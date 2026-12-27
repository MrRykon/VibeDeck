package com.vibedeck.vibe_deck

import android.annotation.SuppressLint
import android.media.MediaDrm
import android.os.Build
import android.provider.Settings
import com.google.android.gms.auth.blockstore.Blockstore
import com.google.android.gms.auth.blockstore.DeleteBytesRequest
import com.google.android.gms.auth.blockstore.RetrieveBytesRequest
import com.google.android.gms.auth.blockstore.StoreBytesData
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.nio.charset.StandardCharsets
import java.security.MessageDigest
import java.util.UUID

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.vibedeck/device_vault"
        private const val VAULT_KEY = "vibedeck_device_profile_vault_v1"
        private val WIDEVINE_UUID = UUID(-0x121074568629b532L, -0x5c37d8232ae2de13L)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getDeviceFingerprint" -> {
                        try {
                            result.success(computeDeviceFingerprint())
                        } catch (e: Exception) {
                            result.success(fallbackFingerprint())
                        }
                    }

                    "readDeviceProfile" -> readFromBlockstore(result)

                    "writeDeviceProfile" -> {
                        val json = call.argument<String>("profileJson")
                        if (json.isNullOrBlank()) {
                            result.success(false)
                        } else {
                            writeToBlockstore(json, result)
                        }
                    }

                    "clearDeviceProfile" -> clearBlockstore(result)

                    else -> result.notImplemented()
                }
            }
    }

    private fun computeDeviceFingerprint(): String {
        val rawBytes: ByteArray? = try {
            val drm = MediaDrm(WIDEVINE_UUID)
            try {
                drm.getPropertyByteArray(MediaDrm.PROPERTY_DEVICE_UNIQUE_ID)
            } finally {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                    drm.close()
                } else {
                    @Suppress("DEPRECATION")
                    drm.release()
                }
            }
        } catch (_: Exception) {
            null
        }

        val seedBytes = if (rawBytes != null && rawBytes.isNotEmpty()) {
            rawBytes
        } else {
            fallbackFingerprint().toByteArray(StandardCharsets.UTF_8)
        }
        val digest = MessageDigest.getInstance("SHA-256").digest(seedBytes)
        return digest.joinToString("") { "%02x".format(it) }
    }

    @SuppressLint("HardwareIds")
    private fun fallbackFingerprint(): String {
        val androidId = try {
            Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID) ?: "unknown"
        } catch (_: Exception) {
            "unknown"
        }
        val combined = "$androidId|${Build.BOARD}|${Build.HARDWARE}|${Build.BRAND}"
        val digest = MessageDigest.getInstance("SHA-256")
            .digest(combined.toByteArray(StandardCharsets.UTF_8))
        return digest.joinToString("") { "%02x".format(it) }
    }

    private fun readFromBlockstore(result: MethodChannel.Result) {
        try {
            val client = Blockstore.getClient(this)
            val req = RetrieveBytesRequest.Builder()
                .setKeys(listOf(VAULT_KEY))
                .build()
            client.retrieveBytes(req)
                .addOnSuccessListener { response ->
                    try {
                        val bytes = response.blockstoreDataMap[VAULT_KEY]?.bytes
                        if (bytes == null || bytes.isEmpty()) {
                            result.success(null)
                            return@addOnSuccessListener
                        }
                        val payload = String(bytes, StandardCharsets.UTF_8)
                        val wrapper = JSONObject(payload)
                        val storedFingerprint = wrapper.optString("deviceFingerprint", "")
                        val currentFingerprint = computeDeviceFingerprint()
                        if (storedFingerprint.isNotEmpty() && storedFingerprint != currentFingerprint) {
                            result.success(null)
                            return@addOnSuccessListener
                        }
                        val profileJson = wrapper.optString("profileJson", "")
                        result.success(if (profileJson.isEmpty()) null else profileJson)
                    } catch (_: Exception) {
                        result.success(null)
                    }
                }
                .addOnFailureListener {
                    result.success(null)
                }
        } catch (_: Exception) {
            result.success(null)
        }
    }

    private fun writeToBlockstore(profileJson: String, result: MethodChannel.Result) {
        try {
            val client = Blockstore.getClient(this)
            val wrapper = JSONObject().apply {
                put("deviceFingerprint", computeDeviceFingerprint())
                put("profileJson", profileJson)
            }
            val data = StoreBytesData.Builder()
                .setKey(VAULT_KEY)
                .setBytes(wrapper.toString().toByteArray(StandardCharsets.UTF_8))
                .setShouldBackupToCloud(false)
                .build()
            client.storeBytes(data)
                .addOnSuccessListener { result.success(true) }
                .addOnFailureListener { result.success(false) }
        } catch (_: Exception) {
            result.success(false)
        }
    }

    private fun clearBlockstore(result: MethodChannel.Result) {
        try {
            val client = Blockstore.getClient(this)
            val req = DeleteBytesRequest.Builder()
                .setKeys(listOf(VAULT_KEY))
                .build()
            client.deleteBytes(req)
                .addOnSuccessListener { result.success(true) }
                .addOnFailureListener { result.success(false) }
        } catch (_: Exception) {
            result.success(false)
        }
    }
}
