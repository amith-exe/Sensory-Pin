import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../controllers/gemini_assistant_controller.dart';
import '../../controllers/perception_controller.dart';
import '../../services/profile_settings_service.dart';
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
    switch (state) {
      case AssistantSessionState.idle:
        return 'READY';
      case AssistantSessionState.listening:
        return 'LISTENING';
      case AssistantSessionState.capturing:
        return 'CAPTURING';
      case AssistantSessionState.analyzing:
        return 'ANALYZING';
      case AssistantSessionState.speaking:
        return 'SPEAKING';
      case AssistantSessionState.timedOut:
        return 'TIMED OUT';
      case AssistantSessionState.error:
        return 'ERROR';
    }
  }

  @override
  Widget build(BuildContext context) {
    final assistant = context.watch<GeminiAssistantController>();
    final settings = context.watch<ProfileSettingsService>();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'GEMINI VISUAL ASSISTANT',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Profile & Settings',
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
              // Status + Mode Row
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF00E5FF).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF00E5FF)),
                    ),
                    child: Text(
                      _statusLabel(assistant.state),
                      style: const TextStyle(
                        color: Color(0xFF00E5FF),
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white10,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      settings.isDeafBlindMode ? 'SILENT' : 'VOICE ON',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const Spacer(),
                  if (assistant.remainingSeconds > 0)
                    Text(
                      'Auto-off: ${assistant.remainingSeconds}s',
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),

              // Captured Snapshot Preview
              Expanded(
                flex: 4,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF131926),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: assistant.lastSnapshotJpeg != null
                      ? Image.memory(
                          assistant.lastSnapshotJpeg!,
                          fit: BoxFit.contain,
                        )
                      : const Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.camera_enhance_rounded,
                                color: Colors.white30,
                                size: 42,
                              ),
                              SizedBox(height: 8),
                              Text(
                                'Tap DESCRIBE ROOM or ASK (MIC)\nto capture the current frame',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 13,
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 14),

              // Question + Response Display
              Expanded(
                flex: 3,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFF131926),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: assistant.errorMessage != null
                          ? const Color(0xFFFF3366)
                          : const Color(0xFF00E5FF).withValues(alpha: 0.35),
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
                              color: Color(0xFF00E5FF),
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
                              color: Color(0xFFFF3366),
                              fontSize: 15,
                              height: 1.4,
                            ),
                          )
                        else if (assistant.responseText.isNotEmpty)
                          Text(
                            assistant.responseText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                              height: 1.4,
                            ),
                          )
                        else
                          const Text(
                            'Ask about obstacles, doors, chairs, or objects in front of you.',
                            style: TextStyle(
                              color: Colors.white54,
                              fontSize: 14,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              // Action Buttons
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
                        icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: const Text('DESCRIBE ROOM'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF00E5FF),
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Semantics(
                      button: true,
                      label: 'Ask Gemini a question using microphone',
                      child: ElevatedButton.icon(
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
                              ? 'LISTENING...'
                              : 'ASK (MIC)',
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF1E2638),
                          foregroundColor: const Color(0xFF00E5FF),
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(color: Color(0xFF00E5FF)),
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
                  label: const Text('STOP & EXIT ASSISTANT'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFFF3366),
                    side: const BorderSide(color: Color(0xFFFF3366)),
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
