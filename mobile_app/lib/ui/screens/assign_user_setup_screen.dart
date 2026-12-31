import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../controllers/perception_controller.dart';
import '../../models/app_config.dart';
import '../theme/app_theme.dart';
import 'caretaker_dashboard_screen.dart';

class AssignUserSetupScreen extends StatefulWidget {
  final bool isEditing;
  const AssignUserSetupScreen({super.key, this.isEditing = false});

  @override
  State<AssignUserSetupScreen> createState() => _AssignUserSetupScreenState();
}

class _AssignUserSetupScreenState extends State<AssignUserSetupScreen> {
  late final TextEditingController _caretakerEmail;
  late final TextEditingController _userEmail;
  late final TextEditingController _wearerName;
  late final TextEditingController _phone;
  late final TextEditingController _pin;
  int _step = 0;
  DisabilityType? _pressedType;
  DisabilityType _disability = DisabilityType.blindLowVision;
  AlertPreset _alertPreset = AlertPreset.balanced;
  double _vibrationStrength = 1;
  bool _voiceGuidance = true;
  bool _visualAlerts = true;
  bool _vibrationAlerts = true;
  double _speechSpeed = 0.5;
  bool _isSaving = false;
  bool _hasExistingHashedPin = false;
  String _existingStoredPin = '';
  String? _error;
  AuthProviderType _authProvider = AuthProviderType.manual;

  bool get _isBlind => _disability == DisabilityType.blindLowVision;
  bool get _isDeafBlind => _disability == DisabilityType.deafBlind;
  bool get _isHardOfHearing => _disability == DisabilityType.hardOfHearingDeaf;
  AssistiveProfile get _assistiveProfile =>
      _isDeafBlind ? AssistiveProfile.deafBlind : AssistiveProfile.navigation;

  @override
  void initState() {
    super.initState();
    final p = context.read<PerceptionController>().profile;
    _caretakerEmail = TextEditingController(text: p.caretakerEmail);
    _userEmail = TextEditingController(text: p.userEmail);
    _wearerName = TextEditingController(text: p.wearerName);
    _phone = TextEditingController(
      text: p.emergencyPhone.isEmpty ? p.caregiverPhone : p.emergencyPhone,
    );
    final storedPin = p.lockPin.isEmpty ? p.caretakerPin : p.lockPin;
    _existingStoredPin = storedPin;
    _hasExistingHashedPin = storedPin.startsWith('sha256:');
    _pin = TextEditingController(
      text: _hasExistingHashedPin ? '' : storedPin,
    );
    _authProvider = p.authProvider;
    _disability = p.isDeafBlind ? DisabilityType.deafBlind : p.disabilityType;
    _alertPreset = p.alertPreset;
    _vibrationStrength = p.vibrationStrength;
    _voiceGuidance = p.voiceGuidanceEnabled;
    _visualAlerts = p.visualAlertsEnabled;
    _vibrationAlerts = p.hapticsEnabled;
    _speechSpeed = p.speechSpeed.clamp(0.25, 1.5);
  }

  @override
  void dispose() {
    _caretakerEmail.dispose();
    _userEmail.dispose();
    _wearerName.dispose();
    _phone.dispose();
    _pin.dispose();
    super.dispose();
  }

  Future<void> _pickGoogleAccount() async {
    final result = await context
        .read<PerceptionController>()
        .signInWithGoogle();
    if (!mounted) return;
    if (result.success && result.email != null) {
      setState(() {
        _caretakerEmail.text = result.email!;
        _authProvider = AuthProviderType.google;
        _error = null;
      });
    } else if (result.errorMessage != null) {
      setState(() => _error = result.errorMessage);
    }
  }

  void _next() {
    if (_step == 0) {
      final c = _caretakerEmail.text.trim();
      final u = _userEmail.text.trim();
      if (!c.contains('@') ||
          !c.contains('.') ||
          !u.contains('@') ||
          !u.contains('.') ||
          _wearerName.text.trim().isEmpty) {
        setState(
          () => _error = 'Enter valid email addresses and the user’s name.',
        );
        return;
      }
    }
    setState(() {
      _error = null;
      if (_step < 2) _step++;
    });
  }

  Future<void> _save() async {
    final pin = _pin.text.trim();
    final keepExistingPin = pin.isEmpty && _hasExistingHashedPin;
    if (_phone.text.trim().isEmpty ||
        (!keepExistingPin && (pin.length != 4 || int.tryParse(pin) == null))) {
      setState(
        () => _error = 'Enter an emergency contact number and a 4-digit Settings Lock PIN.',
      );
      return;
    }
    setState(() {
      _error = null;
      _isSaving = true;
    });
    const dangerByPreset = {
      AlertPreset.close: 35.0,
      AlertPreset.balanced: 50.0,
      AlertPreset.wide: 75.0,
    };
    const cautionByPreset = {
      AlertPreset.close: 75.0,
      AlertPreset.balanced: 100.0,
      AlertPreset.wide: 150.0,
    };
    final c = context.read<PerceptionController>();
    await c.assignUserProfile(
      wearerName: _wearerName.text.trim(),
      userEmail: _userEmail.text.trim().toLowerCase(),
      caretakerEmail: _caretakerEmail.text.trim().toLowerCase(),
      authProvider: _authProvider,
      assistiveProfile: _assistiveProfile,
      disabilityType: _disability,
      alertPreset: _alertPreset,
      dangerThresholdCm: dangerByPreset[_alertPreset]!,
      cautionThresholdCm: cautionByPreset[_alertPreset]!,
      caregiverPhone: _phone.text.trim(),
      caretakerPin: keepExistingPin ? _existingStoredPin : pin,
      hapticsEnabled: _isDeafBlind ? true : _vibrationAlerts,
      ttsEnabled: _isBlind && _voiceGuidance,
      ttsSpeechRate: _speechSpeed,
      vibrationStrength: _vibrationStrength,
      visualAlertsEnabled: _visualAlerts,
      activeRole: widget.isEditing ? c.activeRole : UserRole.caretaker,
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

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();
    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          leading: IconButton(
            constraints: const BoxConstraints(
              minWidth: AppTheme.minTouchTargetSize,
              minHeight: AppTheme.minTouchTargetSize,
            ),
            onPressed: () => _step > 0
                ? setState(() {
                    _step--;
                    _error = null;
                  })
                : Navigator.of(context).maybePop(),
            icon: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
            ),
          ),
          title: const Text('Set Up Wearer Profile'),
        ),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Step ${_step + 1} of 3',
                      style: const TextStyle(
                        color: AppTheme.primaryCyan,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: (_step + 1) / 3,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(8),
                      color: AppTheme.primaryCyan,
                      backgroundColor: AppTheme.surfaceLight,
                    ),
                  ],
                ),
              ),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    child: KeyedSubtree(
                      key: ValueKey<int>(_step),
                      child: _stepContent(controller),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _stepContent(PerceptionController controller) {
    if (_step == 0) return _accountStep();
    if (_step == 1) return _disabilityStep();
    return _preferencesStep(controller);
  }

  Widget _accountStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Account and wearer details',
        style: AppTheme.sectionHeaderStyle,
      ),
      const SizedBox(height: 14),
      OutlinedButton.icon(
        onPressed: _pickGoogleAccount,
        icon: const Icon(Icons.account_circle_rounded),
        label: const Text('Continue with Google'),
      ),
      const SizedBox(height: 12),
      _textField(
        _caretakerEmail,
        'Caretaker Email',
        TextInputType.emailAddress,
        onChanged: (_) => _authProvider = AuthProviderType.manual,
      ),
      const SizedBox(height: 10),
      _textField(_userEmail, 'User Email', TextInputType.emailAddress),
      const SizedBox(height: 10),
      _textField(_wearerName, "User's Name", TextInputType.name),
      _errorWidget(),
      const SizedBox(height: 20),
      _actionButton('Continue', _next),
    ],
  );

  Widget _disabilityStep() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text(
        'Select disability profile',
        style: AppTheme.sectionHeaderStyle,
      ),
      const SizedBox(height: 12),
      _disabilityCard(
        DisabilityType.blindLowVision,
        'Blind / Low Vision',
        Icons.visibility_off_rounded,
        'Voice guidance and distance alerts',
      ),
      const SizedBox(height: 10),
      _disabilityCard(
        DisabilityType.deafBlind,
        'Deaf-Blind',
        Icons.pan_tool_alt_rounded,
        'Silent haptic alerts and high-contrast visuals',
      ),
      const SizedBox(height: 10),
      _disabilityCard(
        DisabilityType.hardOfHearingDeaf,
        'Hard of Hearing / Deaf',
        Icons.hearing_disabled_rounded,
        'Visual and vibration alerts',
      ),
      const SizedBox(height: 12),
      Builder(
        builder: (context) {
          final preset = AssistiveProfilePreset.forDisability(_disability);
          final bannerColor =
              _isDeafBlind ? AppTheme.alertCaution : AppTheme.primary;
          return Semantics(
            liveRegion: true,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: bannerColor.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: bannerColor.withValues(alpha: 0.35)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _isDeafBlind
                        ? Icons.hearing_disabled_rounded
                        : Icons.tune_rounded,
                    color: bannerColor,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      preset.summary,
                      style: TextStyle(color: bannerColor, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      if (_isDeafBlind) ...[
        const SizedBox(height: 8),
        const Text(
          'Zero-Audio Guarantee: voice and speech controls are disabled.',
          style: TextStyle(color: AppTheme.alertCaution, fontSize: 12),
        ),
      ],
      _errorWidget(),
      const SizedBox(height: 20),
      _actionButton('Continue', _next),
    ],
  );

  Widget _preferencesStep(PerceptionController controller) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const Text('Alerts and setup', style: AppTheme.sectionHeaderStyle),
      const SizedBox(height: 12),
      if (!_isHardOfHearing)
        _choiceGroup<AlertPreset>(
          'Alert Distance',
          AlertPreset.values,
          _alertPreset,
          (v) => setState(() => _alertPreset = v),
          (v) => v.name[0].toUpperCase() + v.name.substring(1),
        ),
      if (_isBlind) ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Spoken Voice Guidance'),
          value: _voiceGuidance,
          onChanged: (v) => setState(() => _voiceGuidance = v),
        ),
        if (_voiceGuidance)
          _choiceGroup<double>(
            'Speech Speed',
            const [0.5, 0.75, 1.0, 1.25],
            _speechSpeed,
            (v) => setState(() => _speechSpeed = v),
            (v) => '${v}x',
          ),
      ] else if (_isDeafBlind) ...[
        _choiceGroup<double>(
          'Vibration Strength',
          const [0.5, 1.0],
          _vibrationStrength,
          (v) => setState(() => _vibrationStrength = v),
          (v) => v < 1 ? 'Gentle' : 'Strong',
        ),
      ] else ...[
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Visual Alerts'),
          value: _visualAlerts,
          onChanged: (v) => setState(() => _visualAlerts = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Vibration Alerts'),
          value: _vibrationAlerts,
          onChanged: (v) => setState(() => _vibrationAlerts = v),
        ),
      ],
      const SizedBox(height: 8),
      _textField(_phone, 'Emergency Contact Number', TextInputType.phone),
      const SizedBox(height: 10),
      _textField(
        _pin,
        _hasExistingHashedPin
            ? 'New 4-Digit PIN (optional)'
            : '4-Digit Settings Lock PIN',
        TextInputType.number,
        obscure: true,
        formatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
      ),
      Padding(
        padding: const EdgeInsets.only(top: 5, bottom: 12),
        child: Text(
          _hasExistingHashedPin
              ? 'PIN saved securely — enter 4 digits only if you want to change it.'
              : 'Hold the wearer device control for 3 seconds, then enter this PIN to edit settings.',
          style: AppTheme.captionStyle,
        ),
      ),
      _PermissionTile(
        title: 'Camera',
        status: controller.cameraService.isInitialized
            ? 'Granted'
            : 'Check on use',
        onTap: () => _permissionHint('Camera'),
      ),
      const SizedBox(height: 8),
      _PermissionTile(
        title: 'Phone Calls',
        status: controller.hasPhonePermission ? 'Granted' : 'Grant access',
        onTap: () => controller.requestPhonePermission(),
      ),
      const SizedBox(height: 8),
      _PermissionTile(
        title: 'Navigation',
        status: controller.hasMapNavAccess ? 'Granted' : 'Grant access',
        onTap: controller.openMapNotificationSettings,
      ),
      _errorWidget(),
      const SizedBox(height: 18),
      _actionButton(
        _isSaving ? 'Saving…' : 'Save & Finish Setup',
        _isSaving ? () {} : _save,
      ),
    ],
  );

  Widget _textField(
    TextEditingController c,
    String label,
    TextInputType type, {
    ValueChanged<String>? onChanged,
    bool obscure = false,
    List<TextInputFormatter>? formatters,
  }) => TextField(
    controller: c,
    keyboardType: type,
    onChanged: onChanged,
    obscureText: obscure,
    inputFormatters: formatters,
    autocorrect: false,
    style: const TextStyle(color: Colors.white),
    decoration: InputDecoration(
      labelText: label,
      filled: true,
      fillColor: AppTheme.surface,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    ),
  );

  Widget _disabilityCard(
    DisabilityType type,
    String title,
    IconData icon,
    String subtitle,
  ) {
    final selected = _disability == type;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title. $subtitle',
      child: AnimatedScale(
        scale: _pressedType == type ? 0.985 : 1,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 110),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: selected ? AppTheme.surfaceLight : AppTheme.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppTheme.primaryCyan : AppTheme.surfaceLight,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onHighlightChanged: (pressed) =>
                setState(() => _pressedType = pressed ? type : null),
            onTap: () => setState(() => _disability = type),
            child: ListTile(
              leading: Icon(
                icon,
                color: selected ? AppTheme.primaryCyan : Colors.white70,
              ),
              title: Text(title),
              subtitle: Text(subtitle),
              trailing: selected
                  ? const Icon(Icons.check_circle, color: AppTheme.primaryCyan)
                  : null,
            ),
          ),
        ),
      ),
    );
  }

  Widget _choiceGroup<T>(
    String title,
    List<T> values,
    T selected,
    ValueChanged<T> onSelect,
    String Function(T) label,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: AppTheme.accessibleTitleStyle),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: values
            .map(
              (v) => ChoiceChip(
                label: Text(label(v)),
                selected: v == selected,
                onSelected: (_) => onSelect(v),
              ),
            )
            .toList(),
      ),
      const SizedBox(height: 14),
    ],
  );

  Widget _errorWidget() => _error == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              style: const TextStyle(color: AppTheme.alertDanger),
            ),
          ),
        );
  Widget _actionButton(String label, VoidCallback action) => ElevatedButton(
    onPressed: action,
    style: AppTheme.primaryCtaButtonStyle(),
    child: Text(label),
  );
  void _permissionHint(String permission) => ScaffoldMessenger.of(context)
      .showSnackBar(
        SnackBar(
          content: Text('Review $permission access in Android settings.'),
        ),
      );
}

class _PermissionTile extends StatelessWidget {
  final String title;
  final String status;
  final VoidCallback onTap;
  const _PermissionTile({
    required this.title,
    required this.status,
    required this.onTap,
  });
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: '$title, $status',
    child: Card(
      color: AppTheme.surface,
      child: ListTile(
        title: Text(title),
        trailing: Text(
          status,
          style: const TextStyle(color: AppTheme.primaryCyan),
        ),
        onTap: onTap,
      ),
    ),
  );
}
