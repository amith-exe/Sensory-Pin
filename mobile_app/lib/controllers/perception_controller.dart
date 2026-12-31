import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import '../models/app_config.dart';
import '../models/detection_result.dart';
import '../models/location_log_entry.dart';
import '../models/stream_frame.dart';
import '../services/call_service.dart';
import '../services/credentials_service.dart';
import '../services/gemini_vision_service.dart';
import '../services/google_auth_service.dart';
import '../services/haptic_service.dart';
import '../services/location_log_repository.dart';
import '../services/nav_notification_service.dart';
import '../services/phone_camera_service.dart';
import '../services/pin_hash_helper.dart';
import '../services/profile_repository.dart';
import '../services/profile_settings_service.dart';
import '../services/profile_storage_service.dart';
import '../services/sarvam_tts_service.dart';
import '../services/tts_service.dart';
import '../services/usb_stream_service.dart';
import '../services/yolo_service.dart';

/// Central state controller orchestrating:
/// - USB OTG streaming, phone camera live YOLO inference, and simulator mode
/// - Caretaker <-> Wearer profile pairing, PIN lock & encrypted key sync (#5)
/// - Phone call guard & priority override (#3)
/// - Silent Maps background navigation + directional haptics & danger arbitration (#4)
/// - Multimodal Gemini Room Describe + non-disruptive JPEG snapshot capture (#6)
/// - Physical/virtual ESP32-S3 switch routing (#11)
class PerceptionController extends ChangeNotifier {
  final UsbStreamService _usbService = UsbStreamService();
  final PhoneCameraService _cameraService = PhoneCameraService();
  final YoloService _yoloService = YoloService();
  final HapticService _hapticService = HapticService();
  final NavNotificationService _navService;
  final ProfileRepository _profileRepository;
  final CallService _callService;
  final GeminiVisionService _geminiService;
  final TtsService _ttsService;
  final SarvamTtsService _sarvamTtsService;
  final LocationLogRepository _locationRepository;
  final GoogleAuthService _googleAuthService;

  ProfileSettingsService? _settingsService;
  CredentialsService? _credentialsService;

  List<LocationLogEntry> _locationHistory = [];
  List<LocationLogEntry> get locationHistory =>
      List.unmodifiable(_locationHistory);
  LocationLogEntry? get latestLocation =>
      _locationHistory.isEmpty ? null : _locationHistory.first;
  bool get locationSharingEnabled => _profile.locationSharingEnabled;

  List<String> get recentUsbTxCommands => _usbService.recentTxCommands;
  String get lastOledStatus => _usbService.lastOledStatus;
  CredentialsService? get credentialsService => _credentialsService;
  bool get hasGeminiKey =>
      (_credentialsService?.hasGeminiKey ?? false) ||
      (_settingsService?.hasApiKey ?? false) ||
      _profile.geminiApiKey.trim().isNotEmpty;
  bool get hasSarvamKey => _credentialsService?.hasSarvamKey ?? false;

  InputSource _inputSource = InputSource.esp32Usb;
  InputSource get inputSource => _inputSource;

  YoloModelType get activeModel => _yoloService.activeModel;
  bool get isModelLoaded => _yoloService.isModelLoaded;

  ConnectionStatus _connectionStatus = ConnectionStatus.disconnected;
  ConnectionStatus get connectionStatus => _connectionStatus;

  StreamFrame? _latestFrame;
  StreamFrame? get latestFrame => _latestFrame;

  int _latestDistanceMm = 0;
  int get latestDistanceMm => _latestDistanceMm;
  double get latestDistanceCm =>
      _latestDistanceMm > 0 ? _latestDistanceMm / 10.0 : 0.0;

  AlertLevel get alertLevel => AlertLevel.fromDistanceMm(
    _latestDistanceMm,
    dangerThresholdCm: _profile.dangerThresholdCm,
    cautionThresholdCm: _profile.cautionThresholdCm,
  );

  List<DetectionResult> _detections = [];
  List<DetectionResult> get detections => List.unmodifiable(_detections);

  double _currentFps = 0.0;
  double get currentFps => _currentFps;

  int _frameCount = 0;
  DateTime _fpsStartTime = DateTime.now();

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  bool get isRunning =>
      _connectionStatus == ConnectionStatus.streaming ||
      _connectionStatus == ConnectionStatus.connected;

  bool get hapticsEnabled => _hapticService.enabled;
  PhoneCameraService get cameraService => _cameraService;

  // Assistive User Profile state (#5)
  UserProfileConfig _profile = const UserProfileConfig();
  UserProfileConfig get profile => _profile;

  bool _isProfileLoaded = false;
  bool get isProfileLoaded => _isProfileLoaded;

  bool _isSettingsLocked = false;
  bool get isSettingsLocked => _isSettingsLocked;

  UserRole get activeRole => _profile.activeRole;
  String get userEmail => _profile.userEmail;
  String get caretakerEmail => _profile.caretakerEmail;
  String get wearerName => _profile.wearerName;
  bool get isCaretakerSignedIn => _profile.hasCaretakerEmail;
  bool get hasAssignedUserProfile =>
      _profile.isProfileAssigned && _profile.hasCompletedSetup;

  AssistiveProfile get activeProfile => _profile.activeProfile;
  bool get isDeafBlindMode => _profile.isDeafBlind;
  bool get effectiveTtsEnabled => _profile.effectiveTtsEnabled;

  // Call Override hooks (#3)
  CallStatus _callStatus = CallStatus.idle;
  CallStatus get callStatus => _callStatus;

  String? _callerLabel;
  String? get callerLabel => _callerLabel;

  bool _isCallMuted = false;
  bool get isCallMuted => _isCallMuted;

  Future<void> Function()? onAnswerCallHook;
  Future<void> Function()? onRejectOrEndCallHook;
  Future<void> Function(bool muted)? onToggleCallMuteHook;

  // Silent Maps Navigation Haptics (#4)
  bool _navCueEnabled = true;
  bool get navCueEnabled => _navCueEnabled;

  bool _hasNavNotificationAccess = false;
  bool get hasNavNotificationAccess => _hasNavNotificationAccess;
  bool get hasMapNavAccess => _hasNavNotificationAccess;

  bool _esp32NavTxEnabled = false;
  bool get esp32NavTxEnabled => _esp32NavTxEnabled;

  NavCue? _latestNavCue;
  NavCue? get latestNavCue => _latestNavCue;
  NavCue? get activeNavCue => _latestNavCue;

  String? _lastMotorPacketPreview;
  String? get lastMotorPacketPreview => _lastMotorPacketPreview;

  String get lastHapticStatus => _hapticService.lastArbitrationNote;

  String? _lastVibrationPattern;
  String? get lastVibrationPattern => _lastVibrationPattern;

  String? _lastFiredNavKey;
  int? _lastFiredDistanceMeters;
  DateTime _lastFiredNavTime = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> Function(NavDirection direction)? onNavVibrationHook;

  // Gemini Room Describe & TTS hooks (#6)
  GeminiDescribeState _geminiState = const GeminiDescribeState();
  GeminiDescribeState get geminiState => _geminiState;

  bool _isAudioSpeaking = false;
  bool get isAudioSpeaking => _isAudioSpeaking;

  Future<String> Function(Uint8List? imageBytes, int distanceMm)?
  onGeminiDescribeHook;
  Future<void> Function(String text, double speechRate)? onSpeakHook;
  Future<void> Function()? onStopSpeechHook;
  Future<void> Function()? onSosAlertHook;

  // Hardware Tactile Switch state (#11)
  HardwareSwitchEvent? _lastSwitchEvent;
  HardwareSwitchEvent? get lastSwitchEvent => _lastSwitchEvent;

  bool _sosTriggered = false;
  bool get sosTriggered => _sosTriggered;

  // Android Call Permission Readiness (#3)
  bool _hasPhonePermission = false;
  bool get hasPhonePermission => _hasPhonePermission;

  // Simulator Mode controls
  double _simulatedDistanceCm = 150.0;
  double get simulatedDistanceCm => _simulatedDistanceCm;

  bool _autoWalk = false;
  bool get autoWalk => _autoWalk;
  double _walkDelta = -4.0;

  StreamSubscription<StreamFrame>? _usbFrameSub;
  StreamSubscription<ConnectionStatus>? _usbStatusSub;
  StreamSubscription<HardwareSwitchEvent>? _usbSwitchSub;
  StreamSubscription<NativeCallEvent>? _callEventSub;
  StreamSubscription<NavCue>? _navCueSub;
  StreamSubscription<void>? _navClearedSub;
  Timer? _simulatorTimer;
  DateTime _lastObstacleUsbTx = DateTime.fromMillisecondsSinceEpoch(0);
  String? _lastObstacleUsbPayload;

  Future<void>? _initFuture;
  Future<void> get ready => _initFuture ?? Future.value();

  bool _isInferencing = false;
  bool _disposed = false;
  bool _hasLocalProfileOverride = false;
  Completer<Uint8List?>? _jpegSnapshotCompleter;

  PerceptionController({
    ProfileRepository? profileRepository,
    ProfileStorageService? profileStorage,
    LocationLogRepository? locationRepository,
    NavNotificationService? navService,
    CallService? callService,
    GeminiVisionService? geminiService,
    TtsService? ttsService,
    SarvamTtsService? sarvamTtsService,
    GoogleAuthService? googleAuthService,
    this.onGeminiDescribeHook,
    this.onSpeakHook,
    this.onStopSpeechHook,
    this.onAnswerCallHook,
    this.onRejectOrEndCallHook,
    this.onToggleCallMuteHook,
    this.onNavVibrationHook,
    this.onSosAlertHook,
  }) : _profileRepository =
           profileRepository ?? MockProfileRepository(storage: profileStorage),
       _locationRepository = locationRepository ?? MockLocationLogRepository(),
       _navService = navService ?? NavNotificationService(),
       _callService = callService ?? CallService(),
       _geminiService = geminiService ?? GeminiVisionService(),
       _ttsService = ttsService ?? TtsService(),
       _sarvamTtsService = sarvamTtsService ?? SarvamTtsService(),
       _googleAuthService = googleAuthService ?? GoogleAuthService() {
    _initFuture = _initServices();
  }

  Future<void> _initServices() async {
    final loaded = await _profileRepository.loadActiveProfile();
    if (!_disposed && !_hasLocalProfileOverride) {
      _profile = loaded;
      _hapticService.enabled = loaded.hapticsEnabled;
      _isSettingsLocked = loaded.activeRole == UserRole.wearer;
    }
    _locationHistory = await _locationRepository.fetchHistory();
    _isProfileLoaded = true;
    _attachNativeStreams();
    await _navService.startListening();
    await refreshPermissions();
    await _yoloService.initialize();
    notifyListeners();
  }

  /// Attach the centralized encrypted [CredentialsService] (#27).
  void attachCredentials(CredentialsService credentials) {
    _credentialsService = credentials;
  }

  /// Synchronize feedback mode with [ProfileSettingsService].
  void syncFromProfileSettings(ProfileSettingsService settings) {
    _settingsService = settings;
    if (!settings.isLoaded) return;
    final key = _credentialsService?.geminiApiKey.trim() ?? settings.apiKey.trim();
    if (key.isNotEmpty && _profile.geminiApiKey.trim().isEmpty) {
      _profile = _profile.copyWith(geminiApiKey: key);
    }
  }

  void _attachNativeStreams() {
    _callEventSub ??= _callService.callEvents.listen((event) {
      if (_disposed) return;
      switch (event.status) {
        case CallStatus.ringing:
          onIncomingCallDetected(caller: event.caller);
          break;
        case CallStatus.active:
          unawaited(stopAudioSpeaking());
          _callStatus = CallStatus.active;
          if (event.caller != null && event.caller!.trim().isNotEmpty) {
            _callerLabel = event.caller!.trim();
          }
          _lastVibrationPattern = 'CALL:ACTIVE';
          unawaited(_usbService.sendCallState('ACTIVE'));
          unawaited(_usbService.sendOledStatus('CALL ACTIVE'));
          notifyListeners();
          break;
        case CallStatus.idle:
          if (_callStatus != CallStatus.idle) {
            _callStatus = CallStatus.idle;
            _callerLabel = null;
            _isCallMuted = false;
            unawaited(_usbService.sendCallState('IDLE'));
            unawaited(_usbService.sendOledStatus('SENSORY-PIN READY'));
            notifyListeners();
          }
          break;
      }
    });

    _navCueSub ??= _navService.cueStream.listen((cue) {
      if (_disposed) return;
      unawaited(_onNavCueReceived(cue));
    });

    _navClearedSub ??= _navService.clearedStream.listen((_) {
      if (_disposed) return;
      clearNavCue();
    });

    _usbSwitchSub ??= _usbService.switchEventStream.listen((event) {
      if (_disposed) return;
      unawaited(handleHardwareSwitchEvent(event));
    });
  }

  /// Refresh Android phone call and Maps notification listener permissions.
  Future<void> refreshPermissions() async {
    _hasPhonePermission = await _callService.hasPhonePermission();
    await refreshNavPermission();
  }

  /// Check Android Notification Access permission status and sync cached cue.
  Future<void> refreshNavPermission() async {
    _hasNavNotificationAccess = await _navService.isNotificationAccessGranted();
    if (_hasNavNotificationAccess && _navCueEnabled && _latestNavCue == null) {
      final cached = await _navService.getLatestNavCue();
      if (cached != null) {
        _latestNavCue = cached;
      }
    }
    notifyListeners();
  }

  Future<bool> requestPhonePermission() async {
    final granted = await _callService.requestPhonePermission();
    _hasPhonePermission = granted;
    notifyListeners();
    return granted;
  }

  Future<void> openNavPermissionSettings() async {
    await _navService.openNotificationAccessSettings();
  }

  Future<void> openMapNotificationSettings() async {
    await openNavPermissionSettings();
    await refreshPermissions();
  }

  /// Toggle silent background Maps navigation cue capture.
  Future<void> toggleNavCues() async {
    _navCueEnabled = !_navCueEnabled;
    if (!_navCueEnabled) {
      _latestNavCue = null;
    } else {
      await _navService.startListening();
      await refreshNavPermission();
    }
    notifyListeners();
  }

  /// Toggle opt-in ESP32-S3 USB motor command TX forwarding.
  void toggleEsp32NavTx() {
    _esp32NavTxEnabled = !_esp32NavTxEnabled;
    notifyListeners();
  }

  /// Update and persist user profile preferences reactively.
  Future<bool> updateProfile({
    UserProfileConfig? config,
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
    bool? hasCompletedSetup,
  }) async {
    _hasLocalProfileOverride = true;
    final UserProfileConfig base = config ?? _profile;
    final double nextDanger = (dangerThresholdCm ?? base.dangerThresholdCm)
        .clamp(15.0, 250.0);
    final double nextCaution = (cautionThresholdCm ?? base.cautionThresholdCm)
        .clamp(nextDanger + 10.0, 350.0);
    final double nextRate = (ttsSpeechRate ?? base.ttsSpeechRate).clamp(
      0.1,
      2.0,
    );

    final String? nextPinHash = caretakerPin != null
        ? PinHashHelper.hashPin(caretakerPin.trim())
        : null;

    final updated = base.copyWith(
      activeRole: activeRole,
      authProvider: authProvider,
      wearerName: wearerName,
      userEmail: userEmail,
      caretakerEmail: caretakerEmail,
      caretakerPin: nextPinHash,
      lockPin: nextPinHash,
      isProfileAssigned: isProfileAssigned,
      activeProfile: activeProfile,
      dangerThresholdCm: nextDanger,
      cautionThresholdCm: nextCaution,
      hapticsEnabled: hapticsEnabled,
      ttsEnabled: ttsEnabled,
      ttsSpeechRate: nextRate,
      caregiverPhone: caregiverPhone,
      geminiApiKey: geminiApiKey,
      hasCompletedSetup: hasCompletedSetup,
      updatedAtIso: DateTime.now().toUtc().toIso8601String(),
    );

    _profile = updated;
    _hapticService.enabled = updated.hapticsEnabled;
    _syncSettingsToSecureStore(updated);

    if (!updated.effectiveTtsEnabled && _isAudioSpeaking) {
      await stopAudioSpeaking();
    } else {
      notifyListeners();
    }

    return await _profileRepository.saveActiveProfile(updated);
  }

  void _syncSettingsToSecureStore(UserProfileConfig updated) {
    final settings = _settingsService;
    if (settings == null) return;
    final targetMode = updated.isDeafBlind
        ? AssistantFeedbackMode.deafBlind
        : AssistantFeedbackMode.navigation;
    unawaited(settings.setFeedbackMode(targetMode));
  }

  /// Toggle wearer location sharing privacy flag (#29).
  Future<void> toggleLocationSharing(bool enabled) async {
    _profile = _profile.copyWith(
      locationSharingEnabled: enabled,
      updatedAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    notifyListeners();
    await _profileRepository.saveActiveProfile(_profile);
  }

  /// Append a local-first location log entry (#29 / #16).
  Future<void> recordLocationPing({
    required LocationEventType eventType,
    required String statusLabel,
    String? note,
    double? latitude,
    double? longitude,
    String source = 'mock',
  }) async {
    if (!locationSharingEnabled && eventType != LocationEventType.sos) return;
    final prev = latestLocation;
    final entry = LocationLogEntry(
      id: 'loc-${DateTime.now().microsecondsSinceEpoch}',
      latitude: latitude ?? ((prev?.latitude ?? 9.93123) + 0.00018),
      longitude: longitude ?? ((prev?.longitude ?? 76.26730) + 0.00012),
      accuracyMeters: 9.0,
      timestamp: DateTime.now(),
      eventType: eventType,
      statusLabel: statusLabel,
      note: note,
      source: source,
    );
    await _locationRepository.appendEntry(entry);
    _locationHistory = await _locationRepository.fetchHistory();
    notifyListeners();
  }

  Future<void> clearLocationHistory() async {
    await _locationRepository.clearHistory();
    _locationHistory = [];
    notifyListeners();
  }

  /// Sign in with a Caretaker Gmail identifier and persist locally.
  Future<bool> signInWithCaretakerEmail(
    String email, {
    AuthProviderType authProvider = AuthProviderType.manual,
  }) async {
    final normalized = email.trim().toLowerCase();
    final isValidEmail = normalized.contains('@') && normalized.contains('.');
    if (!isValidEmail) return false;

    final existing = await _profileRepository.getProfileByCaretakerEmail(
      normalized,
    );
    if (existing != null) {
      _hasLocalProfileOverride = true;
      _profile = existing.copyWith(
        activeRole: UserRole.caretaker,
        caretakerEmail: normalized,
        authProvider: authProvider,
        authSessionState: 'active',
        updatedAtIso: DateTime.now().toUtc().toIso8601String(),
      );
      _hapticService.enabled = _profile.hapticsEnabled;
      _isSettingsLocked = false;
      _syncSettingsToSecureStore(_profile);
      notifyListeners();
      return await _profileRepository.saveActiveProfile(_profile);
    }

    return await updateProfile(
      activeRole: UserRole.caretaker,
      caretakerEmail: normalized,
      authProvider: authProvider,
    );
  }

  /// Look up and connect a wearer directly by their [userEmail].
  Future<bool> signInWithUserEmail(String userEmail) async {
    final normalized = userEmail.trim().toLowerCase();
    if (!normalized.contains('@') || !normalized.contains('.')) return false;

    final linked = await _profileRepository.getProfileByUserEmail(normalized);
    if (linked == null) return false;

    _hasLocalProfileOverride = true;
    _profile = linked.copyWith(
      activeRole: UserRole.wearer,
      userEmail: normalized,
      authSessionState: 'active',
      updatedAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    _hapticService.enabled = _profile.hapticsEnabled;
    _isSettingsLocked = true;
    _syncSettingsToSecureStore(_profile);
    notifyListeners();
    return await _profileRepository.saveActiveProfile(_profile);
  }

  /// Launch native Google Account picker and link the selected Gmail.
  Future<GoogleAuthResult> signInWithGoogle() async {
    final result = await _googleAuthService.signInWithGoogle();
    if (result.success && result.email != null) {
      await signInWithCaretakerEmail(
        result.email!,
        authProvider: AuthProviderType.google,
      );
    }
    return result;
  }

  /// Link a wearer directly to an assigned Caretaker email.
  Future<bool> linkWearerToCaretakerEmail(
    String email, {
    AuthProviderType authProvider = AuthProviderType.manual,
  }) async {
    final normalized = email.trim().toLowerCase();
    if (!normalized.contains('@') || !normalized.contains('.')) return false;
    final existing = await _profileRepository.getProfileByCaretakerEmail(
      normalized,
    );
    if (existing == null) return false;

    _hasLocalProfileOverride = true;
    _profile = existing.copyWith(
      activeRole: UserRole.wearer,
      authProvider: authProvider,
      caretakerEmail: normalized,
      authSessionState: 'active',
      updatedAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    _hapticService.enabled = _profile.hapticsEnabled;
    _isSettingsLocked = true;
    _syncSettingsToSecureStore(_profile);
    notifyListeners();
    return await _profileRepository.saveActiveProfile(_profile);
  }

  /// Export a structured, versioned JSON payload ready for backend processing.
  Map<String, dynamic> exportBackendPayload() {
    return _profile.toBackendPayload(
      hasPhonePermission: _hasPhonePermission,
      hasMapNavAccess: _hasNavNotificationAccess,
    );
  }

  Future<bool> switchRole(UserRole role) async {
    _isSettingsLocked = role == UserRole.wearer;
    return await updateProfile(activeRole: role);
  }

  /// End the active local session without deleting saved pairing records.
  Future<void> signOut() async {
    _hasLocalProfileOverride = true;
    _isSettingsLocked = false;
    _profile = const UserProfileConfig(authSessionState: 'signedOut');
    _hapticService.enabled = _profile.hapticsEnabled;
    await _profileRepository.saveActiveProfile(_profile);
    notifyListeners();
  }

  bool verifyCaretakerPin(String pin) {
    final stored = _profile.caretakerPin.trim();
    if (stored.isEmpty) return false;
    return PinHashHelper.verifyPin(pin, stored);
  }

  bool unlockSettingsWithPin(String pin) {
    if (!verifyCaretakerPin(pin)) return false;
    _isSettingsLocked = false;
    notifyListeners();
    return true;
  }

  void lockSettings() {
    _isSettingsLocked = true;
    notifyListeners();
  }

  /// Assign and persist the full wearer profile from Caretaker Setup.
  Future<bool> assignUserProfile({
    required String wearerName,
    String userEmail = '',
    required AssistiveProfile assistiveProfile,
    required double dangerThresholdCm,
    required double cautionThresholdCm,
    required String caregiverPhone,
    String? geminiApiKey,
    required String caretakerPin,
    bool hapticsEnabled = true,
    bool ttsEnabled = true,
    double ttsSpeechRate = 0.50,
    DisabilityType disabilityType = DisabilityType.blindLowVision,
    AlertPreset alertPreset = AlertPreset.balanced,
    double vibrationStrength = 1.0,
    bool visualAlertsEnabled = true,
    UserRole? activeRole,
    String? caretakerEmail,
    AuthProviderType? authProvider,
  }) async {
    _hasLocalProfileOverride = true;
    _isSettingsLocked = false;
    final double nextDanger = dangerThresholdCm.clamp(15.0, 250.0);
    final double nextCaution = cautionThresholdCm.clamp(
      nextDanger + 10.0,
      350.0,
    );
    final double nextRate = ttsSpeechRate.clamp(0.1, 2.0);

    final updated = _profile.copyWith(
      wearerName: wearerName.trim(),
      userEmail: (userEmail.trim().isNotEmpty ? userEmail : _profile.userEmail)
          .trim()
          .toLowerCase(),
      caretakerEmail: (caretakerEmail ?? _profile.caretakerEmail)
          .trim()
          .toLowerCase(),
      authProvider: authProvider ?? _profile.authProvider,
      caretakerPin: PinHashHelper.hashPin(caretakerPin.trim()),
      isProfileAssigned: true,
      hasCompletedSetup: true,
      activeRole: activeRole ?? UserRole.caretaker,
      authSessionState: 'active',
      activeProfile: assistiveProfile,
      dangerThresholdCm: nextDanger,
      cautionThresholdCm: nextCaution,
      caregiverPhone: caregiverPhone.trim(),
      geminiApiKey: geminiApiKey?.trim() ?? _profile.geminiApiKey,
      hapticsEnabled: hapticsEnabled,
      ttsEnabled: ttsEnabled,
      ttsSpeechRate: nextRate,
      voiceGuidanceEnabled: ttsEnabled,
      speechSpeed: nextRate,
      disabilityType: disabilityType,
      alertPreset: alertPreset,
      vibrationStrength: vibrationStrength,
      visualAlertsEnabled: visualAlertsEnabled,
      emergencyPhone: caregiverPhone.trim(),
      lockPin: PinHashHelper.hashPin(caretakerPin.trim()),
      pairId:
          '${(caretakerEmail ?? _profile.caretakerEmail).trim().toLowerCase()}|${(userEmail.trim().isNotEmpty ? userEmail : _profile.userEmail).trim().toLowerCase()}',
      updatedAtIso: DateTime.now().toUtc().toIso8601String(),
    );

    _profile = updated;
    _hapticService.enabled = updated.hapticsEnabled;
    _syncSettingsToSecureStore(updated);

    if (!updated.effectiveTtsEnabled && _isAudioSpeaking) {
      await stopAudioSpeaking();
    } else {
      notifyListeners();
    }

    return await _profileRepository.saveProfileLink(updated);
  }

  /// Switch assistive profile immediately and emit a tactile confirmation tick.
  Future<bool> setAssistiveProfile(AssistiveProfile mode) async {
    final saved = await updateProfile(activeProfile: mode);
    if (_hapticService.enabled) {
      HapticFeedback.selectionClick();
    }
    final modeCmd = mode == AssistiveProfile.deafBlind
        ? 'MODE:DEAFBLIND'
        : 'MODE:NAV';
    unawaited(_usbService.sendCommand(modeCmd));
    _lastVibrationPattern = mode == AssistiveProfile.deafBlind
        ? 'MODE:DEAFBLIND (Silent Haptics)'
        : 'MODE:NAV (Vibration + Opt TTS)';
    notifyListeners();
    return saved;
  }

  Future<bool> cycleAssistiveProfile() async {
    final nextMode = _profile.activeProfile == AssistiveProfile.navigation
        ? AssistiveProfile.deafBlind
        : AssistiveProfile.navigation;
    return setAssistiveProfile(nextMode);
  }

  /// Trigger or simulate an incoming phone call override (#3).
  void onIncomingCallDetected({String? caller}) {
    unawaited(stopAudioSpeaking());
    final fallbackCaller = _profile.caregiverPhone.trim().isNotEmpty
        ? _profile.caregiverPhone.trim()
        : 'Incoming Call';
    _callStatus = CallStatus.ringing;
    _callerLabel = (caller != null && caller.trim().isNotEmpty)
        ? caller.trim()
        : fallbackCaller;
    _isCallMuted = false;
    _lastVibrationPattern = 'CALL:RING (Rhythmic cadence)';
    _hapticService.triggerCallRing();
    unawaited(_usbService.sendCommand('CALL:RING'));
    notifyListeners();
  }

  void simulateIncomingCall({String? caller}) =>
      onIncomingCallDetected(caller: caller);

  Future<void> answerIncomingCall() async {
    if (_callStatus != CallStatus.ringing) return;
    _callStatus = CallStatus.active;
    _isCallMuted = false;
    _lastVibrationPattern = 'CALL:ANSWERED';
    if (_hapticService.enabled) {
      HapticFeedback.mediumImpact();
    }
    notifyListeners();
    if (onAnswerCallHook != null) {
      await onAnswerCallHook!.call();
    } else {
      await _callService.answerCall();
    }
  }

  Future<void> rejectOrEndCall() async {
    if (_callStatus == CallStatus.idle) return;
    _callStatus = CallStatus.idle;
    _callerLabel = null;
    _isCallMuted = false;
    _lastVibrationPattern = 'CALL:ENDED';
    if (_hapticService.enabled) {
      HapticFeedback.lightImpact();
    }
    notifyListeners();
    if (onRejectOrEndCallHook != null) {
      await onRejectOrEndCallHook!.call();
    } else {
      await _callService.rejectOrEndCall();
    }
  }

  Future<void> toggleCallMute() async {
    if (_callStatus != CallStatus.active) return;
    _isCallMuted = !_isCallMuted;
    _lastVibrationPattern = _isCallMuted ? 'CALL:MUTED' : 'CALL:UNMUTED';
    notifyListeners();
    if (onToggleCallMuteHook != null) {
      await onToggleCallMuteHook!.call(_isCallMuted);
    } else {
      await _callService.setMuted(_isCallMuted);
    }
  }

  /// Developer helper: directly trigger a directional cue pattern + motor packet
  Future<void> triggerDeveloperNavCue(NavDirection direction) async {
    if (direction == NavDirection.none) return;
    final cue = NavCue(
      direction: direction,
      rawTitle: 'Developer Test',
      rawText: '${direction.label} (${direction.tactilePatternDesc})',
      sourcePackage: 'dev.simulator',
      timestamp: DateTime.now(),
      isSimulated: true,
    );
    _latestNavCue = cue;
    _lastVibrationPattern =
        'NAV:${direction.code} (${direction.tactilePatternDesc})';
    notifyListeners();
    final packetFuture = _usbService.sendNavCueCommand(
      direction,
      transmitOverUsb: _esp32NavTxEnabled,
    );
    final hapticFuture = _hapticService.triggerNavCue(direction, force: true);
    _lastMotorPacketPreview = await packetFuture;
    notifyListeners();
    await hapticFuture;
    await onNavVibrationHook?.call(direction);
    notifyListeners();
  }

  /// Developer helper: feed realistic Maps notification text through the live parser
  Future<void> simulateMapsNotificationText(
    String text, {
    String title = 'Google Maps (Dev)',
  }) async {
    final cue = _navService.parseDeveloperInstruction(text, title: title);
    if (cue == null) {
      _lastMotorPacketPreview = 'IGNORED (no directional keyword)';
      notifyListeners();
      return;
    }
    await _onNavCueReceived(cue);
  }

  Future<void> _onNavCueReceived(NavCue cue) async {
    if (_disposed || !_navCueEnabled) return;

    _latestNavCue = cue;
    notifyListeners();
    final shouldFire = cue.isSimulated || _shouldFireNavCue(cue);
    if (shouldFire) {
      _lastFiredNavKey = cue.normalizedManeuverKey;
      _lastFiredDistanceMeters = cue.distanceMeters;
      _lastFiredNavTime = DateTime.now();
      _lastVibrationPattern =
          'NAV:${cue.direction.code} (${cue.direction.tactilePatternDesc})';

      final packetFuture = _usbService.sendNavCueCommand(
        cue.direction,
        transmitOverUsb: _esp32NavTxEnabled,
      );
      final hapticFuture = _hapticService.triggerNavCue(
        cue.direction,
        force: cue.isSimulated,
      );
      _lastMotorPacketPreview = await packetFuture;
      notifyListeners();
      await hapticFuture;
      await onNavVibrationHook?.call(cue.direction);
    }
    notifyListeners();
  }

  bool _shouldFireNavCue(NavCue cue) {
    if (_lastFiredNavKey != cue.normalizedManeuverKey) {
      return true;
    }
    if (cue.direction != NavDirection.arrived &&
        cue.distanceMeters != null &&
        cue.distanceMeters! <= 25 &&
        (_lastFiredDistanceMeters == null || _lastFiredDistanceMeters! > 25)) {
      return true;
    }
    final elapsedSec = DateTime.now().difference(_lastFiredNavTime).inSeconds;
    if (cue.direction != NavDirection.arrived &&
        cue.distanceMeters != null &&
        cue.distanceMeters! <= 50 &&
        elapsedSec >= 12) {
      return true;
    }
    return false;
  }

  Future<void> updateNavCue(NavCue? cue) async {
    if (cue == null) {
      clearNavCue();
      return;
    }
    await _onNavCueReceived(cue);
  }

  void clearNavCue() {
    _latestNavCue = null;
    _lastFiredNavKey = null;
    _lastFiredDistanceMeters = null;
    notifyListeners();
  }

  /// Simulate a Google Maps turn notification cue for QA / Developer mode.
  Future<void> simulateNavCue(
    NavDirection direction, {
    int distanceMeters = 40,
  }) async {
    if (direction == NavDirection.none) return;
    final String instruction = switch (direction) {
      NavDirection.left => 'Turn left in $distanceMeters m',
      NavDirection.right => 'Turn right in $distanceMeters m',
      NavDirection.straight => 'Continue straight for $distanceMeters m',
      NavDirection.uTurn => 'Make a U-turn in $distanceMeters m',
      NavDirection.arrived => 'You have arrived at your destination',
      NavDirection.none => '',
    };
    await _onNavCueReceived(
      NavCue(
        direction: direction,
        rawTitle: instruction,
        rawText: instruction,
        distanceMeters: direction == NavDirection.arrived
            ? null
            : distanceMeters,
        isSimulated: true,
      ),
    );
  }

  /// Emit directional tactile feedback pattern for a map navigation direction.
  Future<void> triggerTestVibration(NavDirection direction) async {
    if (direction == NavDirection.none) return;
    _lastVibrationPattern =
        'NAV:${direction.code} (${direction.tactilePatternDesc})';
    _lastMotorPacketPreview = await _usbService.sendNavCueCommand(
      direction,
      transmitOverUsb: _esp32NavTxEnabled,
    );
    await _hapticService.triggerNavCue(direction, force: true);
    notifyListeners();
    await onNavVibrationHook?.call(direction);
  }

  /// Capture a single JPEG snapshot from the currently active source
  /// without interrupting continuous camera, USB, or YOLO processing.
  Future<Uint8List?> captureLatestJpeg() async {
    final usbBytes = _latestFrame?.imageBytes;
    if (usbBytes != null && usbBytes.isNotEmpty) {
      return Uint8List.fromList(usbBytes);
    }

    if (!_cameraService.isInitialized ||
        _connectionStatus != ConnectionStatus.streaming) {
      return null;
    }

    if (_jpegSnapshotCompleter != null &&
        !_jpegSnapshotCompleter!.isCompleted) {
      return _jpegSnapshotCompleter!.future;
    }

    final completer = Completer<Uint8List?>();
    _jpegSnapshotCompleter = completer;

    return completer.future.timeout(
      const Duration(seconds: 2),
      onTimeout: () {
        if (_jpegSnapshotCompleter == completer) {
          _jpegSnapshotCompleter = null;
        }
        return null;
      },
    );
  }

  /// Trigger on-demand Gemini Room / Scene description (#6).
  Future<void> describeCurrentScene() async {
    if (_geminiState.isLoading) return;

    _geminiState = _geminiState.copyWith(isLoading: true, clearError: true);
    _lastVibrationPattern = 'GEMINI:THINKING (60ms tick)';
    _hapticService.triggerGeminiTick(ready: false);
    notifyListeners();

    try {
      final Uint8List? snapshot = await captureLatestJpeg();
      final hook = onGeminiDescribeHook;
      if (hook != null) {
        final description = await hook(snapshot, _latestDistanceMm);
        _geminiState = GeminiDescribeState(
          isLoading: false,
          lastDescription: description,
          updatedAt: DateTime.now(),
        );
        _lastVibrationPattern = 'GEMINI:READY (Double tick)';
        _hapticService.triggerGeminiTick(ready: true);
        notifyListeners();
        await speakIfAllowed(description);
        return;
      }

      final activeKey = (_credentialsService?.geminiApiKey.trim().isNotEmpty ??
              false)
          ? _credentialsService!.geminiApiKey.trim()
          : (_settingsService?.apiKey.trim().isNotEmpty ?? false)
              ? _settingsService!.apiKey.trim()
              : _profile.geminiApiKey.trim();

      if (activeKey.isEmpty) {
        _geminiState = _geminiState.copyWith(
          isLoading: false,
          error:
              'Room description unavailable. Add a Gemini API key in Developer Mode → API Keys & Services.',
        );
        notifyListeners();
        return;
      }

      final description = await _geminiService.describeScene(
        apiKey: activeKey,
        imageBytes: snapshot,
        distanceMm: _latestDistanceMm > 0 ? _latestDistanceMm : null,
        detectedLabels: _detections.map((d) => d.label).toList(),
      );
      _geminiState = GeminiDescribeState(
        isLoading: false,
        lastDescription: description,
        updatedAt: DateTime.now(),
      );
      _lastVibrationPattern = 'GEMINI:READY (Double tick)';
      _hapticService.triggerGeminiTick(ready: true);
      notifyListeners();
      await speakIfAllowed(description);
    } catch (e) {
      _geminiState = _geminiState.copyWith(
        isLoading: false,
        error: 'Gemini scene description failed: $e',
      );
      notifyListeners();
    }
  }

  Future<void> repeatLastGeminiDescription() async {
    final text = _geminiState.lastDescription;
    if (text == null || text.isEmpty) return;
    if (_profile.isDeafBlind && _hapticService.enabled) {
      _hapticService.triggerGeminiTick(ready: true);
    }
    await speakIfAllowed(text);
  }

  Future<void> speakIfAllowed(String text) async {
    if (!effectiveTtsEnabled || text.trim().isEmpty) {
      _isAudioSpeaking = false;
      return;
    }

    _isAudioSpeaking = true;
    notifyListeners();
    try {
      if (onSpeakHook != null) {
        await onSpeakHook!.call(text, _profile.ttsSpeechRate);
      } else {
        final sarvamKey = _credentialsService?.sarvamApiKey.trim() ?? '';
        bool playedSarvam = false;
        if (sarvamKey.isNotEmpty) {
          playedSarvam = await _sarvamTtsService.speak(
            apiKey: sarvamKey,
            text: text,
            silentMode: false,
            languageCode: _credentialsService!.sarvamLanguageCode,
            speaker: _credentialsService!.sarvamSpeaker,
            speechRate: _profile.ttsSpeechRate,
          );
        }
        if (!playedSarvam) {
          await _ttsService.speak(text, speechRate: _profile.ttsSpeechRate);
        }
      }
    } finally {
      _isAudioSpeaking = false;
      notifyListeners();
    }
  }

  Future<void> stopAudioSpeaking() async {
    _isAudioSpeaking = false;
    notifyListeners();
    if (onStopSpeechHook != null) {
      await onStopSpeechHook!.call();
    } else {
      await _sarvamTtsService.stop();
      await _ttsService.stop();
    }
  }

  Future<void> triggerSosAlert() async {
    _sosTriggered = true;
    _lastVibrationPattern = 'SOS:ALERT (Urgent continuous pulse)';
    _hapticService.triggerSos();
    unawaited(_usbService.sendSosAlert(true));
    unawaited(_usbService.sendOledStatus('SOS ALERT ACTIVE'));
    unawaited(
      recordLocationPing(
        eventType: LocationEventType.sos,
        statusLabel: 'SOS Active',
        note: 'SOS triggered from app',
      ),
    );
    notifyListeners();
    if (onSosAlertHook != null) {
      await onSosAlertHook!.call();
    } else if (_profile.caregiverPhone.trim().isNotEmpty) {
      await _callService.triggerSosCall(_profile.caregiverPhone);
    }
  }

  void clearSosAlert() {
    _sosTriggered = false;
    notifyListeners();
  }

  /// Route physical ESP32-S3 or virtual pin switch events (#11) by priority:
  /// Incoming Call > Active Call > Active Speech > Idle/Navigating.
  Future<void> handleHardwareSwitchEvent(HardwareSwitchEvent event) async {
    _lastSwitchEvent = event;
    notifyListeners();

    if (_callStatus == CallStatus.ringing) {
      if (event.button == HardwareSwitchButton.action &&
          event.action == HardwareSwitchAction.tap) {
        await answerIncomingCall();
      } else if (event.button == HardwareSwitchButton.mode &&
          event.action == HardwareSwitchAction.tap) {
        await rejectOrEndCall();
      } else if (event.button == HardwareSwitchButton.navSos &&
          event.action == HardwareSwitchAction.longPress) {
        await triggerSosAlert();
      }
      return;
    }

    if (_callStatus == CallStatus.active) {
      if ((event.button == HardwareSwitchButton.action &&
              event.action == HardwareSwitchAction.longPress) ||
          (event.button == HardwareSwitchButton.mode &&
              event.action == HardwareSwitchAction.tap)) {
        await rejectOrEndCall();
      } else if (event.button == HardwareSwitchButton.navSos) {
        if (event.action == HardwareSwitchAction.longPress) {
          await triggerSosAlert();
        } else {
          await toggleCallMute();
        }
      }
      return;
    }

    if (_isAudioSpeaking) {
      if (event.button == HardwareSwitchButton.action &&
          event.action == HardwareSwitchAction.tap) {
        await repeatLastGeminiDescription();
      } else if (event.button == HardwareSwitchButton.mode &&
          event.action == HardwareSwitchAction.tap) {
        await stopAudioSpeaking();
      } else if (event.button == HardwareSwitchButton.navSos &&
          event.action == HardwareSwitchAction.longPress) {
        await triggerSosAlert();
      }
      return;
    }

    switch (event.button) {
      case HardwareSwitchButton.action:
        if (event.action == HardwareSwitchAction.tap) {
          await describeCurrentScene();
        }
        break;
      case HardwareSwitchButton.mode:
        if (event.action == HardwareSwitchAction.tap) {
          await cycleAssistiveProfile();
        }
        break;
      case HardwareSwitchButton.navSos:
        if (event.action == HardwareSwitchAction.longPress) {
          await triggerSosAlert();
        } else if (_latestNavCue != null) {
          await triggerTestVibration(_latestNavCue!.direction);
        } else {
          _triggerObstacleHaptic();
          _lastVibrationPattern =
              'NAV:RE_PULSE (${alertLevel.name.toUpperCase()})';
          notifyListeners();
        }
        break;
    }
  }

  void _triggerObstacleHaptic() {
    if (_callStatus == CallStatus.ringing) return;
    _hapticService.triggerAlert(alertLevel);
    _dispatchObstacleTelemetry();
  }

  String _resolveObstacleZone() {
    if (_detections.isEmpty) return 'C';
    DetectionResult closest = _detections.first;
    for (final det in _detections.skip(1)) {
      if (det.height * det.width > closest.height * closest.width) {
        closest = det;
      }
    }
    if (closest.centerX < 0.33) return 'L';
    if (closest.centerX > 0.66) return 'R';
    return 'C';
  }

  void _dispatchObstacleTelemetry() {
    final zone = _resolveObstacleZone();
    final level = alertLevel;
    final payload = UsbStreamService.formatObstacleZonePacket(zone, level);
    final now = DateTime.now();
    if (payload == _lastObstacleUsbPayload &&
        now.difference(_lastObstacleUsbTx) < const Duration(milliseconds: 500)) {
      return;
    }
    _lastObstacleUsbPayload = payload;
    _lastObstacleUsbTx = now;
    unawaited(_usbService.sendObstacleZone(zone, level));
    final distText =
        _latestDistanceMm > 0 ? '${latestDistanceCm.toStringAsFixed(0)}cm' : '--';
    unawaited(_usbService.sendOledStatus('${level.name.toUpperCase()} $zone $distText'));
  }

  Future<void> setYoloModel(YoloModelType model) async {
    await (_initFuture ?? Future.value());
    await _yoloService.switchModel(model);
    notifyListeners();
  }

  Future<void> setInputSource(InputSource source) async {
    if (_inputSource == source) return;

    final bool wasRunning = isRunning;
    if (wasRunning) {
      await stopPerception();
    }

    _inputSource = source;
    notifyListeners();

    if (wasRunning) {
      await startPerception();
    }
  }

  Future<void> flipCamera() async {
    if (_inputSource == InputSource.phoneCamera ||
        _inputSource == InputSource.simulator) {
      _detections = [];
      notifyListeners();
      await _cameraService.switchCamera();
      notifyListeners();
    }
  }

  void setSimulatedDistanceCm(double cm) {
    _simulatedDistanceCm = cm.clamp(10.0, 350.0);
    _latestDistanceMm = (_simulatedDistanceCm * 10).round();
    _triggerObstacleHaptic();
    notifyListeners();
  }

  void setDistancePreset(double cm) => setSimulatedDistanceCm(cm);

  void toggleAutoWalk() {
    _autoWalk = !_autoWalk;
    notifyListeners();
  }

  void toggleHaptics() {
    _hapticService.enabled = !_hapticService.enabled;
    _profile = _profile.copyWith(hapticsEnabled: _hapticService.enabled);
    notifyListeners();
    unawaited(_profileRepository.saveActiveProfile(_profile));
  }

  Future<bool> startPerception() async {
    await (_initFuture ?? Future.value());

    _errorMessage = null;
    _detections = [];
    _latestDistanceMm = 0;
    _frameCount = 0;
    _fpsStartTime = DateTime.now();
    _isInferencing = false;

    if (!_yoloService.isModelLoaded) {
      await _yoloService.initialize();
      if (!_yoloService.isModelLoaded) {
        _errorMessage =
            'Failed to load ${_yoloService.activeModel.name} model assets.';
        _connectionStatus = ConnectionStatus.error;
        notifyListeners();
        return false;
      }
    }

    if (_inputSource == InputSource.esp32Usb) {
      return await _startUsbPerception();
    } else if (_inputSource == InputSource.phoneCamera) {
      return await _startCameraPerception();
    } else {
      return await _startSimulatorPerception();
    }
  }

  Future<bool> _startUsbPerception() async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    _usbStatusSub = _usbService.statusStream.listen((status) {
      final wasConnected = _connectionStatus == ConnectionStatus.connected ||
          _connectionStatus == ConnectionStatus.streaming;
      final isNowConnected = status == ConnectionStatus.connected ||
          status == ConnectionStatus.streaming;
      _connectionStatus = status;
      if (!wasConnected && isNowConnected) {
        unawaited(_usbService.sendModeSync(_profile.disabilityType));
        unawaited(
          recordLocationPing(
            eventType: LocationEventType.pinConnected,
            statusLabel: 'Pin Connected',
            note: 'ESP32-S3 USB-OTG linked',
          ),
        );
      } else if (wasConnected && status == ConnectionStatus.disconnected) {
        _latestFrame = null;
        _detections = [];
        unawaited(
          recordLocationPing(
            eventType: LocationEventType.pinDisconnected,
            statusLabel: 'Standby',
            note: 'ESP32-S3 USB-OTG disconnected',
          ),
        );
      }
      notifyListeners();
    });

    _usbFrameSub = _usbService.frameStream.listen((frame) {
      _latestFrame = frame;
      _latestDistanceMm = frame.distanceMm;
      _triggerObstacleHaptic();
      _processUsbFrame(frame.imageBytes, frame.distanceMm);
    });

    final bool connected = await _usbService.connect();
    if (!connected) {
      _errorMessage = 'No ESP32-S3 USB device detected. Plug in USB-C OTG or switch to Phone Camera.';
      _connectionStatus = ConnectionStatus.error;
      notifyListeners();
      return false;
    }

    return true;
  }

  Future<void> _processUsbFrame(Uint8List jpegBytes, int distanceMm) async {
    if (_disposed || _isInferencing) return;
    _isInferencing = true;

    try {
      final results = await _yoloService.detectFromJpeg(
        jpegBytes,
        currentDistanceMm: distanceMm,
      );
      if (!_disposed && _connectionStatus == ConnectionStatus.streaming) {
        _detections = results;
        _updateFps();
        notifyListeners();
      }
    } finally {
      _isInferencing = false;
    }
  }

  Future<bool> _startCameraPerception() async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    final bool initialized = await _cameraService.initialize();
    if (!initialized) {
      _errorMessage = 'Camera permission denied or no camera device available.';
      _connectionStatus = ConnectionStatus.error;
      notifyListeners();
      return false;
    }

    _latestDistanceMm = 0;
    _connectionStatus = ConnectionStatus.streaming;
    notifyListeners();

    await _cameraService.startImageStream(_onCameraFrame);
    return true;
  }

  void _onCameraFrame(CameraImage image) {
    if (_disposed || _connectionStatus != ConnectionStatus.streaming) {
      return;
    }

    // Fulfill non-disruptive on-demand JPEG snapshot request (from PR #24)
    final pendingSnapshot = _jpegSnapshotCompleter;
    if (pendingSnapshot != null && !pendingSnapshot.isCompleted) {
      _jpegSnapshotCompleter = null;
      _encodeCameraImageToJpeg(
        image,
        rotationDegrees: _cameraService.getInferenceRotationDegrees(),
        mirrorHorizontal: _cameraService.isFrontCamera,
      ).then((bytes) {
        if (!pendingSnapshot.isCompleted) pendingSnapshot.complete(bytes);
      }).catchError((_) {
        if (!pendingSnapshot.isCompleted) pendingSnapshot.complete(null);
      });
    }

    if (_isInferencing) {
      return;
    }

    _isInferencing = true;
    final int rotationDegrees = _cameraService.getInferenceRotationDegrees();
    final bool mirrorHorizontal = _cameraService.isFrontCamera;
    final int? distanceMm = _inputSource == InputSource.simulator
        ? _latestDistanceMm
        : null;

    _yoloService
        .detectFromCameraImage(
          image,
          rotationDegrees: rotationDegrees,
          mirrorHorizontal: mirrorHorizontal,
          currentDistanceMm: distanceMm,
        )
        .then((results) {
          if (!_disposed && _connectionStatus == ConnectionStatus.streaming) {
            _detections = results;
            _updateFps();
            notifyListeners();
          }
        })
        .whenComplete(() {
          _isInferencing = false;
        });
  }

  Future<Uint8List?> _encodeCameraImageToJpeg(
    CameraImage image, {
    required int rotationDegrees,
    required bool mirrorHorizontal,
  }) {
    if (image.planes.length < 3) return Future.value(null);
    final payload = _YuvSnapshotPayload(
      width: image.width,
      height: image.height,
      yBytes: Uint8List.fromList(image.planes[0].bytes),
      uBytes: Uint8List.fromList(image.planes[1].bytes),
      vBytes: Uint8List.fromList(image.planes[2].bytes),
      yRowStride: image.planes[0].bytesPerRow,
      uvRowStride: image.planes[1].bytesPerRow,
      uvPixelStride: image.planes[1].bytesPerPixel ?? 1,
      rotationDegrees: rotationDegrees,
      mirrorHorizontal: mirrorHorizontal,
    );
    return compute(_yuv420ToJpegIsolate, payload);
  }

  Future<bool> _startSimulatorPerception() async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    await _cameraService.initialize();

    _connectionStatus = ConnectionStatus.streaming;
    _latestDistanceMm = (_simulatedDistanceCm * 10).round();
    notifyListeners();

    if (_cameraService.isInitialized) {
      await _cameraService.startImageStream(_onCameraFrame);
    }

    _simulatorTimer = Timer.periodic(const Duration(milliseconds: 66), (timer) {
      if (_connectionStatus != ConnectionStatus.streaming) return;

      if (_autoWalk) {
        _simulatedDistanceCm += _walkDelta;
        if (_simulatedDistanceCm <= 20.0) {
          _simulatedDistanceCm = 20.0;
          _walkDelta = 4.0;
        } else if (_simulatedDistanceCm >= 260.0) {
          _simulatedDistanceCm = 260.0;
          _walkDelta = -4.0;
        }
        _latestDistanceMm = (_simulatedDistanceCm * 10).round();
      }

      if (!_cameraService.isInitialized) {
        _updateFps();
        _detections = _yoloService.generateSimulatorFallbackDetections(
          _latestDistanceMm,
        );
      }

      _triggerObstacleHaptic();
      notifyListeners();
    });

    return true;
  }

  void _updateFps() {
    _frameCount++;
    final duration = DateTime.now().difference(_fpsStartTime).inMilliseconds;
    if (duration >= 500) {
      _currentFps = (_frameCount * 1000.0) / duration;
      _frameCount = 0;
      _fpsStartTime = DateTime.now();
    }
  }

  Future<void> stopPerception() async {
    await _usbFrameSub?.cancel();
    _usbFrameSub = null;
    await _usbStatusSub?.cancel();
    _usbStatusSub = null;

    _simulatorTimer?.cancel();
    _simulatorTimer = null;

    if (_inputSource == InputSource.esp32Usb) {
      await _usbService.disconnect();
    } else {
      await _cameraService.dispose();
    }

    _isInferencing = false;
    _connectionStatus = ConnectionStatus.disconnected;
    _latestFrame = null;
    _latestDistanceMm = 0;
    _detections = [];
    _currentFps = 0.0;
    notifyListeners();
  }

  @override
  void notifyListeners() {
    if (!_disposed) {
      super.notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _usbFrameSub?.cancel();
    _usbStatusSub?.cancel();
    _usbSwitchSub?.cancel();
    _callEventSub?.cancel();
    _navCueSub?.cancel();
    _navClearedSub?.cancel();
    _simulatorTimer?.cancel();
    unawaited(_sarvamTtsService.stop());
    unawaited(_ttsService.stop());
    _sarvamTtsService.dispose();
    _navService.dispose();
    _usbService.dispose();
    _cameraService.dispose();
    _yoloService.dispose();
    super.dispose();
  }
}

class _YuvSnapshotPayload {
  final int width;
  final int height;
  final Uint8List yBytes;
  final Uint8List uBytes;
  final Uint8List vBytes;
  final int yRowStride;
  final int uvRowStride;
  final int uvPixelStride;
  final int rotationDegrees;
  final bool mirrorHorizontal;

  const _YuvSnapshotPayload({
    required this.width,
    required this.height,
    required this.yBytes,
    required this.uBytes,
    required this.vBytes,
    required this.yRowStride,
    required this.uvRowStride,
    required this.uvPixelStride,
    required this.rotationDegrees,
    required this.mirrorHorizontal,
  });
}

Uint8List _yuv420ToJpegIsolate(_YuvSnapshotPayload p) {
  final img.Image rgb = img.Image(width: p.width, height: p.height);
  for (int y = 0; y < p.height; y++) {
    final int yRowOffset = y * p.yRowStride;
    final int uvRowOffset = (y >> 1) * p.uvRowStride;
    for (int x = 0; x < p.width; x++) {
      final int yVal = p.yBytes[yRowOffset + x];
      final int uvIdx = uvRowOffset + (x >> 1) * p.uvPixelStride;
      final int uVal = p.uBytes[uvIdx] - 128;
      final int vVal = p.vBytes[uvIdx] - 128;

      final int r = (yVal + (1.370705 * vVal)).round().clamp(0, 255);
      final int g = (yVal - (0.337633 * uVal) - (0.698001 * vVal))
          .round()
          .clamp(0, 255);
      final int b = (yVal + (1.732446 * uVal)).round().clamp(0, 255);
      rgb.setPixelRgb(x, y, r, g, b);
    }
  }

  img.Image oriented = rgb;
  if (p.rotationDegrees != 0) {
    oriented = img.copyRotate(oriented, angle: p.rotationDegrees);
  }
  if (p.mirrorHorizontal) {
    oriented = img.flipHorizontal(oriented);
  }
  if (oriented.width > 512 || oriented.height > 512) {
    oriented = oriented.width >= oriented.height
        ? img.copyResize(oriented, width: 512)
        : img.copyResize(oriented, height: 512);
  }
  return Uint8List.fromList(img.encodeJpg(oriented, quality: 70));
}
