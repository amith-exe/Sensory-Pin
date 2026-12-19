import 'dart:async';
import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import '../models/app_config.dart';
import '../models/stream_frame.dart';
import '../models/detection_result.dart';
import '../services/usb_stream_service.dart';
import '../services/phone_camera_service.dart';
import '../services/yolo_service.dart';
import '../services/haptic_service.dart';
import '../services/profile_storage_service.dart';
import '../services/profile_repository.dart';
import '../services/call_service.dart';
import '../services/map_nav_service.dart';
import '../services/gemini_vision_service.dart';
import '../services/tts_service.dart';
import '../services/google_auth_service.dart';

/// Central state controller orchestrating the perception pipeline,
/// USB OTG streaming, phone camera live YOLO inference, interactive simulator mode,
/// assistive user profile persistence, call/nav/Gemini hooks, and haptic feedback.
class PerceptionController extends ChangeNotifier {
  final UsbStreamService _usbService = UsbStreamService();
  final PhoneCameraService _cameraService = PhoneCameraService();
  final YoloService _yoloService = YoloService();
  final HapticService _hapticService = HapticService();
  final ProfileRepository _profileRepository;
  final CallService _callService;
  final MapNavService _mapNavService;
  final GeminiVisionService _geminiService;
  final TtsService _ttsService;
  final GoogleAuthService _googleAuthService;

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

  // Assistive User Profile state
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

  // Silent Map Navigation hooks (#4)
  NavCue? _activeNavCue;
  NavCue? get activeNavCue => _activeNavCue;

  String? _lastVibrationPattern;
  String? get lastVibrationPattern => _lastVibrationPattern;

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

  // Android Permission Readiness (#3 & #4)
  bool _hasPhonePermission = false;
  bool get hasPhonePermission => _hasPhonePermission;

  bool _hasMapNavAccess = false;
  bool get hasMapNavAccess => _hasMapNavAccess;

  // Simulator Mode controls
  double _simulatedDistanceCm = 150.0;
  double get simulatedDistanceCm => _simulatedDistanceCm;

  bool _autoWalk = false;
  bool get autoWalk => _autoWalk;
  double _walkDelta = -4.0; // Decreasing distance simulates walking toward obstacle

  StreamSubscription<StreamFrame>? _usbFrameSub;
  StreamSubscription<ConnectionStatus>? _usbStatusSub;
  StreamSubscription<NativeCallEvent>? _callEventSub;
  StreamSubscription<NavCue>? _navCueSub;
  Timer? _simulatorTimer;

  Future<void>? _initFuture;
  Future<void> get ready => _initFuture ?? Future.value();

  bool _isInferencing = false;
  bool _disposed = false;
  bool _hasLocalProfileOverride = false;

  PerceptionController({
    ProfileRepository? profileRepository,
    ProfileStorageService? profileStorage,
    CallService? callService,
    MapNavService? mapNavService,
    GeminiVisionService? geminiService,
    TtsService? ttsService,
    GoogleAuthService? googleAuthService,
    this.onGeminiDescribeHook,
    this.onSpeakHook,
    this.onStopSpeechHook,
    this.onAnswerCallHook,
    this.onRejectOrEndCallHook,
    this.onToggleCallMuteHook,
    this.onNavVibrationHook,
    this.onSosAlertHook,
  })  : _profileRepository = profileRepository ??
            MockProfileRepository(storage: profileStorage),
        _callService = callService ?? CallService(),
        _mapNavService = mapNavService ?? MapNavService(),
        _geminiService = geminiService ?? GeminiVisionService(),
        _ttsService = ttsService ?? TtsService(),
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
    _isProfileLoaded = true;
    _attachNativeStreams();
    await refreshPermissions();
    await _yoloService.initialize();
    notifyListeners();
  }

  void _attachNativeStreams() {
    _callEventSub ??= _callService.callEvents.listen((event) {
      if (_disposed) return;
      switch (event.status) {
        case CallStatus.ringing:
          onIncomingCallDetected(caller: event.caller);
          break;
        case CallStatus.active:
          _callStatus = CallStatus.active;
          if (event.caller != null && event.caller!.trim().isNotEmpty) {
            _callerLabel = event.caller!.trim();
          }
          _lastVibrationPattern = 'CALL:ACTIVE';
          notifyListeners();
          break;
        case CallStatus.idle:
          if (_callStatus != CallStatus.idle) {
            _callStatus = CallStatus.idle;
            _callerLabel = null;
            _isCallMuted = false;
            notifyListeners();
          }
          break;
      }
    });

    _navCueSub ??= _mapNavService.navCues.listen((cue) {
      if (_disposed) return;
      unawaited(updateNavCue(cue));
    });
  }

  /// Refresh Android phone call and Google Maps notification listener permissions.
  Future<void> refreshPermissions() async {
    _hasPhonePermission = await _callService.hasPhonePermission();
    _hasMapNavAccess = await _mapNavService.hasNotificationAccess();
    notifyListeners();
  }

  Future<bool> requestPhonePermission() async {
    final granted = await _callService.requestPhonePermission();
    _hasPhonePermission = granted;
    notifyListeners();
    return granted;
  }

  Future<void> openMapNotificationSettings() async {
    await _mapNavService.openNotificationAccessSettings();
    await refreshPermissions();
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
    final double nextDanger =
        (dangerThresholdCm ?? base.dangerThresholdCm).clamp(15.0, 250.0);
    final double nextCaution = (cautionThresholdCm ?? base.cautionThresholdCm)
        .clamp(nextDanger + 10.0, 350.0);
    final double nextRate =
        (ttsSpeechRate ?? base.ttsSpeechRate).clamp(0.1, 2.0);

    final updated = base.copyWith(
      activeRole: activeRole,
      authProvider: authProvider,
      wearerName: wearerName,
      userEmail: userEmail,
      caretakerEmail: caretakerEmail,
      caretakerPin: caretakerPin,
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
    if (!updated.effectiveTtsEnabled && _isAudioSpeaking) {
      await stopAudioSpeaking();
    } else {
      notifyListeners();
    }

    return await _profileRepository.saveActiveProfile(updated);
  }

  /// Sign in with a Caretaker Gmail identifier (manual or Google Auth) and persist locally.
  Future<bool> signInWithCaretakerEmail(
    String email, {
    AuthProviderType authProvider = AuthProviderType.manual,
  }) async {
    final normalized = email.trim().toLowerCase();
    final isValidEmail = normalized.contains('@') && normalized.contains('.');
    if (!isValidEmail) return false;

    final existing =
        await _profileRepository.getProfileByCaretakerEmail(normalized);
    if (existing != null) {
      _hasLocalProfileOverride = true;
      _profile = existing.copyWith(
        activeRole: UserRole.caretaker,
        caretakerEmail: normalized,
        authProvider: authProvider,
        updatedAtIso: DateTime.now().toUtc().toIso8601String(),
      );
      _hapticService.enabled = _profile.hapticsEnabled;
      _isSettingsLocked = false;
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
      updatedAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    _hapticService.enabled = _profile.hapticsEnabled;
    _isSettingsLocked = true;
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

  /// Link a wearer directly to an assigned Caretaker email without requiring user setup.
  Future<bool> linkWearerToCaretakerEmail(
    String email, {
    AuthProviderType authProvider = AuthProviderType.manual,
  }) async {
    final normalized = email.trim().toLowerCase();
    if (!normalized.contains('@') || !normalized.contains('.')) return false;
    final existing =
        await _profileRepository.getProfileByCaretakerEmail(normalized);
    if (existing == null) return false;

    _hasLocalProfileOverride = true;
    _profile = existing.copyWith(
      activeRole: UserRole.wearer,
      authProvider: authProvider,
      caretakerEmail: normalized,
      updatedAtIso: DateTime.now().toUtc().toIso8601String(),
    );
    _hapticService.enabled = _profile.hapticsEnabled;
    _isSettingsLocked = true;
    notifyListeners();
    return await _profileRepository.saveActiveProfile(_profile);
  }

  /// Export a structured, versioned JSON payload ready for backend processing.
  Map<String, dynamic> exportBackendPayload() {
    return _profile.toBackendPayload(
      hasPhonePermission: _hasPhonePermission,
      hasMapNavAccess: _hasMapNavAccess,
    );
  }

  /// Switch active app role between Caretaker Mode and User Accessibility Mode.
  /// Entering User Accessibility Mode automatically locks settings behind the PIN guard.
  Future<bool> switchRole(UserRole role) async {
    _isSettingsLocked = role == UserRole.wearer;
    return await updateProfile(activeRole: role);
  }

  /// Verify the 4-digit Caretaker PIN against the stored profile.
  bool verifyCaretakerPin(String pin) {
    final stored = _profile.caretakerPin.trim();
    if (stored.isEmpty) return false;
    return pin.trim() == stored;
  }

  /// Unlock settings when a valid Caretaker PIN is supplied.
  bool unlockSettingsWithPin(String pin) {
    if (!verifyCaretakerPin(pin)) return false;
    _isSettingsLocked = false;
    notifyListeners();
    return true;
  }

  /// Re-lock settings for User Accessibility Mode.
  void lockSettings() {
    _isSettingsLocked = true;
    notifyListeners();
  }

  /// Assign and persist the full wearer profile from Caretaker Setup,
  /// linking `caretakerEmail <-> userEmail` in [ProfileRepository].
  Future<bool> assignUserProfile({
    required String wearerName,
    String userEmail = '',
    required AssistiveProfile assistiveProfile,
    required double dangerThresholdCm,
    required double cautionThresholdCm,
    required String caregiverPhone,
    required String geminiApiKey,
    required String caretakerPin,
    bool hapticsEnabled = true,
    bool ttsEnabled = true,
    double ttsSpeechRate = 0.50,
    String? caretakerEmail,
    AuthProviderType? authProvider,
  }) async {
    _hasLocalProfileOverride = true;
    _isSettingsLocked = false;
    final double nextDanger = dangerThresholdCm.clamp(15.0, 250.0);
    final double nextCaution =
        cautionThresholdCm.clamp(nextDanger + 10.0, 350.0);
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
      caretakerPin: caretakerPin.trim(),
      isProfileAssigned: true,
      hasCompletedSetup: true,
      activeRole: UserRole.caretaker,
      activeProfile: assistiveProfile,
      dangerThresholdCm: nextDanger,
      cautionThresholdCm: nextCaution,
      caregiverPhone: caregiverPhone.trim(),
      geminiApiKey: geminiApiKey.trim(),
      hapticsEnabled: hapticsEnabled,
      ttsEnabled: ttsEnabled,
      ttsSpeechRate: nextRate,
      updatedAtIso: DateTime.now().toUtc().toIso8601String(),
    );

    _profile = updated;
    _hapticService.enabled = updated.hapticsEnabled;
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
    final modeCmd =
        mode == AssistiveProfile.deafBlind ? 'MODE:DEAFBLIND' : 'MODE:NAV';
    unawaited(_usbService.sendCommand(modeCmd));
    _lastVibrationPattern = mode == AssistiveProfile.deafBlind
        ? 'MODE:DEAFBLIND (Silent Haptics)'
        : 'MODE:NAV (Vibration + Opt TTS)';
    notifyListeners();
    return saved;
  }

  /// Toggle between Navigation Mode and Deaf-Blind Mode.
  Future<bool> cycleAssistiveProfile() async {
    final nextMode = _profile.activeProfile == AssistiveProfile.navigation
        ? AssistiveProfile.deafBlind
        : AssistiveProfile.navigation;
    return setAssistiveProfile(nextMode);
  }

  /// Trigger or simulate an incoming phone call override (#3).
  void onIncomingCallDetected({String? caller}) {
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

  /// Convenience alias for Developer / Simulator call testing.
  void simulateIncomingCall({String? caller}) =>
      onIncomingCallDetected(caller: caller);

  /// Answer an incoming ringing call (#3).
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

  /// Reject a ringing call or end an active call (#3).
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

  /// Mute or unmute an active call (#3).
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

  /// Apply a live navigation cue (#4) and fire its directional haptic pattern.
  Future<void> updateNavCue(NavCue? cue) async {
    _activeNavCue = cue;
    if (cue != null) {
      await triggerTestVibration(cue.direction);
    } else {
      notifyListeners();
    }
  }

  void clearNavCue() {
    _activeNavCue = null;
    notifyListeners();
  }

  /// Simulate a Google Maps turn notification cue for QA / Developer mode.
  Future<void> simulateNavCue(
    NavDirection direction, {
    int distanceMeters = 40,
  }) async {
    final String instruction = switch (direction) {
      NavDirection.left => 'Turn left in $distanceMeters m',
      NavDirection.right => 'Turn right in $distanceMeters m',
      NavDirection.straight => 'Continue straight for $distanceMeters m',
      NavDirection.uTurn => 'Make a U-turn in $distanceMeters m',
      NavDirection.arrived => 'You have arrived at your destination',
    };
    await updateNavCue(
      NavCue(
        direction: direction,
        instruction: instruction,
        distanceMeters: direction == NavDirection.arrived ? null : distanceMeters,
      ),
    );
  }

  /// Emit directional tactile feedback pattern for a map navigation direction.
  Future<void> triggerTestVibration(NavDirection direction) async {
    _lastVibrationPattern = switch (direction) {
      NavDirection.left => 'NAV:LEFT (2 crisp left pulses)',
      NavDirection.right => 'NAV:RIGHT (2 crisp right pulses)',
      NavDirection.straight => 'NAV:STRAIGHT (1 soft center pulse)',
      NavDirection.uTurn => 'NAV:U_TURN (3 rapid pulses)',
      NavDirection.arrived => 'NAV:ARRIVED (3 celebratory pulses)',
    };
    _hapticService.triggerNavPattern(direction);
    unawaited(_usbService.sendCommand('NAV:${direction.shortCode}'));
    notifyListeners();
    await onNavVibrationHook?.call(direction);
  }

  /// Trigger on-demand Gemini Room / Scene description (#6).
  Future<void> describeCurrentScene() async {
    if (_geminiState.isLoading) return;

    _geminiState = _geminiState.copyWith(
      isLoading: true,
      clearError: true,
    );
    _lastVibrationPattern = 'GEMINI:THINKING (60ms tick)';
    _hapticService.triggerGeminiTick(ready: false);
    notifyListeners();

    try {
      final Uint8List? snapshot = await _captureCurrentSnapshot();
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

      if (_profile.geminiApiKey.trim().isEmpty) {
        _geminiState = _geminiState.copyWith(
          isLoading: false,
          error:
              'Gemini API key not configured. Add it in Caretaker Setup.',
        );
        notifyListeners();
        return;
      }

      final description = await _geminiService.describeScene(
        apiKey: _profile.geminiApiKey,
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

  Future<Uint8List?> _captureCurrentSnapshot() async {
    final usbBytes = _latestFrame?.imageBytes;
    if (usbBytes != null && usbBytes.isNotEmpty) return usbBytes;

    if (_cameraService.isInitialized && _cameraService.controller != null) {
      try {
        final file = await _cameraService.controller!.takePicture();
        return await file.readAsBytes();
      } catch (_) {}
    }
    return null;
  }

  /// Repeat the last Gemini room description (respecting Deaf-Blind zero-audio rule).
  Future<void> repeatLastGeminiDescription() async {
    final text = _geminiState.lastDescription;
    if (text == null || text.isEmpty) return;
    if (_profile.isDeafBlind && _hapticService.enabled) {
      _hapticService.triggerGeminiTick(ready: true);
    }
    await speakIfAllowed(text);
  }

  /// Speak [text] only when Navigation Mode + TTS are active.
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
        await _ttsService.speak(text, speechRate: _profile.ttsSpeechRate);
      }
    } finally {
      _isAudioSpeaking = false;
      notifyListeners();
    }
  }

  /// Immediately stop any active TTS speech output.
  Future<void> stopAudioSpeaking() async {
    _isAudioSpeaking = false;
    notifyListeners();
    if (onStopSpeechHook != null) {
      await onStopSpeechHook!.call();
    } else {
      await _ttsService.stop();
    }
  }

  /// Trigger an SOS alert (e.g. Switch 3 long-press or Caretaker SOS button).
  Future<void> triggerSosAlert() async {
    _sosTriggered = true;
    _lastVibrationPattern = 'SOS:ALERT (Urgent continuous pulse)';
    _hapticService.triggerSos();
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

  /// Route physical ESP32-S3 or virtual pin switch events (#11) by system priority:
  /// Incoming Call > Active Call > Active Speech > Idle/Navigating.
  Future<void> handleHardwareSwitchEvent(HardwareSwitchEvent event) async {
    _lastSwitchEvent = event;
    notifyListeners();

    // 1. Incoming Call Priority Override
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

    // 2. Active Call Ongoing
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

    // 3. Gemini / TTS Audio Speaking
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

    // 4. Idle / Navigating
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
        } else if (_activeNavCue != null) {
          await triggerTestVibration(_activeNavCue!.direction);
        } else {
          _triggerObstacleHaptic();
          _lastVibrationPattern = 'NAV:RE_PULSE (${alertLevel.name.toUpperCase()})';
          notifyListeners();
        }
        break;
    }
  }

  void _triggerObstacleHaptic() {
    if (_callStatus == CallStatus.ringing) return;
    _hapticService.triggerAlert(alertLevel);
  }

  /// Change active YOLO model (YOLOv8n vs YOLO26n)
  Future<void> setYoloModel(YoloModelType model) async {
    await (_initFuture ?? Future.value());
    await _yoloService.switchModel(model);
    notifyListeners();
  }

  /// Switch input source between ESP32-S3 USB, Phone camera, and Simulator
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

  /// Toggle between front and back camera (when camera is active)
  Future<void> flipCamera() async {
    if (_inputSource == InputSource.phoneCamera ||
        _inputSource == InputSource.simulator) {
      _detections = [];
      notifyListeners();
      await _cameraService.switchCamera();
      notifyListeners();
    }
  }

  /// Set simulated distance from UI slider
  void setSimulatedDistanceCm(double cm) {
    _simulatedDistanceCm = cm.clamp(10.0, 350.0);
    _latestDistanceMm = (_simulatedDistanceCm * 10).round();
    _triggerObstacleHaptic();
    notifyListeners();
  }

  /// Toggle automated obstacle approach / retreat oscillation
  void toggleAutoWalk() {
    _autoWalk = !_autoWalk;
    notifyListeners();
  }

  /// Quick distance preset for testing alerts
  void setDistancePreset(double cm) {
    _autoWalk = false;
    setSimulatedDistanceCm(cm);
  }

  /// Toggle haptics feedback and persist the updated preference
  void toggleHaptics() {
    _hasLocalProfileOverride = true;
    final nextEnabled = !_hapticService.enabled;
    _hapticService.enabled = nextEnabled;
    _profile = _profile.copyWith(hapticsEnabled: nextEnabled);
    notifyListeners();
    unawaited(_profileRepository.saveActiveProfile(_profile));
  }

  /// Start the perception engine
  Future<bool> startPerception() async {
    await (_initFuture ?? Future.value());

    _errorMessage = null;
    _detections = [];
    _latestDistanceMm = 0;
    _frameCount = 0;
    _fpsStartTime = DateTime.now();
    _isInferencing = false;

    if (_inputSource == InputSource.esp32Usb) {
      return await _startUsbPerception();
    } else if (_inputSource == InputSource.phoneCamera) {
      return await _startCameraPerception();
    } else {
      return await _startSimulatorPerception();
    }
  }

  /// Start USB streaming perception from ESP32-S3
  Future<bool> _startUsbPerception() async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    _usbStatusSub = _usbService.statusStream.listen((status) {
      _connectionStatus = status;
      notifyListeners();
    });

    final bool connected = await _usbService.connect();
    if (!connected) {
      _errorMessage =
          "Could not connect to ESP32-S3. Please ensure USB-OTG cable is connected.";
      _connectionStatus = ConnectionStatus.error;
      notifyListeners();
      return false;
    }

    _usbFrameSub = _usbService.frameStream.listen((frame) {
      _latestFrame = frame;
      _latestDistanceMm = frame.distanceMm;
      _triggerObstacleHaptic();

      if (!_isInferencing) {
        _runUsbJpegInference(frame.imageBytes, frame.distanceMm);
      } else {
        notifyListeners();
      }
    });

    return true;
  }

  Future<void> _runUsbJpegInference(Uint8List jpegBytes, int distanceMm) async {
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

  /// Start phone camera perception with real on-device ONNX YOLO inference
  Future<bool> _startCameraPerception() async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    final bool initialized = await _cameraService.initialize();
    if (!initialized) {
      _errorMessage =
          "Camera permission denied or no camera device available.";
      _connectionStatus = ConnectionStatus.error;
      notifyListeners();
      return false;
    }

    _latestDistanceMm = 0; // Camera-only mode has no physical LiDAR sensor
    _connectionStatus = ConnectionStatus.streaming;
    notifyListeners();

    await _cameraService.startImageStream(_onCameraFrame);
    return true;
  }

  void _onCameraFrame(CameraImage image) {
    if (_disposed ||
        _connectionStatus != ConnectionStatus.streaming ||
        _isInferencing) {
      return;
    }

    _isInferencing = true;
    final int rotationDegrees = _cameraService.getInferenceRotationDegrees();
    final bool mirrorHorizontal = _cameraService.isFrontCamera;
    final int? distanceMm =
        _inputSource == InputSource.simulator ? _latestDistanceMm : null;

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
    }).whenComplete(() {
      _isInferencing = false;
    });
  }

  /// Start interactive hardware simulator mode (NO ESP32 hardware required)
  Future<bool> _startSimulatorPerception() async {
    _connectionStatus = ConnectionStatus.connecting;
    notifyListeners();

    // Use real device camera + real YOLO if available; synthetic grid fallback otherwise
    await _cameraService.initialize();

    _connectionStatus = ConnectionStatus.streaming;
    _latestDistanceMm = (_simulatedDistanceCm * 10).round();
    notifyListeners();

    if (_cameraService.isInitialized) {
      await _cameraService.startImageStream(_onCameraFrame);
    }

    // Run distance telemetry / auto-walk at 15 Hz matching VL53L5CX sampling rate
    _simulatorTimer =
        Timer.periodic(const Duration(milliseconds: 66), (timer) {
      if (_connectionStatus != ConnectionStatus.streaming) return;

      if (_autoWalk) {
        _simulatedDistanceCm += _walkDelta;
        if (_simulatedDistanceCm <= 20.0) {
          _simulatedDistanceCm = 20.0;
          _walkDelta = 4.0; // Walk backward
        } else if (_simulatedDistanceCm >= 260.0) {
          _simulatedDistanceCm = 260.0;
          _walkDelta = -4.0; // Walk forward toward obstacle
        }
        _latestDistanceMm = (_simulatedDistanceCm * 10).round();
      }

      if (!_cameraService.isInitialized) {
        _updateFps();
        _detections =
            _yoloService.generateSimulatorFallbackDetections(_latestDistanceMm);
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

  /// Stop the perception engine and disconnect hardware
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
    _callEventSub?.cancel();
    _navCueSub?.cancel();
    _simulatorTimer?.cancel();
    unawaited(_ttsService.stop());
    _usbService.dispose();
    _cameraService.dispose();
    _yoloService.dispose();
    super.dispose();
  }
}
