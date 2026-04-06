package com.example.socd_v1

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATE_CHANNEL = "socd_v1/app_update"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPDATE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInstalledVersion" -> {
                        try {
                            val packageInfo = packageManager.getPackageInfo(packageName, 0)
                            val buildNumber =
                                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                    packageInfo.longVersionCode
                                } else {
                                    @Suppress("DEPRECATION")
                                    packageInfo.versionCode.toLong()
                                }

                            result.success(
                                mapOf(
                                    "versionName" to (packageInfo.versionName ?: "0.0.0"),
                                    "buildNumber" to buildNumber,
                                    "packageName" to packageName,
                                ),
                            )
                        } catch (error: Exception) {
                            result.error(
                                "version_error",
                                error.message ?: "Unable to read the installed version.",
                                null,
                            )
                        }
                    }

                    "canRequestPackageInstalls" -> {
                        val canInstall =
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                packageManager.canRequestPackageInstalls()
                            } else {
                                true
                            }
                        result.success(canInstall)
                    }

                    "openInstallSettings" -> {
                        try {
                            openInstallSettings()
                            result.success(null)
                        } catch (error: Exception) {
                            result.error(
                                "settings_error",
                                error.message ?: "Unable to open install settings.",
                                null,
                            )
                        }
                    }

                    "installApk" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("path_error", "The APK path is missing.", null)
                            return@setMethodCallHandler
                        }

                        try {
                            installApk(path)
                            result.success(null)
                        } catch (error: Exception) {
                            result.error(
                                "install_error",
                                error.message ?: "Unable to open the package installer.",
                                null,
                            )
                        }
                    }

                    else -> result.notImplemented()
                }
            }
    }

    private fun openInstallSettings() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return
        }

        val intent =
            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                data = Uri.parse("package:$packageName")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        startActivity(intent)
    }

    private fun installApk(path: String) {
        val apkFile = File(path)
        if (!apkFile.exists()) {
            throw IllegalStateException("The downloaded APK could not be found.")
        }

        val apkUri =
            FileProvider.getUriForFile(
                this,
                "$packageName.fileprovider",
                apkFile,
            )

        val installIntent =
            Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(apkUri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                putExtra(Intent.EXTRA_NOT_UNKNOWN_SOURCE, true)
                putExtra(Intent.EXTRA_INSTALLER_PACKAGE_NAME, packageName)
            }

        startActivity(installIntent)
    }
}
