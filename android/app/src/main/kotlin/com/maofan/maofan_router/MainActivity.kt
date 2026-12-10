package com.maofan.maofan_router

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.OpenableColumns
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import android.view.WindowManager
import androidx.core.view.WindowCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileInputStream
import java.io.FileOutputStream
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        WindowCompat.setDecorFitsSystemWindows(window, false)
        @Suppress("DEPRECATION")
        window.statusBarColor = Color.TRANSPARENT
        @Suppress("DEPRECATION")
        window.navigationBarColor = Color.TRANSPARENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.isStatusBarContrastEnforced = false
            window.isNavigationBarContrastEnforced = false
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            window.attributes.layoutInDisplayCutoutMode =
                WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
        }
    }

    private val channelName = "maofan_router/prefs"
    private val keystoreAlias = "maofan_router_aes_gcm_v1"
    private val reqPickFile = 4101
    private val reqSaveFile = 4102

    private var pendingPickResult: MethodChannel.Result? = null
    private var pendingSaveResult: MethodChannel.Result? = null
    private var pendingSaveSrcPath: String? = null

    private fun getOrCreateSecretKey(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        val existing = ks.getKey(keystoreAlias, null) as? SecretKey
        if (existing != null) return existing
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            keystoreAlias,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        gen.init(spec)
        return gen.generateKey()
    }

    private fun encryptSecret(plain: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.ENCRYPT_MODE, getOrCreateSecretKey())
        val iv = cipher.iv
        val cipherBytes = cipher.doFinal(plain.toByteArray(Charsets.UTF_8))
        val combined = ByteArray(1 + iv.size + cipherBytes.size)
        combined[0] = iv.size.toByte()
        System.arraycopy(iv, 0, combined, 1, iv.size)
        System.arraycopy(cipherBytes, 0, combined, 1 + iv.size, cipherBytes.size)
        return Base64.encodeToString(combined, Base64.NO_WRAP)
    }

    private fun decryptSecret(encoded: String): String? {
        return try {
            val combined = Base64.decode(encoded, Base64.NO_WRAP)
            if (combined.size < 2) return null
            val ivLen = combined[0].toInt() and 0xFF
            if (combined.size <= 1 + ivLen) return null
            val iv = combined.copyOfRange(1, 1 + ivLen)
            val cipherBytes = combined.copyOfRange(1 + ivLen, combined.size)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateSecretKey(), GCMParameterSpec(128, iv))
            String(cipher.doFinal(cipherBytes), Charsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val prefs = applicationContext.getSharedPreferences("maofan_router_prefs", Context.MODE_PRIVATE)
        val secretPrefs = applicationContext.getSharedPreferences("maofan_router_secrets", Context.MODE_PRIVATE)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getAll" -> {
                        val map = HashMap<String, Any?>()
                        for ((k, v) in prefs.all) {
                            map[k] = v
                        }
                        result.success(map)
                    }
                    "getAllSecrets" -> {
                        val map = HashMap<String, String>()
                        for ((k, v) in secretPrefs.all) {
                            val enc = v as? String ?: continue
                            val plain = decryptSecret(enc)
                            if (plain != null) map[k] = plain
                        }
                        result.success(map)
                    }
                    "setSecret" -> {
                        val key = call.argument<String>("key")
                        val value = call.argument<String>("value")
                        if (key == null) {
                            result.error("ARG", "Missing key", null)
                        } else if (value.isNullOrEmpty()) {
                            secretPrefs.edit().remove(key).apply()
                            result.success(true)
                        } else {
                            try {
                                secretPrefs.edit().putString(key, encryptSecret(value)).apply()
                                result.success(true)
                            } catch (e: Exception) {
                                result.error("CRYPTO", e.message, null)
                            }
                        }
                    }
                    "removeSecret" -> {
                        val key = call.argument<String>("key")
                        if (key != null) {
                            secretPrefs.edit().remove(key).apply()
                        }
                        result.success(true)
                    }
                    "setString" -> {
                        val key = call.argument<String>("key")
                        val value = call.argument<String>("value")
                        if (key == null) {
                            result.error("ARG", "Missing key", null)
                        } else {
                            prefs.edit().putString(key, value ?: "").apply()
                            result.success(true)
                        }
                    }
                    "setInt" -> {
                        val key = call.argument<String>("key")
                        val value = call.argument<Int>("value")
                        if (key == null || value == null) {
                            result.error("ARG", "Missing key or value", null)
                        } else {
                            prefs.edit().putInt(key, value).apply()
                            result.success(true)
                        }
                    }
                    "setBool" -> {
                        val key = call.argument<String>("key")
                        val value = call.argument<Boolean>("value")
                        if (key == null || value == null) {
                            result.error("ARG", "Missing key or value", null)
                        } else {
                            prefs.edit().putBoolean(key, value).apply()
                            result.success(true)
                        }
                    }
                    "remove" -> {
                        val key = call.argument<String>("key")
                        if (key != null) {
                            prefs.edit().remove(key).apply()
                        }
                        result.success(true)
                    }
                    "getPackageInfo" -> {
                        try {
                            val pInfo = packageManager.getPackageInfo(packageName, 0)
                            val vCode = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                                pInfo.longVersionCode
                            } else {
                                @Suppress("DEPRECATION")
                                pInfo.versionCode.toLong()
                            }
                            result.success(
                                mapOf(
                                    "versionName" to (pInfo.versionName ?: "1.5.3"),
                                    "versionCode" to vCode.toInt(),
                                    "packageName" to packageName
                                )
                            )
                        } catch (e: Exception) {
                            result.error("PKG", e.message, null)
                        }
                    }
                    "pickFile" -> {
                        if (pendingPickResult != null) {
                            result.error("BUSY", "File picker already active", null)
                            return@setMethodCallHandler
                        }
                        pendingPickResult = result
                        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = call.argument<String>("mimeType") ?: "*/*"
                        }
                        startActivityForResult(intent, reqPickFile)
                    }
                    "saveFile" -> {
                        if (pendingSaveResult != null) {
                            result.error("BUSY", "Save dialog already active", null)
                            return@setMethodCallHandler
                        }
                        val fileName = call.argument<String>("fileName") ?: "backup.tar.gz"
                        val mimeType = call.argument<String>("mimeType") ?: "application/gzip"
                        val srcPath = call.argument<String>("srcPath")
                        if (srcPath == null || !File(srcPath).exists()) {
                            result.error("ARG", "Missing temp source file", null)
                            return@setMethodCallHandler
                        }
                        pendingSaveSrcPath = srcPath
                        pendingSaveResult = result
                        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = mimeType
                            putExtra(Intent.EXTRA_TITLE, fileName)
                        }
                        startActivityForResult(intent, reqSaveFile)
                    }
                    "openUrl" -> {
                        val url = call.argument<String>("url")
                        if (url.isNullOrBlank()) {
                            result.success(false)
                        } else {
                            try {
                                val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url)).apply {
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                startActivity(intent)
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == reqPickFile) {
            val res = pendingPickResult ?: return
            pendingPickResult = null
            if (resultCode != Activity.RESULT_OK || data?.data == null) {
                res.success(null)
                return
            }
            val uri = data.data!!
            Thread {
                try {
                    val info = copyUriToCache(uri)
                    runOnUiThread { res.success(info) }
                } catch (e: Exception) {
                    runOnUiThread { res.error("IO", e.message, null) }
                }
            }.start()
        } else if (requestCode == reqSaveFile) {
            val res = pendingSaveResult ?: return
            val src = pendingSaveSrcPath
            pendingSaveResult = null
            pendingSaveSrcPath = null
            if (resultCode != Activity.RESULT_OK || data?.data == null || src == null) {
                res.success(false)
                return
            }
            val uri = data.data!!
            Thread {
                try {
                    val stream = contentResolver.openOutputStream(uri, "wt")
                        ?: throw IllegalStateException("Cannot write selected file")
                    stream.use { out ->
                        FileInputStream(File(src)).use { input ->
                            input.copyTo(out, 65536)
                        }
                    }
                    runOnUiThread { res.success(true) }
                } catch (e: Exception) {
                    runOnUiThread { res.error("IO", e.message, null) }
                }
            }.start()
        }
    }

    private fun copyUriToCache(uri: Uri): Map<String, Any> {
        var displayName = "upload.bin"
        contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (idx >= 0) {
                    val raw = c.getString(idx)
                    if (!raw.isNullOrBlank()) displayName = raw
                }
            }
        }
        val safeName = displayName.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val dest = File(cacheDir, "picked_${System.currentTimeMillis()}_$safeName")
        var total = 0L
        contentResolver.openInputStream(uri)?.use { input ->
            FileOutputStream(dest).use { out ->
                val buf = ByteArray(65536)
                while (true) {
                    val n = input.read(buf)
                    if (n <= 0) break
                    out.write(buf, 0, n)
                    total += n
                }
            }
        } ?: throw IllegalStateException("Cannot read selected file")
        return mapOf(
            "name" to displayName,
            "path" to dest.absolutePath,
            "size" to total
        )
    }
}
