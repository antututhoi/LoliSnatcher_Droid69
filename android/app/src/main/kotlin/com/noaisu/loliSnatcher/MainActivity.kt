package com.noaisu.loliSnatcher

import android.annotation.SuppressLint
import android.Manifest
import android.app.Activity
import android.content.ComponentName
import android.content.ContentResolver
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ResolveInfo
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Rect
import android.media.MediaMetadataRetriever
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.MediaStore
import android.util.Log
import android.view.KeyEvent
import android.view.WindowManager
import android.webkit.MimeTypeMap
import androidx.annotation.NonNull
import androidx.annotation.RequiresApi
import androidx.core.content.FileProvider
import androidx.documentfile.provider.DocumentFile
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.*
import java.net.Inet4Address
import java.net.NetworkInterface
import java.util.*
import java.util.concurrent.Executors

class MainActivity: FlutterFragmentActivity() {
    private val localNetworkPermissionRequestCode = 3701
    private var localNetworkPermissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            // https://stackoverflow.com/questions/49190381/fullscreen-app-with-displaycutout
            window.attributes.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    private val SERVICES_CHANNEL = "com.noaisu.loliSnatcher/services"
    private val VOLUME_CHANNEL = "com.noaisu.loliSnatcher/volume"
    private var volumeSink: EventChannel.EventSink? = null
    private var isSinkingVolume: Boolean = false
    private var SAFUri: String? = ""
    private var methodResult: MethodChannel.Result? = null

    private val activeFiles = Collections.synchronizedMap(mutableMapOf<Uri, OutputStream?>())
    // 69 mod: SAF writes run off the main thread, one after another (keeps the UI smooth on slow providers like rclone)
    private val mod69SafIo = Executors.newSingleThreadExecutor()
    // 69 mod: converting can take minutes (AV1), so it gets its own thread
    private val mod69ConvertIo = Executors.newSingleThreadExecutor()
    // 69 mod: folder test runs on its own, so it never waits behind downloads
    private val mod69TestIo = Executors.newSingleThreadExecutor()
    private val mod69SubDirs = Collections.synchronizedMap(mutableMapOf<String, DocumentFile>())
    // 69 mod: folder + name of every SAF file made, so a converted copy can replace it
    private val mod69SafParents = Collections.synchronizedMap(mutableMapOf<Uri, Pair<DocumentFile, String>>())

    /** 69 mod: run the finished download through 69-Media Helper. Returns the (maybe new) uri or path. */
    private fun mod69ProcessDownload(target: String, options: Bundle? = null): Any {
        if (!Mod69Helper.isInstalled(applicationContext)) return target
        val isSaf = target.startsWith("content://")
        val name: String
        val tmp: File
        if (isSaf) {
            val uri = Uri.parse(target)
            name = mod69SafParents[uri]?.second ?: (DocumentFile.fromSingleUri(applicationContext, uri)?.name ?: return target)
            tmp = File(cacheDir, "mod69_in_" + System.nanoTime() + "_" + name)
            contentResolver.openInputStream(uri)?.use { input -> tmp.outputStream().use { input.copyTo(it, 1 shl 20) } } ?: return target
        } else {
            val f = File(target)
            if (!f.isFile) return target
            name = f.name
            tmp = f
        }
        val ext = name.substringAfterLast('.', "")
        val r = try {
            Mod69Helper.process(applicationContext, tmp, ext, options)
        } catch (e: Exception) {
            Log.w("Mod69", "helper failed", e)
            null
        }
        if (r == null || !r.changed) {
            if (isSaf) tmp.delete()
            return target
        }
        val base = name.substringBeforeLast('.')
        val newName = base + r.suffix + "." + r.extension
        var result = target
        // 69 mod: resolution of the finished file
        val dims: IntArray? = mod69Dims(r.file)
        try {
            if (isSaf) {
                val uri = Uri.parse(target)
                val parent = mod69SafParents.remove(uri)?.first
                if (parent != null) {
                    val mime = r.mime ?: (MimeTypeMap.getSingleton().getMimeTypeFromExtension(r.extension) ?: "application/octet-stream")
                    val doc = parent.createFile(mime, newName)
                    if (doc != null) {
                        contentResolver.openOutputStream(doc.uri)?.use { out -> r.file.inputStream().use { it.copyTo(out, 1 shl 20) } }
                        DocumentFile.fromSingleUri(applicationContext, uri)?.delete()
                        result = doc.uri.toString()
                    }
                }
                tmp.delete()
            } else {
                val dest = File(tmp.parentFile, newName)
                r.file.inputStream().use { input -> dest.outputStream().use { input.copyTo(it, 1 shl 20) } }
                if (dest.absolutePath != tmp.absolutePath) tmp.delete()
                MediaScannerConnection.scanFile(applicationContext, arrayOf(dest.absolutePath), null, null)
                result = dest.absolutePath
            }
        } finally {
            if (r.file.absolutePath != tmp.absolutePath) r.file.delete()
        }
        // 69 mod: info goes to the "Downloaded" list in the downloads panel (no short popup)
        return mapOf("path" to result, "name" to newName, "old" to r.originalSize, "new" to r.finalSize,
            "w" to (dims?.get(0) ?: 0), "h" to (dims?.get(1) ?: 0))
    }
    private fun mod69IsTree(uri: Uri): Boolean = uri.pathSegments.firstOrNull() == "tree"

    /** 69 mod: document id the uri points at (".../document/<id>" or the tree root). */
    private fun mod69DocId(uri: Uri): String =
        if (uri.pathSegments.size >= 4 && uri.pathSegments[2] == "document") DocumentsContract.getDocumentId(uri)
        else DocumentsContract.getTreeDocumentId(uri)

    /** 69 mod: the same folder, reached through a main folder the app already has a lasting permission for. */
    private fun mod69Covered(uri: Uri): Uri? {
        val docId = runCatching { mod69DocId(uri) }.getOrNull() ?: return null
        for (p in contentResolver.persistedUriPermissions) {
            if (!p.isWritePermission || !mod69IsTree(p.uri) || p.uri.authority != uri.authority) continue
            val rootId = runCatching { DocumentsContract.getTreeDocumentId(p.uri) }.getOrNull() ?: continue
            val inside = docId == rootId || (docId.startsWith(rootId) &&
                (rootId.endsWith(":") || rootId.endsWith("/") || docId.getOrNull(rootId.length) == '/'))
            if (!inside) continue
            return if (docId == rootId) p.uri else DocumentsContract.buildDocumentUriUsingTree(p.uri, docId)
        }
        return null
    }

    /** 69 mod: main folders with a lasting permission, for the built-in folder browser. */
    private fun mod69Roots(): List<Map<String, String>> =
        contentResolver.persistedUriPermissions
            .filter { it.isWritePermission && mod69IsTree(it.uri) }
            .map { mapOf("name" to (runCatching { DocumentsContract.getTreeDocumentId(it.uri) }.getOrNull() ?: it.uri.toString()), "uri" to it.uri.toString()) }

    /** 69 mod: sub folders of a folder (works for ".../tree/<root>/document/<folder>" links too). */
    private fun mod69ListDirs(uriString: String): List<Map<String, String>> {
        val uri = Uri.parse(uriString)
        val treeRoot = DocumentsContract.buildTreeDocumentUri(uri.authority, DocumentsContract.getTreeDocumentId(uri))
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(treeRoot, mod69DocId(uri))
        val out = ArrayList<Map<String, String>>()
        contentResolver.query(
            children,
            arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME, DocumentsContract.Document.COLUMN_MIME_TYPE),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                if (c.getString(2) != DocumentsContract.Document.MIME_TYPE_DIR) continue
                val name = c.getString(1) ?: continue
                if (name.startsWith(".")) continue
                out.add(mapOf("name" to name, "uri" to DocumentsContract.buildDocumentUriUsingTree(treeRoot, c.getString(0)).toString()))
            }
        } ?: throw IOException("can't read this folder")
        return out.sortedBy { it["name"]!!.lowercase() }
    }

    /** 69 mod: new folder inside a folder; returns its link. */
    private fun mod69MakeDir(uriString: String, name: String): String {
        val uri = Uri.parse(uriString)
        val treeRoot = DocumentsContract.buildTreeDocumentUri(uri.authority, DocumentsContract.getTreeDocumentId(uri))
        val parent = DocumentsContract.buildDocumentUriUsingTree(treeRoot, mod69DocId(uri))
        val made = DocumentsContract.createDocument(contentResolver, parent, DocumentsContract.Document.MIME_TYPE_DIR, name)
            ?: throw IOException("could not make the folder")
        return DocumentsContract.buildDocumentUriUsingTree(treeRoot, DocumentsContract.getDocumentId(made)).toString()
    }

    /** 69 mod: width × height of a saved picture or video (null if unknown). */
    private fun mod69Dims(f: File?): IntArray? {
        if (f == null || !f.isFile) return null
        try {
            val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(f.absolutePath, o)
            if (o.outWidth > 0 && o.outHeight > 0) return intArrayOf(o.outWidth, o.outHeight)
        } catch (_: Exception) {
        }
        val mmr = MediaMetadataRetriever()
        try {
            mmr.setDataSource(f.absolutePath)
            val w = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)?.toIntOrNull() ?: return null
            val h = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)?.toIntOrNull() ?: return null
            val rot = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toIntOrNull() ?: 0
            return if (rot == 90 || rot == 270) intArrayOf(h, w) else intArrayOf(w, h)
        } catch (_: Exception) {
            return null
        } finally {
            try {
                mmr.release()
            } catch (_: Exception) {
            }
        }
    }

    /**
     * 69 mod: a download that was saved to the app's cache first goes through 69-Media Helper there,
     * then only the finished file is written to the storage folder (rclone / SAF: one upload instead of two).
     */
    private fun mod69SaveProcessed(
        tmpPath: String, fileName: String, fileExt: String, mediaType: String,
        savePath: String, subDir: String?, options: Bundle?, original: Boolean, waitUpload: Boolean = false,
        replace: Boolean = false,
    ): Any {
        val tmp = File(tmpPath)
        if (!tmp.isFile) throw IOException("downloaded file is missing")
        val oldSize = tmp.length()
        var file = tmp
        var ext = fileExt
        var mime: String? = null
        var suffix = ""
        val r = if (!original && Mod69Helper.isInstalled(applicationContext)) {
            try {
                Mod69Helper.process(applicationContext, tmp, fileExt, options)
            } catch (e: Exception) {
                Log.w("Mod69", "helper failed", e)
                null
            }
        } else null
        if (r != null && r.changed) {
            file = r.file
            ext = r.extension
            mime = r.mime
            suffix = r.suffix
        }
        val name = fileName + suffix
        try {
            val m = mime ?: MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext)
                ?: (if (mediaType == "video") "video/$ext" else "image/$ext")
            val finalName = "$name.$ext"
            // 69 mod: "wait for rclone upload": write under a temporary name, then rename it.
            // RSAF holds the rename until the upload is done, so a finished rename = uploaded.
            val partName = "$finalName.69part"
            // 69 mod: the same file is in the folder already: write over it, no "(1)" copy
            val old = if (replace && mod69ExistsInFolder(savePath, subDir, listOf(finalName), null)) {
                mod69Dir(savePath, subDir, false)?.let { mod69Children(it)[finalName]?.first }
            } else null
            if (old != null && waitUpload) runCatching { DocumentsContract.deleteDocument(contentResolver, old) }
            var uri = (if (waitUpload) null else old) ?: mod69CreateSafDoc(savePath, subDir, if (waitUpload) "application/octet-stream" else m, if (waitUpload) partName else finalName)
                ?: throw IOException("could not create the file in the folder")
            contentResolver.openOutputStream(uri, if (uri == old) "wt" else "w")?.use { out -> file.inputStream().use { it.copyTo(out, 1 shl 20) } }
                ?: throw IOException("could not write to the folder")
            var upload = ""
            if (waitUpload) {
                val partUri = uri
                val task = java.util.concurrent.FutureTask {
                    DocumentsContract.renameDocument(contentResolver, partUri, finalName)
                }
                Thread(task, "mod69-upload-wait").start()
                upload = try {
                    val renamed = task.get(10, java.util.concurrent.TimeUnit.MINUTES)
                    if (renamed != null) uri = renamed
                    "ok"
                } catch (e: java.util.concurrent.TimeoutException) {
                    "timeout" // still waiting in the background; it gets its real name when the upload ends
                } catch (e: Exception) {
                    Log.w("Mod69", "upload wait failed", e)
                    "failed"
                }
            }
            mod69Listings["$savePath|${subDir ?: ""}"]?.second?.add(finalName)
            val dims = mod69Dims(file)
            return mapOf("path" to uri.toString(), "name" to finalName, "old" to oldSize, "new" to file.length(),
                "changed" to (r != null && r.changed), "w" to (dims?.get(0) ?: 0), "h" to (dims?.get(1) ?: 0),
                "upload" to upload)
        } finally {
            if (file.absolutePath != tmp.absolutePath) file.delete()
            tmp.delete()
        }
    }

    // 69 mod: file names per folder, listed once and kept a while (rclone listing is slow)
    private val mod69Listings = java.util.concurrent.ConcurrentHashMap<String, Pair<Long, MutableSet<String>>>()

    /** 69 mod: everything in a folder with one question to the storage app: name -> (link, is folder). */
    private fun mod69Children(dir: Uri): Map<String, Pair<Uri, Boolean>> {
        val out = HashMap<String, Pair<Uri, Boolean>>()
        val children = DocumentsContract.buildChildDocumentsUriUsingTree(dir, mod69DocId(dir))
        contentResolver.query(
            children,
            arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME, DocumentsContract.Document.COLUMN_MIME_TYPE),
            null, null, null,
        )?.use { c ->
            while (c.moveToNext()) {
                val name = c.getString(1) ?: continue
                out[name] = Pair(
                    DocumentsContract.buildDocumentUriUsingTree(dir, c.getString(0)),
                    c.getString(2) == DocumentsContract.Document.MIME_TYPE_DIR,
                )
            }
        } ?: throw IOException("can't read the folder")
        return out
    }

    /** 69 mod: the save folder, or the tab folder inside it. null = the tab folder is not there and [create] is off. */
    private fun mod69Dir(savePath: String, subDir: String?, create: Boolean): Uri? {
        val root = DocumentFile.fromTreeUri(applicationContext, Uri.parse(savePath))?.uri ?: return null
        if (subDir.isNullOrBlank()) return root
        val key = "$savePath|$subDir"
        mod69SubDirs[key]?.let { return it.uri }
        val found = mod69Children(root)[subDir]?.takeIf { it.second }?.first
            ?: (if (create) DocumentsContract.createDocument(contentResolver, root, DocumentsContract.Document.MIME_TYPE_DIR, subDir) else null)
            ?: return null
        DocumentFile.fromTreeUri(applicationContext, found)?.let { mod69SubDirs[key] = it }
        return found
    }

    /** 69 mod: is any of [names], or a file with [md5] in its name, in the save folder (and its tab sub folder)? */
    private fun mod69ExistsInFolder(savePath: String, subDir: String?, names: List<String>, md5: String?): Boolean {
        val key = "$savePath|${subDir ?: ""}"
        val now = System.currentTimeMillis()
        val cached = mod69Listings[key]
        val listing = if (cached != null && now - cached.first < 600_000) cached.second else {
            val names1 = try {
                mod69Dir(savePath, subDir, false)?.let { mod69Children(it).keys }
            } catch (e: Exception) {
                // the tab folder may have been moved or deleted since: look it up again
                if (mod69SubDirs.remove(key) == null) throw e
                mod69Dir(savePath, subDir, false)?.let { mod69Children(it).keys }
            }
            val set = java.util.concurrent.ConcurrentHashMap.newKeySet<String>()
            if (names1 != null) set.addAll(names1)
            mod69Listings[key] = Pair(now, set)
            set
        }
        return names.any { it in listing } || (!md5.isNullOrEmpty() && listing.any { it.contains(md5, true) && !it.endsWith(".69part") })
    }

    /** 69 mod: makes a file in the save folder (and its tab sub folder). */
    private fun mod69CreateSafDoc(savePath: String, subDir: String?, mime: String, displayName: String): Uri? {
        val dir = mod69Dir(savePath, subDir, true) ?: return null
        return DocumentsContract.createDocument(contentResolver, dir, mime, displayName)
    }

    /**
     * 69 mod: can the app write into the storage folder? Returns "ok" or the reason.
     * rclone / RSAF can be slow to answer right after the phone starts or when it is still unlocking,
     * so it tries a few times, first with a folder (some providers refuse small text files).
     */
    private fun mod69TestFolder(uriString: String): String {
        val uri = Uri.parse(uriString)
        val granted = contentResolver.persistedUriPermissions.any {
            it.isWritePermission && (uriString.startsWith(it.uri.toString()) ||
                runCatching { DocumentsContract.getTreeDocumentId(it.uri) == DocumentsContract.getTreeDocumentId(uri) }.getOrDefault(false))
        }
        if (!granted) return "The app has no saved permission for this folder (pick it again)"
        var last = "unknown error"
        for (attempt in 1..4) {
            try {
                val dir = DocumentFile.fromTreeUri(applicationContext, uri)
                    ?: throw IOException("the folder link is not valid")
                if (!dir.exists()) throw IOException("the folder can't be reached (is rclone / RSAF running and unlocked?)")
                val testDir = dir.createDirectory(".69test" + System.currentTimeMillis())
                if (testDir != null) {
                    runCatching { testDir.delete() }
                    return "ok"
                }
                val testFile = dir.createFile("application/octet-stream", ".69test" + System.currentTimeMillis())
                if (testFile != null) {
                    runCatching { contentResolver.openOutputStream(testFile.uri)?.use { it.write(1) } }
                    runCatching { testFile.delete() }
                    return "ok"
                }
                if (dir.canWrite()) return "ok"
                throw IOException("the folder refused a new file")
            } catch (e: Exception) {
                last = e.message ?: e.javaClass.simpleName
                Log.w("Mod69", "folder test $attempt failed", e)
            }
            Thread.sleep(1500L * attempt)
        }
        return last
    }

    private fun mod69Io(result: MethodChannel.Result, block: () -> Any?) = mod69Io(result, mod69SafIo, block)

    private fun mod69Io(result: MethodChannel.Result, executor: java.util.concurrent.Executor, block: () -> Any?) {
        executor.execute {
            val r = try { Result.success(block()) } catch (e: Throwable) { Result.failure(e) }
            runOnUiThread {
                r.fold({ result.success(it) }, { result.error("SAF_IO", it.message, null) })
            }
        }
    }

    // url_launcher starts ACTION_VIEW intents through this Activity. Without
    // NEW_TASK, Android may place the external Activity in LoliSnatcher's task.
    override fun startActivity(intent: Intent) {
        if (intent.action == Intent.ACTION_VIEW) {
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        super.startActivity(intent)
    }

    @SuppressLint("WrongThread")
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        Mod69DownloadService.attach(this, MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.noaisu.loliSnatcher/mod69_downloads"))
        val servicesChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SERVICES_CHANNEL)
        servicesChannel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "getExtPath" -> result.success(getExtDir())
                    "scanMedia" -> result.success(call.argument<String>("path")?.let { refreshMedia(it) })
                    "shareText" -> {
                        val text = call.argument<String>("text")
                        val title = call.argument<String>("title")
                        if (text != null) {
                            val shareTextTarget = Intent().apply {
                                action = Intent.ACTION_SEND
                                putExtra(Intent.EXTRA_TEXT, text)
                                // putExtra(Intent.EXTRA_TITLE, title)
                                type = "text/plain"
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            val shareTextIntent = Intent.createChooser(shareTextTarget, null).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }
                            startActivity(shareTextIntent)
                            result.success(true)
                        } else {
                            result.error("INVALID_ARGUMENT", "Text argument is null", null)
                        }
                    }
                    "shareFile" -> {
                        val path = call.argument<String>("path")
                        val mimeType = call.argument<String>("mimeType")
                        val text = call.argument<String>("text")
                        if (path != null && mimeType != null) {
                            val contentUri = FileProvider.getUriForFile(applicationContext, BuildConfig.APPLICATION_ID + ".fileprovider", File(path))
                            val shareFileTarget = Intent().apply {
                                action = Intent.ACTION_SEND
                                type = mimeType
                                putExtra(Intent.EXTRA_STREAM, contentUri)
                                flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK
                                if (text != null) {
                                    putExtra(Intent.EXTRA_TEXT, text)
                                }
                            }
                            val shareFileIntent = Intent.createChooser(shareFileTarget, null).apply {
                                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            }

                            val resInfoList: List<ResolveInfo> = applicationContext.packageManager.queryIntentActivities(shareFileIntent, PackageManager.MATCH_DEFAULT_ONLY)
                            for (resolveInfo in resInfoList) {
                                val packageName = resolveInfo.activityInfo.packageName
                                applicationContext.grantUriPermission(packageName, contentUri, Intent.FLAG_GRANT_WRITE_URI_PERMISSION or Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(shareFileIntent)
                            result.success(true)
                        } else {
                            result.error("INVALID_ARGUMENT", "Path or mimeType is null", null)
                        }
                    }
                    "emptyCache" -> {
                        val dir: File = applicationContext.cacheDir
                        if (dir.deleteRecursively()) {
                            result.success(true)
                        } else {
                            result.error("CACHE_ERROR", "Failed to delete cache directory", null)
                        }
                    }
                    "getPicturesPath" -> result.success(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES)?.absolutePath)
                    "getCachePath" -> result.success(applicationContext.cacheDir.absolutePath)
                    "getSdkVersion" -> result.success(Build.VERSION.SDK_INT)
                    "hasLocalNetworkPermission" -> result.success(
                        Build.VERSION.SDK_INT < 37 ||
                            checkSelfPermission(Manifest.permission.ACCESS_LOCAL_NETWORK) == PackageManager.PERMISSION_GRANTED
                    )
                    "requestLocalNetworkPermission" -> {
                        if (Build.VERSION.SDK_INT < 37 ||
                            checkSelfPermission(Manifest.permission.ACCESS_LOCAL_NETWORK) == PackageManager.PERMISSION_GRANTED) {
                            result.success(true)
                        } else if (localNetworkPermissionResult != null) {
                            result.error("PERMISSION_REQUEST_IN_PROGRESS", "Local network permission request already in progress", null)
                        } else {
                            localNetworkPermissionResult = result
                            requestPermissions(arrayOf(Manifest.permission.ACCESS_LOCAL_NETWORK), localNetworkPermissionRequestCode)
                        }
                    }
                    "writeImage" -> {
                        val imageBytes = call.argument<ByteArray>("imageData")
                        val fileName = call.argument<String>("fileName")
                        val mediaType = call.argument<String>("mediaType")
                        val fileExt = call.argument<String>("fileExt")
                        val extPathOverride = call.argument<String?>("extPathOverride")
                        if (imageBytes != null && mediaType != null && fileExt != null && fileName != null) {
                            writeImage(imageBytes, fileName, mediaType, fileExt, extPathOverride)
                            result.success(fileName)
                        } else {
                            result.error("INVALID_ARGUMENT", "One or more arguments are null", null)
                        }
                    }
                    "setVolumeButtons" -> {
                        val state: Boolean? = call.argument("setActive")
                        isSinkingVolume = !(state ?: true)
                    }
                    "disableSleep" -> window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    "enableSleep" -> window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    "makeVidThumb" -> {
                        val videoURL = call.argument<String>("videoURL")
                        if (videoURL != null) {
                            val retriever = MediaMetadataRetriever()
                            retriever.setDataSource(videoURL, HashMap())
                            val image = retriever.getFrameAtTime(2000000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
                            val stream = ByteArrayOutputStream()
                            image?.compress(Bitmap.CompressFormat.PNG, 100, stream)
                            val byteArray = stream.toByteArray()
                            image?.recycle()
                            result.success(byteArray)
                        } else {
                            result.error("INVALID_ARGUMENT", "videoURL is null", null)
                        }
                    }
                    "sliceImage" -> {
                        val path = call.argument<String>("path")
                        val sliceHeight = call.argument<Int>("sliceHeight")
                        val quality = call.argument<Int>("quality") ?: 90
                        if (path != null && sliceHeight != null) {
                            Executors.newSingleThreadExecutor().execute {
                                try {
                                    val decoder = BitmapRegionDecoder.newInstance(path, false)
                                    if (decoder == null) {
                                        runOnUiThread { result.error("DECODE_ERROR", "Failed to create BitmapRegionDecoder", null) }
                                        return@execute
                                    }
                                    val width = decoder.width
                                    val height = decoder.height
                                    val options = BitmapFactory.Options().apply {
                                        inPreferredConfig = Bitmap.Config.ARGB_8888
                                    }

                                    val slices = mutableListOf<ByteArray>()
                                    var y = 0
                                    while (y < height) {
                                        val currentHeight = minOf(sliceHeight, height - y)
                                        val rect = Rect(0, y, width, y + currentHeight)
                                        val bitmap = decoder.decodeRegion(rect, options)
                                        if (bitmap != null) {
                                            val stream = ByteArrayOutputStream()
                                            bitmap.compress(Bitmap.CompressFormat.JPEG, quality, stream)
                                            slices.add(stream.toByteArray())
                                            bitmap.recycle()
                                        }
                                        y += sliceHeight
                                    }
                                    decoder.recycle()

                                    runOnUiThread { result.success(slices) }
                                } catch (e: Exception) {
                                    runOnUiThread { result.error("SLICE_ERROR", e.message, null) }
                                }
                            }
                        } else {
                            result.error("INVALID_ARGUMENT", "path or sliceHeight is null", null)
                        }
                    }
                    "getIP" -> result.success(getIpv4HostAddress())
                    "setExtPath" -> {
                        methodResult = result
                        // 69 mod: system = always the phone's picker (to give a parent folder)
                        requestDirectoryAccess(call.argument<Boolean>("system") == true)
                    }
                    "mod69Roots" -> mod69Io(result, mod69TestIo) { mod69Roots() }
                    "mod69ExistsInFolder" -> {
                        val savePath = call.argument<String>("savePath") ?: ""
                        val subDir = call.argument<String?>("subDir")
                        val names = call.argument<List<String>>("names") ?: emptyList()
                        mod69Io(result, mod69TestIo) { mod69ExistsInFolder(savePath, subDir, names, call.argument<String?>("md5")) }
                    }
                    "mod69CloseAll" -> {
                        // 69 mod: close every file still open for writing
                        val left = synchronized(activeFiles) { activeFiles.values.toList().also { activeFiles.clear() } }
                        left.forEach { runCatching { it?.close() } }
                        result.success(left.size)
                    }
                    "mod69ListDirs" -> {
                        val uri = call.argument<String>("uri") ?: ""
                        mod69Io(result, mod69TestIo) { mod69ListDirs(uri) }
                    }
                    "mod69MakeDir" -> {
                        val uri = call.argument<String>("uri") ?: ""
                        val name = call.argument<String>("name") ?: ""
                        mod69Io(result, mod69TestIo) { mod69MakeDir(uri, name) }
                    }
                    "getTempDirAccess" -> {
                        methodResult = result
                        requestTemporaryDirectoryAccess()
                    }
                    "selectImage" -> {
                        methodResult = result
                        requestImageAccess()
                    }
                    "getFileBytes" -> {
                        val uri = call.argument<String>("uri")
                        if (uri != null) {
                            result.success(getFileBytesFromUri(uri))
                        } else {
                            result.error("INVALID_ARGUMENT", "URI is null", null)
                        }
                    }
                    "getFileExtension" -> {
                        val uri = call.argument<String>("uri")
                        if (uri != null) {
                            result.success(getFileExt(uri))
                        } else {
                            result.error("INVALID_ARGUMENT", "URI is null", null)
                        }
                    }
                    "getFileByName" -> {
                        val uri = call.argument<String>("uri")
                        val fileName = call.argument<String>("fileName")
                        if (fileName != null && uri != null) {
                            Executors.newSingleThreadExecutor().execute {
                                val fileBytes = getFileByName(uri, fileName)
                                runOnUiThread {
                                    result.success(fileBytes)
                                }
                            }
                        } else {
                            result.error("INVALID_ARGUMENT", "URI or fileName is null", null)
                        }
                    }
                    "existsFileByName" -> {
                        val uri = call.argument<String>("uri")
                        val fileName = call.argument<String>("fileName")
                        if (fileName != null && uri != null) {
                            Executors.newSingleThreadExecutor().execute {
                                val exists = existsByName(uri, fileName)
                                result.success(exists)
                            }
                        } else {
                            result.error("INVALID_ARGUMENT", "URI or fileName is null", null)
                        }
                    }
                    "existsFileByNameFast" -> {
                        val uri = call.argument<String>("uri")
                        val fileName = call.argument<String>("fileName")
                        if (fileName != null && uri != null) {
                            Executors.newSingleThreadExecutor().execute {
                                val exists = existsByNameFast(uri, fileName)
                                result.success(exists)
                            }
                        } else {
                            result.error("INVALID_ARGUMENT", "URI or fileName is null", null)
                        }
                    }
                    "listFileNames" -> {
                        val uri = call.argument<String>("uri")
                        if (uri != null) {
                            Executors.newSingleThreadExecutor().execute {
                                val names = listFileNames(uri)
                                result.success(names)
                            }
                        } else {
                            result.error("INVALID_ARGUMENT", "URI is null", null)
                        }
                    }
                    "deleteFileByName" -> {
                        val uri = call.argument<String>("uri")
                        val fileName = call.argument<String>("fileName")
                        if (fileName != null && uri != null) {
                            result.success(removeByName(uri, fileName))
                        } else {
                            result.error("INVALID_ARGUMENT", "URI or fileName is null", null)
                        }
                    }
                    "createFileStream" -> {
                        val fileName = call.argument<String>("fileName")
                        val mediaType = call.argument<String>("mediaType")
                        val fileExt = call.argument<String>("fileExt")
                        val savePath = call.argument<String?>("savePath")
                        val subDir = call.argument<String?>("subDir")
                        if (mediaType != null && fileExt != null && fileName != null && savePath != null) {
                            mod69Io(result) { createSafFile(fileName, mediaType, fileExt, savePath, subDir)?.toString() }
                        } else {
                            result.error("INVALID_ARGUMENT", "One or more arguments are null", null)
                        }
                    }
                    "writeFileStream" -> {
                        val uri = call.argument<String>("uri")
                        val bytes = call.argument<ByteArray>("data")
                        if (uri != null && bytes != null) {
                            mod69Io(result) { writeSafFileStream(bytes, uri) }
                        } else {
                            result.error("INVALID_ARGUMENT", "URI or data is null", null)
                        }
                    }
                    "mod69Process" -> {
                        val target = call.argument<String>("target")
                        val options = Mod69Helper.optionsBundle(call.argument<Map<String, Any?>>("options"))
                        if (target != null) {
                            mod69Io(result) { mod69ProcessDownload(target, options) }
                        } else {
                            result.error("INVALID_ARGUMENT", "target is null", null)
                        }
                    }
                    "mod69PickerSettings" -> {
                        Mod69Picker.showSettingDialog(this, null)
                        result.success(true)
                    }
                    "mod69PickerName" -> result.success(Mod69Picker.choiceName(this))
                    "mod69PickerGet" -> result.success(Mod69Picker.choice(this))
                    "mod69PickerSet" -> {
                        Mod69Picker.set(this, call.argument<String>("value") ?: Mod69Picker.MATERIAL_FILES)
                        result.success(true)
                    }
                    "mod69HelperInstalled" -> result.success(Mod69Helper.isInstalled(applicationContext))
                    "mod69HelperSettings" -> result.success(Mod69Helper.openSettings(this))
                    "closeStreamToFile" -> {
                        val uri = call.argument<String>("uri")
                        if (uri != null) {
                            mod69Io(result) { closeSafFileStream(uri) }
                        } else {
                            result.error("INVALID_ARGUMENT", "URI is null", null)
                        }
                    }
                    "deleteStreamToFile" -> {
                        val uri = call.argument<String>("uri")
                        if (uri != null) {
                            mod69Io(result) { deleteSafFile(uri) }
                        } else {
                            result.error("INVALID_ARGUMENT", "URI is null", null)
                        }
                    }
                    "existsStreamToFile" -> {
                        val uri = call.argument<String>("uri")
                        if (uri != null) {
                            result.success(existsSafFile(uri))
                        } else {
                            result.error("INVALID_ARGUMENT", "URI is null", null)
                        }
                    }
                    "copySafFileToDir" -> {
                        val uri = call.argument<String>("uri")
                        val fileName = call.argument<String>("fileName")
                        val targetPath = call.argument<String>("targetPath")
                        if (uri != null && fileName != null && targetPath != null) {
                            Executors.newSingleThreadExecutor().execute {
                                val success = copySafFileToDir(uri, fileName, targetPath)
                                result.success(success)
                            }
                        } else {
                            result.error("INVALID_ARGUMENT", "One or more arguments are null", null)
                        }
                    }
                    "copyFileToSafDir" -> {
                        val sourcePath = call.argument<String>("sourcePath")
                        val fileName = call.argument<String>("fileName")
                        val uri = call.argument<String>("uri")
                        val mime = call.argument<String>("mime")
                        if (sourcePath != null && fileName != null && uri != null && mime != null) {
                            Executors.newSingleThreadExecutor().execute {
                                val success = copyFileToSafDir(sourcePath, fileName, uri, mime)
                                result.success(success)
                            }
                        } else {
                            result.error("INVALID_ARGUMENT", "One or more arguments are null", null)
                        }
                    }
                    "testSAF" -> {
                        val uri: String? = call.argument("uri")
                        if (uri != null) {
                            val permissions = contentResolver.persistedUriPermissions.filter { it.isReadPermission && it.isWritePermission }
                            if (permissions.isEmpty()) {
                                methodResult = result
                                requestDirectoryAccess()
                            } else {
                                // 69 mod: background test with retries; answers "ok" or the reason it failed
                                mod69Io(result, mod69TestIo) { mod69TestFolder(uri) }
                            }
                        } else {
                            result.error("INVALID_ARGUMENT", "URI is null", null)
                        }
                    }
                    "mod69SaveProcessed" -> {
                        val tmpPath = call.argument<String>("tmpPath")
                        val fileName = call.argument<String>("fileName")
                        val fileExt = call.argument<String>("fileExt")
                        val mediaType = call.argument<String>("mediaType") ?: "image"
                        val savePath = call.argument<String>("savePath")
                        val subDir = call.argument<String?>("subDir")
                        val options = Mod69Helper.optionsBundle(call.argument<Map<String, Any?>>("options"))
                        val original = call.argument<Boolean>("original") ?: false
                        val waitUpload = call.argument<Boolean>("waitUpload") ?: false
                        if (tmpPath != null && fileName != null && fileExt != null && savePath != null) {
                            mod69Io(result, mod69ConvertIo) { mod69SaveProcessed(tmpPath, fileName, fileExt, mediaType, savePath, subDir, options, original, waitUpload, call.argument<Boolean>("replace") ?: false) }
                        } else {
                            result.error("INVALID_ARGUMENT", "One or more arguments are null", null)
                        }
                    }
                    "openLinkDefaults" -> {
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                            try {
                                val intent = Intent().apply {
                                    action =
                                        android.provider.Settings.ACTION_APP_OPEN_BY_DEFAULT_SETTINGS
                                    addCategory(Intent.CATEGORY_DEFAULT)
                                    data = Uri.parse("package:${packageName}")
                                    addFlags(Intent.FLAG_ACTIVITY_NO_HISTORY)
                                    addFlags(Intent.FLAG_ACTIVITY_EXCLUDE_FROM_RECENTS)
                                }
                                this.startActivity(intent)
                            } catch (ignored: Throwable) {
                            }
                        }
                    }
                    "restartApp" -> {
                        val alias = call.argument<String>("alias")
                        val restartDiagnostics = getRestartDiagnostics(alias)
                        Log.i("MainActivity", "restartApp diagnostics: $restartDiagnostics")
                        result.success(restartDiagnostics)
                        window.decorView.postDelayed({ restartApp(alias) }, 300L)
                    }
                    "setAppAlias" -> {
                        val alias = call.argument<String>("alias")
                        if (alias != null) {
                            result.success(setAppAlias(alias))
                        } else {
                            result.error("INVALID_ARGUMENT", "Alias is null", null)
                        }
                    }
                    "getCurrentAlias" -> {
                        result.success(getCurrentAlias())
                    }
                    "getAvailableAliases" -> {
                        result.success(getAvailableAliases())
                    }
                    "getAppAliasDiagnostics" -> {
                        result.success(getAppAliasDiagnostics(call.argument<String>("alias")))
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("ERROR", e.localizedMessage, null)
            }
        }

        val volumeChannel = EventChannel(flutterEngine.dartExecutor, VOLUME_CHANNEL)
        volumeChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, eventSink: EventChannel.EventSink?) {
                volumeSink = eventSink
            }

            override fun onCancel(arguments: Any?) {
                volumeSink = null
            }
        })
    }

    private fun requestDirectoryAccess(system: Boolean = false) {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            putExtra("pickerMode", "directory")
            flags = Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        }
        // 69 mod: the chosen picker (69-Material Files / MiXplorer / phone)
        try {
            startActivityForResult(if (system) Mod69Picker.systemIntent(this, intent) else Mod69Picker.apply(this, intent), 1)
        } catch (e: Exception) {
            startActivityForResult(intent, 1)
        }
    }

    private fun requestTemporaryDirectoryAccess() {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE).apply {
            putExtra("pickerMode", "directory")
            flags = Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        }

        startActivityForResult(Mod69Picker.apply(this, intent), 1)
    }

    private fun requestImageAccess() {
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
            type = "*/*"
            putExtra(Intent.EXTRA_MIME_TYPES, arrayOf(
                "image/png",
                "image/jpeg",
                "image/jpg",
                "image/gif"
            ))
            flags = Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION or
                    Intent.FLAG_GRANT_READ_URI_PERMISSION or
                    Intent.FLAG_GRANT_WRITE_URI_PERMISSION
        }
        // 69 mod: follows the chosen picker too
        try {
            startActivityForResult(Mod69Picker.apply(this, intent), 1)
        } catch (e: Exception) {
            startActivityForResult(intent, 1)
        }
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == localNetworkPermissionRequestCode) {
            localNetworkPermissionResult?.success(
                checkSelfPermission(Manifest.permission.ACCESS_LOCAL_NETWORK) == PackageManager.PERMISSION_GRANTED
            )
            localNetworkPermissionResult = null
        }
    }

    override fun onDestroy() {
        localNetworkPermissionResult?.error("ACTIVITY_DESTROYED", "Local network permission request was interrupted", null)
        localNetworkPermissionResult = null
        // 69 mod: the downloads run inside this screen's engine; without it there is nothing left to keep alive
        if (!isChangingConfigurations) Mod69DownloadService.stop(this)
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        Mod69DownloadService.appVisible()
    }

    // 69 mod: leaving with "back" while files download only hides the app, so they go on
    override fun finish() {
        if (Mod69DownloadService.wanted && moveTaskToBack(true)) return
        super.finish()
    }

    @RequiresApi(Build.VERSION_CODES.KITKAT)
    override fun onActivityResult(requestCode: Int, resultCode: Int, resultData: Intent?) {
        super.onActivityResult(requestCode, resultCode, resultData)

        if (resultCode == Activity.RESULT_OK && resultData?.data != null) {
            val uri = resultData.data
            val mode = resultData.getStringExtra("pickerMode")

            if (uri != null) {
                SAFUri = uri.toString()
                // 69 mod: a folder inside one the app already has (e.g. the rclone parent) uses that permission,
                // like YTDLnis. Pickers such as 69-Material Files / MiXplorer can't give their own lasting one.
                val covered = if (mod69IsTree(uri)) mod69Covered(uri) else null
                var took = false
                try {
                    contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                    took = true
                } catch (e: Exception) {
                    Log.w("MainActivity", "Failed to take persistable URI permission", e)
                }
                when {
                    covered != null -> methodResult?.success(covered.toString())
                    took -> methodResult?.success(uri.toString())
                    mod69IsTree(uri) -> methodResult?.error("NEED_PARENT", "No lasting permission for this folder", null)
                    else -> methodResult?.error("PERMISSION_ERROR", "Failed to take persistable URI permission", null)
                }
            } else {
                methodResult?.error("INVALID_URI", "URI is null", null)
            }
        } else {
            methodResult?.error("RESULT_ERROR", "Invalid result or data", null)
        }
    }

    private fun getFileBytesFromUri(uriString: String): ByteArray? {
        val uri = Uri.parse(uriString)
        if (uri == Uri.EMPTY) {
            return null
        }

        try {
            val stream = contentResolver.openInputStream(uri)
            return stream?.buffered()?.use { it.readBytes() }
        } catch (e: IOException) {
            if (e is FileNotFoundException) {
                Log.e("MainActivity", "File not found for URI: $uriString")
            } else {
                Log.e("MainActivity", "Error reading from URI: $uriString", e)
            }
        }

        return null
    }

    private fun getFileExt(uriString: String): String {
        val uri = Uri.parse(uriString)
        if (uri == Uri.EMPTY) {
            Log.e("MainActivity", "Invalid URI: $uriString")
            return ""
        }

        return try {
            if (ContentResolver.SCHEME_CONTENT == uri.scheme) {
                val cr = applicationContext.contentResolver
                val mimeType = cr.getType(uri)
                mimeType?.substringAfterLast('/') ?: ""
            } else {
                MimeTypeMap.getFileExtensionFromUrl(uri.toString()) ?: ""
            }
        } catch (e: Exception) {
            Log.e("MainActivity", "Error getting file extension for URI: $uriString", e)
            ""
        }
    }


    private fun getFileByName(uriString: String, fileName: String): ByteArray? {
        val uri = Uri.parse(uriString)
        val documentTree = DocumentFile.fromTreeUri(applicationContext, uri) ?: return null
        val file = documentTree.findFile(fileName) ?: return null
        return try {
            contentResolver.openInputStream(file.uri)?.use { it.readBytes() }
        } catch (e: Exception) {
            Log.e("MainActivity", "Error reading SAF file: $fileName", e)
            null
        }
    }

    private fun existsByName(uriString: String, fileName: String): Boolean {
        val uri = Uri.parse(uriString)
        if (uri == Uri.EMPTY) {
            Log.e("MainActivity", "Invalid URI: $uriString")
            return false
        }

        val documentTree = DocumentFile.fromTreeUri(applicationContext, uri)
        return documentTree?.findFile(fileName)?.exists() ?: false
    }

    private fun findFileUri(uriString: String, fileName: String): Uri? {
        val treeUri = Uri.parse(uriString)
        if (treeUri == Uri.EMPTY) return null

        return try {
            val docId = mod69DocId(treeUri) // 69 mod: also "./document/<folder>" links
            val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, docId)

            val cursor = contentResolver.query(
                childrenUri,
                arrayOf(
                    DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                    DocumentsContract.Document.COLUMN_DISPLAY_NAME
                ),
                "${DocumentsContract.Document.COLUMN_DISPLAY_NAME} = ?",
                arrayOf(fileName),
                null
            ) ?: return null

            cursor.use {
                while (it.moveToNext()) {
                    if (it.getString(1) == fileName) {
                        val foundDocId = it.getString(0)
                        return@use DocumentsContract.buildDocumentUriUsingTree(treeUri, foundDocId)
                    }
                }
                null
            }
        } catch (e: Exception) {
            Log.e("MainActivity", "Error finding file URI: $uriString / $fileName", e)
            null
        }
    }

    private fun existsByNameFast(uriString: String, fileName: String): Boolean {
        return findFileUri(uriString, fileName) != null
    }

    private fun listFileNames(uriString: String): List<String> {
        val treeUri = Uri.parse(uriString)
        if (treeUri == Uri.EMPTY) return emptyList()

        return try {
            val docId = mod69DocId(treeUri) // 69 mod: also "./document/<folder>" links
            val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(treeUri, docId)

            val names = mutableListOf<String>()
            contentResolver.query(
                childrenUri,
                arrayOf(DocumentsContract.Document.COLUMN_DISPLAY_NAME),
                null, null, null
            )?.use { cursor ->
                while (cursor.moveToNext()) {
                    names.add(cursor.getString(0))
                }
            }
            names
        } catch (e: Exception) {
            Log.e("MainActivity", "Error listing SAF files: $uriString", e)
            emptyList()
        }
    }

    private fun removeByName(uriString: String, fileName: String): Boolean {
        val uri = Uri.parse(uriString)
        if (uri == Uri.EMPTY) {
            Log.e("MainActivity", "Invalid URI: $uriString")
            return false
        }

        val documentTree = DocumentFile.fromTreeUri(applicationContext, uri)
        if (documentTree == null) {
            Log.e("MainActivity", "Document tree is null for URI: $uriString")
            return false
        }

        val file = documentTree.findFile(fileName)
        return if (file != null && file.exists()) {
            file.delete()
        } else {
            Log.e("MainActivity", "File not found: $fileName")
            false
        }
    }

    private fun restartApp(alias: String? = null) {
        val component = alias?.let { aliasMap[it] }?.let { ComponentName(packageName, "$packageName$it") }
            ?: packageManager.getLaunchIntentForPackage(packageName)?.component
            ?: run {
                Log.e("MainActivity", "Cannot restart app: launch intent is null. diagnostics=${getRestartDiagnostics(alias)}")
                return
            }

        applicationContext.startActivity(
            Intent.makeRestartActivityTask(component)
        )
        Runtime.getRuntime().exit(0)
    }

    override fun onKeyDown(keyCode: Int, event: KeyEvent?): Boolean {
        if ((keyCode == KeyEvent.KEYCODE_VOLUME_DOWN || keyCode == KeyEvent.KEYCODE_VOLUME_UP) && isSinkingVolume) {
            val direction = when (keyCode) {
                KeyEvent.KEYCODE_VOLUME_DOWN -> "down"
                KeyEvent.KEYCODE_VOLUME_UP -> "up"
                else -> null
            }
            direction?.let { volumeSink?.success(it) }
            return true
        }
        return super.onKeyDown(keyCode, event)
    }

    private fun getIpv4HostAddress(): String {
        return NetworkInterface.getNetworkInterfaces()
            ?.asSequence()
            ?.mapNotNull { networkInterface ->
                networkInterface.inetAddresses?.asSequence()
                    ?.firstOrNull { !it.isLoopbackAddress && it is Inet4Address }
                    ?.let { it.hostAddress }
            }
            ?.firstOrNull()
            ?: ""
    }

    private fun getExtDir(): String {
        return if (Build.VERSION.SDK_INT <= Build.VERSION_CODES.Q) {
            Environment.getExternalStorageDirectory()?.absolutePath ?: ""
        } else {
            applicationContext.dataDir?.absolutePath ?: ""
        }
    }

    @Throws(IOException::class)
    private fun createSafFile(fileName: String, mediaType: String, fileExt: String, savePath: String?, subDir: String? = null): Uri? {
        val thisMediaType = if (mediaType == "animation") "image" else mediaType

        val root = if (!savePath.isNullOrEmpty()) {
            DocumentFile.fromTreeUri(applicationContext, Uri.parse(savePath))
        } else null
        // 69 mod: optional sub folder (for example the tab name); looked up once and remembered
        val doc = if (root != null && !subDir.isNullOrBlank()) {
            val key = "$savePath|$subDir"
            mod69SubDirs[key] ?: (root.findFile(subDir)?.takeIf { it.isDirectory } ?: root.createDirectory(subDir))
                ?.also { mod69SubDirs[key] = it }
        } else root

        if (doc != null) {
            val newFile = doc.createFile("$thisMediaType/$fileExt", "$fileName.$fileExt") ?: return null
            val uri = newFile.uri
            mod69SafParents[uri] = Pair(doc, "$fileName.$fileExt")
            try {
                activeFiles[uri] = contentResolver.openOutputStream(uri)?.let { BufferedOutputStream(it, 1 shl 20) }
            } catch (e: Exception) {
                Log.e("MainActivity", "Error opening output stream for SAF file", e)
                newFile.delete()
                return null
            }
            return uri
        }

        return null
    }

    @Throws(IOException::class)
    private fun deleteSafFile(uriString: String): Boolean {
        val uri: Uri? = Uri.parse(uriString)
        if (uri == null || uri == Uri.EMPTY) {
            Log.e("MainActivity", "Invalid URI: $uriString")
            return false
        }

        val document = DocumentFile.fromSingleUri(applicationContext, uri)
        if (document == null || !document.exists()) {
            Log.e("MainActivity", "Document does not exist for URI: $uriString")
            return false
        }

        try {
            if (document.delete()) {
                activeFiles[uri]?.close()
                activeFiles.remove(uri)
                return true
            } else {
                Log.e("MainActivity", "Failed to delete document for URI: $uriString")
                return false
            }
        } catch (e: Exception) {
            Log.e("MainActivity", "Error deleting SAF document: $uriString", e)
            activeFiles[uri]?.close()
            activeFiles.remove(uri)
            return false
        }
    }

    private fun existsSafFile(uriString: String): Boolean {
        val uri = Uri.parse(uriString) ?: return false
        val document = DocumentFile.fromSingleUri(applicationContext, uri) ?: return false
        return document.exists()
    }

    // write bytes to file asynchronously using SAF
    @Throws(IOException::class)
    private fun writeSafFileStream(fileBytes: ByteArray, uriString: String): Boolean {
        val uri = Uri.parse(uriString) ?: return false
        // 69 mod: no provider query per chunk (that made downloads to rclone/SAF very slow)
        val outputStream = activeFiles[uri] ?: return false
        try {
            outputStream.write(fileBytes)
            return true
        } catch (e: IOException) {
            Log.e("MainActivity", "Failed to write to document for URI: $uriString", e)
            return false
        }
    }

    @Throws(IOException::class)
    private fun closeSafFileStream(uriString: String): Boolean {
        val uri = Uri.parse(uriString)
        if (uri == Uri.EMPTY) {
            Log.e("MainActivity", "Invalid URI: $uriString")
            return false
        }

        val outputStream = activeFiles.remove(uri)
        if (outputStream == null) {
            Log.e("MainActivity", "No active file stream found for URI: $uriString")
            return false
        }

        outputStream.close()
        return true
    }

    @Throws(IOException::class)
    private fun copySafFileToDir(uriString: String, fileName: String, targetPath: String): Boolean {
        val uri = Uri.parse(uriString) ?: return false
        val documentTree = DocumentFile.fromTreeUri(applicationContext, uri) ?: return false
        val file = documentTree.findFile(fileName) ?: return false
        val inputStream = try {
            contentResolver.openInputStream(file.uri) ?: return false
        } catch (e: Exception) {
            Log.e("MainActivity", "Error opening SAF input stream: ${file.uri}", e)
            return false
        }
        return try {
            val outputStream = FileOutputStream(File(targetPath, fileName))
            try {
                inputStream.copyTo(outputStream)
            } finally {
                outputStream.close()
            }
            true
        } catch (e: Exception) {
            Log.e("MainActivity", "Error copying SAF file to $targetPath/$fileName", e)
            false
        } finally {
            inputStream.close()
        }
    }

    @Throws(IOException::class)
    private fun copyFileToSafDir(sourcePath: String, fileName: String, uriString: String, mime: String): Boolean {
        val file = File(sourcePath, fileName)
        if (!file.exists()) {
            return false
        }
        val uri = Uri.parse(uriString)
        if (uri == Uri.EMPTY) {
            return false
        }
        val documentTree = DocumentFile.fromTreeUri(applicationContext, uri) ?: return false
        val targetFile = documentTree.createFile(mime, fileName) ?: return false
        val outputStream = try {
            contentResolver.openOutputStream(targetFile.uri) ?: return false
        } catch (e: Exception) {
            Log.e("MainActivity", "Error opening SAF output stream for: $fileName", e)
            targetFile.delete()
            return false
        }
        val inputStream = FileInputStream(file)
        return try {
            inputStream.copyTo(outputStream)
            true
        } catch (e: Exception) {
            Log.e("MainActivity", "Error copying file to SAF dir: $fileName", e)
            false
        } finally {
            inputStream.close()
            outputStream.close()
        }
    }

    @Throws(IOException::class)
    private fun writeImage(fileBytes: ByteArray, name: String, mediaType: String, fileExt: String, extPathOverride: String?) {
        var fos: OutputStream? = null
        val resolver = contentResolver
        val contentValues = ContentValues()
        var imageUri: Uri? = null
        var thisMediaType: String = mediaType
        if (thisMediaType == "animation") {
            thisMediaType = "image"
        }

        try {
            if (!extPathOverride.isNullOrEmpty()) {
                val doc = DocumentFile.fromTreeUri(applicationContext, Uri.parse(extPathOverride))
                if (doc != null && doc.canWrite()) {
                    val file = doc.createFile("$thisMediaType/$fileExt", "$name.$fileExt")
                    if (file != null) {
                        fos = contentResolver.openOutputStream(file.uri)
                    }
                }
            } else {
                if (thisMediaType == "image") {
                    contentValues.put(MediaStore.MediaColumns.DISPLAY_NAME, "$name.$fileExt")
                    contentValues.put(MediaStore.MediaColumns.MIME_TYPE, "$thisMediaType/$fileExt")
                    contentValues.put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/LoliSnatcher/")
                    imageUri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, contentValues)
                } else {
                    contentValues.put(MediaStore.Video.Media.DISPLAY_NAME, "$name.$fileExt")
                    contentValues.put(MediaStore.Video.Media.MIME_TYPE, "$thisMediaType/$fileExt")
                    contentValues.put(MediaStore.Video.Media.RELATIVE_PATH, Environment.DIRECTORY_MOVIES + "/LoliSnatcher/")
                    imageUri = resolver.insert(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, contentValues)
                }
                if (imageUri != null) {
                    fos = resolver.openOutputStream(imageUri)
                }
            }

            fos?.write(fileBytes)
        } finally {
            fos?.close()
        }
    }

    private fun refreshMedia(filePath: String?): String {
        return try {
            filePath ?: throw NullPointerException("filePath is null")
            val file = File(filePath)
            if (!file.exists()) {
                throw FileNotFoundException("File does not exist: $filePath")
            }

            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
                sendBroadcast(Intent(Intent.ACTION_MEDIA_SCANNER_SCAN_FILE, Uri.fromFile(file)))
            } else {
                MediaScannerConnection.scanFile(
                    applicationContext,
                    arrayOf(file.path),
                    arrayOf(file.name),
                    null,
                )
            }
            "Success show image $filePath in Gallery"
        } catch (e: Exception) {
            e.toString()
        }
    }

    // App alias mapping for changing launcher display name
    private val aliasMap = mapOf(
        "loli_snatcher" to ".MainActivityAlias_LoliSnatcher",
        "loli_snatcher_spaced" to ".MainActivityAlias_LoliSnatcherSpaced",
        "losn" to ".MainActivityAlias_LoSn",
        "ls" to ".MainActivityAlias_LS",
        "booru_snatcher" to ".MainActivityAlias_BooruSnatcher",
        "booru_snatcher_spaced" to ".MainActivityAlias_BooruSnatcherSpaced",
        "booru" to ".MainActivityAlias_Booru"
    )

    private fun setAppAlias(alias: String): Map<String, Any?> {
        val targetAlias = aliasMap[alias]
        if (targetAlias == null) {
            val diagnostics = getAppAliasDiagnostics(alias).toMutableMap()
            diagnostics["success"] = false
            diagnostics["error"] = "Unknown alias: $alias"
            Log.e("MainActivity", "setAppAlias failed: $diagnostics")
            return diagnostics
        }

        val pm = packageManager
        val targetComponent = ComponentName(packageName, "$packageName$targetAlias")
        Log.i("MainActivity", "setAppAlias start requestedAlias=$alias targetComponent=${targetComponent.flattenToString()} before=${getAliasStates()}")

        try {
            pm.setComponentEnabledSetting(
                targetComponent,
                PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                PackageManager.DONT_KILL_APP
            )

            for ((key, aliasComponent) in aliasMap) {
                if (aliasComponent == targetAlias) continue

                val component = ComponentName(packageName, "$packageName$aliasComponent")
                try {
                    pm.setComponentEnabledSetting(
                        component,
                        PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                        PackageManager.DONT_KILL_APP
                    )
                } catch (e: Exception) {
                    Log.e(
                        "MainActivity",
                        "Error disabling alias key=$key component=${component.flattenToString()} package=$packageName sdk=${Build.VERSION.SDK_INT}",
                        e
                    )
                    throw e
                }
            }

            val diagnostics = getAppAliasDiagnostics(alias).toMutableMap()
            diagnostics["success"] = true
            Log.i("MainActivity", "setAppAlias success: $diagnostics")
            return diagnostics
        } catch (e: Exception) {
            val diagnostics = getAppAliasDiagnostics(alias).toMutableMap()
            diagnostics["success"] = false
            diagnostics["error"] = "${e.javaClass.name}: ${e.localizedMessage}"
            diagnostics["targetComponent"] = targetComponent.flattenToString()
            Log.e("MainActivity", "Error setting app alias: $diagnostics", e)
            return diagnostics
        }
    }

    private fun getCurrentAlias(): String {
        val pm = packageManager
        for ((key, alias) in aliasMap) {
            val component = ComponentName(packageName, "$packageName$alias")
            val state = pm.getComponentEnabledSetting(component)
            if (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED ||
                (state == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT && key == "loli_snatcher")) {
                return key
            }
        }
        return "loli_snatcher" // Default
    }

    private fun getAvailableAliases(): List<String> {
        return aliasMap.keys.toList()
    }

    private fun getAppAliasDiagnostics(requestedAlias: String? = null): Map<String, Any?> {
        return mapOf(
            "packageName" to packageName,
            "sdkVersion" to Build.VERSION.SDK_INT,
            "requestedAlias" to requestedAlias,
            "currentAlias" to getCurrentAlias(),
            "targetComponent" to requestedAlias?.let { aliasMap[it] }?.let { "$packageName$it" },
            "launchComponent" to packageManager.getLaunchIntentForPackage(packageName)?.component?.flattenToString(),
            "states" to getAliasStates(),
        )
    }

    private fun getRestartDiagnostics(alias: String? = null): Map<String, Any?> {
        val aliasComponent = alias?.let { aliasMap[it] }?.let { ComponentName(packageName, "$packageName$it") }
        val launchComponent = packageManager.getLaunchIntentForPackage(packageName)?.component
        return mapOf(
            "packageName" to packageName,
            "sdkVersion" to Build.VERSION.SDK_INT,
            "requestedAlias" to alias,
            "targetComponent" to aliasComponent?.flattenToString(),
            "launchComponent" to launchComponent?.flattenToString(),
            "restartComponent" to (aliasComponent ?: launchComponent)?.flattenToString(),
            "states" to getAliasStates(),
        )
    }

    private fun getAliasStates(): List<Map<String, Any?>> {
        val pm = packageManager
        return aliasMap.map { (key, alias) ->
            val component = ComponentName(packageName, "$packageName$alias")
            val state = pm.getComponentEnabledSetting(component)
            val declared = try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    pm.getActivityInfo(
                        component,
                        PackageManager.ComponentInfoFlags.of(PackageManager.MATCH_DISABLED_COMPONENTS.toLong())
                    )
                } else {
                    @Suppress("DEPRECATION")
                    pm.getActivityInfo(component, PackageManager.MATCH_DISABLED_COMPONENTS)
                }
                true
            } catch (e: Exception) {
                false
            }
            val resolvesLauncherIntent = pm.resolveActivity(
                Intent(Intent.ACTION_MAIN).apply {
                    addCategory(Intent.CATEGORY_LAUNCHER)
                    setComponent(component)
                },
                PackageManager.MATCH_DISABLED_COMPONENTS
            ) != null

            mapOf(
                "key" to key,
                "component" to component.flattenToString(),
                "state" to state,
                "stateName" to componentStateName(state),
                "declared" to declared,
                "enabled" to (state == PackageManager.COMPONENT_ENABLED_STATE_ENABLED),
                "default" to (state == PackageManager.COMPONENT_ENABLED_STATE_DEFAULT),
                "resolvesLauncherIntent" to resolvesLauncherIntent,
            )
        }
    }

    private fun componentStateName(state: Int): String {
        return when (state) {
            PackageManager.COMPONENT_ENABLED_STATE_DEFAULT -> "default"
            PackageManager.COMPONENT_ENABLED_STATE_ENABLED -> "enabled"
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED -> "disabled"
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED_USER -> "disabled_user"
            PackageManager.COMPONENT_ENABLED_STATE_DISABLED_UNTIL_USED -> "disabled_until_used"
            else -> "unknown_$state"
        }
    }
}
