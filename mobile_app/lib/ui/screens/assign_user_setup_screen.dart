import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';
import 'caretaker_dashboard_screen.dart';

/// Caretaker setup screen for configuring and assigning a wearer profile
/// (name, assistive mode, alert thresholds, emergency contact, and lock PIN).
class AssignUserSetupScreen extends StatefulWidget {
  final bool isEditing;

  const AssignUserSetupScreen({
    super.key,
    this.isEditing = false,
  });

  @override
  State<AssignUserSetupScreen> createState() => _AssignUserSetupScreenState();
}

class _AssignUserSetupScreenState extends State<AssignUserSetupScreen> {
  late final TextEditingController _caretakerEmailController;
  late final TextEditingController _userEmailController;
  late final TextEditingController _wearerNameController;
  late final TextEditingController _phoneController;
  late final TextEditingController _pinController;

  late AuthProviderType _authProvider;
  late AssistiveProfile _selectedProfile;
  late double _dangerThresholdCm;
  late double _cautionThresholdCm;
  late bool _hapticsEnabled;
  late bool _ttsEnabled;
  late double _ttsSpeechRate;

  bool _obscurePin = true;
  bool _isSaving = false;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final profile = context.read<PerceptionController>().profile;
    _caretakerEmailController =
        TextEditingController(text: profile.caretakerEmail);
    _userEmailController = TextEditingController(text: profile.userEmail);
    _wearerNameController = TextEditingController(text: profile.wearerName);
    _phoneController = TextEditingController(text: profile.caregiverPhone);
    _pinController = TextEditingController(text: profile.caretakerPin);

    _authProvider = profile.authProvider;
    _selectedProfile = profile.activeProfile;
    _dangerThresholdCm = profile.dangerThresholdCm.clamp(15.0, 150.0);
    _cautionThresholdCm = profile.cautionThresholdCm.clamp(
      _dangerThresholdCm + 10.0,
      250.0,
    );
    _hapticsEnabled = profile.hapticsEnabled;
    _ttsEnabled = profile.ttsEnabled;
    _ttsSpeechRate = profile.ttsSpeechRate.clamp(0.25, 1.50);
  }

  @override
  void dispose() {
    _caretakerEmailController.dispose();
    _userEmailController.dispose();
    _wearerNameController.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _pickGoogleAccount() async {
    final controller = context.read<PerceptionController>();
    final result = await controller.signInWithGoogle();
    if (!mounted) return;
    if (result.success && result.email != null) {
      setState(() {
        _caretakerEmailController.text = result.email!;
        _authProvider = AuthProviderType.google;
        _validationError = null;
      });
    } else if (result.errorMessage != null) {
      setState(() => _validationError = result.errorMessage);
    }
  }

  bool get _isDeafBlind => _selectedProfile == AssistiveProfile.deafBlind;

  Future<void> _saveAndAssign() async {
    final caretakerEmail = _caretakerEmailController.text.trim().toLowerCase();
    final userEmail = _userEmailController.text.trim().toLowerCase();
    final wearerName = _wearerNameController.text.trim();
    final pin = _pinController.text.trim();

    if (!caretakerEmail.contains('@') || !caretakerEmail.contains('.')) {
      setState(() => _validationError = 'Enter a valid Caretaker Email.');
      return;
    }
    if (!userEmail.contains('@') || !userEmail.contains('.')) {
      setState(() => _validationError = 'Enter a valid User Email.');
      return;
    }
    if (wearerName.isEmpty) {
      setState(() => _validationError = 'Please enter the wearer name.');
      return;
    }
    if (pin.length != 4 || int.tryParse(pin) == null) {
      setState(
        () => _validationError = 'Enter a valid 4-digit Settings Lock PIN.',
      );
      return;
    }

    setState(() {
      _validationError = null;
      _isSaving = true;
    });

    final controller = context.read<PerceptionController>();
    final double safeCaution = _cautionThresholdCm <= _dangerThresholdCm
        ? (_dangerThresholdCm + 10.0).clamp(25.0, 250.0)
        : _cautionThresholdCm;

    await controller.assignUserProfile(
      wearerName: wearerName,
      userEmail: userEmail,
      caretakerEmail: caretakerEmail,
      authProvider: _authProvider,
      assistiveProfile: _selectedProfile,
      dangerThresholdCm: _dangerThresholdCm,
      cautionThresholdCm: safeCaution,
      caregiverPhone: _phoneController.text.trim(),
      caretakerPin: pin,
      hapticsEnabled: _hapticsEnabled,
      ttsEnabled: _ttsEnabled,
      ttsSpeechRate: _ttsSpeechRate,
    );

    if (!mounted) return;
    setState(() => _isSaving = false);

    if (widget.isEditing && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    } else {
      Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const CaretakerDashboardScreen()),
      );
    }
  }

  void _showPermissionHint(String permissionName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Semantics(
          liveRegion: true,
          child: Text(
            'Review $permissionName access in Android settings.',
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

    return PopScope(
      canPop: true,
      child: Scaffold(
      backgroundColor: AppTheme.background,
      appBar: AppBar(
        leading: Navigator.of(context).canPop()
            ? Semantics(
                button: true,
                label: 'Back',
                child: IconButton(
                  constraints: const BoxConstraints(
                    minWidth: AppTheme.minTouchTargetSize,
                    minHeight: AppTheme.minTouchTargetSize,
                  ),
                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                  ),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              )
            : null,
        title: const Text('Set Up Wearer Profile'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Account Link & Wearer Identity
              const Text(
                '1. ACCOUNT LINK & WEARER',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              Semantics(
                button: true,
                label: 'Use Google Account for Caretaker Email',
                child: OutlinedButton.icon(
                  onPressed: _pickGoogleAccount,
                  style: AppTheme.secondaryActionButtonStyle(
                    borderColor: Colors.white30,
                    foregroundColor: Colors.white,
                  ),
                  icon: const Icon(
                    Icons.account_circle_rounded,
                    color: AppTheme.primaryCyan,
                  ),
                  label: const Text('Continue with Google'),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _caretakerEmailController,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                style: const TextStyle(color: Colors.white),
                onChanged: (_) => _authProvider = AuthProviderType.manual,
                decoration: InputDecoration(
                  labelText: 'Caretaker Email',
                  labelStyle: const TextStyle(color: Colors.white70),
                  hintText: 'caretaker@gmail.com',
                  hintStyle: const TextStyle(color: Colors.white38),
                  prefixIcon: const Icon(
                    Icons.admin_panel_settings_rounded,
                    color: AppTheme.primaryCyan,
                  ),
                  filled: true,
                  fillColor: AppTheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppTheme.surfaceLight),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _userEmailController,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'User Email',
                  labelStyle: const TextStyle(color: Colors.white70),
                  hintText: 'user@gmail.com',
                  hintStyle: const TextStyle(color: Colors.white38),
                  prefixIcon: const Icon(
                    Icons.mail_rounded,
                    color: AppTheme.accentNeon,
                  ),
                  filled: true,
                  fillColor: AppTheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppTheme.surfaceLight),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _wearerNameController,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: "User's Name",
                  labelStyle: const TextStyle(color: Colors.white70),
                  hintText: 'e.g. Ananya',
                  hintStyle: const TextStyle(color: Colors.white38),
                  prefixIcon: const Icon(
                    Icons.person_rounded,
                    color: AppTheme.primaryCyan,
                  ),
                  filled: true,
                  fillColor: AppTheme.surface,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: AppTheme.surfaceLight),
                  ),
                ),
              ),

              const SizedBox(height: 22),

              // 2. Assistive Mode
              const Text(
                '2. ASSIGNED ASSISTIVE PROFILE',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              _ModeChoiceCard(
                title: 'Navigation Mode',
                subtitle: 'Vibration + Map turns + Optional spoken TTS',
                accentColor: AppTheme.primaryCyan,
                selected: _selectedProfile == AssistiveProfile.navigation,
                onTap: () => setState(
                  () => _selectedProfile = AssistiveProfile.navigation,
                ),
              ),
              const SizedBox(height: 10),
              _ModeChoiceCard(
                title: 'Deaf-Blind Mode',
                subtitle: '100% silent haptics + high-contrast text cards',
                accentColor: AppTheme.alertCaution,
                selected: _selectedProfile == AssistiveProfile.deafBlind,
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
                      children: [
                        Icon(
                          Icons.volume_off_rounded,
                          color: AppTheme.alertCaution,
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Zero-Audio Guarantee: TTS speech is automatically disabled in Deaf-Blind Mode.',
                            style: TextStyle(
                              color: AppTheme.alertCaution,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 22),

              // 3. Proximity & Feedback
              const Text(
                '3. PROXIMITY & FEEDBACK',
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
                      _SetupSlider(
                        label: 'Danger Alert Threshold',
                        valueLabel: '${_dangerThresholdCm.round()} cm',
                        color: AppTheme.alertDanger,
                        value: _dangerThresholdCm,
                        min: 15.0,
                        max: 150.0,
                        onChanged: (v) {
                          setState(() {
                            _dangerThresholdCm = v;
                            if (_cautionThresholdCm <= _dangerThresholdCm + 10) {
                              _cautionThresholdCm =
                                  (_dangerThresholdCm + 10).clamp(25.0, 250.0);
                            }
                          });
                        },
                      ),
                      const Divider(color: Colors.white12, height: 22),
                      _SetupSlider(
                        label: 'Caution Alert Threshold',
                        valueLabel: '${_cautionThresholdCm.round()} cm',
                        color: AppTheme.alertCaution,
                        value: _cautionThresholdCm,
                        min: (_dangerThresholdCm + 10.0).clamp(25.0, 240.0),
                        max: 250.0,
                        onChanged: (v) =>
                            setState(() => _cautionThresholdCm = v),
                      ),
                      const Divider(color: Colors.white12, height: 18),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Vibration Feedback',
                          style: AppTheme.accessibleTitleStyle,
                        ),
                        activeThumbColor: AppTheme.primaryCyan,
                        value: _hapticsEnabled,
                        onChanged: (v) => setState(() => _hapticsEnabled = v),
                      ),
                      SwitchListTile(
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
                              : 'Speaks Gemini summaries and optional alerts.',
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
                            : (v) => setState(() => _ttsEnabled = v),
                      ),
                      _SetupSlider(
                        label: 'Voice Speech Rate',
                        valueLabel:
                            '${(_ttsSpeechRate * 2).toStringAsFixed(1)}x',
                        color: _isDeafBlind || !_ttsEnabled
                            ? Colors.white38
                            : AppTheme.primaryCyan,
                        value: _ttsSpeechRate,
                        min: 0.25,
                        max: 1.50,
                        onChanged: _isDeafBlind || !_ttsEnabled
                            ? null
                            : (v) => setState(() => _ttsSpeechRate = v),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: 22),

              // 4. Emergency contact
              const Text(
                '4. EMERGENCY CONTACT',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              Semantics(
                textField: true,
                label: 'Emergency caregiver phone number',
                child: TextField(
                  controller: _phoneController,
                  keyboardType: TextInputType.phone,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Emergency Contact Number',
                    labelStyle: const TextStyle(color: Colors.white70),
                    hintText: '+91 XXXXX XXXXX',
                    hintStyle: const TextStyle(color: Colors.white38),
                    prefixIcon: const Icon(
                      Icons.phone_rounded,
                      color: AppTheme.callAccent,
                    ),
                    filled: true,
                    fillColor: AppTheme.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppTheme.surfaceLight),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),

              // 5. Android Permissions
              const Text(
                '5. ANDROID PERMISSIONS',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 10),
              _PermissionTile(
                title: 'Camera Access',
                status: controller.cameraService.isInitialized
                    ? 'Granted'
                    : 'Check on Use',
                color: controller.cameraService.isInitialized
                    ? AppTheme.alertSafe
                    : AppTheme.alertCaution,
                onTap: () => _showPermissionHint('Camera Access'),
              ),
              const SizedBox(height: 8),
              _PermissionTile(
                title: 'Phone State & Answer Calls',
                status: controller.hasPhonePermission ? 'Granted' : 'Grant ->',
                color: controller.hasPhonePermission
                    ? AppTheme.alertSafe
                    : AppTheme.callAccent,
                onTap: () => controller.requestPhonePermission(),
              ),
              const SizedBox(height: 8),
              _PermissionTile(
                title: 'Maps Notification Access',
                status: controller.hasMapNavAccess ? 'Granted' : 'Grant ->',
                color: controller.hasMapNavAccess
                    ? AppTheme.alertSafe
                    : AppTheme.alertCaution,
                onTap: () => controller.openMapNotificationSettings(),
              ),

              const SizedBox(height: 22),

              // 6. Settings lock PIN
              const Text(
                '6. SETTINGS LOCK PIN',
                style: AppTheme.sectionHeaderStyle,
              ),
              const SizedBox(height: 8),
              const Text(
                'Required after a 3-second hold in User Accessibility Mode to edit settings or switch roles.',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
              const SizedBox(height: 10),
              Semantics(
                textField: true,
                label: 'Settings Lock PIN',
                child: TextField(
                  controller: _pinController,
                  obscureText: _obscurePin,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(4),
                  ],
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 8,
                  ),
                  decoration: InputDecoration(
                    hintText: '••••',
                    hintStyle: const TextStyle(
                      color: Colors.white38,
                      letterSpacing: 8,
                    ),
                    prefixIcon: const Icon(
                      Icons.lock_rounded,
                      color: AppTheme.alertCaution,
                    ),
                    suffixIcon: IconButton(
                      constraints: const BoxConstraints(
                        minWidth: AppTheme.minTouchTargetSize,
                        minHeight: AppTheme.minTouchTargetSize,
                      ),
                      icon: Icon(
                        _obscurePin
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        color: Colors.white70,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePin = !_obscurePin),
                    ),
                    filled: true,
                    fillColor: AppTheme.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppTheme.surfaceLight),
                    ),
                  ),
                ),
              ),

              if (_validationError != null) ...[
                const SizedBox(height: 14),
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.alertDanger.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.alertDanger),
                    ),
                    child: Text(
                      _validationError!,
                      style: const TextStyle(
                        color: AppTheme.alertDanger,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 26),

              Semantics(
                button: true,
                label: 'Save and assign user profile',
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _saveAndAssign,
                  style: AppTheme.primaryCtaButtonStyle(),
                  icon: const Icon(Icons.check_rounded, size: 24),
                  label: Text(
                    _isSaving ? 'SAVING...' : 'Save & Finish Setup',
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

class _ModeChoiceCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final Color accentColor;
  final bool selected;
  final VoidCallback onTap;

  const _ModeChoiceCard({
    required this.title,
    required this.subtitle,
    required this.accentColor,
    required this.selected,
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
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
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
                ),
                const SizedBox(width: 12),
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
                      Text(
                        subtitle,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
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

class _SetupSlider extends StatelessWidget {
  final String label;
  final String valueLabel;
  final Color color;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double>? onChanged;

  const _SetupSlider({
    required this.label,
    required this.valueLabel,
    required this.color,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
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
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          activeColor: color,
          inactiveColor: Colors.white12,
          onChanged: onChanged,
        ),
      ],
    );
  }
}

class _PermissionTile extends StatelessWidget {
  final String title;
  final String status;
  final Color color;
  final VoidCallback onTap;

  const _PermissionTile({
    required this.title,
    required this.status,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: '$title, $status',
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(
              minHeight: AppTheme.minTouchTargetSize + 4,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.surfaceLight),
            ),
            child: Row(
              children: [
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
                Text(
                  status,
                  style: TextStyle(
                    color: color,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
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
