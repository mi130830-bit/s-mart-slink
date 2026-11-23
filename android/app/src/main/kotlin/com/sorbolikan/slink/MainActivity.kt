package com.sorbolikan.slink

import android.content.Context
import android.content.Intent
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.OutputStreamWriter
import java.net.HttpURLConnection
import java.net.URL

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.sorbolikan.slink/payment_listener"
    private var methodChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        methodChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
        methodChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "listenerStatus" -> result.success(PaymentNotificationListenerService.connected)
                "reconnectListener" -> {
                    if (android.os.Build.VERSION.SDK_INT >= 24) {
                        android.service.notification.NotificationListenerService.requestRebind(
                            android.content.ComponentName(this, PaymentNotificationListenerService::class.java))
                    }
                    result.success(true)
                }
                "isPermissionGranted" -> {
                    try {
                        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
                        val isGranted = flat != null && flat.contains(packageName)
                        result.success(isGranted)
                    } catch (e: Exception) {
                        result.success(false)
                    }
                }
                "openPermissionSettings" -> {
                    try {
                        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ERROR", "Cannot open settings: ${e.message}", null)
                    }
                }
                "sendTestWebhook" -> {
                    val amount = call.argument<Double>("amount") ?: 1.0
                    val source = call.argument<String>("source") ?: "mungmee"
                    val text = call.argument<String>("text") ?: "ทดสอบรับเงิน $amount บาท"
                    val targetUrl = call.argument<String>("targetUrl") ?: "https://api.namecheap.work/api/v1/payment/webhook"
                    val argSecret = call.argument<String>("webhookSecret")?.trim().orEmpty()
                    val prefSecret = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
                        .getString("flutter.payment_listener_webhook_secret", "")?.trim().orEmpty()
                    val effectiveSecret = when {
                        argSecret.isNotEmpty() -> argSecret
                        prefSecret.isNotEmpty() -> prefSecret
                        else -> "SmartPOS-Payment-2026"
                    }

                    Thread {
                        try {
                            val json = JSONObject().apply {
                                put("source", "${source}_line")
                                put("packageName", "jp.naver.line.android")
                                put("amount", amount)
                                put("title", "ทดสอบจาก S-Link Admin")
                                put("text", text)
                                put("timestamp", System.currentTimeMillis())
                            }

                            val url = URL(targetUrl)
                            val conn = url.openConnection() as HttpURLConnection
                            conn.requestMethod = "POST"
                            conn.setRequestProperty("Content-Type", "application/json; charset=utf-8")
                            conn.setRequestProperty("X-Payment-Webhook-Key", effectiveSecret)
                            conn.setRequestProperty("X-Payment-Secret", effectiveSecret)
                            conn.connectTimeout = 6000
                            conn.readTimeout = 6000
                            conn.doOutput = true

                            OutputStreamWriter(conn.outputStream, "UTF-8").use { writer ->
                                writer.write(json.toString())
                                writer.flush()
                            }

                            val code = conn.responseCode
                            val responseBody = (if (code in 200..299) conn.inputStream else conn.errorStream)
                                ?.bufferedReader()?.use { it.readText() } ?: "{}"
                            val accepted = try { JSONObject(responseBody).optString("status") == "ok" }
                                catch (_: Exception) { false }
                            conn.disconnect()

                            runOnUiThread {
                                if (code in 200..299 && accepted) {
                                    result.success(mapOf("status" to "ok", "code" to code))
                                } else {
                                    result.error("HTTP_ERROR", "Server responded with code: $code", null)
                                }
                            }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.error("ERROR", "Failed to send: ${e.message}", null)
                            }
                        }
                    }.start()
                }
                else -> {
                    result.notImplemented()
                }
            }
        }

        // เชื่อมโยง Callback จาก Background Service เข้าสู่ Flutter UI
        PaymentNotificationListenerService.onNotificationCaptured = { source, amount, text ->
            runOnUiThread {
                methodChannel?.invokeMethod("onPaymentCaptured", mapOf(
                    "source" to source,
                    "amount" to amount,
                    "text" to text
                ))
            }
        }
    }
}
