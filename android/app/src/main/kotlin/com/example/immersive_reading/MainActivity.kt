package com.example.immersive_reading

import android.net.Uri
import android.provider.DocumentsContract
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val screenAwakeChannel = "immersive_reading/screen_awake"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
