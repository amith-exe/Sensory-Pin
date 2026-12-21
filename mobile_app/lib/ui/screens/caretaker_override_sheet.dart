import 'package:flutter/material.dart';

import '../../controllers/perception_controller.dart';
import '../theme/app_theme.dart';
import 'assign_user_setup_screen.dart';
import 'role_selection_login_screen.dart';

/// A temporary Caretaker surface shown above User Mode after PIN verification.
class CaretakerOverrideSheet extends StatelessWidget {
  final PerceptionController controller;
  const CaretakerOverrideSheet({super.key, required this.controller});

  Future<void> _signOut(BuildContext context) async {
    await controller.signOut();
    if (!context.mounted) return;
    Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const RoleSelectionLoginScreen()),
      (_) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = controller.profile;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Caretaker Override',
              style: AppTheme.sectionHeaderStyle,
            ),
            const SizedBox(height: 8),
            Text(
              'Temporary access for ${profile.caretakerEmail}',
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 18),
            OutlinedButton.icon(
              onPressed: () async {
                await Navigator.of(context).push<bool>(
                  MaterialPageRoute(
                    builder: (_) =>
                        const AssignUserSetupScreen(isEditing: true),
                  ),
                );
              },
              icon: const Icon(Icons.edit_rounded),
              label: const Text('Edit Wearer Profile'),
              style: AppTheme.secondaryActionButtonStyle(),
            ),
            const SizedBox(height: 10),
            ElevatedButton(
              onPressed: () {
                controller.lockSettings();
                Navigator.of(context).pop();
              },
              style: AppTheme.primaryCtaButtonStyle(),
              child: const Text('Done & Return to User Mode'),
            ),
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () => _signOut(context),
              icon: const Icon(Icons.logout_rounded),
              label: const Text('Logout / Sign Out'),
            ),
          ],
        ),
      ),
    );
  }
}
