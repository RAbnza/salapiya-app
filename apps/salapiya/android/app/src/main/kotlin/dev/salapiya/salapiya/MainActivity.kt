package dev.salapiya.salapiya

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.CancellationSignal
import android.util.Log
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
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
    }
}
