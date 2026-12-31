import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../controllers/perception_controller.dart';
import '../theme/app_theme.dart';
import 'assign_user_setup_screen.dart';
import 'caretaker_dashboard_screen.dart';
import 'home_screen.dart';
import 'user_accessibility_home_screen.dart';

/// Minimal two-icon entry screen:
/// Only SENSORY-PIN badge, DEV button, Caretaker Mode card, and User Mode card.
class RoleSelectionLoginScreen extends StatelessWidget {
  const RoleSelectionLoginScreen({super.key});

  void _openCaretakerFlow(
    BuildContext context,
    PerceptionController controller,
  ) {
    final Widget destination = controller.hasAssignedUserProfile
        ? const CaretakerDashboardScreen()
        : const AssignUserSetupScreen();
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => destination));
  }

  void _openUserEmailFlow(BuildContext context) {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const UserEmailLoginScreen()));
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<PerceptionController>();

    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              return SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: constraints.maxHeight - 40,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Minimal top bar: SENSORY-PIN badge + DEV button
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Semantics(
                            header: true,
                            label: 'Sensory-Pin',
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryCyan.withValues(
                                  alpha: 0.14,
                                ),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppTheme.primaryCyan),
                              ),
                              child: const Text(
                                'SENSORY-PIN',
                                style: TextStyle(
                                  color: AppTheme.primaryCyan,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                          ),
                          Semantics(
                            button: true,
                            label: 'Open Developer Mode',
                            child: OutlinedButton(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => const HomeScreen(),
                                  ),
                                );
                              },
                              style: AppTheme.secondaryActionButtonStyle(),
                              child: const Text(
                                'DEV',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 1.0,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),

                      // Centered two large icon cards
                      AnimatedSwitcher(
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 260),
                        child: Column(
                          key: const ValueKey('role-options'),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _MinimalRoleCard(
                              icon: Icons.admin_panel_settings_rounded,
                              title: 'Caretaker Mode',
                              accentColor: AppTheme.primaryCyan,
                              onTap: () =>
                                  _openCaretakerFlow(context, controller),
                            ),
                            const SizedBox(height: 18),
                            _MinimalRoleCard(
                              icon: Icons.accessibility_new_rounded,
                              title: 'User Mode',
                              accentColor: AppTheme.accentNeon,
                              onTap: () => _openUserEmailFlow(context),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _MinimalRoleCard extends StatefulWidget {
  final IconData icon;
  final String title;
  final Color accentColor;
  final VoidCallback onTap;

  const _MinimalRoleCard({
    required this.icon,
    required this.title,
    required this.accentColor,
    required this.onTap,
  });

  @override
  State<_MinimalRoleCard> createState() => _MinimalRoleCardState();
}

class _MinimalRoleCardState extends State<_MinimalRoleCard> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final motionOff = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      label: widget.title,
      child: Material(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onHighlightChanged: (value) => setState(() => _pressed = value),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.985 : 1,
            duration: motionOff
                ? Duration.zero
                : const Duration(milliseconds: 110),
            child: AnimatedContainer(
              duration: motionOff
                  ? Duration.zero
                  : const Duration(milliseconds: 180),
              constraints: const BoxConstraints(minHeight: 156),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: widget.accentColor, width: 1.8),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(widget.icon, color: widget.accentColor, size: 52),
                  const SizedBox(height: 14),
                  Text(
                    widget.title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Minimal User Mode entry screen: single User Email ID field + OPEN USER MODE button.
class UserEmailLoginScreen extends StatefulWidget {
  const UserEmailLoginScreen({super.key});

  @override
  State<UserEmailLoginScreen> createState() => _UserEmailLoginScreenState();
}

class _UserEmailLoginScreenState extends State<UserEmailLoginScreen> {
  late final TextEditingController _userEmailController;
  late final FocusNode _focusNode;
  String? _errorText;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final controller = context.read<PerceptionController>();
    _userEmailController = TextEditingController(text: controller.userEmail);
    _focusNode = FocusNode();
  }

  @override
  void dispose() {
    _userEmailController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _openUserMode() async {
    if (_isSubmitting) return;
    final email = _userEmailController.text.trim().toLowerCase();
    if (!email.contains('@') || !email.contains('.')) {
      setState(() => _errorText = 'Enter a valid User Email ID.');
      return;
    }

    setState(() {
      _errorText = null;
      _isSubmitting = true;
    });

    final controller = context.read<PerceptionController>();
    final linked = await controller.signInWithUserEmail(email);
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (!linked) {
      setState(() {
        _errorText = 'No linked profile found.';
      });
      return;
    }

    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const UserAccessibilityHomeScreen()),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: true,
      child: Scaffold(
        backgroundColor: AppTheme.background,
        appBar: AppBar(
          leading: Semantics(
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
          ),
          title: const Text('USER MODE'),
        ),
        body: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 24),
                TextField(
                  controller: _userEmailController,
                  focusNode: _focusNode,
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.done,
                  autofillHints: const [AutofillHints.email],
                  autocorrect: false,
                  cursorColor: AppTheme.accentNeon,
                  style: const TextStyle(color: Colors.white, fontSize: 16),
                  onSubmitted: (_) => _openUserMode(),
                  onChanged: (_) {
                    if (_errorText != null) setState(() => _errorText = null);
                  },
                  decoration: InputDecoration(
                    labelText: 'User Email ID',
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
                      borderSide: const BorderSide(
                        color: AppTheme.surfaceLight,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppTheme.surfaceLight,
                      ),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(
                        color: AppTheme.accentNeon,
                        width: 1.8,
                      ),
                    ),
                  ),
                ),
                if (_errorText != null) ...[
                  const SizedBox(height: 12),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _errorText!,
                      style: const TextStyle(
                        color: AppTheme.alertDanger,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                Semantics(
                  button: true,
                  label: 'Open User Mode',
                  child: ElevatedButton.icon(
                    onPressed: _isSubmitting ? null : _openUserMode,
                    style: AppTheme.primaryCtaButtonStyle(
                      backgroundColor: AppTheme.accentNeon,
                    ),
                    icon: const Icon(Icons.accessibility_new_rounded, size: 24),
                    label: Text(
                      _isSubmitting ? 'LINKING...' : 'OPEN USER MODE',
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
