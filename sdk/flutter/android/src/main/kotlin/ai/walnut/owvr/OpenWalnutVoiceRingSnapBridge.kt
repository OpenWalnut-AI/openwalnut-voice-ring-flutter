package ai.walnut.owvr

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.input.InputManager
import android.media.session.MediaSession
import android.media.session.PlaybackState
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.InputDevice
import android.view.KeyEvent
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/** Relays the paired OpenWalnutVoiceRing's HID key while its Avo shortcut is armed. */
internal class OpenWalnutVoiceRingSnapBridge(
    private val context: Context,
    messenger: BinaryMessenger,
) {
    private val channel = MethodChannel(messenger, "avo/owvr_snap")
    private val inputs = context.getSystemService(InputManager::class.java)
    private var session: MediaSession? = null
    private var address: String? = null
    private var usesVolumeKey = false
    private val inputListener = object : InputManager.InputDeviceListener {
        override fun onInputDeviceAdded(deviceId: Int) = inputChanged()
        override fun onInputDeviceRemoved(deviceId: Int) = inputChanged()
        override fun onInputDeviceChanged(deviceId: Int) = inputChanged()
    }
    private val bondListener = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) = inputChanged()
    }

    init {
        channel.setMethodCallHandler { call, result ->
            val ringAddress = call.arguments as? String
            if (ringAddress != null && !BluetoothAdapter.checkBluetoothAddress(ringAddress)) {
                result.error("INVALID_RING_ADDRESS", null, null)
                return@setMethodCallHandler
            }
            when (call.method) {
                "setRing", "setVolumeRing" -> {
                    bind(ringAddress, call.method == "setVolumeRing")
                    result.success(null)
                }
                "inputStatus" -> result.success(ringAddress?.let(::inputStatus))
                "pairRing" -> {
                    if (ringAddress != null && ringAddress == address && pairRing(ringAddress)) {
                        result.success(null)
                    } else {
                        result.error("RING_PAIRING_FAILED", null, null)
                    }
                }
                "openBluetoothSettings" -> {
                    try {
                        context.startActivity(Intent(Settings.ACTION_BLUETOOTH_SETTINGS))
                        result.success(null)
                    } catch (error: RuntimeException) {
                        result.error("BLUETOOTH_SETTINGS_UNAVAILABLE", null, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun bind(ringAddress: String?, volumeKey: Boolean = false) {
        if (address == ringAddress && usesVolumeKey == volumeKey) return
        val wasBound = address != null
        session?.release()
        session = null
        address = ringAddress
        usesVolumeKey = volumeKey
        if (!wasBound && ringAddress != null) {
            inputs?.registerInputDeviceListener(inputListener, Handler(Looper.getMainLooper()))
            ContextCompat.registerReceiver(
                context,
                bondListener,
                IntentFilter(BluetoothDevice.ACTION_BOND_STATE_CHANGED),
                ContextCompat.RECEIVER_EXPORTED,
            )
        } else if (wasBound && ringAddress == null) {
            inputs?.unregisterInputDeviceListener(inputListener)
            context.unregisterReceiver(bondListener)
        }
        if (ringAddress == null || volumeKey) return

        session = MediaSession(context, "AvoOpenWalnutVoiceRingVoice").apply {
            setPlaybackState(
                PlaybackState.Builder()
                    .setActions(PlaybackState.ACTION_PLAY or PlaybackState.ACTION_PLAY_PAUSE)
                    .setState(PlaybackState.STATE_PAUSED, 0L, 0f)
                    .build(),
            )
            setCallback(object : MediaSession.Callback() {
                override fun onMediaButtonEvent(intent: Intent): Boolean {
                    return address == ringAddress && mediaKey(intent)?.let(::handleKey) == true
                }
            })
            isActive = true
        }
    }

    fun handleKey(key: KeyEvent): Boolean {
        val ringAddress = address ?: return false
        if (!isShortcutKey(key.keyCode, usesVolumeKey)) return false
        val input = key.device ?: return false
        val matches = try {
            val ring = remoteDevice(ringAddress) ?: return false
            ring.bondState == BluetoothDevice.BOND_BONDED && matchesRingInput(input, ring)
        } catch (_: SecurityException) {
            false
        }
        if (!matches) return false
        if (key.action == KeyEvent.ACTION_DOWN && key.repeatCount == 0) {
            channel.invokeMethod("snap", ringAddress)
        }
        return true
    }

    private fun remoteDevice(ringAddress: String): BluetoothDevice? =
        context.getSystemService(BluetoothManager::class.java)
            ?.adapter?.getRemoteDevice(ringAddress)

    private fun inputStatus(ringAddress: String): String? {
        try {
            val ring = remoteDevice(ringAddress) ?: return null
            return when (ring.bondState) {
                BluetoothDevice.BOND_BONDING -> "pairing"
                BluetoothDevice.BOND_BONDED -> {
                    val connected = inputs?.let { manager ->
                        manager.inputDeviceIds.any { id ->
                            manager.getInputDevice(id)?.let { matchesRingInput(it, ring) } == true
                        }
                    } == true
                    if (connected) "ready" else "waitingForInput"
                }
                else -> "unpaired"
            }
        } catch (_: SecurityException) {
            return null
        }
    }

    private fun pairRing(ringAddress: String): Boolean {
        try {
            val ring = remoteDevice(ringAddress) ?: return false
            return ring.bondState != BluetoothDevice.BOND_NONE || ring.createBond()
        } catch (_: SecurityException) {
            return false
        }
    }

    private fun matchesRingInput(input: InputDevice, ring: BluetoothDevice): Boolean {
        if (input.isVirtual || (Build.VERSION.SDK_INT >= 29 && !input.isExternal)) return false
        return matchesPairedRing(input.name, ring.name) ||
            (Build.VERSION.SDK_INT >= 30 && matchesPairedRing(input.name, ring.alias))
    }

    private fun inputChanged() {
        address?.let { channel.invokeMethod("inputChanged", it) }
    }

    @Suppress("DEPRECATION")
    private fun mediaKey(intent: Intent): KeyEvent? =
        if (intent.action == Intent.ACTION_MEDIA_BUTTON) {
            intent.getParcelableExtra(Intent.EXTRA_KEY_EVENT)
        } else {
            null
        }

    fun dispose() {
        bind(null)
        channel.setMethodCallHandler(null)
    }

    companion object {
        internal fun isShortcutKey(keyCode: Int, usesVolumeKey: Boolean): Boolean =
            if (usesVolumeKey) {
                // Android can expose a Bluetooth shutter as either volume key or as Camera.
                keyCode == KeyEvent.KEYCODE_VOLUME_UP || keyCode == KeyEvent.KEYCODE_VOLUME_DOWN ||
                    keyCode == KeyEvent.KEYCODE_CAMERA
            } else {
                keyCode == KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE || keyCode == KeyEvent.KEYCODE_MEDIA_PLAY
            }

        internal fun matchesPairedRing(inputName: String?, ringName: String?): Boolean =
            !inputName.isNullOrBlank() &&
                !ringName.isNullOrBlank() &&
                inputName.trim().equals(ringName.trim(), ignoreCase = true)
    }
}
