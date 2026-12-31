library;

export 'nav_cue.dart' show NavCue;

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
    description:
        'Interactive test mode with virtual LiDAR distance slider & auto-walk',
  );

  final String title;
  final String description;

  const InputSource({required this.title, required this.description});
}

enum ConnectionStatus { disconnected, connecting, connected, streaming, error }

enum AlertLevel {
  safe,
  caution,
  danger,
  unknown;

  static AlertLevel fromDistanceMm(
    int distanceMm, {
    double dangerThresholdCm = 50.0,
    double cautionThresholdCm = 100.0,
  }) {
    if (distanceMm <= 0) return AlertLevel.unknown;
    final double distanceCm = distanceMm / 10.0;
    if (distanceCm < dangerThresholdCm) return AlertLevel.danger;
    if (distanceCm < cautionThresholdCm) return AlertLevel.caution;
    return AlertLevel.safe;
  }
}

enum UserRole {
  caretaker(
    label: 'Caretaker Mode (Primary)',
    subtitle: 'Sign in, enter user details, thresholds & assign profile',
  ),
  wearer(
    label: 'User Accessibility Mode',
    subtitle: 'Enter User email to link to your assigned profile',
  );

  final String label;
  final String subtitle;

  const UserRole({required this.label, required this.subtitle});

  static UserRole fromName(String? value) {
    for (final role in values) {
      if (role.name == value) return role;
    }
    return UserRole.caretaker;
  }
}

enum AuthProviderType {
  manual,
  google;

  static AuthProviderType fromName(String? value) {
    for (final provider in values) {
      if (provider.name == value) return provider;
    }
    return AuthProviderType.manual;
  }
}

enum DisabilityType { blindLowVision, deafBlind, hardOfHearingDeaf }

enum AlertPreset { close, balanced, wide }

extension DisabilityTypeStorage on DisabilityType {
  String get storageValue => switch (this) {
    DisabilityType.blindLowVision => 'blind_low_vision',
    DisabilityType.deafBlind => 'deaf_blind',
    DisabilityType.hardOfHearingDeaf => 'hard_of_hearing_deaf',
  };

  static DisabilityType parse(Object? value) => switch (value) {
    'blind_low_vision' || 'blindLowVision' => DisabilityType.blindLowVision,
    'deaf_blind' || 'deafBlind' => DisabilityType.deafBlind,
    'hard_of_hearing_deaf' ||
    'hardOfHearingDeaf' => DisabilityType.hardOfHearingDeaf,
    _ => DisabilityType.blindLowVision,
  };
}

enum AssistiveProfile {
  navigation(title: 'Navigation Mode', subtitle: 'Vibration + Optional TTS'),
  deafBlind(title: 'Deaf-Blind Mode', subtitle: '100% Silent Haptics');

  final String title;
  final String subtitle;

  const AssistiveProfile({required this.title, required this.subtitle});

  static AssistiveProfile fromName(String? value) {
    for (final profile in values) {
      if (profile.name == value) return profile;
    }
    return AssistiveProfile.navigation;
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
  uTurn(
    code: 'U_TURN',
    shortCode: 'U',
    label: 'Make a U-Turn',
    tactilePatternDesc: '3 quick pulses',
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

enum CallStatus { idle, ringing, active }

enum HardwareSwitchButton { action, mode, navSos }

enum HardwareSwitchAction { tap, longPress }

/// Auto-applied accessibility & feedback preset for each [DisabilityType].
class AssistiveProfilePreset {
  final AssistiveProfile assistiveProfile;
  final bool ttsEnabled;
  final bool ttsLockedOff;
  final bool hapticsEnabled;
  final double vibrationStrength;
  final bool visualAlertsEnabled;
  final String summary;

  const AssistiveProfilePreset({
    required this.assistiveProfile,
    required this.ttsEnabled,
    required this.ttsLockedOff,
    required this.hapticsEnabled,
    required this.vibrationStrength,
    required this.visualAlertsEnabled,
    required this.summary,
  });

  static AssistiveProfilePreset forDisability(DisabilityType type) {
    return switch (type) {
      DisabilityType.blindLowVision => const AssistiveProfilePreset(
          assistiveProfile: AssistiveProfile.navigation,
          ttsEnabled: true,
          ttsLockedOff: false,
          hapticsEnabled: true,
          vibrationStrength: 0.85,
          visualAlertsEnabled: true,
          summary:
              'Blind / Low-Vision preset active: Voice guidance ON, directional haptics ON.',
        ),
      DisabilityType.deafBlind => const AssistiveProfilePreset(
          assistiveProfile: AssistiveProfile.deafBlind,
          ttsEnabled: false,
          ttsLockedOff: true,
          hapticsEnabled: true,
          vibrationStrength: 1.0,
          visualAlertsEnabled: true,
          summary:
              'Deaf-Blind preset active: Voice TTS locked OFF, zero audio, max-strength haptics.',
        ),
      DisabilityType.hardOfHearingDeaf => const AssistiveProfilePreset(
          assistiveProfile: AssistiveProfile.deafBlind,
          ttsEnabled: false,
          ttsLockedOff: false,
          hapticsEnabled: true,
          vibrationStrength: 1.0,
          visualAlertsEnabled: true,
          summary:
              'Hard of Hearing preset active: High-contrast visual alerts & strong haptics enabled.',
        ),
    };
  }
}

class HardwareSwitchEvent {
  final HardwareSwitchButton button;
  final HardwareSwitchAction action;
  final DateTime timestamp;

  HardwareSwitchEvent({
    required this.button,
    this.action = HardwareSwitchAction.tap,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  /// Parse an explicit ASCII wire token (`BTN:ACTION`, `BTN:ACTION:LONG`,
  /// `BTN:MODE`, `BTN:NAV`, `BTN:SOS`). Returns null for unknown tokens.
  static HardwareSwitchEvent? fromWireToken(String raw) {
    final normalized = raw.trim().toUpperCase();
    if (!normalized.startsWith('BTN:')) return null;
    final parts = normalized.split(':');
    if (parts.length < 2) return null;
    final isLong = parts.length >= 3 &&
        (parts[2] == 'LONG' || parts[2] == 'HOLD' || parts[2] == 'SOS');
    return switch (parts[1]) {
      'ACTION' || 'SW1' => HardwareSwitchEvent(
          button: HardwareSwitchButton.action,
          action: isLong ? HardwareSwitchAction.longPress : HardwareSwitchAction.tap,
        ),
      'MODE' || 'SW2' => HardwareSwitchEvent(
          button: HardwareSwitchButton.mode,
          action: isLong ? HardwareSwitchAction.longPress : HardwareSwitchAction.tap,
        ),
      'NAV' || 'SW3' => HardwareSwitchEvent(
          button: HardwareSwitchButton.navSos,
          action: isLong ? HardwareSwitchAction.longPress : HardwareSwitchAction.tap,
        ),
      'SOS' => HardwareSwitchEvent(
          button: HardwareSwitchButton.navSos,
          action: HardwareSwitchAction.longPress,
        ),
      _ => null,
    };
  }

  String get displayLabel {
    final String buttonLabel = switch (button) {
      HardwareSwitchButton.action => 'BTN_ACTION',
      HardwareSwitchButton.mode => 'BTN_MODE',
      HardwareSwitchButton.navSos => 'BTN_NAV_SOS',
    };
    final String actionLabel = action == HardwareSwitchAction.longPress
        ? 'Long Press'
        : 'Tap';
    return '$buttonLabel ($actionLabel)';
  }
}

class GeminiDescribeState {
  final bool isLoading;
  final String? lastDescription;
  final String? error;
  final DateTime? updatedAt;

  const GeminiDescribeState({
    this.isLoading = false,
    this.lastDescription,
    this.error,
    this.updatedAt,
  });

  GeminiDescribeState copyWith({
    bool? isLoading,
    String? lastDescription,
    String? error,
    DateTime? updatedAt,
    bool clearError = false,
  }) {
    return GeminiDescribeState(
      isLoading: isLoading ?? this.isLoading,
      lastDescription: lastDescription ?? this.lastDescription,
      error: clearError ? null : (error ?? this.error),
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class UserProfileConfig {
  final bool voiceGuidanceEnabled;
  final double speechSpeed;
  final DisabilityType disabilityType;
  final AlertPreset alertPreset;
  final double vibrationStrength;
  final bool visualAlertsEnabled;
  final String emergencyPhone;
  final String lockPin;
  final String pairId;
  final String? authSessionState;
  final UserRole activeRole;
  final AuthProviderType authProvider;
  final String wearerName;
  final String userEmail;
  final String caretakerEmail;
  final String caretakerPin;
  final bool isProfileAssigned;
  final AssistiveProfile activeProfile;
  final double dangerThresholdCm;
  final double cautionThresholdCm;
  final bool hapticsEnabled;
  final bool ttsEnabled;
  final double ttsSpeechRate;
  final String caregiverPhone;
  final String geminiApiKey;
  final bool locationSharingEnabled;
  final bool hasCompletedSetup;
  final String? updatedAtIso;

  const UserProfileConfig({
    this.voiceGuidanceEnabled = true,
    this.speechSpeed = 0.50,
    this.disabilityType = DisabilityType.blindLowVision,
    this.alertPreset = AlertPreset.balanced,
    this.vibrationStrength = 1.0,
    this.visualAlertsEnabled = true,
    this.emergencyPhone = '',
    this.lockPin = '',
    this.pairId = '',
    this.authSessionState,
    this.activeRole = UserRole.caretaker,
    this.authProvider = AuthProviderType.manual,
    this.wearerName = '',
    this.userEmail = '',
    this.caretakerEmail = '',
    this.caretakerPin = '',
    this.isProfileAssigned = false,
    this.activeProfile = AssistiveProfile.navigation,
    this.dangerThresholdCm = 50.0,
    this.cautionThresholdCm = 100.0,
    this.hapticsEnabled = true,
    this.ttsEnabled = true,
    this.ttsSpeechRate = 0.50,
    this.caregiverPhone = '',
    this.geminiApiKey = '',
    this.locationSharingEnabled = true,
    this.hasCompletedSetup = false,
    this.updatedAtIso,
  });

  bool get isDeafBlind => activeProfile == AssistiveProfile.deafBlind;

  /// Deaf-Blind mode enforces zero audio output regardless of stored ttsEnabled.
  bool get effectiveTtsEnabled => !isDeafBlind && ttsEnabled;

  bool get hasUserEmail => userEmail.trim().isNotEmpty;

  bool get hasCaretakerEmail => caretakerEmail.trim().isNotEmpty;

  bool get hasCaretakerPin =>
      caretakerPin.trim().length == 4 ||
      caretakerPin.trim().startsWith('sha256:');

  UserProfileConfig copyWith({
    bool? voiceGuidanceEnabled,
    double? speechSpeed,
    DisabilityType? disabilityType,
    AlertPreset? alertPreset,
    double? vibrationStrength,
    bool? visualAlertsEnabled,
    String? emergencyPhone,
    String? lockPin,
    String? pairId,
    String? authSessionState,
    UserRole? activeRole,
    AuthProviderType? authProvider,
    String? wearerName,
    String? userEmail,
    String? caretakerEmail,
    String? caretakerPin,
    bool? isProfileAssigned,
    AssistiveProfile? activeProfile,
    double? dangerThresholdCm,
    double? cautionThresholdCm,
    bool? hapticsEnabled,
    bool? ttsEnabled,
    double? ttsSpeechRate,
    String? caregiverPhone,
    String? geminiApiKey,
    bool? locationSharingEnabled,
    bool? hasCompletedSetup,
    String? updatedAtIso,
  }) {
    return UserProfileConfig(
      voiceGuidanceEnabled: voiceGuidanceEnabled ?? this.voiceGuidanceEnabled,
      speechSpeed: speechSpeed ?? this.speechSpeed,
      disabilityType: disabilityType ?? this.disabilityType,
      alertPreset: alertPreset ?? this.alertPreset,
      vibrationStrength: vibrationStrength ?? this.vibrationStrength,
      visualAlertsEnabled: visualAlertsEnabled ?? this.visualAlertsEnabled,
      emergencyPhone: emergencyPhone ?? this.emergencyPhone,
      lockPin: lockPin ?? this.lockPin,
      pairId: pairId ?? this.pairId,
      authSessionState: authSessionState ?? this.authSessionState,
      activeRole: activeRole ?? this.activeRole,
      authProvider: authProvider ?? this.authProvider,
      wearerName: wearerName ?? this.wearerName,
      userEmail: userEmail ?? this.userEmail,
      caretakerEmail: caretakerEmail ?? this.caretakerEmail,
      caretakerPin: caretakerPin ?? this.caretakerPin,
      isProfileAssigned: isProfileAssigned ?? this.isProfileAssigned,
      activeProfile: activeProfile ?? this.activeProfile,
      dangerThresholdCm: dangerThresholdCm ?? this.dangerThresholdCm,
      cautionThresholdCm: cautionThresholdCm ?? this.cautionThresholdCm,
      hapticsEnabled: hapticsEnabled ?? this.hapticsEnabled,
      ttsEnabled: ttsEnabled ?? this.ttsEnabled,
      ttsSpeechRate: ttsSpeechRate ?? this.ttsSpeechRate,
      caregiverPhone: caregiverPhone ?? this.caregiverPhone,
      geminiApiKey: geminiApiKey ?? this.geminiApiKey,
      locationSharingEnabled:
          locationSharingEnabled ?? this.locationSharingEnabled,
      hasCompletedSetup: hasCompletedSetup ?? this.hasCompletedSetup,
      updatedAtIso: updatedAtIso ?? this.updatedAtIso,
    );
  }

  Map<String, dynamic> toJson({bool includeSensitiveFields = true}) {
    return {
      'activeRole': activeRole.name,
      'voiceGuidanceEnabled': voiceGuidanceEnabled,
      'speechSpeed': speechSpeed,
      'disabilityType': disabilityType.storageValue,
      'alertPreset': alertPreset.name,
      'vibrationStrength': vibrationStrength,
      'visualAlertsEnabled': visualAlertsEnabled,
      'emergencyPhone': emergencyPhone,
      'lockPin': lockPin,
      'pairId': pairId,
      'authSessionState': authSessionState,
      'authProvider': authProvider.name,
      'wearerName': wearerName,
      'userEmail': userEmail,
      'caretakerEmail': caretakerEmail,
      'caretakerPin': caretakerPin,
      'isProfileAssigned': isProfileAssigned,
      'activeProfile': activeProfile.name,
      'dangerThresholdCm': dangerThresholdCm,
      'cautionThresholdCm': cautionThresholdCm,
      'hapticsEnabled': hapticsEnabled,
      'ttsEnabled': ttsEnabled,
      'ttsSpeechRate': ttsSpeechRate,
      'caregiverPhone': caregiverPhone,
      if (includeSensitiveFields) 'geminiApiKey': geminiApiKey,
      'locationSharingEnabled': locationSharingEnabled,
      'hasCompletedSetup': hasCompletedSetup,
      'updatedAtIso': updatedAtIso,
    };
  }

  /// Structured, versioned payload ready for REST/Firestore/Supabase backend ingestion.
  Map<String, dynamic> toBackendPayload({
    bool hasPhonePermission = false,
    bool hasMapNavAccess = false,
  }) {
    return {
      'schemaVersion': '1.0',
      'updatedAt': updatedAtIso ?? DateTime.now().toUtc().toIso8601String(),
      'caretaker': {
        'email': caretakerEmail.trim().toLowerCase(),
        'authProvider': authProvider.name,
        'emergencyPhone': caregiverPhone.trim(),
        'pinConfigured': hasCaretakerPin,
      },
      'wearer': {
        'name': wearerName.trim(),
        'email': userEmail.trim().toLowerCase(),
        'linkedCaretakerEmail': caretakerEmail.trim().toLowerCase(),
        'assignedProfile': activeProfile.name,
        'isProfileAssigned': isProfileAssigned,
        'hasCompletedSetup': hasCompletedSetup,
      },
      'thresholds': {
        'dangerCm': dangerThresholdCm,
        'cautionCm': cautionThresholdCm,
      },
      'feedback': {
        'hapticsEnabled': hapticsEnabled,
        'ttsEnabled': ttsEnabled,
        'effectiveTtsEnabled': effectiveTtsEnabled,
        'ttsSpeechRate': ttsSpeechRate,
      },
      'integrations': {
        'geminiKeyConfigured': geminiApiKey.trim().isNotEmpty,
        'phoneCallGuardReady': hasPhonePermission,
        'mapNotificationSyncReady': hasMapNavAccess,
      },
    };
  }

  factory UserProfileConfig.fromJson(Map<String, dynamic> json) {
    final double rawDanger =
        (json['dangerThresholdCm'] as num?)?.toDouble() ?? 50.0;
    final double danger = rawDanger.isFinite && rawDanger > 0
        ? rawDanger
        : 50.0;

    final double rawCaution =
        (json['cautionThresholdCm'] as num?)?.toDouble() ?? 100.0;
    final double caution = rawCaution.isFinite && rawCaution > danger
        ? rawCaution
        : (danger >= 100.0 ? danger + 50.0 : 100.0);

    final double rawRate = (json['ttsSpeechRate'] as num?)?.toDouble() ?? 0.50;
    final double speechRate = rawRate.isFinite ? rawRate.clamp(0.1, 2.0) : 0.50;

    return UserProfileConfig(
      activeRole: UserRole.fromName(json['activeRole'] as String?),
      voiceGuidanceEnabled:
          json['voiceGuidanceEnabled'] as bool? ??
          json['ttsEnabled'] as bool? ??
          true,
      speechSpeed:
          (json['speechSpeed'] as num?)?.toDouble() ??
          (json['ttsSpeechRate'] as num?)?.toDouble() ??
          0.50,
      disabilityType: DisabilityTypeStorage.parse(json['disabilityType']),
      alertPreset: AlertPreset.values.firstWhere(
        (v) => v.name == json['alertPreset'],
        orElse: () => AlertPreset.balanced,
      ),
      vibrationStrength: (json['vibrationStrength'] as num?)?.toDouble() ?? 1.0,
      visualAlertsEnabled: json['visualAlertsEnabled'] as bool? ?? true,
      emergencyPhone:
          json['emergencyPhone'] as String? ??
          json['caregiverPhone'] as String? ??
          '',
      lockPin:
          json['lockPin'] as String? ?? json['caretakerPin'] as String? ?? '',
      pairId: json['pairId'] as String? ?? '',
      authSessionState: json['authSessionState'] as String?,
      authProvider: AuthProviderType.fromName(json['authProvider'] as String?),
      wearerName: json['wearerName'] is String
          ? json['wearerName'] as String
          : '',
      userEmail: json['userEmail'] is String ? json['userEmail'] as String : '',
      caretakerEmail: json['caretakerEmail'] is String
          ? json['caretakerEmail'] as String
          : '',
      caretakerPin: json['caretakerPin'] is String
          ? json['caretakerPin'] as String
          : '',
      isProfileAssigned: json['isProfileAssigned'] is bool
          ? json['isProfileAssigned'] as bool
          : false,
      activeProfile: AssistiveProfile.fromName(
        json['activeProfile'] as String?,
      ),
      dangerThresholdCm: danger,
      cautionThresholdCm: caution,
      hapticsEnabled: json['hapticsEnabled'] is bool
          ? json['hapticsEnabled'] as bool
          : true,
      ttsEnabled: json['ttsEnabled'] is bool
          ? json['ttsEnabled'] as bool
          : true,
      ttsSpeechRate: speechRate,
      caregiverPhone: json['caregiverPhone'] is String
          ? json['caregiverPhone'] as String
          : '',
      geminiApiKey: json['geminiApiKey'] is String
          ? json['geminiApiKey'] as String
          : '',
      locationSharingEnabled: json['locationSharingEnabled'] is bool
          ? json['locationSharingEnabled'] as bool
          : true,
      hasCompletedSetup: json['hasCompletedSetup'] is bool
          ? json['hasCompletedSetup'] as bool
          : false,
      updatedAtIso: json['updatedAtIso'] is String
          ? json['updatedAtIso'] as String
          : null,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is UserProfileConfig &&
        other.voiceGuidanceEnabled == voiceGuidanceEnabled &&
        other.speechSpeed == speechSpeed &&
        other.disabilityType == disabilityType &&
        other.alertPreset == alertPreset &&
        other.vibrationStrength == vibrationStrength &&
        other.visualAlertsEnabled == visualAlertsEnabled &&
        other.emergencyPhone == emergencyPhone &&
        other.lockPin == lockPin &&
        other.pairId == pairId &&
        other.authSessionState == authSessionState &&
        other.activeRole == activeRole &&
        other.authProvider == authProvider &&
        other.wearerName == wearerName &&
        other.userEmail == userEmail &&
        other.caretakerEmail == caretakerEmail &&
        other.caretakerPin == caretakerPin &&
        other.isProfileAssigned == isProfileAssigned &&
        other.activeProfile == activeProfile &&
        other.dangerThresholdCm == dangerThresholdCm &&
        other.cautionThresholdCm == cautionThresholdCm &&
        other.hapticsEnabled == hapticsEnabled &&
        other.ttsEnabled == ttsEnabled &&
        other.ttsSpeechRate == ttsSpeechRate &&
        other.caregiverPhone == caregiverPhone &&
        other.geminiApiKey == geminiApiKey &&
        other.locationSharingEnabled == locationSharingEnabled &&
        other.hasCompletedSetup == hasCompletedSetup &&
        other.updatedAtIso == updatedAtIso;
  }

  @override
  int get hashCode => Object.hashAll([
    voiceGuidanceEnabled,
    speechSpeed,
    disabilityType,
    alertPreset,
    vibrationStrength,
    visualAlertsEnabled,
    emergencyPhone,
    lockPin,
    pairId,
    authSessionState,
    activeRole,
    authProvider,
    wearerName,
    userEmail,
    caretakerEmail,
    caretakerPin,
    isProfileAssigned,
    activeProfile,
    dangerThresholdCm,
    cautionThresholdCm,
    hapticsEnabled,
    ttsEnabled,
    ttsSpeechRate,
    caregiverPhone,
    geminiApiKey,
    locationSharingEnabled,
    hasCompletedSetup,
    updatedAtIso,
  ]);
}
