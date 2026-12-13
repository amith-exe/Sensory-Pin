package com.sensorypin.sensory_pin_app

import ai.onnxruntime.OnnxTensor
import ai.onnxruntime.OrtEnvironment
import ai.onnxruntime.OrtSession
import ai.onnxruntime.TensorInfo
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import io.flutter.FlutterInjector
import java.io.File
import java.io.FileOutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.util.Collections
import kotlin.math.max
import kotlin.math.min

/**
 * Native On-Device ONNX Runtime inference engine for YOLOv8n and YOLO26n (320x320).
 * Handles asset extraction, YUV_420_888 / JPEG preprocessing with aspect-preserving
 * letterboxing, tensor execution, and Non-Maximum Suppression (NMS).
 */
class YoloOnnxEngine(private val context: Context) {

    companion object {
        const val INPUT_SIZE = 320
        private const val PAD_VALUE = 114f / 255f
        private const val MAX_DETECTIONS = 25
    }

    private val ortEnv: OrtEnvironment = OrtEnvironment.getEnvironment()
    private var session: OrtSession? = null
    private var loadedModelCode: String? = null
    private val sessionLock = Any()

    // Reusable buffers to avoid GC churn per frame
    private val inputData = FloatArray(3 * INPUT_SIZE * INPUT_SIZE)
    private val directInputBuffer: FloatBuffer = ByteBuffer
        .allocateDirect(3 * INPUT_SIZE * INPUT_SIZE * 4)
        .order(ByteOrder.nativeOrder())
        .asFloatBuffer()
    private val pixelBuffer = IntArray(INPUT_SIZE * INPUT_SIZE)

    @Synchronized
    fun loadModel(modelCode: String): Boolean {
        if (loadedModelCode == modelCode && session != null) {
            return true
        }

        val assetRelativePath = when (modelCode) {
            "yolov8n" -> "assets/models/yolov8n.onnx"
            "yolo26n" -> "assets/models/yolo26n.onnx"
            else -> throw IllegalArgumentException("Unsupported model code: $modelCode")
        }

        val modelFile = extractAssetIfNeeded(assetRelativePath, "$modelCode.onnx")

        val options = OrtSession.SessionOptions().apply {
            setIntraOpNumThreads(4)
            setOptimizationLevel(OrtSession.SessionOptions.OptLevel.ALL_OPT)
        }

        val newSession = ortEnv.createSession(modelFile.absolutePath, options)

        synchronized(sessionLock) {
            session?.close()
            session = newSession
            loadedModelCode = modelCode
        }
        return true
    }

    private fun extractAssetIfNeeded(assetPath: String, targetFileName: String): File {
        val outFile = File(context.filesDir, targetFileName)
        val loader = FlutterInjector.instance().flutterLoader()
        val lookupKey = loader.getLookupKeyForAsset(assetPath)

        // Check expected asset size when possible, or extract if missing/empty
        val assetBytesLen = context.assets.open(lookupKey).use { input ->
            if (outFile.exists() && outFile.length() > 0) {
                val available = input.available()
                if (available > 0 && outFile.length() == available.toLong()) {
                    return outFile
                }
            }
            val tmpFile = File(context.filesDir, "$targetFileName.tmp")
            FileOutputStream(tmpFile).use { output ->
                val buf = ByteArray(64 * 1024)
                var total = 0L
                while (true) {
                    val read = input.read(buf)
                    if (read <= 0) break
                    output.write(buf, 0, read)
                    total += read
                }
            }
            if (outFile.exists()) outFile.delete()
            tmpFile.renameTo(outFile)
            outFile.length()
        }

        if (assetBytesLen <= 0L) {
            throw IllegalStateException("Failed to extract ONNX asset: $assetPath")
        }
        return outFile
    }

    fun detectYuv420(
        yPlane: ByteArray,
        uPlane: ByteArray,
        vPlane: ByteArray,
        width: Int,
        height: Int,
        yRowStride: Int,
        uvRowStride: Int,
        uvPixelStride: Int,
        rotationDegrees: Int,
        mirrorHorizontal: Boolean,
        confThreshold: Float,
        iouThreshold: Float
    ): List<Map<String, Any>> {
        val uprightW: Int
        val uprightH: Int
        val rot = ((rotationDegrees % 360) + 360) % 360
        if (rot == 90 || rot == 270) {
            uprightW = height
            uprightH = width
        } else {
            uprightW = width
            uprightH = height
        }

        val scale = min(INPUT_SIZE.toFloat() / uprightW, INPUT_SIZE.toFloat() / uprightH)
        val newW = uprightW * scale
        val newH = uprightH * scale
        val padX = (INPUT_SIZE - newW) / 2f
        val padY = (INPUT_SIZE - newH) / 2f

        val planeStride = INPUT_SIZE * INPUT_SIZE
        val invScale = 1f / scale
        val ySize = yPlane.size
        val uSize = uPlane.size
        val vSize = vPlane.size

        for (dy in 0 until INPUT_SIZE) {
            val uyRaw = (dy - padY) * invScale
            val rowOffset = dy * INPUT_SIZE

            if (uyRaw < 0f || uyRaw >= uprightH) {
                for (dx in 0 until INPUT_SIZE) {
                    val idx = rowOffset + dx
                    inputData[idx] = PAD_VALUE
                    inputData[planeStride + idx] = PAD_VALUE
                    inputData[2 * planeStride + idx] = PAD_VALUE
                }
                continue
            }

            val uy = uyRaw.toInt().coerceIn(0, uprightH - 1)

            for (dx in 0 until INPUT_SIZE) {
                val idx = rowOffset + dx
                val uxRaw = (dx - padX) * invScale
                if (uxRaw < 0f || uxRaw >= uprightW) {
                    inputData[idx] = PAD_VALUE
                    inputData[planeStride + idx] = PAD_VALUE
                    inputData[2 * planeStride + idx] = PAD_VALUE
                    continue
                }

                var ux = uxRaw.toInt().coerceIn(0, uprightW - 1)
                if (mirrorHorizontal) {
                    ux = (uprightW - 1) - ux
                }

                val sx: Int
                val sy: Int
                when (rot) {
                    90 -> {
                        sx = uy
                        sy = (height - 1) - ux
                    }
                    180 -> {
                        sx = (width - 1) - ux
                        sy = (height - 1) - uy
                    }
                    270 -> {
                        sx = (width - 1) - uy
                        sy = ux
                    }
                    else -> {
                        sx = ux
                        sy = uy
                    }
                }

                val yIdx = (sy * yRowStride + sx).coerceIn(0, ySize - 1)
                val uvIdx = ((sy shr 1) * uvRowStride + (sx shr 1) * uvPixelStride)

                val yVal = yPlane[yIdx].toInt() and 0xFF
                val uVal = (uPlane[uvIdx.coerceIn(0, uSize - 1)].toInt() and 0xFF) - 128
                val vVal = (vPlane[uvIdx.coerceIn(0, vSize - 1)].toInt() and 0xFF) - 128

                // BT.601 YUV -> RGB normalized to [0.0, 1.0]
                var r = yVal + 1.370705f * vVal
                var g = yVal - 0.337633f * uVal - 0.698001f * vVal
                var b = yVal + 1.732446f * uVal

                r = (r / 255f).coerceIn(0f, 1f)
                g = (g / 255f).coerceIn(0f, 1f)
                b = (b / 255f).coerceIn(0f, 1f)

                inputData[idx] = r
                inputData[planeStride + idx] = g
                inputData[2 * planeStride + idx] = b
            }
        }

        return runInferenceAndDecode(
            padX = padX,
            padY = padY,
            newW = newW,
            newH = newH,
            confThreshold = confThreshold,
            iouThreshold = iouThreshold
        )
    }

    fun detectJpeg(
        jpegBytes: ByteArray,
        rotationDegrees: Int,
        confThreshold: Float,
        iouThreshold: Float
    ): List<Map<String, Any>> {
        val rawBitmap = BitmapFactory.decodeByteArray(jpegBytes, 0, jpegBytes.size)
            ?: return emptyList()

        val bitmap = if (rotationDegrees % 360 != 0) {
            val matrix = Matrix().apply { postRotate(rotationDegrees.toFloat()) }
            val rotated = Bitmap.createBitmap(
                rawBitmap, 0, 0, rawBitmap.width, rawBitmap.height, matrix, true
            )
            if (rotated !== rawBitmap) rawBitmap.recycle()
            rotated
        } else {
            rawBitmap
        }

        val uprightW = bitmap.width
        val uprightH = bitmap.height
        val scale = min(INPUT_SIZE.toFloat() / uprightW, INPUT_SIZE.toFloat() / uprightH)
        val newW = uprightW * scale
        val newH = uprightH * scale
        val padX = (INPUT_SIZE - newW) / 2f
        val padY = (INPUT_SIZE - newH) / 2f

        val letterboxed = Bitmap.createBitmap(INPUT_SIZE, INPUT_SIZE, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(letterboxed)
        canvas.drawColor(Color.rgb(114, 114, 114))
        val paint = Paint(Paint.FILTER_BITMAP_FLAG)
        canvas.drawBitmap(bitmap, null, RectF(padX, padY, padX + newW, padY + newH), paint)
        bitmap.recycle()

        letterboxed.getPixels(pixelBuffer, 0, INPUT_SIZE, 0, 0, INPUT_SIZE, INPUT_SIZE)
        letterboxed.recycle()

        val planeStride = INPUT_SIZE * INPUT_SIZE
        for (i in 0 until planeStride) {
            val px = pixelBuffer[i]
            inputData[i] = ((px ushr 16) and 0xFF) / 255f
            inputData[planeStride + i] = ((px ushr 8) and 0xFF) / 255f
            inputData[2 * planeStride + i] = (px and 0xFF) / 255f
        }

        return runInferenceAndDecode(
            padX = padX,
            padY = padY,
            newW = newW,
            newH = newH,
            confThreshold = confThreshold,
            iouThreshold = iouThreshold
        )
    }

    private fun runInferenceAndDecode(
        padX: Float,
        padY: Float,
        newW: Float,
        newH: Float,
        confThreshold: Float,
        iouThreshold: Float
    ): List<Map<String, Any>> {
        val activeSession: OrtSession
        synchronized(sessionLock) {
            activeSession = session ?: return emptyList()
        }

        val inputName = activeSession.inputNames.iterator().next()
        val shape = longArrayOf(1L, 3L, INPUT_SIZE.toLong(), INPUT_SIZE.toLong())
        directInputBuffer.clear()
        directInputBuffer.put(inputData)
        directInputBuffer.rewind()

        OnnxTensor.createTensor(ortEnv, directInputBuffer, shape).use { inputTensor ->
            activeSession.run(Collections.singletonMap(inputName, inputTensor)).use { outputs ->
                val outTensor = outputs[0] as OnnxTensor
                val outShape = (outTensor.info as TensorInfo).shape
                if (outShape.size != 3) return emptyList()

                val numChannels = outShape[1].toInt()
                val numAnchors = outShape[2].toInt()
                val numClasses = numChannels - 4
                if (numClasses <= 0 || numAnchors <= 0) return emptyList()

                val fb = outTensor.floatBuffer
                val raw = FloatArray(fb.remaining())
                fb.get(raw)

                return parseAndNms(
                    raw = raw,
                    numClasses = numClasses,
                    numAnchors = numAnchors,
                    padX = padX,
                    padY = padY,
                    newW = newW,
                    newH = newH,
                    confThreshold = confThreshold,
                    iouThreshold = iouThreshold
                )
            }
        }
    }

    private data class CandidateBox(
        val classId: Int,
        val confidence: Float,
        val left: Float,
        val top: Float,
        val right: Float,
        val bottom: Float
    )

    private fun parseAndNms(
        raw: FloatArray,
        numClasses: Int,
        numAnchors: Int,
        padX: Float,
        padY: Float,
        newW: Float,
        newH: Float,
        confThreshold: Float,
        iouThreshold: Float
    ): List<Map<String, Any>> {
        val candidates = ArrayList<CandidateBox>()

        for (anchor in 0 until numAnchors) {
            var bestScore = confThreshold
            var bestClass = -1

            for (c in 0 until numClasses) {
                val score = raw[(4 + c) * numAnchors + anchor]
                if (score > bestScore) {
                    bestScore = score
                    bestClass = c
                }
            }

            if (bestClass < 0) continue

            val cx = raw[anchor]
            val cy = raw[numAnchors + anchor]
            val bw = raw[2 * numAnchors + anchor]
            val bh = raw[3 * numAnchors + anchor]

            val x1 = ((cx - bw * 0.5f - padX) / newW).coerceIn(0f, 1f)
            val y1 = ((cy - bh * 0.5f - padY) / newH).coerceIn(0f, 1f)
            val x2 = ((cx + bw * 0.5f - padX) / newW).coerceIn(0f, 1f)
            val y2 = ((cy + bh * 0.5f - padY) / newH).coerceIn(0f, 1f)

            if (x2 > x1 + 0.005f && y2 > y1 + 0.005f) {
                candidates.add(CandidateBox(bestClass, bestScore, x1, y1, x2, y2))
            }
        }

        if (candidates.isEmpty()) return emptyList()

        candidates.sortByDescending { it.confidence }

        val selected = ArrayList<CandidateBox>()
        for (cand in candidates) {
            var suppressed = false
            for (kept in selected) {
                if (kept.classId == cand.classId && computeIoU(cand, kept) > iouThreshold) {
                    suppressed = true
                    break
                }
            }
            if (!suppressed) {
                selected.add(cand)
                if (selected.size >= MAX_DETECTIONS) break
            }
        }

        return selected.map { box ->
            mapOf(
                "classId" to box.classId,
                "confidence" to box.confidence.toDouble(),
                "left" to box.left.toDouble(),
                "top" to box.top.toDouble(),
                "width" to (box.right - box.left).toDouble(),
                "height" to (box.bottom - box.top).toDouble()
            )
        }
    }

    private fun computeIoU(a: CandidateBox, b: CandidateBox): Float {
        val interLeft = max(a.left, b.left)
        val interTop = max(a.top, b.top)
        val interRight = min(a.right, b.right)
        val interBottom = min(a.bottom, b.bottom)

        val interW = max(0f, interRight - interLeft)
        val interH = max(0f, interBottom - interTop)
        val interArea = interW * interH
        if (interArea <= 0f) return 0f

        val areaA = (a.right - a.left) * (a.bottom - a.top)
        val areaB = (b.right - b.left) * (b.bottom - b.top)
        val union = areaA + areaB - interArea
        return if (union > 0f) interArea / union else 0f
    }

    fun close() {
        synchronized(sessionLock) {
            session?.close()
            session = null
            loadedModelCode = null
        }
    }
}
