package dev.salapiya.salapiya

import android.content.ActivityNotFoundException
import android.content.Intent
import android.app.NotificationManager
import android.content.Context
import android.content.pm.ApplicationInfo
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.provider.Settings
import android.util.Log
import android.view.WindowManager
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import androidx.credentials.CredentialManager
import androidx.credentials.CredentialManagerCallback
import androidx.credentials.CustomCredential
import androidx.credentials.GetCredentialRequest
import androidx.credentials.GetCredentialResponse
import androidx.credentials.exceptions.GetCredentialCancellationException
import androidx.credentials.exceptions.GetCredentialException
import com.google.android.libraries.identity.googleid.GetSignInWithGoogleOption
import com.google.android.libraries.identity.googleid.GoogleIdTokenCredential
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec

// App lock (0.9) needs a FragmentActivity for local_auth's fingerprint
// prompt. The channels below, onCreate and onNewIntent work the same on it;
// FlutterFragment passes new intents on to app_links.
class MainActivity : FlutterFragmentActivity() {
    // Launcher shortcuts (0.8): the shortcut that started the app, until Dart
    // asks for it once, and the channel for the ones that reach it later.
    private var pendingAction: String? = null
    private var launchChannel: MethodChannel? = null

    /// The shortcut's action, or null for any other start. A start from
    /// Recents brings the old intent back, so it's never a shortcut.
    private fun launchAction(intent: Intent?): String? {
        if (intent?.action != LAUNCH_ACTION ||
            (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        ) {
            return null
        }
        return intent.getStringExtra("action")?.takeIf { it in LAUNCH_ACTIONS }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // A recreated activity has already shown its shortcut.
        if (savedInstanceState == null) pendingAction = launchAction(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val action = launchAction(intent) ?: return
        launchChannel?.invokeMethod("action", action)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        launchChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "salapiya/launch")
            .also { channel ->
                channel.setMethodCallHandler { call, result ->
                    if (call.method != "initial") {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                    result.success(pendingAction)
                    pendingAction = null
                }
            }
        // Hands a temporary copy to another app for reading only. The grant
        // covers this one file, and only for the app that opens it.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "salapiya/open_file")
            .setMethodCallHandler { call, result ->
                if (call.method != "open") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val file = File(call.argument<String>("path")!!)
                val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
                val view = Intent(Intent.ACTION_VIEW)
                    .setDataAndType(uri, call.argument<String>("mime"))
                    .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                try {
                    startActivity(view)
                    result.success(true)
                } catch (_: ActivityNotFoundException) {
                    result.success(false)
                }
            }
        // Updates (0.8): only a file in the updates cache, after Dart has
        // checked its size and SHA-256 against the signed manifest. Android
        // asks me to confirm, checks the signature and refuses a lower
        // versionCode.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "salapiya/update")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canInstall" -> result.success(
                        Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
                            packageManager.canRequestPackageInstalls(),
                    )
                    "openInstallSettings" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                        Uri.parse("package:$packageName"),
                                    ),
                                )
                            }
                            result.success(null)
                        } catch (_: ActivityNotFoundException) {
                            result.error("unavailable", null, null)
                        }
                    }
                    "install" -> {
                        val file = File(call.argument<String>("path")!!)
                        val updates = File(cacheDir, "salapiya-updates")
                        if (file.parentFile?.canonicalPath != updates.canonicalPath ||
                            !file.name.endsWith(".apk") || !file.isFile
                        ) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val uri = FileProvider.getUriForFile(this, "$packageName.files", file)
                        val install = Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "application/vnd.android.package-archive")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        try {
                            startActivity(install)
                            result.success(true)
                        } catch (_: ActivityNotFoundException) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        // Google's account list over the app. Dart sends the hashed nonce and
        // gets the ID token back, or one of two codes: "cancelled" when the
        // list was closed, "unavailable" for anything else, which sends
        // sign-in to the browser. No token, nonce or message is logged.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "salapiya/google_picker")
            .setMethodCallHandler { call, result ->
                if (call.method != "pick") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                fun unavailable(why: Exception?) {
                    val debuggable =
                        (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0
                    if (debuggable && why != null) {
                        // The kind of failure only, for telling a missing
                        // SHA-1 from missing Google Play services.
                        Log.d("SalapiyaGoogle", why.javaClass.simpleName)
                    }
                    result.error("unavailable", null, null)
                }
                try {
                    val option = GetSignInWithGoogleOption
                        .Builder(call.argument<String>("serverClientId")!!)
                        .setNonce(call.argument<String>("hashedNonce")!!)
                        .build()
                    val request = GetCredentialRequest.Builder()
                        .addCredentialOption(option)
                        .build()
                    CredentialManager.create(this).getCredentialAsync(
                        this,
                        request,
                        CancellationSignal(),
                        ContextCompat.getMainExecutor(this),
                        object : CredentialManagerCallback<GetCredentialResponse, GetCredentialException> {
                            override fun onResult(response: GetCredentialResponse) {
                                val credential = response.credential
                                val token = try {
                                    if (credential is CustomCredential) {
                                        GoogleIdTokenCredential.createFrom(credential.data).idToken
                                    } else {
                                        null
                                    }
                                } catch (_: Exception) {
                                    null
                                }
                                if (token.isNullOrEmpty()) unavailable(null) else result.success(token)
                            }

                            override fun onError(e: GetCredentialException) {
                                if (e is GetCredentialCancellationException) {
                                    result.error("cancelled", null, null)
                                } else {
                                    unavailable(e)
                                }
                            }
                        },
                    )
                } catch (e: Exception) {
                    unavailable(e)
                }
            }
        // Sounds (0.9): Cue asks before each sound whether the phone is on
        // silent or vibrate, or Do Not Disturb is on, and stays quiet if so.
        // Reading both needs no permission. "sdk" is the Android version, for
        // the haptics Flutter only has from Android 11 (API 30).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "salapiya/sound")
            .setMethodCallHandler { call, result ->
                if (call.method == "sdk") {
                    result.success(Build.VERSION.SDK_INT)
                    return@setMethodCallHandler
                }
                if (call.method != "quiet") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager?
                val notifications =
                    getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager?
                val silent = audio != null && audio.ringerMode != AudioManager.RINGER_MODE_NORMAL
                val doNotDisturb = notifications != null &&
                    notifications.currentInterruptionFilter >
                    NotificationManager.INTERRUPTION_FILTER_ALL
                result.success(silent || doNotDisturb)
            }
        // App lock (0.9). "pbkdf2": the PIN's hash, PBKDF2-HMAC-SHA256, off
        // the main thread.
        // "privacy": hides the Recents preview while the lock is on; before
        // Android 13 that takes the secure flag, which blocks screenshots too.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "salapiya/lock")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pbkdf2" -> {
                        val pin = call.argument<String>("pin")
                        val salt = call.argument<ByteArray>("salt")
                        val iterations = call.argument<Int>("iterations")
                        if (pin == null || salt == null || iterations == null || iterations < 1) {
                            result.error("invalid", null, null)
                            return@setMethodCallHandler
                        }
                        Thread {
                            val hash = try {
                                pbkdf2Sha256(pin, salt, iterations)
                            } catch (_: Exception) {
                                null
                            }
                            runOnUiThread {
                                if (hash == null) result.error("unavailable", null, null) else result.success(hash)
                            }
                        }.start()
                    }
                    "privacy" -> {
                        val on = call.arguments as? Boolean ?: false
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                            setRecentsScreenshotEnabled(!on)
                        } else if (on) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /// PBKDF2-HMAC-SHA256, 32 bytes (one block), on the platform's own HMAC.
    /// Android's "PBKDF2WithHmacSHA256" key factory is BouncyCastle's Java
    /// code and took about 2 s for 200,000 iterations on the emulator; this
    /// HMAC is BoringSSL's.
    private fun pbkdf2Sha256(pin: String, salt: ByteArray, iterations: Int): ByteArray {
        val key = pin.toByteArray(Charsets.UTF_8)
        val mac = Mac.getInstance("HmacSHA256")
        mac.init(SecretKeySpec(key, "HmacSHA256"))
        key.fill(0)
        mac.update(salt)
        mac.update(byteArrayOf(0, 0, 0, 1))
        val u = mac.doFinal()
        val out = u.copyOf()
        for (i in 1 until iterations) {
            mac.update(u)
            mac.doFinal(u, 0)
            for (j in out.indices) out[j] = (out[j].toInt() xor u[j].toInt()).toByte()
        }
        u.fill(0)
        return out
    }

    companion object {
        /// The shortcuts' intent action and the actions Dart knows
        /// (`LaunchAction` in lib/app/launch_actions.dart).
        private const val LAUNCH_ACTION = "dev.salapiya.salapiya.LAUNCH_ACTION"
        private val LAUNCH_ACTIONS = setOf("log-expense", "groceries", "add-task")
    }
}
