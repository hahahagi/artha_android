package id.hagi.artha.artha_android

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.nio.charset.StandardCharsets
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

class ArthaSecureStorageHandler(
    private val context: Context,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "id.artha.app/secure_storage"
        private const val ANDROID_KEYSTORE = "AndroidKeyStore"
        private const val KEY_ALIAS = "artha_byok_master_key"
        private const val CIPHER_TRANSFORMATION = "AES/GCM/NoPadding"
        private const val GCM_TAG_LENGTH_BITS = 128
        private const val PREFS_NAME = "artha_secure_prefs"
        private const val PREF_API_KEY_CIPHER = "byok_api_key_cipher"
        private const val PREF_API_KEY_IV = "byok_api_key_iv"
    }

    private val prefs by lazy {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "writeApiKey" -> {
                val rawKey = call.argument<String>("key")
                if (rawKey.isNullOrEmpty()) {
                    result.success(deleteApiKey())
                } else {
                    result.success(writeApiKey(rawKey))
                }
            }

            "readApiKey" -> result.success(readApiKey())
            "deleteApiKey" -> result.success(deleteApiKey())
            "hasApiKey" -> result.success(hasApiKey())
            else -> result.notImplemented()
        }
    }

    private fun getOrCreateSecretKey(): SecretKey {
        val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
        val existing = keyStore.getKey(KEY_ALIAS, null) as? SecretKey
        if (existing != null) {
            return existing
        }
        val keyGenerator = KeyGenerator.getInstance(
            KeyProperties.KEY_ALGORITHM_AES,
            ANDROID_KEYSTORE,
        )
        val spec = KeyGenParameterSpec.Builder(
            KEY_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT,
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        keyGenerator.init(spec)
        return keyGenerator.generateKey()
    }

    private fun writeApiKey(secret: String): Boolean {
        return try {
            val cipher = Cipher.getInstance(CIPHER_TRANSFORMATION)
            cipher.init(Cipher.ENCRYPT_MODE, getOrCreateSecretKey())
            val encrypted = cipher.doFinal(secret.toByteArray(StandardCharsets.UTF_8))
            val ivBase64 = Base64.encodeToString(cipher.iv, Base64.NO_WRAP)
            val cipherBase64 = Base64.encodeToString(encrypted, Base64.NO_WRAP)
            prefs.edit()
                .putString(PREF_API_KEY_IV, ivBase64)
                .putString(PREF_API_KEY_CIPHER, cipherBase64)
                .commit()
        } catch (_: Exception) {
            false
        }
    }

    private fun readApiKey(): String? {
        val ivBase64 = prefs.getString(PREF_API_KEY_IV, null) ?: return null
        val cipherBase64 = prefs.getString(PREF_API_KEY_CIPHER, null) ?: return null
        return try {
            val keyStore = KeyStore.getInstance(ANDROID_KEYSTORE).apply { load(null) }
            val secretKey = keyStore.getKey(KEY_ALIAS, null) as? SecretKey ?: return null
            val iv = Base64.decode(ivBase64, Base64.NO_WRAP)
            val encrypted = Base64.decode(cipherBase64, Base64.NO_WRAP)
            val cipher = Cipher.getInstance(CIPHER_TRANSFORMATION)
            cipher.init(Cipher.DECRYPT_MODE, secretKey, GCMParameterSpec(GCM_TAG_LENGTH_BITS, iv))
            val decrypted = cipher.doFinal(encrypted)
            String(decrypted, StandardCharsets.UTF_8)
        } catch (_: Exception) {
            null
        }
    }

    private fun deleteApiKey(): Boolean {
        return prefs.edit()
            .remove(PREF_API_KEY_IV)
            .remove(PREF_API_KEY_CIPHER)
            .commit()
    }

    private fun hasApiKey(): Boolean {
        val iv = prefs.getString(PREF_API_KEY_IV, null)
        val cipher = prefs.getString(PREF_API_KEY_CIPHER, null)
        return !iv.isNullOrEmpty() && !cipher.isNullOrEmpty()
    }
}
