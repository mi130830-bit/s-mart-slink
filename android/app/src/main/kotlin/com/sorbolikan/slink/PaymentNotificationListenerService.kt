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

            // ตรวจสอบตัวเลือกธนาคารจาก SharedPreferences
            val checkMungmee = prefs.getBoolean("flutter.payment_listener_mungmee", true)
            val checkMaemanee = prefs.getBoolean("flutter.payment_listener_maemanee", true)
            val checkKshop = prefs.getBoolean("flutter.payment_listener_kshop", true)
            val checkDungngern = prefs.getBoolean("flutter.payment_listener_dungngern", true)
            val checkTtb = prefs.getBoolean("flutter.payment_listener_ttb", true)
            val checkAll = prefs.getBoolean("flutter.payment_listener_all", true)

            var matchedSource: String? = null

            // 1. กรุงศรี มั่งมี ช้อป (หลักของร้าน)
            if (checkMungmee && (pkg.contains("mungmee") || fullText.contains("มั่งมี") || fullText.contains("krungsri"))) {
                matchedSource = "mungmee"
            }
            // 2. แม่มณี / SCB
            else if (checkMaemanee && (pkg.contains("maemanee") || pkg.contains("scb") || fullText.contains("แม่มณี"))) {
                matchedSource = "maemanee"
            }
            // 3. K SHOP / กสิกร
            else if (checkKshop && (pkg.contains("kshop") || pkg.contains("kasikorn") || fullText.contains("k shop", ignoreCase = true))) {
                matchedSource = "kshop"
            }
            // 4. ถุงเงิน / กรุงไทย
            else if (checkDungngern && (pkg.contains("dungngern") || pkg.contains("ktb") || fullText.contains("ถุงเงิน"))) {
                matchedSource = "dungngern"
            }
            // 5. ttb smart shop
            else if (checkTtb && (pkg.contains("smartshop") || pkg.contains("ttb") || fullText.contains("smart shop", ignoreCase = true))) {
                matchedSource = "ttb"
            }
            // 6. ตรวจจับคำทั่วไป (ถ้าเปิดไว้)
            else if (checkAll && (fullText.contains("รับเงิน") || fullText.contains("เงินเข้า") || fullText.contains("โอนเข้า")) && fullText.contains("บาท")) {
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

            // ป้องกันการยิงซ้ำ (Debounce 3 วินาที)
            val currentKey = "$matchedSource:$amount:$fullText"
            val now = System.currentTimeMillis()
            if (currentKey == lastProcessedKey && (now - lastProcessedTime) < 3500L) {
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
