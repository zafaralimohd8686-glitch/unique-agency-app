
package com.uniqueagency.app

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {

    private val channelId =
        "unique_agency_admin_requests_v1"

    private var nextId =
        (System.currentTimeMillis() % 1000000000).toInt()

    override fun configureFlutterEngine(
        flutterEngine: FlutterEngine
    ) {

        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "unique_agency/admin_alerts"
        ).setMethodCallHandler { call, result ->

            when (call.method) {

                "requestPermission" -> {

                    ensureChannel()

                    if (
                        Build.VERSION.SDK_INT >= 33 &&
                        checkSelfPermission(
                            Manifest.permission.POST_NOTIFICATIONS
                        ) != PackageManager.PERMISSION_GRANTED
                    ) {

                        val prefs = getSharedPreferences(
                            "unique_agency_notification",
                            MODE_PRIVATE
                        )

                        if (!prefs.getBoolean("asked", false)) {

                            prefs.edit()
                                .putBoolean("asked", true)
                                .apply()

                            requestPermissions(
                                arrayOf(
                                    Manifest.permission.POST_NOTIFICATIONS
                                ),
                                910
                            )
                        }
                    }

                    result.success(null)
                }

                "show" -> {

                    try {

                        result.success(
                            showAlert(
                                call.argument<String>("title")
                                    ?: "Unique Agency",

                                call.argument<String>("body")
                                    ?: "New request"
                            )
                        )

                    } catch (e: Exception) {

                        result.error(
                            "NOTIFICATION_ERROR",
                            e.message,
                            null
                        )
                    }
                }

                else -> result.notImplemented()
            }
        }
    }

    private fun ensureChannel() {

        if (Build.VERSION.SDK_INT >= 26) {

            val manager = getSystemService(
                NotificationManager::class.java
            )

            if (
                manager.getNotificationChannel(channelId)
                == null
            ) {

                val channel = NotificationChannel(
                    channelId,
                    "New orders and payments",
                    NotificationManager.IMPORTANCE_HIGH
                )

                val sound =
                    RingtoneManager.getDefaultUri(
                        RingtoneManager.TYPE_NOTIFICATION
                    )

                val attributes =
                    AudioAttributes.Builder()
                        .setUsage(
                            AudioAttributes.USAGE_NOTIFICATION
                        )
                        .build()

                channel.setSound(
                    sound,
                    attributes
                )

                channel.enableVibration(true)

                channel.lockscreenVisibility =
                    Notification.VISIBILITY_PRIVATE

                manager.createNotificationChannel(
                    channel
                )
            }
        }
    }

    private fun showAlert(
        title: String,
        body: String
    ): Boolean {

        if (
            Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(
                Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }

        val manager = getSystemService(
            NotificationManager::class.java
        )

        if (!manager.areNotificationsEnabled()) {
            return false
        }

        ensureChannel()

        if (
            Build.VERSION.SDK_INT >= 26 &&
            manager.getNotificationChannel(channelId)
                ?.importance ==
                NotificationManager.IMPORTANCE_NONE
        ) {
            return false
        }

        val intent = Intent(
            this,
            MainActivity::class.java
        ).apply {

            flags =
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
        }

        val pending = PendingIntent.getActivity(
            this,
            0,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or
                PendingIntent.FLAG_IMMUTABLE
        )

        val builder =
            if (Build.VERSION.SDK_INT >= 26) {

                Notification.Builder(
                    this,
                    channelId
                )

            } else {

                Notification.Builder(this)
            }

        builder
            .setSmallIcon(
                android.R.drawable.ic_dialog_info
            )
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(
                Notification.BigTextStyle()
                    .bigText(body)
            )
            .setContentIntent(pending)
            .setAutoCancel(true)
            .setVisibility(
                Notification.VISIBILITY_PRIVATE
            )

        if (Build.VERSION.SDK_INT < 26) {

            builder
                .setPriority(
                    Notification.PRIORITY_HIGH
                )
                .setDefaults(
                    Notification.DEFAULT_ALL
                )
        }

        manager.notify(
            nextId++,
            builder.build()
        )

        return true
    }
}
