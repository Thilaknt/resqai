package com.example.mobile_app

import android.Manifest
import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.telephony.SmsManager
import android.telephony.SubscriptionManager
import android.telephony.TelephonyManager
import android.util.Log
import androidx.annotation.NonNull
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.Collections
import java.util.LinkedHashSet
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.example.mobile_app/telephony"
    private val PERMISSION_REQUEST_CODE_SMS = 1001
    private var pendingPermissionResult: MethodChannel.Result? = null
    private val permissionTimeoutHandler = Handler(Looper.getMainLooper())

    // Deduplication cache: tracks recent successful or in-flight SMS transmissions
    private val recentDispatches = Collections.synchronizedSet(LinkedHashSet<String>())

    companion object {
        private const val TAG = "ResQ_Telephony"
        const val ACTION_SMS_SENT = "com.example.mobile_app.SMS_SENT"
        const val ACTION_SMS_DELIVERED = "com.example.mobile_app.SMS_DELIVERED"
        private const val MODEM_TIMEOUT_MS = 20000L
        private const val PERMISSION_TIMEOUT_MS = 12000L

        // Strict safety blocklist: Automated SMS to national emergency numbers is prohibited
        val BLOCKED_SHORTCODES = setOf("112", "100", "101", "102", "108", "911", "999", "000")
    }

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "checkTelephonyCapabilities" -> {
                    val capabilities = checkCapabilities()
                    result.success(capabilities)
                }
                "shouldShowSmsRationale" -> {
                    val shouldShow = ActivityCompat.shouldShowRequestPermissionRationale(
                        this,
                        Manifest.permission.SEND_SMS
                    )
                    result.success(shouldShow)
                }
                "requestSmsPermission" -> {
                    if (hasSmsPermission()) {
                        result.success(true)
                    } else {
                        // Prevent leaking any previous in-flight permission request
                        pendingPermissionResult?.success(false)
                        pendingPermissionResult = result

                        // Watchdog: Ensure the channel NEVER hangs if the OS suppresses the dialog
                        permissionTimeoutHandler.removeCallbacksAndMessages(null)
                        permissionTimeoutHandler.postDelayed({
                            if (pendingPermissionResult != null) {
                                Log.w(TAG, "Watchdog timeout: System permission request timed out or was suppressed by OS")
                                pendingPermissionResult?.success(hasSmsPermission())
                                pendingPermissionResult = null
                            }
                        }, PERMISSION_TIMEOUT_MS)

                        try {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.SEND_SMS),
                                PERMISSION_REQUEST_CODE_SMS
                            )
                        } catch (e: Exception) {
                            Log.e(TAG, "Failed to invoke ActivityCompat.requestPermissions", e)
                            permissionTimeoutHandler.removeCallbacksAndMessages(null)
                            pendingPermissionResult?.success(false)
                            pendingPermissionResult = null
                        }
                    }
                }
                "sendDirectSms" -> {
                    val recipient = call.argument<String>("recipient")
                    val message = call.argument<String>("message")
                    val clientIncidentId = call.argument<String>("clientIncidentId") ?: ""

                    if (recipient.isNullOrBlank() || message.isNullOrBlank()) {
                        result.error("INVALID_ARGUMENTS", "Recipient and message must not be blank", null)
                        return@setMethodCallHandler
                    }

                    sendSmsDirect(recipient, message, clientIncidentId, result)
                }
                else -> {
                    result.notImplemented()
                }
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST_CODE_SMS) {
            permissionTimeoutHandler.removeCallbacksAndMessages(null)
            val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPermissionResult?.success(granted)
            pendingPermissionResult = null
        }
    }

    override fun onDestroy() {
        permissionTimeoutHandler.removeCallbacksAndMessages(null)
        pendingPermissionResult?.success(false)
        pendingPermissionResult = null
        super.onDestroy()
    }

    private fun hasSmsPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.SEND_SMS
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun checkCapabilities(): Map<String, Any?> {
        val packageManager = packageManager
        val hasTelephony = packageManager.hasSystemFeature(PackageManager.FEATURE_TELEPHONY)

        val telephonyManager = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        val hasSim = telephonyManager?.simState == TelephonyManager.SIM_STATE_READY
        val isAirplaneMode = Settings.Global.getInt(
            contentResolver,
            Settings.Global.AIRPLANE_MODE_ON, 0
        ) != 0

        val permissionGranted = hasSmsPermission()
        val canSend = hasTelephony && hasSim && !isAirplaneMode && permissionGranted

        // Query active subscription count where supported (Multi-SIM detection)
        var multiSimDetected = false
        var activeSubCount = if (hasSim) 1 else 0
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.LOLLIPOP_MR1) {
                val subscriptionManager = getSystemService(Context.TELEPHONY_SUBSCRIPTION_SERVICE) as? SubscriptionManager
                if (subscriptionManager != null) {
                    val defaultSubId = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        SubscriptionManager.getDefaultSmsSubscriptionId()
                    } else {
                        -1
                    }
                    if (defaultSubId >= 0 && defaultSubId != SubscriptionManager.INVALID_SUBSCRIPTION_ID) {
                        multiSimDetected = true
                    }
                }
            }
        } catch (e: Exception) {
            Log.d(TAG, "Multi-SIM inspection note: ${e.message}")
        }

        return mapOf(
            "hasTelephony" to hasTelephony,
            "hasSim" to hasSim,
            "isAirplaneMode" to isAirplaneMode,
            "permissionGranted" to permissionGranted,
            "canSend" to canSend,
            "multiSimDetected" to multiSimDetected,
            "activeSubCount" to activeSubCount,
            "carrierName" to (telephonyManager?.networkOperatorName ?: "UNKNOWN")
        )
    }

    private fun sendSmsDirect(
        recipient: String,
        message: String,
        clientIncidentId: String,
        result: MethodChannel.Result
    ) {
        // 1. Permission Check
        if (!hasSmsPermission()) {
            result.success(mapOf(
                "success" to false,
                "status" to "BLOCKED_PERMISSION",
                "clientIncidentId" to clientIncidentId,
                "errorMessage" to "SEND_SMS permission has not been granted by user (BLOCKED_PERMISSION)."
            ))
            return
        }

        // 2. National Emergency Shortcode Safety Policy Check
        val sanitizedRecipient = recipient.trim().replace("[^0-9+]".toRegex(), "")
        if (BLOCKED_SHORTCODES.contains(sanitizedRecipient) || BLOCKED_SHORTCODES.contains(recipient.trim())) {
            result.success(mapOf(
                "success" to false,
                "status" to "BLOCKED_SAFETY_POLICY",
                "clientIncidentId" to clientIncidentId,
                "errorMessage" to "Automated SMS to national emergency service shortcode ($recipient) is strictly blocked by safety policy."
            ))
            return
        }

        // 3. Telephony and Radio Capability Check
        val capabilities = checkCapabilities()
        val hasSim = capabilities["hasSim"] as Boolean
        val isAirplaneMode = capabilities["isAirplaneMode"] as Boolean
        val hasTelephony = capabilities["hasTelephony"] as Boolean

        if (!hasTelephony || !hasSim || isAirplaneMode) {
            val reason = if (isAirplaneMode) "Airplane mode is active."
                         else if (!hasSim) "No active SIM card detected."
                         else "Device lacks telephony radio hardware."
            result.success(mapOf(
                "success" to false,
                "status" to "CELLULAR_UNAVAILABLE",
                "clientIncidentId" to clientIncidentId,
                "errorMessage" to reason
            ))
            return
        }

        // 4. Duplicate Transmission Suppression (Idempotency)
        if (clientIncidentId.isNotBlank() && recentDispatches.contains(clientIncidentId)) {
            Log.i(TAG, "Duplicate SMS request suppressed for $clientIncidentId")
            result.success(mapOf(
                "success" to true,
                "status" to "SENT_TO_MODEM",
                "clientIncidentId" to clientIncidentId,
                "message" to "Transmission accepted previously (duplicate transmission suppressed)."
            ))
            return
        }

        try {
            // 5. Multi-SIM Compatible SmsManager Resolution
            val smsManager: SmsManager = run {
                var subId = -1
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                    subId = SubscriptionManager.getDefaultSmsSubscriptionId()
                }
                if (subId >= 0 && subId != SubscriptionManager.INVALID_SUBSCRIPTION_ID) {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        applicationContext.getSystemService(SmsManager::class.java).createForSubscriptionId(subId)
                    } else {
                        @Suppress("DEPRECATION")
                        SmsManager.getSmsManagerForSubscriptionId(subId)
                    }
                } else {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                        applicationContext.getSystemService(SmsManager::class.java)
                    } else {
                        @Suppress("DEPRECATION")
                        SmsManager.getDefault()
                    }
                }
            }

            val sentIntentFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }

            val requestCode = (clientIncidentId.hashCode() and 0x7FFFFFFF)

            val sentIntent = PendingIntent.getBroadcast(
                this,
                requestCode,
                Intent(ACTION_SMS_SENT).apply {
                    putExtra("clientIncidentId", clientIncidentId)
                    setPackage(packageName)
                },
                sentIntentFlags
            )

            val deliveryIntent = PendingIntent.getBroadcast(
                this,
                requestCode + 1,
                Intent(ACTION_SMS_DELIVERED).apply {
                    putExtra("clientIncidentId", clientIncidentId)
                    setPackage(packageName)
                },
                sentIntentFlags
            )

            val parts = smsManager.divideMessage(message)
            val partsCount = parts.size
            val remainingParts = AtomicInteger(partsCount)
            val hasReplied = AtomicBoolean(false)
            val mainHandler = Handler(Looper.getMainLooper())

            // 6. SENT Broadcast Receiver
            val sentReceiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    val code = resultCode
                    Log.d(TAG, "ACTION_SMS_SENT onReceive code=$code, remaining=${remainingParts.get() - 1}")

                    if (code == Activity.RESULT_OK) {
                        if (remainingParts.decrementAndGet() <= 0) {
                            try {
                                unregisterReceiver(this)
                            } catch (_: Exception) {}

                            if (hasReplied.compareAndSet(false, true)) {
                                if (clientIncidentId.isNotBlank()) {
                                    recentDispatches.add(clientIncidentId)
                                }
                                result.success(mapOf(
                                    "success" to true,
                                    "status" to "SENT_TO_MODEM",
                                    "clientIncidentId" to clientIncidentId,
                                    "partsCount" to partsCount,
                                    "message" to "Transmission accepted by cellular radio modem."
                                ))
                            }
                        }
                    } else {
                        try {
                            unregisterReceiver(this)
                        } catch (_: Exception) {}

                        if (hasReplied.compareAndSet(false, true)) {
                            val statusStr = if (code == SmsManager.RESULT_ERROR_NO_SERVICE || code == SmsManager.RESULT_ERROR_RADIO_OFF) {
                                "CELLULAR_UNAVAILABLE"
                            } else {
                                "FAILED"
                            }
                            result.success(mapOf(
                                "success" to false,
                                "status" to statusStr,
                                "clientIncidentId" to clientIncidentId,
                                "errorCode" to code,
                                "errorMessage" to "Cellular modem transmission error (code: $code)."
                            ))
                        }
                    }
                }
            }

            // 7. DELIVERED Broadcast Receiver (DLR Tracking)
            val deliveryReceiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context?, intent: Intent?) {
                    try {
                        unregisterReceiver(this)
                    } catch (_: Exception) {}
                    val incId = intent?.getStringExtra("clientIncidentId") ?: clientIncidentId
                    Log.i(TAG, "Carrier SMSC confirmed delivery receipt for $incId (code: $resultCode).")
                }
            }

            // Register receivers with API 33+ RECEIVER_NOT_EXPORTED flag
            val sentFilter = IntentFilter(ACTION_SMS_SENT)
            val deliveryFilter = IntentFilter(ACTION_SMS_DELIVERED)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(sentReceiver, sentFilter, Context.RECEIVER_NOT_EXPORTED)
                registerReceiver(deliveryReceiver, deliveryFilter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                registerReceiver(sentReceiver, sentFilter)
                registerReceiver(deliveryReceiver, deliveryFilter)
            }

            // 8. Modem Hang Protection Timeout (20 seconds)
            val timeoutRunnable = Runnable {
                try {
                    unregisterReceiver(sentReceiver)
                } catch (_: Exception) {}
                try {
                    unregisterReceiver(deliveryReceiver)
                } catch (_: Exception) {}

                if (hasReplied.compareAndSet(false, true)) {
                    Log.w(TAG, "Modem timeout: no broadcast received within ${MODEM_TIMEOUT_MS}ms")
                    result.success(mapOf(
                        "success" to false,
                        "status" to "MODEM_TIMEOUT",
                        "clientIncidentId" to clientIncidentId,
                        "errorMessage" to "Cellular radio modem did not acknowledge SMS transmission within 20s timeout."
                    ))
                }
            }
            mainHandler.postDelayed(timeoutRunnable, MODEM_TIMEOUT_MS)

            // 9. Dispatch via SmsManager
            if (parts.size > 1) {
                val sentIntents = ArrayList<PendingIntent>()
                val deliveryIntents = ArrayList<PendingIntent>()
                for (i in parts.indices) {
                    sentIntents.add(sentIntent)
                    deliveryIntents.add(deliveryIntent)
                }
                smsManager.sendMultipartTextMessage(recipient, null, parts, sentIntents, deliveryIntents)
            } else {
                smsManager.sendTextMessage(recipient, null, message, sentIntent, deliveryIntent)
            }

        } catch (e: Exception) {
            Log.e(TAG, "SMS dispatch exception", e)
            result.success(mapOf(
                "success" to false,
                "status" to "FAILED",
                "clientIncidentId" to clientIncidentId,
                "errorMessage" to (e.message ?: "Unknown platform exception during SMS transmission.")
            ))
        }
    }
}
