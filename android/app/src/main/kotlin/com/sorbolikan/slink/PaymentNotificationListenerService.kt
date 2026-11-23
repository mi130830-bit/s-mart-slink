package com.sorbolikan.slink

import android.app.Notification
import android.content.Context
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.util.Log
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL

class PaymentNotificationListenerService : NotificationListenerService() {

    companion object {
        private const val TAG = "PaymentListener"
        @Volatile var connected = false
        private var lastProcessedKey: String = ""
        private var lastProcessedTime: Long = 0L

        // Listener สำหรับแจ้งเตือนไปยัง Flutter เมื่อแอปเปิดอยู่
        var onNotificationCaptured: ((source: String, amount: Double, text: String) -> Unit)? = null
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        connected = true
    }

    override fun onListenerDisconnected() {
        connected = false
        super.onListenerDisconnected()
        if (android.os.Build.VERSION.SDK_INT >= 24) {
            requestRebind(android.content.ComponentName(this, PaymentNotificationListenerService::class.java))
        }
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        if (sbn == null) return

        try {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            val isEnabled = prefs.getBoolean("flutter.payment_listener_enabled", false)
            if (!isEnabled) {
                return
            }

            val pkg = sbn.packageName?.lowercase() ?: ""

            // 🛑 1. ป้องกัน Echo Loop: บล็อกแอปสนทนาอื่นๆ โซเชียล และ Telegram 100%
            val blacklistedPackages = listOf(
                "org.telegram.messenger",
                "org.telegram.plus",
                "org.thunderdog.challegram",
                "telegram",
                "com.facebook.orca",
                "com.discord",
                "com.slack",
                "com.google.android.talk"
            )
            for (bp in blacklistedPackages) {
                if (pkg.contains(bp)) {
                    return
                }
            }

            // 🛑 2. กรองเฉพาะ LINE เท่านั้นตามคำสั่งพี่ติ: "ลองเปลี่ยนตรวจจับจากไลน์ ไม่ต้องตรวจจาก app ธนาคาร"
            if (pkg != "jp.naver.line.android") {
                return
            }

            prefs.edit().putLong("flutter.payment_listener_last_line", System.currentTimeMillis()).apply()
            val extras = sbn.notification?.extras ?: return

            val title = extras.getString(Notification.EXTRA_TITLE)
                ?: extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
                ?: ""
            val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
                ?: extras.getString(Notification.EXTRA_TEXT)
                ?: ""
            val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
                ?: ""

            // ใช้ bigText เป็นหลักหากมี (เพราะมักเป็นข้อความเต็ม) ถ้าไม่มีใช้ text เพื่อป้องกันข้อความซ้ำซ้อน
            val messageBody = when {
                bigText.isNotEmpty() -> bigText
                text.isNotEmpty() -> text
                else -> extras.getCharSequenceArray(Notification.EXTRA_TEXT_LINES)
                    ?.joinToString("\n") ?: ""
            }

            val fullText = "$title $messageBody".trim()
            if (fullText.isEmpty()) return

            val lowerFullText = fullText.lowercase()

            // 🛑 3. ป้องกันข้อความของบอท / ระบบร้าน (Self-Alert Echo Rejection)
            val selfKeywords = listOf(
                "pos notfy",
                "pos notify",
                "เงินเข้าบัญชีร้านค้า!",
                "ระบบแจ้งเตือนร้านค้า",
                "ช่องทาง:"
            )
            for (sk in selfKeywords) {
                if (lowerFullText.contains(sk)) {
                    Log.d(TAG, "Self-notification / Echo loop rejected: $sk")
                    return
                }
            }

            // 🛑 4. กรองยอดเงินออก (Debit / Expense) เด็ดขาด
            val debitKeywords = listOf(
                "โอนเงินสำเร็จ",
                "โอนเงินให้",
                "คุณได้โอนเงิน",
                "โอนไปยัง",
                "โอนให้",
                "โอนออก",
                "เงินออก",
                "หักบัญชี",
                "หักเงิน",
                "ถอนเงิน",
                "ชำระเงิน",
                "ชำระค่า",
                "จ่ายเงิน",
                "จ่ายบิล",
                "ซื้อสินค้า",
                "สแกนจ่าย",
                "ตัดเงิน",
                "ค่าธรรมเนียม"
            )
            for (dk in debitKeywords) {
                if (lowerFullText.contains(dk)) {
                    Log.d(TAG, "Outgoing/Debit transaction skipped: $dk")
                    return
                }
            }

            // 🛑 5. เน้นเฉพาะ "เงินเข้า" และ "รับเงิน" ชัดเจนตามคำสั่งพี่ติ: "เน้นที่เงินเข้า รับเงงินนะ"
            val incomingKeywords = listOf(
                "เงินเข้า",
                "รับเงิน",
                "มีเงินเข้า",
                "ได้รับเงิน",
                "โอนเข้า",
                "เงินโอนเข้า",
                "รับโอน",
                "ยอดเงินเข้า",
                "รับชำระ"
            )
            var hasIncomingKeyword = false
            for (ik in incomingKeywords) {
                if (lowerFullText.contains(ik)) {
                    hasIncomingKeyword = true
                    break
                }
            }
            if (!hasIncomingKeyword) {
                // ข้ามแชทคุยเล่นทั่วไปบน LINE ที่ไม่มีคีย์เวิร์ดเงินเข้า
                return
            }

            // สกัดแหล่งที่มาของธนาคารจาก LINE แจ้งเตือน
            var matchedSource = "line_payment"
            if (lowerFullText.contains("kbank") || lowerFullText.contains("k plus") || lowerFullText.contains("กสิกร")) {
                matchedSource = "kbank_line"
            } else if (lowerFullText.contains("scb") || lowerFullText.contains("ไทยพาณิชย์") || lowerFullText.contains("แม่มณี")) {
                matchedSource = "scb_line"
            } else if (lowerFullText.contains("krungthai") || lowerFullText.contains("connext") || lowerFullText.contains("กรุงไทย")) {
                matchedSource = "krungthai_line"
            } else if (lowerFullText.contains("krungsri") || lowerFullText.contains("กรุงศรี") || lowerFullText.contains("simple") || lowerFullText.contains("มั่งมี")) {
                matchedSource = "krungsri_line"
            } else if (lowerFullText.contains("ttb") || lowerFullText.contains("tmb")) {
                matchedSource = "ttb_line"
            } else if (lowerFullText.contains("gsb") || lowerFullText.contains("ออมสิน")) {
                matchedSource = "gsb_line"
            }

            // สกัดยอดเงิน (Amount) จากข้อความ (รองรับทั้ง "บาท" และ "บ.")
            val amountRegex = Regex("""(?:ยอดเงิน|ยอด|เงินเข้า|จำนวนเงิน|จำนวน|รับเงิน|ได้รับเงิน)?[:\s]*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*(?:บาท|บ\.)""")
            val match = amountRegex.find(fullText)
            var amount = 0.0
            if (match != null && match.groupValues.size > 1) {
                val numStr = match.groupValues[1].replace(",", "").trim()
                amount = numStr.toDoubleOrNull() ?: 0.0
            }

            // หากไม่เจอยอดเงิน ลองค้นหาตัวเลขทั่วไปที่อยู่หน้าคำว่า 'บาท' หรือ 'บ.'
            if (amount <= 0.0) {
                val fallbackRegex = Regex("""([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*(?:บาท|บ\.)""")
                val fallbackMatch = fallbackRegex.find(fullText)
                if (fallbackMatch != null && fallbackMatch.groupValues.size > 1) {
                    val numStr = fallbackMatch.groupValues[1].replace(",", "").trim()
                    amount = numStr.toDoubleOrNull() ?: 0.0
                }
            }

            if (amount <= 0.0) {
                return
            }

            // ป้องกันการยิงซ้ำ (Debounce 15 วินาที สำหรับแหล่งที่มา + ยอดเงินเดียวกัน ไม่นำ fullText มารวมเพื่อบล็อก stage event ในเสี้ยววินาที)
            val currentKey = "$matchedSource:$fullText"
            val now = System.currentTimeMillis()
            if (currentKey == lastProcessedKey && (now - lastProcessedTime) < 15000L) {
                Log.d(TAG, "Duplicate notification skipped within debounce window: $currentKey")
                return
            }
            lastProcessedKey = currentKey
            lastProcessedTime = now

            Log.i(TAG, "Payment captured; forwarding to server")

            // บันทึก Log ล่าสุดลง SharedPreferences เพื่อให้ UI หน้าจอดูได้
            prefs.edit().apply {
                putString("flutter.payment_listener_delivery", "กำลังส่งถึงเซิร์ฟเวอร์…")
                putString("flutter.payment_listener_last_source", matchedSource)
                putString("flutter.payment_listener_last_amount", amount.toString())
                putString("flutter.payment_listener_last_text", fullText)
                putLong("flutter.payment_listener_last_timestamp", now)
                apply()
            }

            // ส่งข้อมูลไปยัง Flutter UI หากแอปเปิดอยู่
            onNotificationCaptured?.invoke(matchedSource, amount, fullText)

            // ยิง HTTP Webhook ไปยัง Backend ใน Background Thread
            val targetUrl = prefs.getString("flutter.payment_listener_target_url", "https://api.namecheap.work/api/v1/payment/webhook")
                ?: "https://api.namecheap.work/api/v1/payment/webhook"

            sendWebhook(
                urlStr = targetUrl,
                source = matchedSource,
                packageName = pkg,
                amount = amount,
                title = title,
                text = fullText,
                timestamp = now
            )

        } catch (e: Exception) {
            Log.e(TAG, "Error in onNotificationPosted", e)
        }
    }

    private fun sendWebhook(
        urlStr: String,
        source: String,
        packageName: String,
        amount: Double,
        title: String,
        text: String,
        timestamp: Long
    ) {
        Thread {
            val prefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            fun status(message: String) {
                // An older request must not overwrite the newest capture's status.
                if (prefs.getLong("flutter.payment_listener_last_timestamp", 0L) == timestamp) {
                    prefs.edit().putString("flutter.payment_listener_delivery", message).apply()
                }
            }
            val json = JSONObject().apply {
                put("source", source)
                put("packageName", packageName)
                put("amount", amount)
                put("title", title)
                put("text", text)
                put("timestamp", timestamp)
            }
            // Three bounded attempts stay inside the server's 60-second dedup window.
            for (attempt in 1..3) {
                var conn: HttpURLConnection? = null
                try {
                    conn = URL(urlStr).openConnection() as HttpURLConnection
                    conn.requestMethod = "POST"
                    conn.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                    val customSecret = prefs.getString("flutter.payment_listener_webhook_secret", "")?.trim().orEmpty()
                    val effectiveSecret = if (customSecret.isNotEmpty()) customSecret else "SmartPOS-Payment-2026"
                    conn.setRequestProperty("X-Payment-Webhook-Key", effectiveSecret)
                    conn.setRequestProperty("X-Payment-Secret", effectiveSecret)
                    conn.connectTimeout = 6000
                    conn.readTimeout = 6000
                    conn.doOutput = true
                    OutputStreamWriter(conn.outputStream, "UTF-8").use { it.write(json.toString()) }
                    val code = conn.responseCode
                    val stream = if (code in 200..299) conn.inputStream else conn.errorStream
                    val body = stream?.bufferedReader()?.use { it.readText() } ?: ""
                    val result = try { JSONObject(body) } catch (_: Exception) { JSONObject() }
                    val accepted = result.optString("status") == "ok"
                    val duplicate = result.optString("status") == "ignored" &&
                        result.optString("reason").startsWith("Duplicate payment notification")
                    if (code in 200..299 && (accepted || duplicate)) {
                        status(if (duplicate) "เซิร์ฟเวอร์ข้ามรายการซ้ำ — ตรวจยอดที่ POS" else "ส่งถึงเซิร์ฟเวอร์แล้ว — ตรวจเสียงที่ POS")
                        return@Thread
                    }
                    if (code in 200..499) {
                        status("เซิร์ฟเวอร์ไม่รับรายการ (HTTP $code) — ตรวจการตั้งค่า")
                        return@Thread
                    }
                } catch (_: Exception) {
                    // Retry a transient network failure without logging banking text.
                } finally {
                    conn?.disconnect()
                }
                if (attempt < 3) {
                    status("เน็ตขัดข้อง กำลังส่งซ้ำ ($attempt/3)…")
                    Thread.sleep(1000L)
                }
            }
            status("ส่งไม่สำเร็จหลังลอง 3 ครั้ง — ตรวจเน็ตและตรวจยอดรายการนี้ที่ POS")
        }.start()
    }
}
