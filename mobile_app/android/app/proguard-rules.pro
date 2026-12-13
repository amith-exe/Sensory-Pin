# Keep ONNX Runtime classes, methods, and JNI signatures intact in R8 release builds
-keep class ai.onnxruntime.** { *; }
-dontwarn ai.onnxruntime.**

# Keep USB-Serial JNI/reflection classes
-keep class dev.bessems.usbserial.** { *; }
-keep class com.felhr.** { *; }
-dontwarn com.felhr.**

# Keep Flutter / Android native bridge classes
-keep class com.sensorypin.sensory_pin_app.** { *; }
-keepattributes Signature,InnerClasses,EnclosingMethod
