import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/credentials_service.dart';
import '../../services/gemini_vision_service.dart';
import '../../services/sarvam_tts_service.dart';
import '../theme/app_theme.dart';

/// Centralized Developer Mode credentials & backend configuration screen (#27).
/// Manages Gemini Vision (#6), Sarvam AI TTS (#26), and Supabase client config (#16)
/// inside Android Keystore encrypted storage via [CredentialsService].
class DevApiKeysScreen extends StatefulWidget {
  final GeminiVisionService? geminiValidator;
  final SarvamTtsService? sarvamTester;

  const DevApiKeysScreen({
    super.key,
    this.geminiValidator,
    this.sarvamTester,
  });

  @override
  State<DevApiKeysScreen> createState() => _DevApiKeysScreenState();
}

class _DevApiKeysScreenState extends State<DevApiKeysScreen> {
  late final TextEditingController _geminiController;
  late final TextEditingController _sarvamController;
  late final TextEditingController _supabaseUrlController;
  late final TextEditingController _supabaseAnonController;

  late final GeminiVisionService _gemini;
  late final SarvamTtsService _sarvam;

  late String _selectedLanguage;
  late bool _cloudSyncEnabled;

  bool _obscureGemini = true;
  bool _obscureSarvam = true;
  bool _obscureAnon = true;

  bool _validatingGemini = false;
  ApiKeyValidationResult? _geminiResult;

  bool _testingSarvam = false;
  SarvamTestResult? _sarvamResult;

  String? _supabaseError;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final creds = context.read<CredentialsService>();
    _geminiController = TextEditingController(text: creds.storedGeminiApiKey);
    _sarvamController = TextEditingController(text: creds.storedSarvamApiKey);
    _supabaseUrlController =
        TextEditingController(text: creds.storedSupabaseUrl);
    _supabaseAnonController =
        TextEditingController(text: creds.storedSupabaseAnonKey);
    _selectedLanguage = creds.sarvamLanguageCode;
    _cloudSyncEnabled = creds.supabaseCloudEnabled;

    _gemini = widget.geminiValidator ?? GeminiVisionService();
    _sarvam = widget.sarvamTester ?? SarvamTtsService();
  }

  @override
  void dispose() {
    _geminiController.dispose();
    _sarvamController.dispose();
    _supabaseUrlController.dispose();
    _supabaseAnonController.dispose();
    if (widget.geminiValidator == null) _gemini.dispose();
    if (widget.sarvamTester == null) _sarvam.dispose();
    super.dispose();
  }

  Future<void> _validateGemini() async {
    final key = _geminiController.text.trim();
    setState(() {
      _validatingGemini = true;
      _geminiResult = null;
    });
    final result = await _gemini.validateApiKey(key);
    if (!mounted) return;
    setState(() {
      _validatingGemini = false;
      _geminiResult = result;
    });
  }

  Future<void> _testSarvam() async {
    final key = _sarvamController.text.trim();
    setState(() {
      _testingSarvam = true;
      _sarvamResult = null;
    });
    final result = await _sarvam.validateAndTest(
      apiKey: key,
      languageCode: _selectedLanguage,
    );
    if (!mounted) return;
    setState(() {
      _testingSarvam = false;
      _sarvamResult = result;
    });
  }

  Future<void> _saveAll() async {
    final creds = context.read<CredentialsService>();
    final url = _supabaseUrlController.text.trim();
    final anon = _supabaseAnonController.text.trim();

    if (!CredentialsService.isValidSupabaseUrl(url)) {
      setState(() {
        _supabaseError = 'Enter a valid https:// Supabase project URL.';
      });
      return;
    }
    if (CredentialsService.looksLikeServiceRoleKey(anon)) {
      setState(() {
        _supabaseError =
            'Refused: never enter a Supabase service_role or secret key. Use the public anon key only.';
      });
      return;
    }

    setState(() {
      _supabaseError = null;
      _isSaving = true;
    });

    try {
      await creds.saveCredentials(
        geminiApiKey: _geminiController.text.trim(),
        sarvamApiKey: _sarvamController.text.trim(),
        sarvamLanguageCode: _selectedLanguage,
        supabaseUrl: url,
        supabaseAnonKey: anon,
        supabaseCloudEnabled: _cloudSyncEnabled,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Credentials saved to encrypted device storage.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _supabaseError = e.toString());
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmClearAll() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear all saved keys?'),
        content: const Text(
          'Removes Gemini, Sarvam AI, and Supabase configuration from this device. App falls back to offline TTS and local mock storage.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.alertDanger,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Clear All'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    await context.read<CredentialsService>().clearAllCredentials();
    if (!mounted) return;
    _geminiController.clear();
    _sarvamController.clear();
    _supabaseUrlController.clear();
    _supabaseAnonController.clear();
    setState(() {
      _selectedLanguage = CredentialsService.defaultSarvamLanguage;
      _cloudSyncEnabled = false;
      _geminiResult = null;
      _sarvamResult = null;
      _supabaseError = null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('All stored keys cleared.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final creds = context.watch<CredentialsService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('API Keys & Services'),
        actions: [
          IconButton(
            tooltip: 'Clear all saved keys',
            icon: const Icon(
              Icons.delete_sweep_rounded,
              color: AppTheme.alertDanger,
            ),
            onPressed: _confirmClearAll,
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Security & Status Overview Banner
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.borderSubtle),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppTheme.iconBadge(
                          Icons.key_rounded,
                          color: AppTheme.primary,
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Encrypted Device Vault',
                                style: AppTheme.accessibleTitleStyle,
                              ),
                              SizedBox(height: 2),
                              Text(
                                'Stored via Android Keystore. Never committed to code.',
                                style: AppTheme.captionStyle,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _ReadinessPill(
                          label: creds.hasGeminiKey
                              ? (creds.isGeminiFromEnv
                                  ? 'Gemini: Env'
                                  : 'Gemini: Set')
                              : 'Gemini: Missing',
                          active: creds.hasGeminiKey,
                        ),
                        _ReadinessPill(
                          label: creds.hasSarvamKey
                              ? (creds.isSarvamFromEnv
                                  ? 'Sarvam: Env'
                                  : 'Sarvam: Set')
                              : 'Sarvam: Offline TTS',
                          active: creds.hasSarvamKey,
                        ),
                        _ReadinessPill(
                          label: creds.supabaseCloudEnabled &&
                                  creds.hasSupabaseConfig
                              ? 'Supabase: Cloud Ready'
                              : 'Supabase: Local Mock',
                          active: creds.hasSupabaseConfig,
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 18),

              // 1. Gemini Vision Card
              _ServiceCard(
                icon: Icons.center_focus_strong_rounded,
                accentColor: AppTheme.primary,
                title: 'Gemini Vision',
                subtitle: 'Model: gemini-2.5-flash · Scene & room description',
                children: [
                  Semantics(
                    textField: true,
                    label: 'Gemini API key',
                    child: TextField(
                      controller: _geminiController,
                      obscureText: _obscureGemini,
                      style: const TextStyle(color: AppTheme.textPrimary),
                      decoration: AppTheme.inputDecoration(
                        labelText: 'API Key',
                        hintText: 'Paste Google AI Studio key',
                        prefixIcon: const Icon(
                          Icons.vpn_key_rounded,
                          color: AppTheme.textSecondary,
                          size: 18,
                        ),
                        suffixIcon: IconButton(
                          tooltip: _obscureGemini ? 'Show key' : 'Hide key',
                          icon: Icon(
                            _obscureGemini
                                ? Icons.visibility_rounded
                                : Icons.visibility_off_rounded,
                            color: AppTheme.textSecondary,
                          ),
                          onPressed: () =>
                              setState(() => _obscureGemini = !_obscureGemini),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: _validatingGemini ? null : _validateGemini,
                      icon: _validatingGemini
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.verified_user_rounded, size: 16),
                      label: Text(
                        _validatingGemini ? 'Validating...' : 'Validate Key',
                      ),
                    ),
                  ),
                  if (_geminiResult != null) ...[
                    const SizedBox(height: 10),
                    _InlineFeedback(
                      message: _geminiResult!.message,
                      isSuccess: _geminiResult!.isValid,
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 16),

              // 2. Sarvam AI TTS Card
              _ServiceCard(
                icon: Icons.record_voice_over_rounded,
                accentColor: AppTheme.accent,
                title: 'Sarvam AI Voice',
                subtitle: 'Bulbul v2 TTS with automatic offline fallback',
                children: [
                  Semantics(
                    textField: true,
                    label: 'Sarvam AI API key',
                    child: TextField(
                      controller: _sarvamController,
                      obscureText: _obscureSarvam,
                      style: const TextStyle(color: AppTheme.textPrimary),
                      decoration: AppTheme.inputDecoration(
                        labelText: 'API Subscription Key',
                        hintText: 'Paste Sarvam AI subscription key',
                        prefixIcon: const Icon(
                          Icons.vpn_key_rounded,
                          color: AppTheme.textSecondary,
                          size: 18,
                        ),
                        suffixIcon: IconButton(
                          tooltip: _obscureSarvam ? 'Show key' : 'Hide key',
                          icon: Icon(
                            _obscureSarvam
                                ? Icons.visibility_rounded
                                : Icons.visibility_off_rounded,
                            color: AppTheme.textSecondary,
                          ),
                          onPressed: () =>
                              setState(() => _obscureSarvam = !_obscureSarvam),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _selectedLanguage,
                    dropdownColor: AppTheme.surfaceLight,
                    style: const TextStyle(color: AppTheme.textPrimary),
                    decoration: AppTheme.inputDecoration(
                      labelText: 'Voice Language',
                      prefixIcon: const Icon(
                        Icons.translate_rounded,
                        color: AppTheme.textSecondary,
                        size: 18,
                      ),
                    ),
                    items: CredentialsService.supportedSarvamLanguages.entries
                        .map(
                          (entry) => DropdownMenuItem<String>(
                            value: entry.key,
                            child: Text('${entry.value} (${entry.key})'),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) setState(() => _selectedLanguage = val);
                    },
                  ),
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton.icon(
                      onPressed: _testingSarvam ? null : _testSarvam,
                      icon: _testingSarvam
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.volume_up_rounded, size: 16),
                      label: Text(_testingSarvam ? 'Testing...' : 'Test Voice'),
                    ),
                  ),
                  if (_sarvamResult != null) ...[
                    const SizedBox(height: 10),
                    _InlineFeedback(
                      message: _sarvamResult!.message,
                      isSuccess: _sarvamResult!.isValid,
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 16),

              // 3. Supabase Backend Card (Local-First)
              _ServiceCard(
                icon: Icons.cloud_sync_rounded,
                accentColor: AppTheme.alertSafe,
                title: 'Supabase Backend',
                subtitle: 'Local-first mock until cloud sync is enabled',
                children: [
                  TextField(
                    controller: _supabaseUrlController,
                    keyboardType: TextInputType.url,
                    style: const TextStyle(color: AppTheme.textPrimary),
                    decoration: AppTheme.inputDecoration(
                      labelText: 'Project URL',
                      hintText: 'https://your-project.supabase.co',
                      prefixIcon: const Icon(
                        Icons.link_rounded,
                        color: AppTheme.textSecondary,
                        size: 18,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _supabaseAnonController,
                    obscureText: _obscureAnon,
                    style: const TextStyle(color: AppTheme.textPrimary),
                    decoration: AppTheme.inputDecoration(
                      labelText: 'Public Anon Key (Never service_role)',
                      hintText: 'Paste publishable / anon key',
                      prefixIcon: const Icon(
                        Icons.shield_rounded,
                        color: AppTheme.textSecondary,
                        size: 18,
                      ),
                      suffixIcon: IconButton(
                        tooltip: _obscureAnon ? 'Show key' : 'Hide key',
                        icon: Icon(
                          _obscureAnon
                              ? Icons.visibility_rounded
                              : Icons.visibility_off_rounded,
                          color: AppTheme.textSecondary,
                        ),
                        onPressed: () =>
                            setState(() => _obscureAnon = !_obscureAnon),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Enable Cloud Sync',
                      style: TextStyle(
                        color: AppTheme.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: const Text(
                      'Leave off during local-first development and testing.',
                      style: AppTheme.captionStyle,
                    ),
                    value: _cloudSyncEnabled,
                    onChanged: (v) => setState(() => _cloudSyncEnabled = v),
                  ),
                  if (_supabaseError != null) ...[
                    const SizedBox(height: 8),
                    _InlineFeedback(
                      message: _supabaseError!,
                      isSuccess: false,
                    ),
                  ],
                ],
              ),

              const SizedBox(height: 22),

              Semantics(
                button: true,
                label: 'Save all API keys and service settings',
                child: ElevatedButton.icon(
                  onPressed: _isSaving ? null : _saveAll,
                  style: AppTheme.primaryCtaButtonStyle(),
                  icon: const Icon(Icons.save_rounded, size: 20),
                  label: Text(_isSaving ? 'Saving...' : 'Save All Credentials'),
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  final IconData icon;
  final Color accentColor;
  final String title;
  final String subtitle;
  final List<Widget> children;

  const _ServiceCard({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppTheme.borderSubtle),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AppTheme.iconBadge(icon, color: accentColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: AppTheme.accessibleTitleStyle),
                      const SizedBox(height: 2),
                      Text(subtitle, style: AppTheme.captionStyle),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _ReadinessPill extends StatelessWidget {
  final String label;
  final bool active;

  const _ReadinessPill({required this.label, required this.active});

  @override
  Widget build(BuildContext context) {
    final color = active ? AppTheme.alertSafe : AppTheme.alertCaution;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _InlineFeedback extends StatelessWidget {
  final String message;
  final bool isSuccess;

  const _InlineFeedback({required this.message, required this.isSuccess});

  @override
  Widget build(BuildContext context) {
    final color = isSuccess ? AppTheme.alertSafe : AppTheme.alertDanger;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          Icon(
            isSuccess ? Icons.check_circle_rounded : Icons.error_outline_rounded,
            color: color,
            size: 16,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: color, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
