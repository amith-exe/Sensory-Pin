import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../services/gemini_vision_service.dart';
import '../../services/profile_settings_service.dart';

/// Profile & Settings screen for managing the Gemini API key,
/// Navigation vs. Deaf-Blind output mode, and inactivity timeout.
class ProfileSettingsScreen extends StatefulWidget {
  const ProfileSettingsScreen({super.key});

  @override
  State<ProfileSettingsScreen> createState() => _ProfileSettingsScreenState();
}

class _ProfileSettingsScreenState extends State<ProfileSettingsScreen> {
  final TextEditingController _apiKeyController = TextEditingController();
  final GeminiVisionService _validator = GeminiVisionService();

  bool _obscureKey = true;
  bool _isValidating = false;
  ApiKeyValidationResult? _validationResult;

  @override
  void initState() {
    super.initState();
    final settings = context.read<ProfileSettingsService>();
    _apiKeyController.text = settings.apiKey;
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _validator.dispose();
    super.dispose();
  }

  Future<void> _saveAndValidate() async {
    final settings = context.read<ProfileSettingsService>();
    final key = _apiKeyController.text.trim();
    await settings.saveApiKey(key);

    setState(() {
      _isValidating = true;
      _validationResult = null;
    });

    final result = await _validator.validateApiKey(key);
    if (!mounted) return;
    setState(() {
      _isValidating = false;
      _validationResult = result;
    });
  }

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<ProfileSettingsService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'PROFILE & ASSISTANT SETTINGS',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'GEMINI 3.8 FLASH API KEY',
              style: TextStyle(
                color: Color(0xFF00E5FF),
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _apiKeyController,
              obscureText: _obscureKey,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                hintText: 'Paste your Gemini API key',
                hintStyle: const TextStyle(color: Colors.white38),
                filled: true,
                fillColor: const Color(0xFF131926),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Colors.white12),
                ),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                  icon: Icon(
                    _obscureKey ? Icons.visibility : Icons.visibility_off,
                    color: Colors.white54,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _isValidating ? null : _saveAndValidate,
                    icon: _isValidating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.verified_user_rounded, size: 18),
                    label: Text(
                      _isValidating ? 'VALIDATING...' : 'SAVE & VALIDATE KEY',
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF00E5FF),
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                IconButton(
                  tooltip: 'Clear saved key',
                  onPressed: () async {
                    _apiKeyController.clear();
                    await settings.clearApiKey();
                    if (!mounted) return;
                    setState(() => _validationResult = null);
                  },
                  icon: const Icon(Icons.delete_outline, color: Colors.white54),
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0xFF131926),
                    padding: const EdgeInsets.all(14),
                  ),
                ),
              ],
            ),
            if (_validationResult != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: (_validationResult!.isValid
                          ? const Color(0xFF00FF66)
                          : const Color(0xFFFF3366))
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _validationResult!.isValid
                        ? const Color(0xFF00FF66)
                        : const Color(0xFFFF3366),
                  ),
                ),
                child: Text(
                  _validationResult!.message,
                  style: TextStyle(
                    color: _validationResult!.isValid
                        ? const Color(0xFF00FF66)
                        : const Color(0xFFFF3366),
                    fontSize: 13,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 28),
            const Text(
              'ASSISTANT FEEDBACK MODE',
              style: TextStyle(
                color: Color(0xFF00E5FF),
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            for (final mode in AssistantFeedbackMode.values) ...[
              _buildModeTile(settings, mode),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 20),
            const Text(
              'INACTIVITY AUTO-TIMEOUT',
              style: TextStyle(
                color: Color(0xFF00E5FF),
                fontSize: 12,
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 10,
              children: [15, 30, 60, 0].map((seconds) {
                final selected = settings.inactivityTimeoutSeconds == seconds;
                final label = seconds == 0 ? 'Off' : '${seconds}s';
                return ChoiceChip(
                  label: Text(label),
                  selected: selected,
                  selectedColor: const Color(0xFF00E5FF),
                  labelStyle: TextStyle(
                    color: selected ? Colors.black : Colors.white70,
                    fontWeight: FontWeight.bold,
                  ),
                  backgroundColor: const Color(0xFF131926),
                  onSelected: (_) =>
                      settings.setInactivityTimeoutSeconds(seconds),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeTile(
    ProfileSettingsService settings,
    AssistantFeedbackMode mode,
  ) {
    final selected = settings.feedbackMode == mode;
    return GestureDetector(
      onTap: () => settings.setFeedbackMode(mode),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF1B2438) : const Color(0xFF131926),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? const Color(0xFF00E5FF) : Colors.white12,
            width: selected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Icon(
              mode == AssistantFeedbackMode.navigation
                  ? Icons.volume_up_rounded
                  : Icons.hearing_disabled_rounded,
              color: selected ? const Color(0xFF00E5FF) : Colors.white54,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    mode.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    mode.subtitle,
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked,
              color: selected ? const Color(0xFF00E5FF) : Colors.white30,
            ),
          ],
        ),
      ),
    );
  }
}
