package com.example.borrow_ledger

import android.content.Intent
import android.net.Uri
import java.io.File
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private companion object {
        const val UPI_CHANNEL = "com.example.borrow_ledger/upi"
        const val RECEIPT_BACKUP_CHANNEL = "com.example.borrow_ledger/receipt_backup"
        const val SAVE_BACKUP_REQUEST = 61942
        const val OPENED = "launched"
        const val UNAVAILABLE = "unavailable"

        val KNOWN_UPI_PACKAGES = mapOf(
            "com.google.android.apps.nbu.paisa.user" to "Google Pay",
            "com.phonepe.app" to "PhonePe",
            "net.one97.paytm" to "Paytm",
            "in.org.npci.upiapp" to "BHIM",
            "in.amazon.mShop.android.shopping" to "Amazon",
            "com.mobikwik_new" to "MobiKwik",
            "com.freecharge.android" to "Freecharge",
            "com.myairtel" to "Airtel Thanks",
            "com.dreamplug.androidapp" to "CRED",
        )
    }

    private var pendingBackupSaveResult: MethodChannel.Result? = null
    private var pendingBackupSourcePath: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UPI_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getUpiApps" -> result.success(findUpiApps().map { it.toMap() })
                    "openUpiApp" -> openUpiApp(call.argument<String>("packageName"), result)

                    else -> result.notImplemented()
                }
            }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            RECEIPT_BACKUP_CHANNEL,
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveBackup" -> saveBackup(
                    call.argument<String>("sourcePath"),
                    call.argument<String>("fileName"),
                    result,
                )
                else -> result.notImplemented()
            }
        }
    }

    private fun saveBackup(
        sourcePath: String?,
        fileName: String?,
        result: MethodChannel.Result,
    ) {
        if (sourcePath.isNullOrBlank() || fileName.isNullOrBlank()) {
            result.error("invalid_arguments", "Backup path is missing.", null)
            return
        }
        if (pendingBackupSaveResult != null) {
            result.error("operation_in_progress", "Another save is in progress.", null)
            return
        }

        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
            addCategory(Intent.CATEGORY_OPENABLE)
            type = "application/octet-stream"
            putExtra(Intent.EXTRA_TITLE, fileName)
        }
        pendingBackupSaveResult = result
        pendingBackupSourcePath = sourcePath
        try {
            startActivityForResult(intent, SAVE_BACKUP_REQUEST)
        } catch (error: Exception) {
            pendingBackupSaveResult = null
            pendingBackupSourcePath = null
            result.error("save_picker_failed", error.message, null)
        }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != SAVE_BACKUP_REQUEST) return

        val result = pendingBackupSaveResult ?: return
        val sourcePath = pendingBackupSourcePath
        pendingBackupSaveResult = null
        pendingBackupSourcePath = null
        if (resultCode != RESULT_OK || data?.data == null) {
            result.success(null)
            return
        }

        try {
            val source = File(sourcePath ?: throw IllegalStateException("Backup source is missing."))
            val destination = contentResolver.openOutputStream(data.data!!)
                ?: throw IllegalStateException("Could not open the selected destination.")
            source.inputStream().use { input ->
                destination.use { output -> input.copyTo(output) }
            }
            result.success(data.data.toString())
        } catch (error: Exception) {
            result.error("save_failed", error.message, null)
        }
    }

    private fun findUpiApps(): List<UpiApp> {
        val upiIntent = Intent(Intent.ACTION_VIEW, Uri.parse("upi://pay"))
        val intentApps = packageManager
            .queryIntentActivities(upiIntent, 0)
            .mapNotNull { resolveInfo ->
                val packageName = resolveInfo.activityInfo.packageName
                val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
                    ?: return@mapNotNull null
                val label = packageManager
                    .getApplicationLabel(resolveInfo.activityInfo.applicationInfo)
                    .toString()
                UpiApp(
                    packageName = packageName,
                    label = label,
                    launchIntent = launchIntent,
                )
            }

        val knownApps = KNOWN_UPI_PACKAGES.mapNotNull { (packageName, fallbackLabel) ->
            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
                ?: return@mapNotNull null
            val label = runCatching {
                packageManager.getApplicationLabel(
                    packageManager.getApplicationInfo(packageName, 0),
                ).toString()
            }.getOrDefault(fallbackLabel)
            UpiApp(
                packageName = packageName,
                label = label,
                launchIntent = launchIntent,
            )
        }

        val upiApps = (intentApps + knownApps)
            .filter { it.packageName != packageName }
            .distinctBy { it.packageName }
            .sortedBy { it.label.lowercase() }

        return upiApps
    }

    private fun openUpiApp(packageName: String?, result: MethodChannel.Result) {
        if (packageName.isNullOrBlank()) {
            result.success(UNAVAILABLE)
            return
        }

        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        if (launchIntent == null) {
            result.success(UNAVAILABLE)
            return
        }

        try {
            startActivity(launchIntent)
            result.success(OPENED)
        } catch (_: Exception) {
            result.success(UNAVAILABLE)
        }
    }

    private data class UpiApp(
        val packageName: String,
        val label: String,
        val launchIntent: Intent,
    ) {
        fun toMap(): Map<String, String> = mapOf(
            "packageName" to packageName,
            "label" to label,
        )
    }
}
