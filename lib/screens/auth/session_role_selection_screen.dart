import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_colors.dart';
import '../../models/user_role.dart';
import '../../routing/app_routes.dart';
import '../../services/auth_controller.dart';
import '../../widgets/auth_page_scaffold.dart';
import '../../widgets/intellicareer_logo.dart';
import '../../widgets/status_banner.dart';

/// Session role selection screen shown after successful authentication when
/// the same user account holds multiple active roles (e.g., Student and
/// Student Coordinator). Uses the existing Firebase session and UID without
/// asking for the password again.
class SessionRoleSelectionScreen extends StatelessWidget {
  const SessionRoleSelectionScreen({super.key, required this.authController});

  final AuthController authController;

  void _continueAs(BuildContext context, UserRole role) {
    final allowed = authController.selectActiveRole(role);
    if (!allowed) return;
    final route = AppRoutes.dashboardRouteForRole(role);
    Navigator.of(context).pushNamedAndRemoveUntil(route, (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: authController,
      builder: (context, _) {
        final user = authController.currentUser;
        if (user == null || !authController.isAuthenticated) {
          return AuthPageScaffold(
            maxWidth: 480,
            brandVariant: BrandingVariant.roleHeader,
            brandSubtitle: 'Session Expired',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const StatusBanner(
                  tone: BannerTone.error,
                  title: 'Authentication Required',
                  message: 'Please sign in to choose your active role.',
                ),
                const SizedBox(height: 18),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.of(
                        context,
                      ).pushNamedAndRemoveUntil(AppRoutes.login, (r) => false);
                    },
                    child: const Text('Return to Login'),
                  ),
                ),
              ],
            ),
          );
        }

        final availableRoles = user.availableSessionRoles;

        return AuthPageScaffold(
          maxWidth: 540,
          brandVariant: BrandingVariant.full,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose Your Role',
                key: const Key('session_role_selection_title'),
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: AppColors.darkNavyBlue,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Welcome back, ${user.name}. Select which role you want to use for this session.',
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: AppColors.greyBlue, fontSize: 13.5),
              ),
              const SizedBox(height: 18),
              ...availableRoles.map((role) {
                final title = switch (role) {
                  UserRole.student => 'Continue as Student',
                  UserRole.studentCoordinator =>
                    'Continue as Student Coordinator',
                  _ => 'Continue as ${role.displayName}',
                };
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: _SessionRoleOptionCard(
                    cardKey: Key('session_role_${role.firestoreValue}'),
                    icon: role.icon,
                    title: title,
                    onTap: () => _continueAs(context, role),
                  ),
                );
              }),
              const SizedBox(height: 8),
              const Divider(color: AppColors.softBlue, height: 1),
              const SizedBox(height: 12),
              Center(
                child: TextButton.icon(
                  key: const Key('session_role_sign_out_button'),
                  onPressed: () async {
                    await authController.signOut();
                    if (!context.mounted) return;
                    Navigator.of(context)
                        .pushNamedAndRemoveUntil(AppRoutes.login, (r) => false);
                  },
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text('Sign Out'),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SessionRoleOptionCard extends StatefulWidget {
  const _SessionRoleOptionCard({
    required this.cardKey,
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final Key cardKey;
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  State<_SessionRoleOptionCard> createState() => _SessionRoleOptionCardState();
}

class _SessionRoleOptionCardState extends State<_SessionRoleOptionCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: InkWell(
        key: widget.cardKey,
        borderRadius: BorderRadius.circular(14),
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _hovered ? AppColors.lightBlue : AppColors.offWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _hovered ? AppColors.brightCyanBlue : AppColors.softBlue,
              width: _hovered ? 1.6 : 1.1,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.softBlue),
                ),
                child: Icon(
                  widget.icon,
                  color: AppColors.brightCyanBlue,
                  size: 24,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: const TextStyle(
                        color: AppColors.darkNavyBlue,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.arrow_forward_rounded,
                color: AppColors.brightCyanBlue,
                size: 20,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
