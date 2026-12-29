import 'package:material_ui/material_ui.dart';

import '../../core/theme/app_theme.dart';
import '../../core/validators/form_validators.dart';
import '../../routing/app_routes.dart';
import '../../services/auth_controller.dart';
import '../../widgets/app_text_field.dart';
import '../../widgets/auth_page_scaffold.dart';
import '../../widgets/field_label.dart';
import '../../widgets/intellicareer_logo.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/status_banner.dart';

/// First screen of IntelliCareer: Login page with validation and role-based routing.
class LoginScreen extends StatefulWidget {
  const LoginScreen({
    super.key,
    required this.authController,
  });

  final AuthController authController;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _rememberMe = false;
  String? _errorMessage;
  bool _isPendingBanner = false;

  @override
  void initState() {
    super.initState();
    _loadRememberedCredentials();
  }

  Future<void> _loadRememberedCredentials() async {
    final remember = await widget.authController.getRememberMePreference();
    final savedEmail = await widget.authController.getRememberedEmail();
    if (!mounted) return;
    setState(() {
      _rememberMe = remember;
      if (savedEmail != null && savedEmail.isNotEmpty) {
        _emailController.text = savedEmail;
      }
    });
  }

  bool get _isFormValid {
    return FormValidators.validateLoginIdentifier(_emailController.text) ==
            null &&
        FormValidators.validateLoginPassword(_passwordController.text) == null;
  }

  Future<void> _handleLogin() async {
    setState(() {
      _errorMessage = null;
      _isPendingBanner = false;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    final result = await widget.authController.signIn(
      email: _emailController.text,
      password: _passwordController.text,
      rememberMe: _rememberMe,
    );

    if (!mounted) return;

    if (result.success && result.profile != null) {
      final availableRoles = result.profile!.availableSessionRoles;
      if (availableRoles.length > 1) {
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.sessionRoleSelection,
          (r) => false,
        );
        return;
      }
      final targetRole = availableRoles.isNotEmpty
          ? availableRoles.first
          : result.profile!.role;
      widget.authController.selectActiveRole(targetRole);
      final route = AppRoutes.dashboardRouteForRole(targetRole);
      Navigator.of(context).pushNamedAndRemoveUntil(route, (r) => false);
      return;
    }

    setState(() {
      _errorMessage = result.message;
      _isPendingBanner = result.isPendingApproval;
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.authController,
      builder: (context, _) {
        final isSubmitting = widget.authController.isSubmitting;

        return AuthPageScaffold(
          maxWidth: 460,
          brandVariant: BrandingVariant.full,
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome to IntelliCareer',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: context.appTextPrimary,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.3,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Sign in with your institutional account to continue.',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: context.appTextSecondary,
                        fontSize: 13.5,
                      ),
                ),
                if (!widget.authController.isFirebaseReady) ...[
                  const SizedBox(height: 16),
                  const StatusBanner(
                    tone: BannerTone.info,
                    title: 'Firebase Configuration Pending',
                    message:
                        'UI and validation are active. Add your Firebase project keys via flutterfire configure or --dart-define to enable live authentication.',
                  ),
                ],
                if (_errorMessage != null) ...[
                  const SizedBox(height: 16),
                  StatusBanner(
                    tone: _isPendingBanner
                        ? BannerTone.warning
                        : BannerTone.error,
                    title: _isPendingBanner
                        ? 'Approval Required'
                        : 'Sign-In Failed',
                    message: _errorMessage!,
                  ),
                ],
                const SizedBox(height: 18),
                AppTextField(
                  key: const Key('login_email_field'),
                  label: 'Email or Username',
                  controller: _emailController,
                  hintText: 'student@gmail.com',
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: TextInputAction.next,
                  enabled: !isSubmitting,
                  prefixIcon: Icon(
                    Icons.mail_outline_rounded,
                    color: context.appTextSecondary,
                    size: 20,
                  ),
                  validator: FormValidators.validateLoginIdentifier,
                  onChanged: (_) => setState(() {}),
                ),
                const SizedBox(height: 16),
                const FieldLabel(label: 'Password', isRequired: true),
                TextFormField(
                  key: const Key('login_password_field'),
                  controller: _passwordController,
                  enabled: !isSubmitting,
                  obscureText: _obscurePassword,
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  textInputAction: TextInputAction.done,
                  validator: FormValidators.validateLoginPassword,
                  onChanged: (_) => setState(() {}),
                  onFieldSubmitted: (_) {
                    if (_isFormValid && !isSubmitting) {
                      _handleLogin();
                    }
                  },
                  style: TextStyle(
                    color: context.appTextPrimary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                  decoration: InputDecoration(
                    hintText: 'Enter your password',
                    prefixIcon: Icon(
                      Icons.lock_outline_rounded,
                      color: context.appTextSecondary,
                      size: 20,
                    ),
                    suffixIcon: IconButton(
                      key: const Key('login_toggle_password_visibility'),
                      tooltip:
                          _obscurePassword ? 'Show password' : 'Hide password',
                      onPressed: () {
                        setState(() => _obscurePassword = !_obscurePassword);
                      },
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        color: context.appTextSecondary,
                        size: 20,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: 6,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 24,
                          height: 24,
                          child: Checkbox(
                            key: const Key('login_remember_me_checkbox'),
                            value: _rememberMe,
                            onChanged: isSubmitting
                                ? null
                                : (value) {
                                    setState(
                                      () => _rememberMe = value ?? false,
                                    );
                                  },
                          ),
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: isSubmitting
                              ? null
                              : () {
                                  setState(() => _rememberMe = !_rememberMe);
                                },
                          child: Text(
                            'Remember Me',
                            style: TextStyle(
                              color: context.appTextSecondary,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    TextButton(
                      key: const Key('login_forgot_password_link'),
                      onPressed: isSubmitting
                          ? null
                          : () {
                              Navigator.of(context)
                                  .pushNamed(AppRoutes.forgotPassword);
                            },
                      child: const Text('Forgot Password?'),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                PrimaryButton(
                  key: const Key('login_submit_button'),
                  label: 'Login',
                  isLoading: isSubmitting,
                  onPressed: _isFormValid ? _handleLogin : null,
                ),
                const SizedBox(height: 20),
                Divider(color: context.appBorder, height: 1),
                const SizedBox(height: 16),
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'New to IntelliCareer?',
                        style: TextStyle(
                          color: context.appTextSecondary,
                          fontSize: 13.5,
                        ),
                      ),
                      TextButton(
                        key: const Key('login_create_account_link'),
                        onPressed: isSubmitting
                            ? null
                            : () {
                                Navigator.of(context)
                                    .pushNamed(AppRoutes.roleSelection);
                              },
                        child: const Text('Create an Account'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
