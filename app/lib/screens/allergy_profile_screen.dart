import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../models/allergy_profile_model.dart';
import '../services/app_exception.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/constants.dart';
import '../utils/validators.dart';
import '../widgets/allergen_chip.dart';
import '../widgets/custom_button.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/loading_widget.dart';
import '../widgets/pressable.dart';
import '../widgets/state_views.dart';

/// Lists the user's allergy profiles and lets them pick the one used for scanning.
class AllergyProfileScreen extends StatefulWidget {
  const AllergyProfileScreen({super.key, this.selectMode = false});

  /// When true (opened from the scanner), tapping a profile selects it and closes the screen.
  final bool selectMode;

  @override
  State<AllergyProfileScreen> createState() => _AllergyProfileScreenState();
}

class _AllergyProfileScreenState extends State<AllergyProfileScreen> {
  bool _loading = true;
  String? _error;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await AppScope.read(context).refreshProfiles();
    } on AppException catch (e) {
      _error = e.message;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _edit([AllergyProfile? profile]) async {
    final state = AppScope.read(context);
    if (profile == null && state.profiles.length >= AppLimits.maxProfiles) {
      showAppSnack(context, 'You can have up to ${AppLimits.maxProfiles} profiles.', error: true);
      return;
    }
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => ProfileEditorScreen(profile: profile)),
    );
    if (saved == true && mounted) {
      await _load();
      state.refreshNotifications();
    }
  }

  Future<void> _select(AllergyProfile profile) async {
    setState(() => _busyId = profile.id);
    try {
      await AppScope.read(context).setActiveProfile(profile);
      if (!mounted) return;
      if (widget.selectMode) {
        Navigator.pop(context, profile);
      } else {
        showAppSnack(context, '"${profile.profileName}" will be used for scanning.');
      }
    } on AppException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  Future<void> _delete(AllergyProfile profile) async {
    final ok = await confirmDialog(
      context,
      title: 'Delete "${profile.profileName}"?',
      message: 'This profile will be removed. Saved scans stay in your history.',
      confirmLabel: 'Delete',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busyId = profile.id);
    try {
      final state = AppScope.read(context);
      await state.services.allergy.deleteProfile(profile.id);
      await state.refreshProfiles();
      state.refreshNotifications();
      if (mounted) showAppSnack(context, 'Profile deleted.');
    } on AppException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final profiles = state.profiles;
    final active = state.activeProfile;
    return Scaffold(
      appBar: AppBar(title: Text(widget.selectMode ? 'Choose a profile' : 'Allergy profiles')),
      floatingActionButton: profiles.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _edit(),
              backgroundColor: AppColors.deepNavy,
              foregroundColor: AppColors.white,
              icon: const Icon(Icons.add_rounded),
              label: const Text('New profile'),
            ),
      body: _loading && profiles.isEmpty
          ? const LoadingWidget(message: 'Loading your profiles…')
          : _error != null && profiles.isEmpty
              ? ErrorView(message: _error!, onRetry: _load)
              : profiles.isEmpty
                  ? EmptyState(
                      title: 'Create your first profile',
                      message: 'Add the allergens to watch for. You can create separate profiles '
                          'for family members too.',
                      actionLabel: 'Create profile',
                      icon: Icons.add_rounded,
                      onAction: () => _edit(),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
                        itemCount: profiles.length + 1,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, i) {
                          if (i == 0) {
                            return Text(
                              widget.selectMode
                                  ? 'Which profile should this scan be checked against?'
                                  : 'The highlighted profile is used when you scan. Tap a profile to use it.',
                              style: Theme.of(context).textTheme.bodyMedium,
                            );
                          }
                          final p = profiles[i - 1];
                          return _ProfileCard(
                            profile: p,
                            active: p.id == active?.id,
                            busy: _busyId == p.id,
                            onSelect: () => _select(p),
                            onEdit: () => _edit(p),
                            onDelete: () => _delete(p),
                          ).animate().fadeIn(delay: (60 * i).ms, duration: 300.ms);
                        },
                      ),
                    ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({
    required this.profile,
    required this.active,
    required this.busy,
    required this.onSelect,
    required this.onEdit,
    required this.onDelete,
  });

  final AllergyProfile profile;
  final bool active;
  final bool busy;
  final VoidCallback onSelect;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Semantics(
      selected: active,
      button: true,
      label: '${profile.profileName}${active ? ', active profile' : ''}. '
          '${profile.allergens.length} allergens: ${profile.allergens.join(', ')}',
      child: Pressable(
        onTap: busy ? null : onSelect,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          padding: const EdgeInsets.fromLTRB(16, 14, 6, 14),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(AppTheme.radius),
            border: Border.all(color: active ? AppColors.primaryBlue : AppColors.divider, width: active ? 2 : 1),
            boxShadow: const [BoxShadow(color: AppColors.shadow, blurRadius: 14, offset: Offset(0, 6))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: active ? AppColors.primaryBlue : AppColors.iceBlue,
                    child: Text(
                      profile.profileName.characters.first.toUpperCase(),
                      style: text.titleMedium?.copyWith(color: active ? AppColors.white : AppColors.deepNavy),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(profile.profileName, style: text.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                        Text(
                          active ? 'Active for scanning' : '${profile.allergens.length} allergens',
                          style: text.bodySmall?.copyWith(color: active ? AppColors.primaryBlue : null),
                        ),
                      ],
                    ),
                  ),
                  if (busy)
                    const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  else ...[
                    IconButton(tooltip: 'Edit ${profile.profileName}', onPressed: onEdit, icon: const Icon(Icons.edit_rounded)),
                    IconButton(
                      tooltip: 'Delete ${profile.profileName}',
                      onPressed: onDelete,
                      icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final a in profile.allergens)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(color: AppColors.iceBlue, borderRadius: BorderRadius.circular(20)),
                      child: Text(a, style: text.labelMedium?.copyWith(color: AppColors.deepNavy)),
                    ),
                ],
              ),
              if (profile.notes != null) ...[
                const SizedBox(height: 8),
                Text(profile.notes!, style: text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Create or edit a profile: name, common allergen chips, custom allergens, notes.
class ProfileEditorScreen extends StatefulWidget {
  const ProfileEditorScreen({super.key, this.profile});

  final AllergyProfile? profile;

  @override
  State<ProfileEditorScreen> createState() => _ProfileEditorScreenState();
}

class _ProfileEditorScreenState extends State<ProfileEditorScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(text: widget.profile?.profileName ?? '');
  late final TextEditingController _notes = TextEditingController(text: widget.profile?.notes ?? '');
  final _custom = TextEditingController();
  final _customFocus = FocusNode();
  late final List<String> _selected = [...?widget.profile?.allergens];
  String? _customError;
  String? _selectionError;
  String? _saveError;
  bool _saving = false;

  bool get _isEdit => widget.profile != null;

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    _custom.dispose();
    _customFocus.dispose();
    super.dispose();
  }

  bool _isSelected(String name) => _selected.any((s) => s.toLowerCase() == name.toLowerCase());

  void _toggle(String name) {
    setState(() {
      if (_isSelected(name)) {
        _selected.removeWhere((s) => s.toLowerCase() == name.toLowerCase());
      } else if (_selected.length < AppLimits.allergensPerProfileMax) {
        _selected.add(name);
      }
      _selectionError = null;
    });
  }

  void _addCustom() {
    final error = Validators.customAllergen(_custom.text, _selected);
    setState(() => _customError = error);
    if (error != null) return;
    setState(() {
      _selected.add(Validators.normalizeAllergen(_custom.text));
      _custom.clear();
      _selectionError = null;
    });
    _customFocus.requestFocus();
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final state = AppScope.read(context);
    final selectionError = Validators.allergenSelection(_selected);
    setState(() {
      _selectionError = selectionError;
      _saveError = null;
    });
    final formOk = _formKey.currentState!.validate();
    if (!formOk || selectionError != null) return;

    setState(() => _saving = true);
    try {
      if (_isEdit) {
        await state.services.allergy.updateProfile(
          widget.profile!.copyWith(profileName: _name.text.trim(), allergens: _selected, notes: _notes.text),
        );
      } else {
        await state.services.allergy.createProfile(
          name: _name.text,
          allergens: _selected,
          notes: _notes.text,
          makeActive: state.profiles.isEmpty, // the first profile becomes active automatically
        );
      }
      if (mounted) Navigator.pop(context, true);
    } on AppException catch (e) {
      if (mounted) setState(() => _saveError = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final otherNames = AppScope.of(context)
        .profiles
        .where((p) => p.id != widget.profile?.id)
        .map((p) => p.profileName);
    final customSelected =
        _selected.where((s) => !commonAllergens.any((c) => c.name.toLowerCase() == s.toLowerCase())).toList();

    return Scaffold(
      appBar: AppBar(title: Text(_isEdit ? 'Edit profile' : 'New profile')),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Form(
          key: _formKey,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              CustomTextField(
                key: const Key('profile_name'),
                controller: _name,
                label: 'Profile name',
                hint: 'e.g. My Profile, Aarav, Mum',
                icon: Icons.badge_outlined,
                textCapitalization: TextCapitalization.words,
                maxLength: AppLimits.profileNameMax,
                textInputAction: TextInputAction.next,
                validator: (v) => Validators.profileName(v, existing: otherNames),
              ),
              const SizedBox(height: 24),
              Text('Common allergens', style: text.titleMedium),
              const SizedBox(height: 4),
              Text('Tap to select all that apply.', style: text.bodySmall),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 10,
                children: [
                  for (final a in commonAllergens)
                    Tooltip(
                      message: a.hint,
                      child: AllergenChip(
                        key: Key('chip_${a.name}'),
                        label: a.name,
                        icon: a.icon,
                        selected: _isSelected(a.name),
                        onTap: () => _toggle(a.name),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              Text('Other allergens', style: text.titleMedium),
              const SizedBox(height: 4),
              Text('Add anything not listed above, such as mustard, kiwi or celery.', style: text.bodySmall),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('custom_allergen'),
                      controller: _custom,
                      focusNode: _customFocus,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.done,
                      maxLength: AppLimits.customAllergenMax,
                      onSubmitted: (_) => _addCustom(),
                      onChanged: (_) {
                        if (_customError != null) setState(() => _customError = null);
                      },
                      decoration: InputDecoration(
                        labelText: 'Add an allergen',
                        prefixIcon: const Icon(Icons.add_circle_outline_rounded),
                        errorText: _customError,
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    height: 56,
                    child: FilledButton(
                      key: const Key('add_custom'),
                      style: FilledButton.styleFrom(minimumSize: const Size(64, 56)),
                      onPressed: _addCustom,
                      child: const Text('Add'),
                    ),
                  ),
                ],
              ),
              if (customSelected.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 10,
                  children: [
                    for (final c in customSelected)
                      AllergenChip(label: c, selected: true, onTap: () => _toggle(c), onRemove: () => _toggle(c)),
                  ],
                ),
              ],
              if (_selectionError != null) ...[
                const SizedBox(height: 12),
                InfoBanner(key: const Key('selection_error'), message: _selectionError!, tone: BannerTone.danger),
              ],
              const SizedBox(height: 24),
              CustomTextField(
                controller: _notes,
                label: 'Notes (optional)',
                hint: 'e.g. severe reaction, carries an auto-injector',
                icon: Icons.notes_rounded,
                maxLines: 3,
                minLines: 2,
                maxLength: AppLimits.notesMax,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 8),
              Text(
                'Notes are private to your account. Only add what helps you.',
                style: text.bodySmall,
              ),
              const SizedBox(height: 20),
              if (_saveError != null) ...[
                InfoBanner(message: _saveError!, tone: BannerTone.danger),
                const SizedBox(height: 14),
              ],
              Semantics(
                label: '${_selected.length} allergens selected',
                child: Text('${_selected.length} selected', style: text.labelMedium, textAlign: TextAlign.center),
              ),
              const SizedBox(height: 10),
              CustomButton(
                key: const Key('save_profile'),
                label: _isEdit ? 'Save changes' : 'Create profile',
                icon: Icons.check_rounded,
                loading: _saving,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
