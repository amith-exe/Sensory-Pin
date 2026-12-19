import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';

/// Profile setup and accessibility preferences screen.
/// Persists [UserProfileConfig] locally via [PerceptionController.updateProfile].
class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  late AssistiveProfile _selectedProfile;
  late double _dangerThresholdCm;
  late double _cautionThresholdCm;
  late bool _hapticsEnabled;
  late bool _ttsEnabled;
  late double _ttsSpeechRate;
  late final TextEditingController _phoneController;
  late final TextEditingController _apiKeyController;

  bool _obscureApiKey = true;
  bool _isSaving = false;
  bool _isTestingGemini = false;
  String? _statusMessage;
  bool _statusIsError = false;

  @override
  void initState() {
    super.initState();
    final profile = context.read<PerceptionController>().profile;
    _selectedProfile = profile.activeProfile;
    _dangerThresholdCm = profile.dangerThresholdCm.clamp(15.0, 150.0);
    _cautionThresholdCm = profile.cautionThresholdCm.clamp(
      _dangerThresholdCm + 10.0,
      250.0,
    );
    _hapticsEnabled = profile.hapticsEnabled;
    _ttsEnabled = profile.ttsEnabled;
    _ttsSpeechRate = profile.ttsSpeechRate.clamp(0.25, 1.50);
    _phoneController = TextEditingController(text: profile.caregiverPhone);
    _apiKeyController = TextEditingController(text: profile.geminiApiKey);
  }

  @override
  void dispose() {
    _phoneController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  bool get _isDeafBlind => _selectedProfile == AssistiveProfile.deafBlind;

  Future<void> _testGeminiConnection() async {
    final controller = context.read<PerceptionController>();
    final trimmedKey = _apiKeyController.text.trim();

    setState(() {
      _isTestingGemini = true;
      _statusMessage = null;
      _statusIsError = false;
    });

    await controller.updateProfile(
      geminiApiKey: trimmedKey,
      activeProfile: _selectedProfile,
      ttsEnabled: _isDeafBlind ? false : _ttsEnabled,
    );
    await controller.describeCurrentScene();

    if (!mounted) return;
    final geminiState = controller.geminiState;
    setState(() {
      _isTestingGemini = false;
      if (geminiState.error != null) {
        _statusMessage = geminiState.error;
        _statusIsError = true;
      } else {
        _statusMessage =
            geminiState.lastDescription ?? 'Gemini Room AI test completed.';
        _statusIsError = false;
      }
    });
  }

  Future<void> _saveProfile() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    final controller = context.read<PerceptionController>();
    final double safeCaution = _cautionThresholdCm <= _dangerThresholdCm
        ? (_dangerThresholdCm + 10.0).clamp(25.0, 250.0)
        : _cautionThresholdCm;

    await controller.updateProfile(
      activeProfile: _selectedProfile,
      dangerThresholdCm: _dangerThresholdCm,
      cautionThresholdCm: safeCaution,
      hapticsEnabled: _hapticsEnabled,
      ttsEnabled: _ttsEnabled,
      ttsSpeechRate: _ttsSpeechRate,
      caregiverPhone: _phoneController.text.trim(),
      geminiApiKey: _apiKeyController.text.trim(),
      hasCompletedSetup: true,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Semantics(
          liveRegion: true,
          child: Text(
            _isDeafBlind
                ? 'Profile saved: Deaf-Blind Mode (100% silent haptics)'
                : 'Profile saved: Navigation Mode',
          ),
        ),
        backgroundColor: AppTheme.alertSafe.withValues(alpha: 0.9),
        behavior: SnackBarBehavior.floating,
      ),
    );
    Navigator.of(context).pop(true);
  }

  void _showPermissionHint(String permissionName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Semantics(
          liveRegion: true,
          child: Text(
            '$permissionName bridge will be wired in Step 4 (native Android services).',
          ),
        ),
        backgroundColor: AppTheme.surfaceLight,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();
    final bool hasKey = _apiKeyController.text.trim().isNotEmpty;

    return Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        leading: Semantics(
          button: true,
          label: 'Back to User Home',
          child: IconButton(
            constraints: const BoxConstraints(
              minWidth: AppTheme.minTouchTargetSize,
              minHeight: AppTheme.minTouchTargetSize,
            ),
            icon: const Icon(Icons.arrow_back_ios_new_rounded,
                color: Colors.white),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ),
        title: const Text('PROFILE & PREFERENCES'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Default Assistive Profile
              const Text(
                '1. DEFAULT ASSISTIVE PROFILE',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              _ProfileRadioTile(
                title: 'Navigation Mode (Haptics + Optional TTS)',
                subtitle: 'Obstacle & map turn vibration with spoken cues.',
                selected: _selectedProfile == AssistiveProfile.navigation,
                accentColor: AppTheme.primaryCyan,
                onTap: () => setState(
                  () => _selectedProfile = AssistiveProfile.navigation,
                ),
              ),
              const SizedBox(height: 10),
              _ProfileRadioTile(
                title: 'Deaf-Blind Mode (100% Silent Vibration Only)',
                subtitle:
                    'Disables all spoken TTS audio automatically and uses high-contrast cards + haptics.',
                selected: _selectedProfile == AssistiveProfile.deafBlind,
                accentColor: AppTheme.alertCaution,
                onTap: () => setState(
                  () => _selectedProfile = AssistiveProfile.deafBlind,
                ),
              ),

              if (_isDeafBlind) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.alertCaution.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.alertCaution.withValues(alpha: 0.7),
                      ),
                    ),
                    child: const Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.volume_off_rounded,
                            color: AppTheme.alertCaution, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Zero-Audio Guarantee Active: All TTS speech output is silenced in Deaf-Blind Mode.',
                            style: TextStyle(
                              color: AppTheme.alertCaution,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 24),

              // 2. Proximity & Feedback
              const Text(
                '2. PROXIMITY & FEEDBACK',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              Material(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.surfaceLight),
                  ),
                  child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _ThresholdSliderRow(
                      label: 'Danger Alert Threshold',
                      valueLabel: '${_dangerThresholdCm.round()} cm',
                      valueColor: AppTheme.alertDanger,
                      value: _dangerThresholdCm,
                      min: 15.0,
                      max: 150.0,
                      semanticLabel:
                          'Danger alert threshold, ${_dangerThresholdCm.round()} centimeters',
                      onChanged: (val) {
                        setState(() {
                          _dangerThresholdCm = val;
                          if (_cautionThresholdCm <= _dangerThresholdCm + 10) {
                            _cautionThresholdCm =
                                (_dangerThresholdCm + 10).clamp(25.0, 250.0);
                          }
                        });
                      },
                    ),
                    const Divider(color: Colors.white12, height: 24),
                    _ThresholdSliderRow(
                      label: 'Caution Alert Threshold',
                      valueLabel: '${_cautionThresholdCm.round()} cm',
                      valueColor: AppTheme.alertCaution,
                      value: _cautionThresholdCm,
                      min: (_dangerThresholdCm + 10.0).clamp(25.0, 240.0),
                      max: 250.0,
                      semanticLabel:
                          'Caution alert threshold, ${_cautionThresholdCm.round()} centimeters',
                      onChanged: (val) {
                        setState(() => _cautionThresholdCm = val);
                      },
                    ),
                    const Divider(color: Colors.white12, height: 24),
                    Semantics(
                      toggled: _hapticsEnabled,
                      label: 'Vibration feedback',
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Vibration Feedback',
                          style: AppTheme.accessibleTitleStyle,
                        ),
                        subtitle: const Text(
                          'Haptic pulses for obstacles, turns, and calls.',
                          style: TextStyle(color: Colors.white60, fontSize: 12),
                        ),
                        activeThumbColor: AppTheme.primaryCyan,
                        value: _hapticsEnabled,
                        onChanged: (val) =>
                            setState(() => _hapticsEnabled = val),
                      ),
                    ),
                    const Divider(color: Colors.white12, height: 12),
                    Semantics(
                      toggled: !_isDeafBlind && _ttsEnabled,
                      enabled: !_isDeafBlind,
                      label: 'Spoken voice guidance for navigation mode',
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          'Spoken Voice Guidance (Nav Mode)',
                          style: AppTheme.accessibleTitleStyle.copyWith(
                            color: _isDeafBlind ? Colors.white38 : Colors.white,
                          ),
                        ),
                        subtitle: Text(
                          _isDeafBlind
                              ? 'Automatically silenced in Deaf-Blind Mode.'
                              : 'Speaks Gemini room descriptions and optional cues.',
                          style: TextStyle(
                            color: _isDeafBlind
                                ? AppTheme.alertCaution
                                : Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                        activeThumbColor: AppTheme.primaryCyan,
                        value: _isDeafBlind ? false : _ttsEnabled,
                        onChanged: _isDeafBlind
                            ? null
                            : (val) => setState(() => _ttsEnabled = val),
                      ),
                    ),
                    const SizedBox(height: 8),
                    _ThresholdSliderRow(
                      label: 'Voice Speech Rate',
                      valueLabel: '${(_ttsSpeechRate * 2).toStringAsFixed(1)}x',
                      valueColor: _isDeafBlind || !_ttsEnabled
                          ? Colors.white38
                          : AppTheme.primaryCyan,
                      value: _ttsSpeechRate,
                      min: 0.25,
                      max: 1.50,
                      semanticLabel:
                          'Voice speech rate, ${(_ttsSpeechRate * 2).toStringAsFixed(1)} times',
                      onChanged: _isDeafBlind || !_ttsEnabled
                          ? null
                          : (val) => setState(() => _ttsSpeechRate = val),
                    ),
                  ],
                ),
                ),
              ),

              const SizedBox(height: 24),

              // 3. Call & Safety Contacts
              const Text(
                '3. CALL & SAFETY CONTACTS',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.surfaceLight),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Caregiver / SOS Phone Number',
                      style: AppTheme.accessibleTitleStyle,
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      textField: true,
                      label: 'Caregiver or SOS phone number',
                      child: TextField(
                        controller: _phoneController,
                        keyboardType: TextInputType.phone,
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: '+91 XXXXX XXXXX',
                          hintStyle: const TextStyle(color: Colors.white38),
                          prefixIcon: const Icon(
                            Icons.phone_rounded,
                            color: AppTheme.callAccent,
                          ),
                          filled: true,
                          fillColor: AppTheme.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: AppTheme.surfaceLight),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // 4. Gemini Room AI (#6)
              const Text(
                '4. GEMINI ROOM AI (#6)',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.surfaceLight),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Gemini API Key (Stored Locally Only)',
                      style: AppTheme.accessibleTitleStyle,
                    ),
                    const SizedBox(height: 8),
                    Semantics(
                      textField: true,
                      label: 'Gemini API key stored locally on device',
                      child: TextField(
                        controller: _apiKeyController,
                        obscureText: _obscureApiKey,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(color: Colors.white),
                        decoration: InputDecoration(
                          hintText: 'Enter Gemini API key',
                          hintStyle: const TextStyle(color: Colors.white38),
                          prefixIcon: const Icon(
                            Icons.auto_awesome_rounded,
                            color: AppTheme.primaryCyan,
                          ),
                          suffixIcon: Semantics(
                            button: true,
                            label: _obscureApiKey
                                ? 'Show Gemini API key'
                                : 'Hide Gemini API key',
                            child: IconButton(
                              constraints: const BoxConstraints(
                                minWidth: AppTheme.minTouchTargetSize,
                                minHeight: AppTheme.minTouchTargetSize,
                              ),
                              icon: Icon(
                                _obscureApiKey
                                    ? Icons.visibility_rounded
                                    : Icons.visibility_off_rounded,
                                color: Colors.white70,
                              ),
                              onPressed: () => setState(
                                () => _obscureApiKey = !_obscureApiKey,
                              ),
                            ),
                          ),
                          filled: true,
                          fillColor: AppTheme.background,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: AppTheme.surfaceLight),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            hasKey
                                ? 'Local key entered (saved to profile_config.json).'
                                : 'No API key set yet.',
                            style: TextStyle(
                              color:
                                  hasKey ? AppTheme.alertSafe : Colors.white60,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Semantics(
                          button: true,
                          label: 'Test Gemini Room AI hook',
                          child: OutlinedButton(
                            onPressed:
                                _isTestingGemini ? null : _testGeminiConnection,
                            style: AppTheme.secondaryActionButtonStyle(),
                            child: Text(_isTestingGemini ? 'Testing...' : 'Test'),
                          ),
                        ),
                      ],
                    ),
                    if (_statusMessage != null) ...[
                      const SizedBox(height: 10),
                      Semantics(
                        liveRegion: true,
                        child: Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: (_statusIsError
                                    ? AppTheme.alertDanger
                                    : AppTheme.primaryCyan)
                                .withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _statusIsError
                                  ? AppTheme.alertDanger
                                  : AppTheme.primaryCyan,
                            ),
                          ),
                          child: Text(
                            _statusMessage!,
                            style: TextStyle(
                              color: _statusIsError
                                  ? AppTheme.alertDanger
                                  : Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              const SizedBox(height: 24),

              // 5. Android Permissions
              const Text(
                '5. ANDROID PERMISSIONS',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              _PermissionStatusRow(
                icon: Icons.camera_alt_rounded,
                title: 'Camera Access',
                statusLabel: controller.cameraService.isInitialized
                    ? 'Granted'
                    : 'Check on Use',
                statusColor: controller.cameraService.isInitialized
                    ? AppTheme.alertSafe
                    : AppTheme.alertCaution,
                onTap: () => _showPermissionHint('Camera Access'),
              ),
              const SizedBox(height: 8),
              _PermissionStatusRow(
                icon: Icons.call_rounded,
                title: 'Phone State & Answer Calls',
                statusLabel:
                    controller.hasPhonePermission ? 'Granted' : 'Grant ->',
                statusColor: controller.hasPhonePermission
                    ? AppTheme.alertSafe
                    : AppTheme.callAccent,
                onTap: () => controller.requestPhonePermission(),
              ),
              const SizedBox(height: 8),
              _PermissionStatusRow(
                icon: Icons.navigation_rounded,
                title: 'Maps Notification Access',
                statusLabel:
                    controller.hasMapNavAccess ? 'Granted' : 'Grant ->',
                statusColor: controller.hasMapNavAccess
                    ? AppTheme.alertSafe
                    : AppTheme.alertCaution,
                onTap: () => controller.openMapNotificationSettings(),
              ),

              const SizedBox(height: 28),

              // Save Profile CTA
              Semantics(
                button: true,
                label: 'Save profile and preferences',
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _saveProfile,
                  style: AppTheme.primaryCtaButtonStyle(),
                  icon: const Icon(Icons.check_rounded, size: 24),
                  label: Text(_isSaving ? 'SAVING...' : 'SAVE PROFILE'),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileRadioTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool selected;
  final Color accentColor;
  final VoidCallback onTap;

  const _ProfileRadioTile({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.accentColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $subtitle',
      child: Material(
        color: selected ? AppTheme.surfaceLight : AppTheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 68),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected ? accentColor : Colors.white12,
                width: selected ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected ? accentColor : Colors.white38,
                  size: 26,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ThresholdSliderRow extends StatelessWidget {
  final String label;
  final String valueLabel;
  final Color valueColor;
  final double value;
  final double min;
  final double max;
  final String semanticLabel;
  final ValueChanged<double>? onChanged;

  const _ThresholdSliderRow({
    required this.label,
    required this.valueLabel,
    required this.valueColor,
    required this.value,
    required this.min,
    required this.max,
    required this.semanticLabel,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final double clampedValue = value.clamp(min, max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              label,
              style: TextStyle(
                color: onChanged == null ? Colors.white38 : Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              valueLabel,
              style: TextStyle(
                color: valueColor,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        Semantics(
          slider: true,
          label: semanticLabel,
          child: Slider(
            value: clampedValue,
            min: min,
            max: max,
            activeColor: valueColor,
            inactiveColor: Colors.white12,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _PermissionStatusRow extends StatelessWidget {
  final IconData icon;
  final String title;
  final String statusLabel;
  final Color statusColor;
  final VoidCallback onTap;

  const _PermissionStatusRow({
    required this.icon,
    required this.title,
    required this.statusLabel,
    required this.statusColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title, $statusLabel',
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppTheme.minTouchTargetSize + 8,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.surfaceLight),
            ),
            child: Row(
              children: [
                Icon(icon, color: Colors.white70, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(8),
                    border:
                        Border.all(color: statusColor.withValues(alpha: 0.6)),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
