import 'package:material_ui/material_ui.dart';

import '../services/app_exception.dart';
import '../services/auth_service.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../utils/validators.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/custom_button.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/mascot_widget.dart';
import '../widgets/state_views.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();
  bool _obscure = true;
  bool _obscureConfirm = true;
  bool _loading = false;
  String? _error;
  String? _confirmationSentTo;

  @override
  void dispose() {
    for (final c in [_name, _email, _password, _confirm]) {
      c.dispose();
    }
    for (final f in [_emailFocus, _passwordFocus, _confirmFocus]) {
      f.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      final outcome = await AppScope.read(context).services.auth.signUp(
            fullName: _name.text,
            email: _email.text,
            password: _password.text,
          );
      if (!mounted) return;
      if (outcome == SignUpOutcome.confirmEmail) {
        setState(() => _confirmationSentTo = _email.text.trim());
      } else {
        Navigator.of(context).popUntil((r) => r.isFirst);
      }
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_confirmationSentTo != null) return _confirmationView(context);
    final text = Theme.of(context).textTheme;
    return AuthScaffold(
      title: 'Create account',
      subtitle: 'Set up NutriScan for you and your family.',
      showBack: true,
      child: AutofillGroup(
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CustomTextField(
                key: const Key('signup_name'),
                controller: _name,
                label: 'Full name',
                icon: Icons.person_outline_rounded,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.name],
                maxLength: 60,
                validator: Validators.fullName,
                onSubmitted: (_) => _emailFocus.requestFocus(),
              ),
              const SizedBox(height: 14),
              CustomTextField(
                key: const Key('signup_email'),
                controller: _email,
                focusNode: _emailFocus,
                label: 'Email',
                icon: Icons.mail_outline_rounded,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.email],
                validator: Validators.email,
                onSubmitted: (_) => _passwordFocus.requestFocus(),
              ),
              const SizedBox(height: 14),
              CustomTextField(
                key: const Key('signup_password'),
                controller: _password,
                focusNode: _passwordFocus,
                label: 'Password',
                icon: Icons.lock_outline_rounded,
                obscure: _obscure,
                onToggleObscure: () => setState(() => _obscure = !_obscure),
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.newPassword],
                validator: Validators.newPassword,
                onSubmitted: (_) => _confirmFocus.requestFocus(),
              ),
              Padding(
                padding: const EdgeInsets.only(left: 4, top: 6),
                child: Text('At least 8 characters, with a letter and a number.', style: text.bodySmall),
              ),
              const SizedBox(height: 14),
              CustomTextField(
                key: const Key('signup_confirm'),
                controller: _confirm,
                focusNode: _confirmFocus,
                label: 'Confirm password',
                icon: Icons.lock_outline_rounded,
                obscure: _obscureConfirm,
                onToggleObscure: () => setState(() => _obscureConfirm = !_obscureConfirm),
                textInputAction: TextInputAction.done,
                validator: (v) => Validators.confirmPassword(v, _password.text),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 18),
              if (_error != null) ...[
                InfoBanner(key: const Key('signup_error'), message: _error!, tone: BannerTone.danger),
                const SizedBox(height: 14),
              ],
              CustomButton(
                key: const Key('signup_submit'),
                label: 'Create account',
                icon: Icons.person_add_alt_1_rounded,
                loading: _loading,
                onPressed: _submit,
              ),
              const SizedBox(height: 12),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text('Already have an account?', style: text.bodyMedium),
                  TextButton(
                    onPressed: _loading ? null : () => Navigator.pop(context),
                    child: const Text('Log in'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _confirmationView(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AuthScaffold(
      title: 'Check your inbox',
      subtitle: 'One last step to activate your account.',
      showBack: true,
      mood: MascotMood.curious,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.mark_email_unread_rounded, size: 56, color: AppColors.primaryBlue),
          const SizedBox(height: 14),
          Text('Confirm your email', style: text.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(
            'We sent a confirmation link to $_confirmationSentTo. Open the email on this phone and tap '
            'the link, then come back and log in.\n\nCan\'t find it? Check your spam or promotions folder.',
            style: text.bodyMedium,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          CustomButton(
            label: 'Back to log in',
            icon: Icons.login_rounded,
            onPressed: () => Navigator.of(context).popUntil((r) => r.isFirst),
          ),
        ],
      ),
    );
  }
}
