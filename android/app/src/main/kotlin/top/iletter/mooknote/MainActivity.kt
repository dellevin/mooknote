package top.iletter.mooknote

import android.app.Activity
import android.app.ActivityManager
import android.content.ComponentName
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.provider.OpenableColumns
import com.umeng.commonsdk.UMConfigure
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.net.Inet4Address
import java.net.NetworkInterface
import java.util.Collections

class MainActivity : FlutterActivity() {

    private val CHANNEL = "top.iletter.mooknote/icon"
    private val UMENG_PRIVACY_CHANNEL = "top.iletter.mooknote/umeng_privacy"
    private val IMAGE_SAVE_CHANNEL = "top.iletter.mooknote/image_save"
    private val FILE_EXPORT_CHANNEL = "top.iletter.mooknote/file_export"
    private val IMAGE_SAVE_REQUEST_CODE = 8472
    private val FILE_EXPORT_REQUEST_CODE = 8473
    private val LAN_SYNC_CHANNEL = "top.iletter.mooknote/lan_sync"
    private val DEBUG_STATS_CHANNEL = "top.iletter.mooknote/debug_stats"
    private var multicastLock: WifiManager.MulticastLock? = null
    private var pendingImageSaveResult: MethodChannel.Result? = null
    private var pendingImageBytes: ByteArray? = null
    private var pendingFileExportResult: MethodChannel.Result? = null
    private var pendingFileExportSourcePath: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, UMENG_PRIVACY_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "preInit" -> {
                    val appKey = call.argument<String>("appKey")
                    val channel = call.argument<String>("channel")
                    if (appKey.isNullOrBlank() || channel.isNullOrBlank()) {
                        result.error("INVALID_ARGUMENT", "appKey and channel are required", null)
                    } else {
                        try {
                            UMConfigure.preInit(applicationContext, appKey, channel)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("UMENG_PRE_INIT_FAILED", e.message, null)
                        }
                    }
                }
                "submitPolicyGrantResult" -> {
                    val granted = call.argument<Boolean>("granted")
                    if (granted == null) {
                        result.error("INVALID_ARGUMENT", "granted is required", null)
                    } else {
                        try {
                            UMConfigure.submitPolicyGrantResult(applicationContext, granted)
                            result.success(null)
                        } catch (e: Exception) {
                            result.error("UMENG_POLICY_RESULT_FAILED", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "switchIcon" -> {
                    val iconName = call.argument<String>("iconName")
                    if (iconName != null) {
                        switchLauncherIcon(iconName)
                        result.success(true)
                    } else {
                        result.error("INVALID_ARGUMENT", "iconName is required", null)
                    }
                }
                "getCurrentIcon" -> {
                    result.success(getCurrentIcon())
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, DEBUG_STATS_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getMemoryStats" -> {
                    Thread {
                        try {
                            val stats = getMemoryStats()
                            runOnUiThread { result.success(stats) }
                        } catch (e: Exception) {
                            runOnUiThread {
                                result.error("MEMORY_STATS_FAILED", e.message, null)
                            }
                        }
                    }.start()
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LAN_SYNC_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "acquireMulticastLock" -> {
                    try {
                        if (multicastLock?.isHeld != true) {
                            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
                            multicastLock = wifi.createMulticastLock("mooknote_lan_sync").apply {
                                setReferenceCounted(false)
                                acquire()
                            }
                        }
                        result.success(null)
                    } catch (e: Exception) {
                        result.error("MULTICAST_LOCK", e.message, null)
                    }
                }
                "getBroadcastAddresses" -> {
                    try {
                        val addresses = Collections.list(NetworkInterface.getNetworkInterfaces())
                            .filter { it.isUp && !it.isLoopback }
                            .flatMap { it.interfaceAddresses }
                            .mapNotNull { address ->
                                if (address.address is Inet4Address) address.broadcast?.hostAddress else null
                            }
                            .distinct()
                        result.success(addresses)
                    } catch (e: Exception) {
                        result.error("BROADCAST_ADDRESSES", e.message, null)
                    }
                }
                "releaseMulticastLock" -> {
                    if (multicastLock?.isHeld == true) multicastLock?.release()
                    multicastLock = null
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, FILE_EXPORT_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveFileFromPath" -> {
                    val sourcePath = call.argument<String>("sourcePath")
                    val fileName = call.argument<String>("fileName")
                    val mimeType = call.argument<String>("mimeType") ?: "*/*"
                    if (sourcePath.isNullOrBlank() || fileName.isNullOrBlank()) {
                        result.error("INVALID_ARGUMENT", "sourcePath and fileName are required", null)
                    } else if (!File(sourcePath).isFile) {
                        result.error("SOURCE_NOT_FOUND", "Source file does not exist", null)
                    } else if (pendingFileExportResult != null) {
                        result.error("SAVE_IN_PROGRESS", "Another file is being saved", null)
                    } else {
                        pendingFileExportResult = result
                        pendingFileExportSourcePath = sourcePath
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = mimeType
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        try {
                            startActivityForResult(intent, FILE_EXPORT_REQUEST_CODE)
                        } catch (e: Exception) {
                            pendingFileExportResult = null
                            pendingFileExportSourcePath = null
                            result.error("OPEN_DOCUMENT_FAILED", e.message, null)
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, IMAGE_SAVE_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "saveImage" -> {
                    val bytes = call.argument<ByteArray>("bytes")
                    val fileName = call.argument<String>("fileName")
                    val mimeType = call.argument<String>("mimeType") ?: "image/png"
                    if (bytes == null || fileName.isNullOrBlank()) {
                        result.error("INVALID_ARGUMENT", "bytes and fileName are required", null)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        Thread {
                            try {
                                val uri = saveImageWithMediaStore(bytes, fileName, mimeType)
                                runOnUiThread { result.success(uri?.toString()) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("SAVE_FAILED", e.message, null) }
                            }
                        }.start()
                    } else if (pendingImageSaveResult != null) {
                        result.error("SAVE_IN_PROGRESS", "Another image is being saved", null)
                    } else {
                        pendingImageSaveResult = result
                        pendingImageBytes = bytes
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = mimeType
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        startActivityForResult(intent, IMAGE_SAVE_REQUEST_CODE)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /// 统计本应用全部进程的 PSS 内存总和（KB）与进程数，供调试悬浮窗显示。
    private fun getMemoryStats(): Map<String, Any> {
        val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val processPrefix = "$packageName:"
        val pids = activityManager.runningAppProcesses
            ?.filter {
                it.processName == packageName || it.processName.startsWith(processPrefix)
            }
            ?.mapTo(mutableSetOf()) { it.pid }
            ?: mutableSetOf()
        // 某些设备的列表可能尚未包含当前进程，始终补上自己。
        pids.add(android.os.Process.myPid())

        var totalPssKb = 0L
        val memoryInfos = activityManager.getProcessMemoryInfo(pids.toIntArray())
        memoryInfos?.forEach { info ->
            if (info != null) totalPssKb += info.totalPss
        }
        return mapOf(
            "totalPssKb" to totalPssKb,
            "processCount" to pids.size
        )
    }

    private fun saveImageWithMediaStore(
        bytes: ByteArray,
        fileName: String,
        mimeType: String
    ): Uri? {
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, fileName)
            put(MediaStore.Images.Media.MIME_TYPE, mimeType)
            put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/mooknote")
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: return null
        try {
            contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                ?: throw IllegalStateException("Cannot open image output stream")
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            return uri
        } catch (e: Exception) {
            contentResolver.delete(uri, null, null)
            throw e
        }
    }

    @Deprecated("Deprecated in Android API")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == FILE_EXPORT_REQUEST_CODE) {
            handleFileExportResult(resultCode, data)
            return
        }
        if (requestCode != IMAGE_SAVE_REQUEST_CODE) return
        val result = pendingImageSaveResult
        val bytes = pendingImageBytes
        pendingImageSaveResult = null
        pendingImageBytes = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || bytes == null) {
            result?.success(null)
            return
        }
        Thread {
            try {
                contentResolver.openOutputStream(uri)?.use { it.write(bytes) }
                    ?: throw IllegalStateException("Cannot open image output stream")
                runOnUiThread { result?.success(uri.toString()) }
            } catch (e: Exception) {
                runOnUiThread { result?.error("SAVE_FAILED", e.message, null) }
            }
        }.start()
    }

    private fun handleFileExportResult(resultCode: Int, data: Intent?) {
        val result = pendingFileExportResult
        val sourcePath = pendingFileExportSourcePath
        pendingFileExportResult = null
        pendingFileExportSourcePath = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || sourcePath == null) {
            result?.success(null)
            return
        }
        Thread {
            try {
                File(sourcePath).inputStream().use { input ->
                    contentResolver.openOutputStream(uri)?.use { output ->
                        input.copyTo(output, 64 * 1024)
                        output.flush()
                    } ?: throw IllegalStateException("Cannot open file output stream")
                }
                val displayPath = readableDocumentPath(uri)
                runOnUiThread {
                    result?.success(mapOf(
                        "uri" to uri.toString(),
                        "displayPath" to displayPath
                    ))
                }
            } catch (e: Exception) {
                runOnUiThread { result?.error("SAVE_FAILED", e.message, null) }
            }
        }.start()
    }

    private fun readableDocumentPath(uri: Uri): String {
        val displayName = queryDisplayName(uri) ?: uri.lastPathSegment ?: ""
        if (DocumentsContract.isDocumentUri(this, uri)) {
            val documentId = try {
                DocumentsContract.getDocumentId(uri)
            } catch (_: Exception) {
                null
            }
            if (documentId != null) {
                if (uri.authority == "com.android.externalstorage.documents") {
                    val parts = documentId.split(":", limit = 2)
                    val volume = parts[0]
                    val relative = parts.getOrElse(1) { "" }
                    val root = when (volume.lowercase()) {
                        "primary" -> "/storage/emulated/0"
                        "home" -> "/storage/emulated/0/Documents"
                        else -> "/storage/$volume"
                    }
                    return if (relative.isEmpty()) root else "$root/$relative"
                }
                if (uri.authority == "com.android.providers.downloads.documents") {
                    if (documentId.startsWith("raw:")) {
                        return documentId.removePrefix("raw:")
                    }
                    return "Download/$displayName"
                }
            }
        }

        val providerName = uri.authority?.let { authority ->
            packageManager.resolveContentProvider(authority, 0)
                ?.loadLabel(packageManager)?.toString()
        }
        return if (providerName.isNullOrBlank()) displayName else "$providerName/$displayName"
    }

    private fun queryDisplayName(uri: Uri): String? {
        return try {
            contentResolver.query(
                uri,
                arrayOf(OpenableColumns.DISPLAY_NAME),
                null,
                null,
                null
            )?.use { cursor ->
                if (!cursor.moveToFirst()) return@use null
                val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (index < 0) null else cursor.getString(index)
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun switchLauncherIcon(iconName: String) {
        val pm = packageManager
        val mainActivity = ComponentName(this, "${packageName}.MainActivity")
        val icon1 = ComponentName(this, "${packageName}.MainActivityIcon1")
        val icon2 = ComponentName(this, "${packageName}.MainActivityIcon2")
        val icon3 = ComponentName(this, "${packageName}.MainActivityIcon3")
        val icon4 = ComponentName(this, "${packageName}.MainActivityIcon4")
        val icon5 = ComponentName(this, "${packageName}.MainActivityIcon5")

        // 先禁用所有别名
        pm.setComponentEnabledSetting(icon1, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        pm.setComponentEnabledSetting(icon2, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        pm.setComponentEnabledSetting(icon3, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        pm.setComponentEnabledSetting(icon4, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
        pm.setComponentEnabledSetting(icon5, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)

        when (iconName) {
            "app_icon2" -> {
                // 切换到图标2：禁用主Activity的LAUNCHER，启用别名
                pm.setComponentEnabledSetting(mainActivity, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
                pm.setComponentEnabledSetting(icon2, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
            }
            "app_icon_m" -> {
                // 切换到图标3：禁用主Activity的LAUNCHER，启用别名
                pm.setComponentEnabledSetting(mainActivity, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
                pm.setComponentEnabledSetting(icon3, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
            }
            "app_icon_mm1" -> {
                // 切换到图标4：禁用主Activity的LAUNCHER，启用别名
                pm.setComponentEnabledSetting(mainActivity, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
                pm.setComponentEnabledSetting(icon4, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
            }
            "app_icon_mm2" -> {
                // 切换到图标5：禁用主Activity的LAUNCHER，启用别名
                pm.setComponentEnabledSetting(mainActivity, PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
                pm.setComponentEnabledSetting(icon5, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
            }
            else -> {
                // 切换回默认图标：启用主Activity，禁用所有别名（已在上面禁用）
                pm.setComponentEnabledSetting(mainActivity, PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
            }
        }
    }

    override fun onDestroy() {
        if (multicastLock?.isHeld == true) multicastLock?.release()
        multicastLock = null
        super.onDestroy()
    }

    private fun getCurrentIcon(): String {
        val pm = packageManager
        val icon2 = ComponentName(this, "${packageName}.MainActivityIcon2")
        val icon3 = ComponentName(this, "${packageName}.MainActivityIcon3")
        val icon4 = ComponentName(this, "${packageName}.MainActivityIcon4")
        val icon5 = ComponentName(this, "${packageName}.MainActivityIcon5")

        return when {
            pm.getComponentEnabledSetting(icon2) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> "app_icon2"
            pm.getComponentEnabledSetting(icon3) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> "app_icon_m"
            pm.getComponentEnabledSetting(icon4) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> "app_icon_mm1"
            pm.getComponentEnabledSetting(icon5) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> "app_icon_mm2"
            else -> "app_icon"
        }
    }
}
