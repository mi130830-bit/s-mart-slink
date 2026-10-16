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
        private var lastProcessedKey: String = ""
        private var lastProcessedTime: Long = 0L

        // Listener สำหรับแจ้งเตือนไปยัง Flutter เมื่อแอปเปิดอยู่
        var onNotificationCaptured: ((source: String, amount: Double, text: String) -> Unit)? = null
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

            // 🛑 1. ป้องกัน Echo Loop: บล็อกแอปสนทนา โซเชียล และ Telegram 100%
            val blacklistedPackages = listOf(
                "org.telegram.messenger",
                "org.telegram.plus",
                "org.thunderdog.challegram",
                "telegram",
                "jp.naver.line.android",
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

            val extras = sbn.notification?.extras ?: return

            val title = extras.getString(Notification.EXTRA_TITLE)
                ?: extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
                ?: ""
            val text = extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
                ?: extras.getString(Notification.EXTRA_TEXT)
                ?: ""
            val bigText = extras.getCharSequence(Notification.EXTRA_BIG_TEXT)?.toString()
                ?: ""

            val fullText = "$title $text $bigText".trim()
            if (fullText.isEmpty()) return

            val lowerFullText = fullText.lowercase()

            // 🛑 2. ป้องกันข้อความของบอท / ระบบร้าน (Self-Alert Echo Rejection)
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

            // 🛑 3. กรองยอดเงินออก (Debit / Expense) เด็ดขาดตามคำสั่งพี่ติ: "ดักจับยอดเงินเข้าอย่างเดียวนะ ยอดเงินออกไม่ต้อง"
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

            // ตรวจสอบตัวเลือกธนาคารจาก SharedPreferences
            val checkMungmee = prefs.getBoolean("flutter.payment_listener_mungmee", true)
            val checkMaemanee = prefs.getBoolean("flutter.payment_listener_maemanee", true)
            val checkKshop = prefs.getBoolean("flutter.payment_listener_kshop", true)
            val checkDungngern = prefs.getBoolean("flutter.payment_listener_dungngern", true)
            val checkTtb = prefs.getBoolean("flutter.payment_listener_ttb", true)
            val checkAll = prefs.getBoolean("flutter.payment_listener_all", true)

            var matchedSource: String? = null

            // 1. กรุงศรี มั่งมี ช้อป (หลักของร้าน - กรองเฉพาะกรณีมีเงินเข้า)
            if (checkMungmee && (pkg.contains("mungmee") || lowerFullText.contains("มั่งมี") || (lowerFullText.contains("krungsri") && (lowerFullText.contains("เงินเข้า") || lowerFullText.contains("รับเงิน") || lowerFullText.contains("มีเงินเข้า"))))) {
                matchedSource = "mungmee"
            }
            // 2. แม่มณี / SCB
            else if (checkMaemanee && (pkg.contains("maemanee") || lowerFullText.contains("แม่มณี") || (pkg.contains("scb") && (lowerFullText.contains("เงินเข้า") || lowerFullText.contains("รับเงิน"))))) {
                matchedSource = "maemanee"
            }
            // 3. K SHOP / กสิกร
            else if (checkKshop && (pkg.contains("kshop") || lowerFullText.contains("k shop") || (pkg.contains("kasikorn") && (lowerFullText.contains("เงินเข้า") || lowerFullText.contains("รับเงิน"))))) {
                matchedSource = "kshop"
            }
            // 4. ถุงเงิน / กรุงไทย
            else if (checkDungngern && (pkg.contains("dungngern") || lowerFullText.contains("ถุงเงิน") || (pkg.contains("ktb") && (lowerFullText.contains("เงินเข้า") || lowerFullText.contains("รับเงิน"))))) {
                matchedSource = "dungngern"
            }
            // 5. ttb smart shop
            else if (checkTtb && (pkg.contains("smartshop") || lowerFullText.contains("smart shop") || (pkg.contains("ttb") && (lowerFullText.contains("เงินเข้า") || lowerFullText.contains("รับเงิน"))))) {
                matchedSource = "ttb"
            }
            // 6. ตรวจจับคำทั่วไป (ถ้าเปิดไว้ - บังคับต้องมีคำเงินเข้าชัดเจน)
            else if (checkAll && (lowerFullText.contains("รับเงิน") || lowerFullText.contains("เงินเข้า") || lowerFullText.contains("มีเงินเข้า") || lowerFullText.contains("โอนเข้า") || lowerFullText.contains("ได้รับเงิน")) && lowerFullText.contains("บาท")) {
                matchedSource = "custom"
            }

            if (matchedSource == null) {
                return
            }

            // สกัดยอดเงิน (Amount) จากข้อความ
            val amountRegex = Regex("""(?:ยอดเงิน|ยอด|เงินเข้า|จำนวน|รับเงิน|ได้รับเงิน)?[:\s]*([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*บาท?""")
            val match = amountRegex.find(fullText)
            var amount = 0.0
            if (match != null && match.groupValues.size > 1) {
                val numStr = match.groupValues[1].replace(",", "").trim()
                amount = numStr.toDoubleOrNull() ?: 0.0
            }

            // หากไม่เจอยอดเงิน ลองค้นหาตัวเลขทั่วไปที่อยู่หน้าคำว่า 'บาท'
            if (amount <= 0.0) {
                val fallbackRegex = Regex("""([0-9]{1,3}(?:,[0-9]{3})*(?:\.[0-9]{1,2})?|[0-9]+(?:\.[0-9]{1,2})?)\s*บาท""")
                val fallbackMatch = fallbackRegex.find(fullText)
                if (fallbackMatch != null && fallbackMatch.groupValues.size > 1) {
                    val numStr = fallbackMatch.groupValues[1].replace(",", "").trim()
                    amount = numStr.toDoubleOrNull() ?: 0.0
                }
            }

            // ป้องกันการยิงซ้ำ (Debounce 10 วินาที)
            val currentKey = "$matchedSource:$amount:$fullText"
            val now = System.currentTimeMillis()
            if (currentKey == lastProcessedKey && (now - lastProcessedTime) < 10000L) {
                Log.d(TAG, "Duplicate notification skipped within debounce window: $currentKey")
                return
            }
            lastProcessedKey = currentKey
            lastProcessedTime = now

            Log.i(TAG, "🔔 Payment Captured! Source: $matchedSource, Amount: $amount, Text: $fullText")

            // บันทึก Log ล่าสุดลง SharedPreferences เพื่อให้ UI หน้าจอดูได้
            prefs.edit().apply {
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
            try {
                val json = JSONObject().apply {
                    put("source", source)
                    put("packageName", packageName)
                    put("amount", amount)
                    put("title", title)
                    put("text", text)
                    put("timestamp", timestamp)
                }

                val url = URL(urlStr)
                val conn = url.openConnection() as HttpURLConnection
                conn.requestMethod = "POST"
                conn.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                conn.setRequestProperty("X-Payment-Secret", "SmartPOS-Payment-2026")
                conn.connectTimeout = 6000
                conn.readTimeout = 6000
                conn.doOutput = true

                OutputStreamWriter(conn.outputStream, "UTF-8").use { writer ->
                    writer.write(json.toString())
                    writer.flush()
                }

                val responseCode = conn.responseCode
                Log.i(TAG, "Webhook sent to $urlStr -> Response Code: $responseCode")
                conn.disconnect()
            } catch (e: Exception) {
                Log.e(TAG, "Failed to send webhook to $urlStr: ${e.message}")
            }
        }.start()
    }
}
