import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../controllers/gemini_assistant_controller.dart';
import '../../controllers/perception_controller.dart';
import '../../services/profile_settings_service.dart';
import '../theme/app_theme.dart';
import 'profile_settings_screen.dart';

/// Dedicated Gemini Visual Assistant screen for voice Q&A and room description
/// using on-demand snapshots from the active PerceptionController source.
class GeminiAssistantScreen extends StatelessWidget {
  const GeminiAssistantScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider(
      create: (ctx) => GeminiAssistantController(
        perception: ctx.read<PerceptionController>(),
        settings: ctx.read<ProfileSettingsService>(),
      ),
      child: const _GeminiAssistantBody(),
    );
  }
}

class _GeminiAssistantBody extends StatelessWidget {
  const _GeminiAssistantBody();

  String _statusLabel(AssistantSessionState state) {
    return switch (state) {
      AssistantSessionState.idle => 'Ready',
      AssistantSessionState.listening => 'Listening',
      AssistantSessionState.capturing => 'Capturing',
      AssistantSessionState.analyzing => 'Analyzing',
      AssistantSessionState.speaking => 'Speaking',
      AssistantSessionState.timedOut => 'Timed Out',
      AssistantSessionState.error => 'Error',
    };
  }

  @override
  Widget build(BuildContext context) {
    final assistant = context.watch<GeminiAssistantController>();
    final settings = context.watch<ProfileSettingsService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Visual Assistant'),
        actions: [
          IconButton(
            tooltip: 'Assistant Settings',
            icon: const Icon(Icons.settings_rounded),
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => const ProfileSettingsScreen(),
                ),
              );
            },
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.primary.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(8),
                      border:
                          Border.all(color: AppTheme.primary.withValues(alpha: 0.4)),
                    ),
                    child: Text(
                      _statusLabel(assistant.state),
                      style: const TextStyle(
                        color: AppTheme.primary,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceLight,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.borderSubtle),
                    ),
                    child: Text(
                      settings.isDeafBlindMode ? 'Silent Mode' : 'Voice On',
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (assistant.remainingSeconds > 0)
                    Text(
                      'Auto-off: ${assistant.remainingSeconds}s',
                      style: const TextStyle(
                        color: AppTheme.textMuted,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Expanded(
                flex: 4,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.borderSubtle),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: assistant.lastSnapshotJpeg != null
                      ? Image.memory(
                          assistant.lastSnapshotJpeg!,
                          fit: BoxFit.contain,
                        )
                      : Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppTheme.iconBadge(
                                Icons.center_focus_strong_rounded,
                                color: AppTheme.textSecondary,
                                size: 52,
                                iconSize: 26,
                                radius: 14,
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'Tap Describe Room or Ask (Mic)\nto capture the current frame',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppTheme.textSecondary,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                flex: 3,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: assistant.errorMessage != null
                          ? AppTheme.alertDanger.withValues(alpha: 0.6)
                          : AppTheme.borderSubtle,
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (assistant.lastQuestion.isNotEmpty) ...[
                          Text(
                            'Q: ${assistant.lastQuestion}',
                            style: const TextStyle(
                              color: AppTheme.primary,
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        if (assistant.errorMessage != null)
                          Text(
                            assistant.errorMessage!,
                            style: const TextStyle(
                              color: AppTheme.alertDanger,
                              fontSize: 15,
                              height: 1.45,
                            ),
                          )
                        else if (assistant.responseText.isNotEmpty)
                          Text(
                            assistant.responseText,
                            style: const TextStyle(
                              color: AppTheme.textPrimary,
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                              height: 1.45,
                            ),
                          )
                        else
                          const Text(
                            'Ask about obstacles, doors, chairs, or objects in front of you.',
                            style: TextStyle(
                              color: AppTheme.textSecondary,
                              fontSize: 14,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Describe room with Gemini AI',
                      child: ElevatedButton.icon(
                        onPressed: assistant.isBusy
                            ? null
                            : () => assistant.describeRoom(),
                        icon: const Icon(
                          Icons.center_focus_strong_rounded,
                          size: 18,
                        ),
                        label: const Text('Describe Room'),
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Ask Gemini a question using microphone',
                      child: OutlinedButton.icon(
                        onPressed: assistant.isBusy
                            ? null
                            : () => assistant.startVoiceQuestion(),
                        icon: Icon(
                          assistant.state == AssistantSessionState.listening
                              ? Icons.hearing_rounded
                              : Icons.mic_rounded,
                          size: 20,
                        ),
                        label: Text(
                          assistant.state == AssistantSessionState.listening
                              ? 'Listening...'
                              : 'Ask (Mic)',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.primary,
                          side: BorderSide(
                            color: AppTheme.primary.withValues(alpha: 0.6),
                          ),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Semantics(
                button: true,
                label: 'Stop and exit Gemini assistant',
                child: OutlinedButton.icon(
                  onPressed: () async {
                    await assistant.stopAssistant();
                    if (context.mounted) {
                      Navigator.of(context).pop();
                    }
                  },
                  icon: const Icon(Icons.stop_circle_outlined, size: 18),
                  label: const Text('Stop & Exit Assistant'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.alertDanger,
                    side: BorderSide(
                      color: AppTheme.alertDanger.withValues(alpha: 0.6),
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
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
}
