library;

/// Sensory-Pin Mobile App Configuration & Enums
/// Version: 1.0.0-alpha

enum YoloModelType {
  yolov8n(
    name: 'YOLOv8 Nano',
    code: 'yolov8n',
    description: 'Ultralytics v8 Nano model (80 COCO classes, high FPS)',
  ),
  yolo26n(
    name: 'YOLO26 Nano',
    code: 'yolo26n',
    description: 'Next-Generation YOLO26 model (optimized edge inference)',
  );

  final String name;
  final String code;
  final String description;

  const YoloModelType({
    required this.name,
    required this.code,
    required this.description,
  });
}

enum InputSource {
  esp32Usb(
    title: 'ESP32-S3 Stream (Wired OTG)',
    description: 'OV2640 Video + VL53L5CX LiDAR depth via USB-C OTG cable',
  ),
  phoneCamera(
    title: 'Phone Inbuilt Camera',
    description: 'Device camera for standalone YOLO object detection testing',
  ),
  simulator(
    title: 'Hardware Simulator (No Hardware)',
    description: 'Interactive test mode with virtual LiDAR distance slider & auto-walk',
  );

  final String title;
  final String description;

  const InputSource({
    required this.title,
    required this.description,
  });
}

enum ConnectionStatus {
  disconnected,
  connecting,
  connected,
  streaming,
  error,
}

enum AlertLevel {
  safe,
  caution,
  danger,
  unknown;

  static AlertLevel fromDistanceMm(int distanceMm) {
    if (distanceMm <= 0) return AlertLevel.unknown;
    if (distanceMm < 500) return AlertLevel.danger;
    if (distanceMm < 1000) return AlertLevel.caution;
    return AlertLevel.safe;
  }
}

/// Directional walking navigation cues derived from background Maps notifications
enum NavDirection {
  left(
    code: 'LEFT',
    shortCode: 'L',
    label: 'Turn Left',
    tactilePatternDesc: '2 short taps',
  ),
  right(
    code: 'RIGHT',
    shortCode: 'R',
    label: 'Turn Right',
    tactilePatternDesc: '1 long pulse',
  ),
  straight(
    code: 'STRAIGHT',
    shortCode: 'S',
    label: 'Go Straight',
    tactilePatternDesc: '1 brief tick',
  ),
  arrived(
    code: 'ARRIVED',
    shortCode: 'A',
    label: 'Arrived',
    tactilePatternDesc: '3-beat cadence',
  ),
  none(
    code: 'NONE',
    shortCode: '-',
    label: 'No Cue',
    tactilePatternDesc: 'Idle',
  );

  final String code;
  final String shortCode;
  final String label;
  final String tactilePatternDesc;

  const NavDirection({
    required this.code,
    required this.shortCode,
    required this.label,
    required this.tactilePatternDesc,
  });
}
