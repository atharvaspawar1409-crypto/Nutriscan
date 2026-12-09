import 'package:material_ui/material_ui.dart';

/// Labelled text field. The parent owns (and disposes) the controller and focus node,
/// which avoids "used after being disposed" errors.
class CustomTextField extends StatelessWidget {
  const CustomTextField({
    super.key,
    required this.controller,
    required this.label,
    this.hint,
    this.icon,
    this.validator,
    this.keyboardType,
    this.textInputAction,
    this.focusNode,
    this.onSubmitted,
    this.autofillHints,
    this.obscure = false,
    this.onToggleObscure,
    this.enabled = true,
    this.maxLength,
    this.maxLines = 1,
    this.minLines,
    this.textCapitalization = TextCapitalization.none,
    this.onChanged,
  });

  final TextEditingController controller;
  final String label;
  final String? hint;
  final IconData? icon;
  final String? Function(String?)? validator;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final FocusNode? focusNode;
  final ValueChanged<String>? onSubmitted;
  final Iterable<String>? autofillHints;
  final bool obscure;

  /// When set, a show/hide password button is displayed.
  final VoidCallback? onToggleObscure;
  final bool enabled;
  final int? maxLength;
  final int maxLines;
  final int? minLines;
  final TextCapitalization textCapitalization;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      focusNode: focusNode,
      validator: validator,
      keyboardType: keyboardType,
      textInputAction: textInputAction,
      onFieldSubmitted: onSubmitted,
      autofillHints: autofillHints,
      obscureText: obscure,
      enableSuggestions: !obscure,
      autocorrect: !obscure && keyboardType != TextInputType.emailAddress,
      enabled: enabled,
      maxLength: maxLength,
      maxLines: obscure ? 1 : maxLines,
      minLines: minLines,
      textCapitalization: textCapitalization,
      onChanged: onChanged,
      autovalidateMode: AutovalidateMode.onUserInteraction,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: icon == null ? null : Icon(icon),
        counterText: maxLength == null ? null : '',
        suffixIcon: onToggleObscure == null
            ? null
            : IconButton(
                tooltip: obscure ? 'Show password' : 'Hide password',
                icon: Icon(obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                onPressed: onToggleObscure,
              ),
      ),
    );
  }
}
