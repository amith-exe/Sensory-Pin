package com.sensorypin.sensory_pin_app

import android.content.Intent
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.Executors

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.sensorypin.sensory_pin_app/yolo"
        private const val NAV_CHANNEL = "com.sensorypin.sensory_pin_app/nav"
        private const val NAV_EVENTS_CHANNEL = "com.sensorypin.sensory_pin_app/nav_events"
        private const val HAPTICS_CHANNEL = "com.sensorypin.sensory_pin_app/haptics"
    }

    private val inferenceExecutor = Executors.newSingleThreadExecutor()
    private val mainHandler = Handler(Looper.getMainLooper())
    private lateinit var yoloEngine: YoloOnnxEngine
    private lateinit var directionalHapticEngine: DirectionalHapticEngine
    private lateinit var callManagerPlugin: CallManagerPlugin
    private lateinit var assistiveBridgePlugin: AssistiveBridgePlugin
    private lateinit var googleAuthPlugin: GoogleAuthPlugin

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        yoloEngine = YoloOnnxEngine(applicationContext)
        directionalHapticEngine = DirectionalHapticEngine(applicationContext)
        callManagerPlugin = CallManagerPlugin(this).also { it.attach(messenger) }
        assistiveBridgePlugin = AssistiveBridgePlugin(applicationContext).also { it.attach(messenger) }
        googleAuthPlugin = GoogleAuthPlugin(this).also { it.attach(messenger) }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "loadModel" -> {
                        val modelCode = call.argument<String>("modelCode") ?: "yolov8n"
                        inferenceExecutor.execute {
                            try {
                                val ok = yoloEngine.loadModel(modelCode)
                                mainHandler.post { result.success(ok) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("MODEL_LOAD_ERROR", e.message, null)
                                }
                            }
                        }
                    }

                    "detectYuv420" -> {
                        val y = call.argument<ByteArray>("y")
                        val u = call.argument<ByteArray>("u")
                        val v = call.argument<ByteArray>("v")
                        val width = call.argument<Int>("width") ?: 0
                        val height = call.argument<Int>("height") ?: 0
                        val yRowStride = call.argument<Int>("yRowStride") ?: width
                        val uvRowStride = call.argument<Int>("uvRowStride") ?: (width / 2)
                        val uvPixelStride = call.argument<Int>("uvPixelStride") ?: 1
                        val rotationDegrees = call.argument<Int>("rotationDegrees") ?: 0
                        val mirrorHorizontal = call.argument<Boolean>("mirrorHorizontal") ?: false
                        val confThreshold = (call.argument<Double>("confThreshold") ?: 0.40).toFloat()
                        val iouThreshold = (call.argument<Double>("iouThreshold") ?: 0.45).toFloat()

                        if (y == null || u == null || v == null || width <= 0 || height <= 0) {
                            result.success(emptyList<Map<String, Any>>())
                            return@setMethodCallHandler
                        }

                        inferenceExecutor.execute {
                            try {
                                val detections = yoloEngine.detectYuv420(
                                    yPlane = y,
                                    uPlane = u,
                                    vPlane = v,
                                    width = width,
                                    height = height,
                                    yRowStride = yRowStride,
                                    uvRowStride = uvRowStride,
                                    uvPixelStride = uvPixelStride,
                                    rotationDegrees = rotationDegrees,
                                    mirrorHorizontal = mirrorHorizontal,
                                    confThreshold = confThreshold,
                                    iouThreshold = iouThreshold
                                )
                                mainHandler.post { result.success(detections) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("INFERENCE_ERROR", e.message, null)
                                }
                            }
                        }
                    }

                    "detectJpeg" -> {
                        val jpegBytes = call.argument<ByteArray>("jpegBytes")
                        val rotationDegrees = call.argument<Int>("rotationDegrees") ?: 0
                        val confThreshold = (call.argument<Double>("confThreshold") ?: 0.40).toFloat()
                        val iouThreshold = (call.argument<Double>("iouThreshold") ?: 0.45).toFloat()

                        if (jpegBytes == null || jpegBytes.isEmpty()) {
                            result.success(emptyList<Map<String, Any>>())
                            return@setMethodCallHandler
                        }

                        inferenceExecutor.execute {
                            try {
                                val detections = yoloEngine.detectJpeg(
                                    jpegBytes = jpegBytes,
                                    rotationDegrees = rotationDegrees,
                                    confThreshold = confThreshold,
                                    iouThreshold = iouThreshold
                                )
                                mainHandler.post { result.success(detections) }
                            } catch (e: Exception) {
                                mainHandler.post {
                                    result.error("INFERENCE_ERROR", e.message, null)
                                }
                            }
                        }
                    }

                    "dispose" -> {
                        inferenceExecutor.execute {
                            yoloEngine.close()
                            mainHandler.post { result.success(true) }
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NAV_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isNotificationAccessGranted" -> {
                        result.success(
                            NavNotificationListenerService.isNotificationAccessGranted(applicationContext)
                        )
                    }
                    "openNotificationAccessSettings" -> {
                        NavNotificationListenerService.openNotificationAccessSettings(applicationContext)
                        result.success(true)
                    }
                    "getLatestNavNotification" -> {
                        result.success(NavNotificationListenerService.getLatestPayload())
                    }
                    else -> result.notImplemented()
                }
            }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, NAV_EVENTS_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    NavNotificationListenerService.attachEventSink(events)
                }

                override fun onCancel(arguments: Any?) {
                    NavNotificationListenerService.attachEventSink(null)
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, HAPTICS_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "triggerCue" -> {
                        val direction = call.argument<String>("direction") ?: ""
                        result.success(directionalHapticEngine.triggerCue(direction))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (::googleAuthPlugin.isInitialized &&
            googleAuthPlugin.onActivityResult(requestCode, resultCode, data)
        ) {
            return
        }
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (::callManagerPlugin.isInitialized) {
            callManagerPlugin.onRequestPermissionsResult(requestCode, grantResults)
        }
    }

    override fun onDestroy() {
        if (::callManagerPlugin.isInitialized) {
            callManagerPlugin.dispose()
        }
        if (::assistiveBridgePlugin.isInitialized) {
            assistiveBridgePlugin.dispose()
        }
        if (::googleAuthPlugin.isInitialized) {
            googleAuthPlugin.dispose()
        }
        inferenceExecutor.execute {
            if (::yoloEngine.isInitialized) {
                yoloEngine.close()
            }
        }
        inferenceExecutor.shutdown()
        super.onDestroy()
    }
}
