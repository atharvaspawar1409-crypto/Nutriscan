import 'package:material_ui/material_ui.dart';

import '../services/app_exception.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../utils/validators.dart';
import '../widgets/app_logo.dart';
import '../widgets/custom_button.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/state_views.dart';
import 'allergy_profile_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final text = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          SectionCard(
            child: Row(
              children: [
                CircleAvatar(
                  radius: 28,
                  backgroundColor: AppColors.powderBlue,
                  child: Text(user?.initials ?? '', style: text.titleLarge),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(user?.fullName ?? 'Your account', style: text.titleMedium),
                      Text(user?.email ?? '', style: text.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Edit name',
                  icon: const Icon(Icons.edit_rounded),
                  onPressed: () => showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    showDragHandle: true,
                    builder: (_) => AppScope(state: state, child: _EditNameSheet(initial: user?.fullName ?? '')),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          _Group(title: 'Your data', children: [
            _Tile(
              icon: Icons.family_restroom_rounded,
              title: 'Manage allergy profiles',
              subtitle: '${state.profiles.length} saved',
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AllergyProfileScreen())),
            ),
            _Tile(
              icon: Icons.notifications_none_rounded,
              title: 'Notifications',
              subtitle: 'In-app only: account, profile and saved-scan updates. No push messages are sent.',
            ),
          ]),
          _Group(title: 'Privacy', children: [
            _Tile(
              icon: Icons.shield_outlined,
              title: 'How your data is handled',
              subtitle: 'Label photos are not stored',
              onTap: () => _showInfo(context, 'Privacy', _privacyText),
            ),
          ]),
          _Group(title: 'About', children: [
            _Tile(
              icon: Icons.help_outline_rounded,
              title: 'Help & support',
              subtitle: 'Tips for better scans',
              onTap: () => _showInfo(context, 'Help & support', _helpText),
            ),
            _Tile(
              icon: Icons.info_outline_rounded,
              title: 'About NutriScan',
              subtitle: 'Version 1.0.0',
              onTap: () => showAboutDialog(
                context: context,
                applicationName: 'NutriScan',
                applicationVersion: '1.0.0',
                applicationIcon: const AppLogo(size: 48),
                applicationLegalese: 'NutriScan helps you read ingredient labels. It does not provide medical advice '
                    'and cannot guarantee a product is free from allergens.',
              ),
            ),
          ]),
          const SizedBox(height: 8),
          CustomButton(
            key: const Key('logout'),
            label: 'Log out',
            icon: Icons.logout_rounded,
            variant: ButtonVariant.secondary,
            onPressed: () async {
              final ok = await confirmDialog(context,
                  title: 'Log out?', message: 'You can log back in at any time.', confirmLabel: 'Log out');
              if (ok) await state.services.auth.signOut();
            },
          ),
          const SizedBox(height: 12),
          CustomButton(
            label: 'Delete account',
            icon: Icons.delete_forever_rounded,
            variant: ButtonVariant.danger,
            onPressed: () => _deleteAccount(context),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAccount(BuildContext context) async {
    final state = AppScope.read(context);
    final ok = await confirmDialog(
      context,
      title: 'Delete your account?',
      message: 'This permanently deletes your account, all allergy profiles, all saved scans and notifications. '
          'This cannot be undone.',
      confirmLabel: 'Continue',
      destructive: true,
    );
    if (!ok || !context.mounted) return;
    final typed = await showDialog<bool>(context: context, builder: (_) => const _TypeDeleteDialog());
    if (typed != true || !context.mounted) return;
    try {
      await state.services.auth.deleteAccount();
    } on AppException catch (e) {
      if (context.mounted) showAppSnack(context, e.message, error: true);
    }
  }

  static void _showInfo(BuildContext context, String title, String body) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.92,
        builder: (_, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
          children: [
            Text(title, style: Theme.of(ctx).textTheme.headlineSmall),
            const SizedBox(height: 12),
            Text(body, style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(color: AppColors.deepNavy)),
          ],
        ),
      ),
    );
  }

  static const _privacyText = '''
What we store (in your private Supabase account):
• Your name and email address.
• Your allergy profiles and any notes you add.
• Scans you choose to save: the ingredient text, the result and the date.
• In-app notifications about your account.

What we do NOT store:
• Label photos. The text is normally read on your phone, and only the text is sent to the NutriScan server. If the phone can't read a photo, the photo is sent securely to the server, read in memory and discarded immediately. It is never saved to disk or uploaded to storage.
  If the optional Claude reader is turned on, the server passes the photo to Anthropic's Claude API to read the text. NutriScan does not keep the photo.
• Your password. It is handled only by Supabase Authentication.

Who can see your data:
• Only you. Database security rules (Row Level Security) prevent other accounts from reading your profiles or scans.

Deleting your data:
• Delete individual scans or clear your whole history from Scan History.
• "Delete account" in Settings permanently removes your account and everything linked to it.''';

  static const _helpText = '''
Getting a good scan:
• Use good, even light and avoid glare on shiny packaging.
• Fill the frame with the ingredient list and hold the phone steady.
• Use Crop / rotate to remove everything except the ingredients.
• Always read the extracted text and fix any mistakes before analysing.

Understanding results:
• Red – an ingredient matching your profile was found.
• Amber – something needs checking: an unclear ingredient, a "may contain" warning, or incomplete text.
• Green – none of your selected allergens were found in the readable text. This is not a guarantee.

If you're unsure about a product, contact the manufacturer and talk to your doctor or allergist.''';
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(title.toUpperCase(),
                style: Theme.of(context).textTheme.labelMedium?.copyWith(letterSpacing: 1.1)),
          ),
          SectionCard(padding: const EdgeInsets.symmetric(vertical: 4), child: Column(children: children)),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.icon, required this.title, required this.subtitle, this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: Icon(icon, color: AppColors.primaryBlue),
      title: Text(title, style: Theme.of(context).textTheme.titleSmall),
      subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right_rounded),
      onTap: onTap,
    );
  }
}

class _EditNameSheet extends StatefulWidget {
  const _EditNameSheet({required this.initial});

  final String initial;

  @override
  State<_EditNameSheet> createState() => _EditNameSheetState();
}

class _EditNameSheetState extends State<_EditNameSheet> {
  final _formKey = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.initial);
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final state = AppScope.read(context);
    try {
      await state.services.auth.updateFullName(_name.text);
      state.setUser(await state.services.auth.loadUser());
      if (mounted) Navigator.pop(context);
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Your name', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 14),
            CustomTextField(
              controller: _name,
              label: 'Full name',
              icon: Icons.person_outline_rounded,
              textCapitalization: TextCapitalization.words,
              validator: Validators.fullName,
              maxLength: 60,
            ),
            if (_error != null) ...[const SizedBox(height: 10), InfoBanner(message: _error!, tone: BannerTone.danger)],
            const SizedBox(height: 16),
            CustomButton(label: 'Save', loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}

class _TypeDeleteDialog extends StatefulWidget {
  const _TypeDeleteDialog();

  @override
  State<_TypeDeleteDialog> createState() => _TypeDeleteDialogState();
}

class _TypeDeleteDialogState extends State<_TypeDeleteDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = _controller.text.trim().toUpperCase() == 'DELETE';
    return AlertDialog(
      backgroundColor: AppColors.white,
      title: const Text('Type DELETE to confirm'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(hintText: 'DELETE'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        TextButton(
          onPressed: ok ? () => Navigator.pop(context, true) : null,
          style: TextButton.styleFrom(foregroundColor: AppColors.danger),
          child: const Text('Delete forever'),
        ),
      ],
    );
  }
}
