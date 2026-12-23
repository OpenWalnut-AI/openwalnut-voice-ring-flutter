package ai.walnut.owvr

import android.view.KeyEvent
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.BinaryMessenger

class OpenWalnutVoiceRingPlugin : FlutterPlugin, ActivityAware {
    private lateinit var messenger: BinaryMessenger
    private var bridge: OpenWalnutVoiceRingSnapBridge? = null

    fun handleKey(event: KeyEvent) = bridge?.handleKey(event) == true

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        messenger = binding.binaryMessenger
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        bridge = OpenWalnutVoiceRingSnapBridge(binding.activity, messenger)
    }

    override fun onDetachedFromActivity() {
        bridge?.dispose()
        bridge = null
    }

    override fun onDetachedFromActivityForConfigChanges() = onDetachedFromActivity()
    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) =
        onAttachedToActivity(binding)
    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) =
        onDetachedFromActivity()
}
