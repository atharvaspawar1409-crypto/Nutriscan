import 'package:material_ui/material_ui.dart';

import '../services/app_exception.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../utils/validators.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/custom_button.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/state_views.dart';
import 'forgot_password_screen.dart';
import 'signup_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      // The session is remembered by Supabase, so the user stays logged in next time.
      await AppScope.read(context).services.auth.signIn(email: _email.text, password: _password.text);
      // AuthGate switches to the dashboard when the sign-in event arrives.
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AuthScaffold(
      title: 'Welcome back',
      subtitle: 'Log in to check labels against your allergy profiles.',
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CustomTextField(
                key: const Key('login_email'),
                controller: _email,
                label: 'Email',
                hint: 'you@example.com',
                icon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: Validators.email,
                onSubmitted: (_) => _passwordFocus.requestFocus(),
              ),
              const SizedBox(height: 14),
              CustomTextField(
                key: const Key('login_password'),
                controller: _password,
                focusNode: _passwordFocus,
                label: 'Password',
                icon: Icons.lock_outline_rounded,
                obscure: _obscure,
                onToggleObscure: () => setState(() => _obscure = !_obscure),
                textInputAction: TextInputAction.done,
                autofillHints: const [AutofillHints.password],
                validator: Validators.loginPassword,
                onSubmitted: (_) => _submit(),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: _loading
                      ? null
                      : () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => ForgotPasswordScreen(initialEmail: _email.text)),
                          ),
                  child: const Text('Forgot password?'),
                ),
              ),
              if (_error != null) ...[
                InfoBanner(key: const Key('login_error'), message: _error!, tone: BannerTone.danger),
                const SizedBox(height: 14),
              ],
              CustomButton(
                key: const Key('login_submit'),
                label: 'Log in',
                icon: Icons.login_rounded,
                loading: _loading,
                onPressed: _submit,
              ),
              const SizedBox(height: 18),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('New to NutriScan?', style: text.bodyMedium),
                  TextButton(
                    key: const Key('go_signup'),
                    onPressed: _loading
                        ? null
                        : () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SignupScreen())),
                    child: const Text('Create an account'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'NutriScan helps you read labels. It does not replace medical advice.',
                textAlign: TextAlign.center,
                style: text.bodySmall?.copyWith(color: AppColors.textBlue),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
