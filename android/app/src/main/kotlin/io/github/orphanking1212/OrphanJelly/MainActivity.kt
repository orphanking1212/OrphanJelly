package io.github.orphanking1212.OrphanJelly

import android.app.PendingIntent
import android.app.PictureInPictureParams
import android.app.RemoteAction
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.hardware.input.InputManager
import android.graphics.drawable.Icon
import android.os.Build
import androidx.annotation.RequiresApi
import android.util.Rational
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import android.os.Bundle
import android.os.Handler
import android.view.KeyEvent
import android.view.MotionEvent
import io.flutter.embedding.android.FlutterActivity
import org.flame_engine.gamepads_android.GamepadsCompatibleActivity

class MainActivity : FlutterActivity(), GamepadsCompatibleActivity {
    private var keyListener: ((KeyEvent) -> Boolean)? = null
    private var motionListener: ((MotionEvent) -> Boolean)? = null
    private var pip: MethodChannel? = null
    private var stopped = false
    private var playing = false
    private var autoPip = false

    /// Taps on the buttons of the system's picture-in-picture window.
    private val pipButtons = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            pip?.invokeMethod("action", intent.getStringExtra("do"))
        }
    }

    private fun pipSupported() = Build.VERSION.SDK_INT >= 26 &&
        packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        pip = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "orphanjelly/pip")
        pip?.setMethodCallHandler { call, result ->
            when (call.method) {
                "supported" -> result.success(pipSupported())
                "enter" -> {
                    enterPip()
                    result.success(null)
                }
                "update" -> {
                    playing = call.argument<Boolean>("playing") == true
                    autoPip = call.argument<Boolean>("auto") == true
                    if (Build.VERSION.SDK_INT >= 26 && pipSupported()) {
                        try {
                            setPictureInPictureParams(pipParams())
                        } catch (_: IllegalStateException) {
                        }
                    }
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val filter = IntentFilter(PIP_ACTION)
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(pipButtons, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            registerReceiver(pipButtons, filter)
        }
    }

    override fun onDestroy() {
        unregisterReceiver(pipButtons)
        super.onDestroy()
    }

    private fun enterPip() {
        if (Build.VERSION.SDK_INT < 26 || !pipSupported()) return
        try {
            enterPictureInPictureMode(pipParams())
        } catch (_: IllegalStateException) {
            // Picture in picture is switched off for this app in the system.
        }
    }

    @RequiresApi(26)
    private fun pipParams(): PictureInPictureParams {
        val params = PictureInPictureParams.Builder()
            .setAspectRatio(Rational(16, 9))
            .setActions(listOf(
                pipAction(1, "rewind", "Back", android.R.drawable.ic_media_rew),
                if (playing) pipAction(2, "pause", "Pause", android.R.drawable.ic_media_pause)
                else pipAction(3, "play", "Play", android.R.drawable.ic_media_play),
                pipAction(4, "forward", "Forward", android.R.drawable.ic_media_ff)))
        if (Build.VERSION.SDK_INT >= 31) params.setAutoEnterEnabled(autoPip && playing)
        return params.build()
    }

    @RequiresApi(26)
    private fun pipAction(code: Int, name: String, label: String, icon: Int): RemoteAction {
        val intent = Intent(PIP_ACTION).setPackage(packageName).putExtra("do", name)
        return RemoteAction(Icon.createWithResource(this, icon), label, label,
            PendingIntent.getBroadcast(this, code, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
    }

    /// Android 12 and later open the window themselves (setAutoEnterEnabled).
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (Build.VERSION.SDK_INT in 26..30 && autoPip && playing) enterPip()
    }

    override fun onPictureInPictureModeChanged(inPip: Boolean, config: Configuration) {
        super.onPictureInPictureModeChanged(inPip, config)
        pip?.invokeMethod("changed", inPip)
        if (!inPip && stopped) pip?.invokeMethod("closed", null)
    }

    override fun onStart() {
        super.onStart()
        stopped = false
    }

    override fun onStop() {
        super.onStop()
        stopped = true
        if (Build.VERSION.SDK_INT >= 26 && isInPictureInPictureMode) {
            pip?.invokeMethod("closed", null)
        }
    }

    override fun dispatchGenericMotionEvent(motionEvent: MotionEvent): Boolean {
        if (motionListener?.invoke(motionEvent) == true) return true
        return super.dispatchGenericMotionEvent(motionEvent)
    }

    override fun dispatchKeyEvent(keyEvent: KeyEvent): Boolean {
        if (keyListener?.invoke(keyEvent) == true) return true
        return super.dispatchKeyEvent(keyEvent)
    }

    override fun registerInputDeviceListener(
        listener: InputManager.InputDeviceListener, handler: Handler?) {
        val inputManager = getSystemService(INPUT_SERVICE) as InputManager
        inputManager.registerInputDeviceListener(listener, null)
    }

    override fun registerKeyEventHandler(handler: (KeyEvent) -> Boolean) {
        keyListener = handler
    }

    override fun registerMotionEventHandler(handler: (MotionEvent) -> Boolean) {
        motionListener = handler
    }

    companion object {
        private const val PIP_ACTION = "io.github.orphanking1212.OrphanJelly.PIP"
    }
}
