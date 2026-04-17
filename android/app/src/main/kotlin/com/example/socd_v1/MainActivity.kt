package com.example.socd_v1

import android.app.DownloadManager
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest

class MainActivity : FlutterActivity() {
    companion object {
        private const val UPDATE_CHANNEL = "socd_v1/app_update"
    }

    private class AppUpdateValidationException(
        val errorCode: String,
        override val message: String,
    ) : IllegalStateException(message)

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

                    "enqueuePublicApkDownload" -> {
                        val url = call.argument<String>("url")
                        val fileName = call.argument<String>("fileName")
                        if (url.isNullOrBlank()) {
                            result.error("download_error", "The APK download URL is missing.", null)
                            return@setMethodCallHandler
                        }

                        try {
                            enqueuePublicApkDownload(url, fileName ?: "safe_trike_update.apk")
                            result.success(null)
                        } catch (error: Exception) {
                            result.error(
                                "download_error",
                                error.message ?: "Unable to save the release APK to Downloads.",
                                null,
                            )
                        }
                    }

                    "openUninstallScreen" -> {
                        try {
                            openUninstallScreen()
                            result.success(null)
                        } catch (error: Exception) {
                            result.error(
                                "uninstall_error",
                                error.message ?: "Unable to open the uninstall screen.",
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
                        } catch (error: AppUpdateValidationException) {
                            result.error(error.errorCode, error.message, null)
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

    private fun enqueuePublicApkDownload(url: String, fileName: String) {
        val downloadManager =
            getSystemService(DOWNLOAD_SERVICE) as? DownloadManager
                ?: throw IllegalStateException("Android Download Manager is unavailable.")

        val request =
            DownloadManager.Request(Uri.parse(url)).apply {
                setTitle("Safe Trike update")
                setDescription("Downloading the latest Safe Trike release APK.")
                setMimeType("application/vnd.android.package-archive")
                setNotificationVisibility(DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED)
                setAllowedOverMetered(true)
                setAllowedOverRoaming(true)
                setVisibleInDownloadsUi(true)
                setDestinationInExternalPublicDir(Environment.DIRECTORY_DOWNLOADS, fileName)
            }

        downloadManager.enqueue(request)
    }

    private fun openUninstallScreen() {
        val intent =
            Intent(Intent.ACTION_DELETE).apply {
                data = Uri.parse("package:$packageName")
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
        startActivity(intent)
    }

    private fun installApk(path: String) {
        val apkFile = File(path)
        if (!apkFile.exists()) {
            throw AppUpdateValidationException(
                "apk_missing",
                "The downloaded APK could not be found.",
            )
        }

        validateDownloadedApk(apkFile)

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

    private fun validateDownloadedApk(apkFile: File) {
        val archiveInfo =
            readArchivePackageInfo(apkFile)
                ?: throw AppUpdateValidationException(
                    "invalid_apk",
                    "The downloaded update could not be read as a valid APK.",
                )

        if (archiveInfo.packageName != packageName) {
            throw AppUpdateValidationException(
                "wrong_package",
                "The downloaded APK is for ${archiveInfo.packageName}, not $packageName.",
            )
        }

        val installedInfo = readInstalledPackageInfo()
        val installedVersionCode = readVersionCode(installedInfo)
        val archiveVersionCode = readVersionCode(archiveInfo)

        if (archiveVersionCode <= installedVersionCode) {
            throw AppUpdateValidationException(
                "version_not_newer",
                "The downloaded APK is not newer than the installed app. " +
                    "Installed: ${installedInfo.versionName ?: "unknown"}+$installedVersionCode. " +
                    "Downloaded: ${archiveInfo.versionName ?: "unknown"}+$archiveVersionCode.",
            )
        }

        val installedCertificates = readSigningDigests(installedInfo)
        val archiveCertificates = readSigningDigests(archiveInfo)

        if (
            installedCertificates.isNotEmpty() &&
            archiveCertificates.isNotEmpty() &&
            installedCertificates != archiveCertificates
        ) {
            val debugHint =
                if (isInstalledBuildDebuggable()) {
                    " The currently installed app looks like a debug/development build."
                } else {
                    ""
                }

            throw AppUpdateValidationException(
                "signature_mismatch",
                "This update was signed with a different certificate than the " +
                    "installed app.$debugHint Uninstall the current Safe Trike app " +
                    "first, then install the release APK.",
            )
        }
    }

    private fun readInstalledPackageInfo(): PackageInfo =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageInfo(
                packageName,
                PackageManager.PackageInfoFlags.of(packageInfoFlags().toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageInfo(packageName, packageInfoFlags())
        }

    private fun readArchivePackageInfo(apkFile: File): PackageInfo? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            packageManager.getPackageArchiveInfo(
                apkFile.absolutePath,
                PackageManager.PackageInfoFlags.of(packageInfoFlags().toLong()),
            )
        } else {
            @Suppress("DEPRECATION")
            packageManager.getPackageArchiveInfo(apkFile.absolutePath, packageInfoFlags())
        }

    private fun packageInfoFlags(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            PackageManager.GET_SIGNING_CERTIFICATES
        } else {
            @Suppress("DEPRECATION")
            PackageManager.GET_SIGNATURES
        }

    private fun readVersionCode(packageInfo: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            packageInfo.longVersionCode
        } else {
            @Suppress("DEPRECATION")
            packageInfo.versionCode.toLong()
        }

    private fun readSigningDigests(packageInfo: PackageInfo): Set<String> {
        val signatures =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val signingInfo = packageInfo.signingInfo ?: return emptySet()
                if (signingInfo.hasMultipleSigners()) {
                    signingInfo.apkContentsSigners.orEmpty()
                } else {
                    signingInfo.signingCertificateHistory.orEmpty()
                }
            } else {
                @Suppress("DEPRECATION")
                packageInfo.signatures.orEmpty()
            }

        return signatures
            .map { signature ->
                MessageDigest
                    .getInstance("SHA-256")
                    .digest(signature.toByteArray())
                    .joinToString(separator = "") { byte -> "%02X".format(byte) }
            }.toSet()
    }

    private fun isInstalledBuildDebuggable(): Boolean =
        (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
}
