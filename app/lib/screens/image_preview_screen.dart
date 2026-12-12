import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../services/api_service.dart';
import '../models/scan_model.dart';
import '../services/app_exception.dart';
import '../services/device_ocr_service.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/custom_button.dart';
import '../widgets/loading_widget.dart';
import '../widgets/mascot_widget.dart';
import '../widgets/state_views.dart';
import 'ocr_review_screen.dart';

/// Shows the captured/selected photo: retake, crop/rotate, or send it for text reading.
class ImagePreviewScreen extends StatefulWidget {
  const ImagePreviewScreen({super.key, required this.image, this.fromGallery = false});

  final File image;
  final bool fromGallery;

  @override
  State<ImagePreviewScreen> createState() => _ImagePreviewScreenState();
}

class _ImagePreviewScreenState extends State<ImagePreviewScreen> {
  late File _image = widget.image;
  bool _processing = false;
  int _step = 0;
  AppException? _error;

  static const _steps = ['Reading the text', 'Finding the ingredient list', 'Checking for misreads'];

  Future<void> _crop() async {
    try {
      final cropped = await AppScope.read(context).services.scanner.cropAndRotate(_image);
      if (cropped != null && mounted) setState(() => _image = cropped);
    } on AppException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    }
  }

  Future<void> _process() async {
    final services = AppScope.read(context).services;
    final api = services.api;
    setState(() {
      _processing = true;
      _error = null;
      _step = 0;
    });
    // The step labels advance while the server works so the wait feels predictable.
    final ticker = Stream.periodic(const Duration(milliseconds: 900), (i) => i + 1).take(2).listen((i) {
      if (mounted && _processing) setState(() => _step = i);
    });
    try {
      final result = await _read(api, services.deviceOcr);
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => OcrReviewScreen(image: _image, ocr: result)),
      );
    } on AppException catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      await ticker.cancel();
      if (mounted) setState(() => _processing = false);
    }
  }

  /// Reads the label on the phone first (free and offline; only the text goes to the server).
  /// The photo is sent to the server only when the phone can't read it, or when the server
  /// has the more accurate Claude reader turned on.
  Future<OcrResult> _read(ApiService api, DeviceOcrService deviceOcr) async {
    if (!api.serverReadsWithVision) {
      final local = await deviceOcr.read(_image);
      if (local != null && local.wordCount >= minDeviceWords) {
        try {
          return await api.cleanDeviceText(local);
        } on AppException catch (e) {
          if (e.code != 'no_text') rethrow;
        }
      }
    }
    return api.extractText(_image);
  }

  static const minDeviceWords = 3;

  @override
  Widget build(BuildContext context) {
    if (_processing) {
      return Scaffold(
        body: SafeArea(
          child: ScanProcessingView(title: 'Reading your label…', steps: _steps, activeStep: _step),
        ),
      );
    }
    final text = Theme.of(context).textTheme;
    final error = _error;
    return Scaffold(
      appBar: AppBar(title: const Text('Check your photo')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTheme.radius),
              child: Container(
                color: AppColors.deepNavy,
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.5),
                child: Image.file(
                  _image,
                  key: ValueKey(_image.path),
                  fit: BoxFit.contain,
                  semanticLabel: 'Photo of the ingredient label',
                  errorBuilder: (_, _, _) => const Padding(
                    padding: EdgeInsets.all(40),
                    child: Text('This image could not be displayed.', style: TextStyle(color: Colors.white)),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (error != null) ...[
              _ErrorPanel(error: error),
              const SizedBox(height: 16),
            ] else ...[
              Text('Is the ingredient list clear and complete?', style: text.titleMedium),
              const SizedBox(height: 4),
              Text(
                'Crop to just the ingredients for the best result. The text is read on your phone, and '
                'the photo is not stored.',
                style: text.bodyMedium,
              ),
              const SizedBox(height: 16),
            ],
            CustomButton(
              key: const Key('use_photo'),
              label: error == null ? 'Read ingredients' : 'Try again',
              icon: Icons.auto_awesome_rounded,
              onPressed: _process,
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: CustomButton(
                    label: 'Crop / rotate',
                    icon: Icons.crop_rotate_rounded,
                    variant: ButtonVariant.secondary,
                    onPressed: _crop,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: CustomButton(
                    label: widget.fromGallery ? 'Choose another' : 'Retake',
                    icon: widget.fromGallery ? Icons.photo_library_rounded : Icons.camera_alt_rounded,
                    variant: ButtonVariant.secondary,
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
              ],
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              CustomButton(
                label: 'Type the ingredients instead',
                icon: Icons.keyboard_rounded,
                variant: ButtonVariant.ghost,
                onPressed: () => Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const OcrReviewScreen.manual()),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorPanel extends StatelessWidget {
  const _ErrorPanel({required this.error});

  final AppException error;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final issues = error is ImageQualityException ? (error as ImageQualityException).issues : const [];
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const MascotWidget(size: 52, mood: MascotMood.thinking),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  issues.isNotEmpty ? 'Let\'s get a clearer photo' : 'We couldn\'t read this label',
                  style: text.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (issues.isEmpty)
            Text(error.message, style: text.bodyMedium)
          else
            for (final issue in issues)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: InfoBanner(
                  tone: issue.blocking ? BannerTone.danger : BannerTone.warning,
                  title: issue.message,
                  message: issue.tip,
                ),
              ),
        ],
      ),
    );
  }
}
