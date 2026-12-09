import 'package:material_ui/material_ui.dart';

import '../services/app_exception.dart';
import '../state/app_state.dart';
import '../utils/validators.dart';
import '../widgets/auth_scaffold.dart';
import '../widgets/custom_button.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/state_views.dart';

/// Opened automatically after the user taps the password-reset link in their email.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    setState(() => _loading = true);
    try {
      await AppScope.read(context).services.auth.updatePassword(_password.text);
      if (!mounted) return;
      showAppSnack(context, 'Your password has been updated.');
      Navigator.pop(context);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'New password',
      subtitle: 'Choose a new password for your account.',
      showBack: true,
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CustomTextField(
              controller: _password,
              label: 'New password',
              icon: Icons.lock_outline_rounded,
              obscure: _obscure,
              onToggleObscure: () => setState(() => _obscure = !_obscure),
              autofillHints: const [AutofillHints.newPassword],
              textInputAction: TextInputAction.next,
              validator: Validators.newPassword,
            ),
            const SizedBox(height: 14),
            CustomTextField(
              controller: _confirm,
              label: 'Confirm new password',
              icon: Icons.lock_outline_rounded,
              obscure: _obscure,
              textInputAction: TextInputAction.done,
              validator: (v) => Validators.confirmPassword(v, _password.text),
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 18),
            if (_error != null) ...[
              InfoBanner(message: _error!, tone: BannerTone.danger),
              const SizedBox(height: 14),
            ],
            CustomButton(label: 'Update password', icon: Icons.check_rounded, loading: _loading, onPressed: _submit),
          ],
        ),
      ),
    );
  }
}
