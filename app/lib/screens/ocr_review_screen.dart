import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/allergy_profile_model.dart';
import '../models/scan_model.dart';
import '../services/app_exception.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/constants.dart';
import '../utils/validators.dart';
import '../widgets/custom_button.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/loading_widget.dart';
import '../widgets/state_views.dart';
import 'allergy_profile_screen.dart';
import 'scan_results_screen.dart';

/// Review and correct the extracted text before analysis. OCR is never assumed to be right.
class OcrReviewScreen extends StatefulWidget {
  const OcrReviewScreen({super.key, required File this.image, required OcrResult this.ocr, this.initialText})
      : manual = false;

  /// Type or paste ingredients without a photo.
  const OcrReviewScreen.manual({super.key, this.initialText})
      : image = null,
        ocr = null,
        manual = true;

  final File? image;
  final OcrResult? ocr;
  final String? initialText;
  final bool manual;

  @override
  State<OcrReviewScreen> createState() => _OcrReviewScreenState();
}

class _OcrReviewScreenState extends State<OcrReviewScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _text =
      TextEditingController(text: widget.initialText ?? widget.ocr?.reviewText ?? '');
  final _productName = TextEditingController();
  bool _analyzing = false;
  bool _edited = false;
  String? _error;
  AllergyProfile? _profile;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _profile ??= AppScope.of(context).activeProfile;
  }

  @override
  void dispose() {
    _text.dispose();
    _productName.dispose();
    super.dispose();
  }

  Future<void> _chooseProfile() async {
    final chosen = await Navigator.push<AllergyProfile>(
      context,
      MaterialPageRoute(builder: (_) => const AllergyProfileScreen(selectMode: true)),
    );
    if (chosen != null && mounted) setState(() => _profile = chosen);
  }

  Future<void> _analyze() async {
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    if (!_formKey.currentState!.validate()) return;
    final profile = _profile;
    if (profile == null) {
      setState(() => _error = 'Choose an allergy profile to check against.');
      return;
    }
    setState(() => _analyzing = true);
    try {
      final result = await AppScope.read(context).services.api.analyze(
            text: _text.text,
            allergens: profile.allergens,
            ocrConfidence: widget.manual || _edited ? null : widget.ocr?.confidence,
            manualEntry: widget.manual,
            productName: _productName.text,
          );
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ScanResultsScreen(
            analysis: result,
            profile: profile,
            productName: _productName.text.trim(),
            extractedText: _text.text,
            ocrConfidence: widget.ocr?.confidence,
          ),
        ),
      );
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _analyzing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_analyzing) {
      return const Scaffold(
        body: SafeArea(
          child: ScanProcessingView(
            title: 'Checking ingredients…',
            steps: ['Splitting the ingredient list', 'Matching allergen names', 'Preparing your result'],
            activeStep: 1,
          ),
        ),
      );
    }
    final text = Theme.of(context).textTheme;
    final ocr = widget.ocr;
    return Scaffold(
      appBar: AppBar(title: Text(widget.manual ? 'Enter ingredients' : 'Review the text')),
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Form(
          key: _formKey,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
            children: [
              if (widget.image != null) ...[
                ClipRRect(
                  borderRadius: BorderRadius.circular(AppTheme.radiusSmall),
                  child: Container(
                    height: 150,
                    color: AppColors.deepNavy,
                    child: Image.file(widget.image!, fit: BoxFit.contain, semanticLabel: 'Scanned label'),
                  ),
                ),
                const SizedBox(height: 14),
              ],
              if (ocr != null) ...[
                InfoBanner(
                  tone: BannerTone.warning,
                  icon: Icons.spellcheck_rounded,
                  title: 'Please check this text',
                  message: '${ocr.notice} For example "S0y" should be "Soy". '
                      'Reading confidence: ${ocr.confidence.toStringAsFixed(0)}%.',
                ),
                for (final w in ocr.warnings) ...[
                  const SizedBox(height: 8),
                  InfoBanner(tone: BannerTone.info, title: w.message, message: w.tip),
                ],
                const SizedBox(height: 16),
              ] else ...[
                Text(
                  'Type or paste the ingredient list exactly as printed, including any "Contains" or '
                  '"May contain" lines.',
                  style: text.bodyMedium,
                ),
                const SizedBox(height: 14),
              ],
              Text(ocr != null ? 'Extracted text (tap to edit)' : 'Ingredients', style: text.titleMedium),
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('ocr_text'),
                controller: _text,
                minLines: 6,
                maxLines: 14,
                maxLength: AppLimits.ingredientTextMax,
                textCapitalization: TextCapitalization.sentences,
                validator: Validators.ingredientText,
                onChanged: (_) => _edited = true,
                style: text.bodyLarge?.copyWith(height: 1.5),
                decoration: const InputDecoration(
                  hintText: 'Ingredients: wheat flour, sugar, milk solids…',
                  counterText: '',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 16),
              CustomTextField(
                controller: _productName,
                label: 'Product name (optional)',
                hint: 'e.g. Chocolate biscuits',
                icon: Icons.label_outline_rounded,
                maxLength: AppLimits.productNameMax,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 16),
              _ProfilePicker(profile: _profile, onChange: _chooseProfile),
              const SizedBox(height: 18),
              if (_error != null) ...[
                InfoBanner(message: _error!, tone: BannerTone.danger),
                const SizedBox(height: 14),
              ],
              CustomButton(
                key: const Key('analyze'),
                label: 'Analyse ingredients',
                icon: Icons.fact_check_rounded,
                onPressed: _analyze,
              ),
              if (widget.image != null) ...[
                const SizedBox(height: 10),
                CustomButton(
                  label: 'Retake photo',
                  icon: Icons.camera_alt_rounded,
                  variant: ButtonVariant.secondary,
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfilePicker extends StatelessWidget {
  const _ProfilePicker({required this.profile, required this.onChange});

  final AllergyProfile? profile;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SectionCard(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          const Icon(Icons.family_restroom_rounded, color: AppColors.primaryBlue),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Checking against', style: text.bodySmall),
                Text(profile?.profileName ?? 'No profile selected', style: text.titleSmall),
                if (profile != null)
                  Text(profile!.allergens.join(', '),
                      style: text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          TextButton(onPressed: onChange, child: const Text('Change')),
        ],
      ),
    );
  }
}
