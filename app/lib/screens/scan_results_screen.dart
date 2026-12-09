import 'package:material_ui/material_ui.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:intl/intl.dart';

import '../models/allergen_model.dart';
import '../models/allergy_profile_model.dart';
import '../models/scan_model.dart';
import '../services/app_exception.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../widgets/custom_button.dart';
import '../widgets/result_card.dart';
import '../widgets/state_views.dart';
import 'alternatives_screen.dart';
import 'scanner_screen.dart';

/// Shows an analysis. Used right after a scan (can be saved) and for saved scans from history.
class ScanResultsScreen extends StatefulWidget {
  const ScanResultsScreen({
    super.key,
    required AnalysisResult this.analysis,
    required AllergyProfile this.profile,
    required this.productName,
    required this.extractedText,
    this.ocrConfidence,
  }) : record = null;

  ScanResultsScreen.fromRecord(ScanRecord this.record, {super.key})
      : analysis = record.analysis,
        profile = null,
        productName = record.productName,
        extractedText = record.extractedText,
        ocrConfidence = record.ocrConfidence;

  final AnalysisResult? analysis;
  final AllergyProfile? profile;
  final String productName;
  final String extractedText;
  final double? ocrConfidence;
  final ScanRecord? record;

  @override
  State<ScanResultsScreen> createState() => _ScanResultsScreenState();
}

class _ScanResultsScreenState extends State<ScanResultsScreen> {
  bool _saving = false;
  ScanRecord? _saved;

  bool get _isSaved => widget.record != null || _saved != null;

  Future<void> _save() async {
    final analysis = widget.analysis;
    final profile = widget.profile;
    if (analysis == null || profile == null) return;
    setState(() => _saving = true);
    final state = AppScope.read(context);
    try {
      final saved = await state.services.history.saveScan(
        productName: widget.productName,
        extractedText: widget.extractedText,
        analysis: analysis,
        profile: profile,
        ocrConfidence: widget.ocrConfidence,
      );
      if (!mounted) return;
      setState(() => _saved = saved);
      showAppSnack(context, 'Scan saved to your history.');
      state.refreshScans();
      state.refreshNotifications();
    } on AppException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _scanAnother() {
    Navigator.of(context).popUntil((r) => r.isFirst);
    startScanFlow(context);
  }

  void _openAlternatives() {
    final state = AppScope.read(context);
    // A saved scan remembers which profile it was checked for; use it if it still exists.
    final profile = widget.profile ??
        state.profiles.where((p) => p.id == widget.record?.profileId).firstOrNull ??
        state.activeProfile;
    final name = widget.productName.trim();
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AlternativesScreen(
        profile: profile,
        initialQuery: name.isEmpty || name == 'Unnamed scan' ? null : name,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final analysis = widget.analysis;
    final text = Theme.of(context).textTheme;
    if (analysis == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Scan details')),
        body: const ErrorView(message: 'The details of this scan are not available.'),
      );
    }
    final profileName = widget.profile?.profileName ?? widget.record?.profileName ?? 'Deleted profile';
    final relevantPrecautions = analysis.precautionaryStatements;

    final sections = <Widget>[
      StatusHeroCard(result: analysis, profileName: profileName, productName: widget.productName),
      if (widget.record != null)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text('Saved ${DateFormat('d MMM y, h:mm a').format(widget.record!.createdAt)}',
              style: text.bodySmall, textAlign: TextAlign.center),
        ),
      if (analysis.completenessIssues.isNotEmpty) ...[
        const SizedBox(height: 16),
        InfoBanner(
          tone: BannerTone.warning,
          title: 'The text may be incomplete',
          message: analysis.completenessIssues.join('\n'),
        ),
      ],
      for (final w in analysis.warnings) ...[
        const SizedBox(height: 10),
        InfoBanner(message: w),
      ],
      if (analysis.detected.isNotEmpty) ...[
        _Heading(icon: ScanStatus.red.icon, color: ScanStatus.red.color, title: 'Potential allergens',
            count: analysis.detected.length),
        for (final m in analysis.detected) ...[
          MatchCard(match: m, confirmed: true),
          const SizedBox(height: 10),
        ],
      ],
      if (analysis.uncertain.isNotEmpty) ...[
        _Heading(icon: ScanStatus.yellow.icon, color: ScanStatus.yellow.color, title: 'Check these yourself',
            count: analysis.uncertain.length),
        for (final m in analysis.uncertain) ...[
          MatchCard(match: m, confirmed: false),
          const SizedBox(height: 10),
        ],
      ],
      if (relevantPrecautions.isNotEmpty) ...[
        _Heading(icon: Icons.campaign_rounded, color: AppColors.warning, title: 'Precautionary statements',
            count: relevantPrecautions.length),
        Text(
          '"May contain" warnings are not ingredients. They mean the product may have come into contact '
          'with an allergen during production.',
          style: text.bodySmall,
        ),
        const SizedBox(height: 10),
        for (final p in relevantPrecautions) ...[
          _PrecautionCard(statement: p),
          const SizedBox(height: 10),
        ],
      ],
      const SizedBox(height: 8),
      _IngredientsPanel(analysis: analysis, ocrConfidence: widget.ocrConfidence),
      const SizedBox(height: 16),
      InfoBanner(icon: Icons.shield_outlined, title: 'Important', message: analysis.disclaimer),
      if (analysis.status != ScanStatus.green) ...[
        const SizedBox(height: 16),
        CustomButton(
          key: const Key('find_alternatives'),
          label: 'Find safe alternatives',
          icon: Icons.swap_horiz_rounded,
          variant: ButtonVariant.secondary,
          onPressed: _openAlternatives,
        ),
      ],
      const SizedBox(height: 20),
      if (widget.record == null) ...[
        CustomButton(
          key: const Key('save_scan'),
          label: _isSaved ? 'Saved to history' : 'Save scan',
          icon: _isSaved ? Icons.check_rounded : Icons.bookmark_add_rounded,
          loading: _saving,
          onPressed: _isSaved ? null : _save,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: CustomButton(
                label: 'Edit text',
                icon: Icons.edit_note_rounded,
                variant: ButtonVariant.secondary,
                onPressed: () => Navigator.pop(context),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: CustomButton(
                label: 'Scan another',
                icon: Icons.document_scanner_rounded,
                variant: ButtonVariant.secondary,
                onPressed: _scanAnother,
              ),
            ),
          ],
        ),
      ] else
        CustomButton(label: 'Scan another product', icon: Icons.document_scanner_rounded, onPressed: _scanAnother),
    ];

    return Scaffold(
      appBar: AppBar(title: Text(widget.record == null ? 'Your result' : 'Scan details')),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
          itemCount: sections.length,
          itemBuilder: (context, i) => sections[i]
              .animate()
              .fadeIn(delay: (40 * i.clamp(0, 10)).ms, duration: 350.ms)
              .slideY(begin: 0.04, curve: Curves.easeOut),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading({required this.icon, required this.color, required this.title, required this.count});

  final IconData icon;
  final Color color;
  final String title;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 10),
      child: Semantics(
        header: true,
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 8),
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
            Text('$count', style: Theme.of(context).textTheme.titleMedium?.copyWith(color: color)),
          ],
        ),
      ),
    );
  }
}

class _PrecautionCard extends StatelessWidget {
  const _PrecautionCard({required this.statement});

  final PrecautionaryStatement statement;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final String note;
    final BannerTone tone;
    if (statement.selectedAllergens.isNotEmpty) {
      note = 'Mentions ${statement.selectedAllergens.join(', ')} from your profile. Consider avoiding this product '
          'or contacting the manufacturer.';
      tone = BannerTone.warning;
    } else if (statement.unclear) {
      note = 'Doesn\'t name specific allergens. Check the packaging or contact the manufacturer.';
      tone = BannerTone.warning;
    } else {
      note = 'Mentions ${statement.otherAllergens.join(', ')}, which ${statement.otherAllergens.length == 1 ? 'is' : 'are'} '
          'not in this profile.';
      tone = BannerTone.info;
    }
    return SectionCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('“${statement.text}”', style: text.bodyLarge?.copyWith(fontStyle: FontStyle.italic)),
          const SizedBox(height: 8),
          InfoBanner(message: note, tone: tone),
        ],
      ),
    );
  }
}

class _IngredientsPanel extends StatelessWidget {
  const _IngredientsPanel({required this.analysis, this.ocrConfidence});

  final AnalysisResult analysis;
  final double? ocrConfidence;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final flagged = {
      ...analysis.detected.map((m) => m.matchedIngredient),
    };
    final unsure = {...analysis.uncertain.map((m) => m.matchedIngredient)};
    return SectionCard(
      padding: EdgeInsets.zero,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          leading: const Icon(Icons.list_alt_rounded, color: AppColors.primaryBlue),
          title: Text('Analysed ingredients (${analysis.ingredients.length})', style: text.titleMedium),
          subtitle: Text(
            ocrConfidence == null ? 'Tap to review' : 'Text confidence ${ocrConfidence!.toStringAsFixed(0)}%',
            style: text.bodySmall,
          ),
          children: [
            if (analysis.ingredients.isEmpty)
              Text('No individual ingredients could be identified.', style: text.bodyMedium)
            else
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final ing in analysis.ingredients)
                    _IngredientTag(
                      label: ing,
                      status: flagged.contains(ing)
                          ? ScanStatus.red
                          : unsure.contains(ing)
                              ? ScanStatus.yellow
                              : null,
                    ),
                ],
              ),
            const SizedBox(height: 14),
            Align(alignment: Alignment.centerLeft, child: Text('Full analysed text', style: text.titleSmall)),
            const SizedBox(height: 6),
            SelectableText(
              analysis.ingredientText.isEmpty ? '—' : analysis.ingredientText,
              style: text.bodyMedium?.copyWith(color: AppColors.deepNavy),
            ),
          ],
        ),
      ),
    );
  }
}

class _IngredientTag extends StatelessWidget {
  const _IngredientTag({required this.label, this.status});

  final String label;
  final ScanStatus? status;

  @override
  Widget build(BuildContext context) {
    final s = status;
    return Semantics(
      label: s == null ? label : '$label, ${s.shortLabel}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: s?.softColor ?? AppColors.iceBlue,
          borderRadius: BorderRadius.circular(16),
          border: s == null ? null : Border.all(color: s.color.withValues(alpha: 0.5)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (s != null) ...[Icon(s.icon, size: 14, color: s.color), const SizedBox(width: 4)],
            Text(label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(color: s?.textColor ?? AppColors.deepNavy)),
          ],
        ),
      ),
    );
  }
}
