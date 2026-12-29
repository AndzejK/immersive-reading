package com.example.immersive_reading

import android.net.Uri
import android.provider.DocumentsContract
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val screenAwakeChannel = "immersive_reading/screen_awake"

    private var dictation: NoteDictation? = null

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, results: IntArray) {
        if (requestCode == NoteDictation.REQUEST_MIC) {
            dictation?.permission(results.firstOrNull() == android.content.pm.PackageManager.PERMISSION_GRANTED)
        } else {
            super.onRequestPermissionsResult(requestCode, permissions, results)
        }
    }

    override fun onStop() {
        dictation?.cancel()
        super.onStop()
    }

    private lateinit var playback: MethodChannel

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        dictation?.dispose()
        dictation = null
        playback.setMethodCallHandler(null)
        PlaybackService.detach(this, playback)
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "immersive_reading/note_export", io.flutter.plugin.common.StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()).setMethodCallHandler { call, result ->
            if (call.method != "write") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            try {
                val tree = Uri.parse(call.argument<String>("destination")!!)
                val folder = call.argument<String>("folder")!!
                require(folder.isNotBlank() && '/' !in folder && folder != "." && folder != "..")
                val root = DocumentsContract.buildDocumentUriUsingTree(tree, DocumentsContract.getTreeDocumentId(tree))
                fun child(parent: Uri, name: String, mime: String): Pair<Uri, Boolean> {
                    val children = DocumentsContract.buildChildDocumentsUriUsingTree(tree, DocumentsContract.getDocumentId(parent))
                    val columns = arrayOf(DocumentsContract.Document.COLUMN_DOCUMENT_ID, DocumentsContract.Document.COLUMN_DISPLAY_NAME)
                    val cursor = contentResolver.query(children, columns, null, null, null) ?: error("Cannot list folder")
                    cursor.use {
                        while (it.moveToNext()) {
                            if (it.getString(1) == name) return DocumentsContract.buildDocumentUriUsingTree(tree,it.getString(0)) to true
                        }
                    }
                    val uri = DocumentsContract.createDocument(contentResolver,parent,mime,name) ?: error("Cannot create document")
                    return uri to false
                }
                val dir = child(root,folder,DocumentsContract.Document.MIME_TYPE_DIR).first
                val (uri, exists) = child(dir,"Notes.md","text/markdown")
                if (exists) {
                    val marker = contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readLine() }
                    require(marker == "<!-- Immersive Reading export -->") { "Existing file belongs to another application" }
                }
                val stream = contentResolver.openOutputStream(uri,"wt") ?: error("Cannot write export")
                stream.use { it.write(call.argument<String>("body")!!.toByteArray(Charsets.UTF_8)) }
                result.success(null)
            } catch (e: Exception) { result.error("EXPORT", e.localizedMessage, null) }
        }
        dictation = NoteDictation(this, flutterEngine.dartExecutor.binaryMessenger)
        playback = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "immersive_reading/playback")
        playback.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "update" -> PlaybackService.update(this, playback, call)
                    "clear" -> PlaybackService.detach(this, playback)
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                result.success(null)
            } catch (error: RuntimeException) {
                result.error("PLAYBACK_SERVICE", error.message, null)
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, screenAwakeChannel)
            .setMethodCallHandler { call, result ->
                if (call.method != "setScreenAwake") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }

                val keepAwake = call.argument<Boolean>("enabled") ?: false
                if (keepAwake) {
                    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                } else {
                    window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                }
                result.success(null)
            }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "immersive_reading/book_files"
        ).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "listDirectory" -> {
                        val uri = Uri.parse(call.argument<String>("uri")!!)
                        val documentId = DocumentsContract.getTreeDocumentId(uri)
                        val childrenUri = DocumentsContract.buildChildDocumentsUriUsingTree(
                            uri,
                            documentId
                        )
                        val entries = mutableListOf<Map<String, Any>>()
                        contentResolver.query(
                            childrenUri,
                            arrayOf(
                                DocumentsContract.Document.COLUMN_DOCUMENT_ID,
                                DocumentsContract.Document.COLUMN_DISPLAY_NAME,
                                DocumentsContract.Document.COLUMN_MIME_TYPE
                            ),
                            null,
                            null,
                            null
                        )?.use { cursor ->
                            while (cursor.moveToNext()) {
                                val childId = cursor.getString(0)
                                val name = cursor.getString(1) ?: continue
                                val mimeType = cursor.getString(2)
                                val childUri = DocumentsContract.buildDocumentUriUsingTree(
                                    uri,
                                    childId
                                )
                                entries.add(
                                    mapOf(
                                        "name" to name,
                                        "uri" to childUri.toString(),
                                        "isDirectory" to (mimeType == DocumentsContract.Document.MIME_TYPE_DIR)
                                    )
                                )
                            }
                        }
                        result.success(entries)
                    }
                    "readText" -> {
                        val uri = Uri.parse(call.argument<String>("uri")!!)
                        val text = contentResolver.openInputStream(uri)
                            ?.bufferedReader(Charsets.UTF_8)
                            ?.use { it.readText() }
                            ?: throw IllegalStateException("Could not read the selected transcript.")
                        result.success(text)
                    }
                    else -> result.notImplemented()
                }
            } catch (error: Exception) {
                result.error("BOOK_FILE_ACCESS", error.message, null)
            }
        }
    }
}
