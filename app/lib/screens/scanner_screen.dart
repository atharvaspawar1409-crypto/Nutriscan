import 'dart:io';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

import '../services/app_exception.dart';
import '../state/app_state.dart';
import '../theme/app_colors.dart';
import '../widgets/custom_button.dart';
import '../widgets/loading_widget.dart';
import '../widgets/mascot_widget.dart';
import '../widgets/state_views.dart';
import 'allergy_profile_screen.dart';
import 'image_preview_screen.dart';
import 'ocr_review_screen.dart';

/// Entry point for scanning from anywhere in the app. Makes sure there is a profile first.
Future<void> startScanFlow(BuildContext context) async {
  final state = AppScope.read(context);
  if (state.profiles.isEmpty) {
    final create = await confirmDialog(
      context,
      title: 'Create a profile first',
      message: 'NutriScan checks labels against the allergens in a profile. Create one now?',
      confirmLabel: 'Create profile',
    );
    if (!create || !context.mounted) return;
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const ProfileEditorScreen()),
    );
    if (saved != true || !context.mounted) return;
    await state.refreshProfiles();
    if (!context.mounted) return;
  }
  await Navigator.push(context, MaterialPageRoute(builder: (_) => const ScannerScreen()));
  // The whole scan flow sits above the scanner, so once it closes no screen shows the photo.
  await state.services.scanner.deleteTemporaryImages();
}

class ScannerScreen extends StatefulWidget {
  const ScannerScreen({super.key});

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  bool _initializing = true;
  bool _capturing = false;
  bool _flashOn = false;
  bool _flashSupported = true;
  String? _cameraError;
  bool _permissionDenied = false;
  Offset? _focusPoint; // shown as a focus ring after a tap
  DateTime? _lastFocusAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    // Release the camera when the app goes to the background, and reopen it on return.
    if (state == AppLifecycleState.inactive || state == AppLifecycleState.paused) {
      _controller = null;
      controller?.dispose();
      if (mounted) setState(() {});
    } else if (state == AppLifecycleState.resumed && controller == null && !_permissionDenied) {
      _initCamera();
    }
  }

  Future<void> _initCamera() async {
    setState(() {
      _initializing = true;
      _cameraError = null;
    });
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw const AppException('No camera was found on this device. You can upload a photo instead.');
      }
      final back = cameras.firstWhere((c) => c.lensDirection == CameraLensDirection.back,
          orElse: () => cameras.first);
      // ultraHigh = 4K (about 8 MP): sharp enough for small label print, and the JPEG stays well
      // under the 8 MB upload limit. (veryHigh is only 1080p, which blurred small text.)
      final controller = CameraController(back, ResolutionPreset.ultraHigh,
          enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await controller.initialize();
      try {
        await controller.setFlashMode(FlashMode.off);
        await controller.setFocusMode(FocusMode.auto);
      } catch (_) {
        _flashSupported = false;
      }
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() {
        _controller = controller;
        _flashOn = false;
        _permissionDenied = false;
      });
    } on CameraException catch (e) {
      final denied = e.code.contains('AccessDenied') || e.code.contains('Restricted');
      setState(() {
        _permissionDenied = denied;
        _cameraError = denied
            ? 'NutriScan needs camera permission to scan labels. You can allow it in your phone\'s '
                'Settings > Apps > NutriScan > Permissions, or upload a photo from your gallery instead.'
            : 'The camera could not be started. You can upload a photo from your gallery instead.';
      });
    } on AppException catch (e) {
      setState(() => _cameraError = e.message);
    } catch (_) {
      setState(() => _cameraError = 'The camera could not be started. You can upload a photo instead.');
    } finally {
      if (mounted) setState(() => _initializing = false);
    }
  }

  Future<void> _toggleFlash() async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.setFlashMode(_flashOn ? FlashMode.off : FlashMode.torch);
      setState(() => _flashOn = !_flashOn);
    } catch (_) {
      setState(() => _flashSupported = false);
      if (mounted) showAppSnack(context, 'The flashlight is not available on this device.', error: true);
    }
  }

  /// Focus and expose on [point] (0..1 in preview coordinates). Ignored where unsupported.
  Future<void> _focusAt(Offset point) async {
    final c = _controller;
    if (c == null || !c.value.isInitialized) return;
    _lastFocusAt = DateTime.now();
    if (mounted) setState(() => _focusPoint = point);
    try {
      if (c.value.focusPointSupported) await c.setFocusPoint(point);
      if (c.value.exposurePointSupported) await c.setExposurePoint(point);
    } catch (_) {
      // Some devices reject metering points; continuous autofocus still works.
    }
    Future.delayed(const Duration(milliseconds: 1200), () {
      if (mounted && _lastFocusAt != null && DateTime.now().difference(_lastFocusAt!).inMilliseconds >= 1100) {
        setState(() => _focusPoint = null);
      }
    });
  }

  Future<void> _capture() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _capturing) return;
    setState(() => _capturing = true);
    try {
      // Re-focus on the scan frame (centre) unless the user just tapped to focus somewhere,
      // then give the lens a moment to settle so small print is sharp.
      final recentTap = _lastFocusAt != null && DateTime.now().difference(_lastFocusAt!).inSeconds < 3;
      if (!recentTap && c.value.focusPointSupported) {
        await _focusAt(const Offset(0.5, 0.5));
        await Future.delayed(const Duration(milliseconds: 600));
      }
      final shot = await c.takePicture();
      if (_flashOn) {
        await c.setFlashMode(FlashMode.off);
        _flashOn = false;
      }
      if (!mounted) return;
      await _openPreview(AppScope.read(context).services.scanner.track(File(shot.path)));
    } catch (_) {
      if (mounted) showAppSnack(context, 'Could not take the photo. Please try again.', error: true);
    } finally {
      if (mounted) setState(() => _capturing = false);
    }
  }

  Future<void> _pickFromGallery() async {
    try {
      final file = await AppScope.read(context).services.scanner.pickFromGallery();
      if (file != null && mounted) await _openPreview(file, fromGallery: true);
    } on AppException catch (e) {
      if (mounted) showAppSnack(context, e.message, error: true);
    }
  }

  Future<void> _openPreview(File file, {bool fromGallery = false}) {
    return Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => ImagePreviewScreen(image: file, fromGallery: fromGallery)),
    );
  }

  void _typeManually() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const OcrReviewScreen.manual()));
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ready = controller != null && controller.value.isInitialized;
    return Scaffold(
      backgroundColor: AppColors.deepNavy,
      appBar: AppBar(
        backgroundColor: AppColors.deepNavy,
        foregroundColor: AppColors.white,
        title: Text('Scan ingredients',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(color: AppColors.white)),
        actions: [
          if (ready && _flashSupported)
            IconButton(
              tooltip: _flashOn ? 'Turn flashlight off' : 'Turn flashlight on',
              onPressed: _toggleFlash,
              icon: Icon(_flashOn ? Icons.flash_on_rounded : Icons.flash_off_rounded),
            ),
          IconButton(
            tooltip: 'Type ingredients instead',
            onPressed: _typeManually,
            icon: const Icon(Icons.keyboard_rounded),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _initializing
                  ? const LoadingWidget(message: 'Starting camera…')
                  : _cameraError != null
                      ? _CameraUnavailable(
                          message: _cameraError!,
                          onRetry: _initCamera,
                          onGallery: _pickFromGallery,
                          onManual: _typeManually,
                        )
                      : ready
                          ? _Viewfinder(controller: controller, focusPoint: _focusPoint, onFocus: _focusAt)
                          : const LoadingWidget(message: 'Starting camera…'),
            ),
            _Controls(
              canCapture: ready && !_capturing,
              capturing: _capturing,
              onCapture: _capture,
              onGallery: _pickFromGallery,
            ),
          ],
        ),
      ),
    );
  }
}

class _Viewfinder extends StatelessWidget {
  const _Viewfinder({required this.controller, required this.focusPoint, required this.onFocus});

  final CameraController controller;
  final Offset? focusPoint;
  final ValueChanged<Offset> onFocus;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, constraints) {
      final frameW = constraints.maxWidth * 0.86;
      final frameH = (constraints.maxHeight * 0.62).clamp(160.0, frameW * 1.4);
      return Stack(
        fit: StackFit.expand,
        children: [
          GestureDetector(
            // Tap anywhere to focus there (helps with small or curved labels).
            onTapUp: (d) => onFocus(Offset(
              (d.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0),
              (d.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0),
            )),
            child: ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(
                  width: constraints.maxWidth,
                  height: constraints.maxWidth * controller.value.aspectRatio,
                  child: CameraPreview(controller),
                ),
              ),
            ),
          ),
          // Dim everything outside the scan frame
          IgnorePointer(child: CustomPaint(painter: _DimPainter(Size(frameW, frameH)))),
          if (focusPoint != null)
            Positioned(
              left: focusPoint!.dx * constraints.maxWidth - 32,
              top: focusPoint!.dy * constraints.maxHeight - 32,
              child: IgnorePointer(
                child: Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.white, width: 2),
                  ),
                ),
              ),
            ),
          IgnorePointer(
            child: Center(
              child: SizedBox(
                width: frameW,
                height: frameH,
                child: CustomPaint(painter: _FrameCornersPainter()),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            top: 16,
            child: Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.deepNavy.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  'Fit the whole ingredient list inside the frame. Tap to focus, hold steady, avoid glare.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.white),
                ),
              ),
            ),
          ),
        ],
      );
    });
  }
}

class _DimPainter extends CustomPainter {
  _DimPainter(this.frame);

  final Size frame;

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(
      Rect.fromCenter(center: size.center(Offset.zero), width: frame.width, height: frame.height),
      const Radius.circular(22),
    );
    final path = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRRect(hole),
    );
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: 0.45));
  }

  @override
  bool shouldRepaint(covariant _DimPainter oldDelegate) => oldDelegate.frame != frame;
}

class _FrameCornersPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = AppColors.powderBlue
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    const l = 34.0, r = 22.0;
    final w = size.width, h = size.height;
    final paths = [
      Path()..moveTo(0, l)..lineTo(0, r)..arcToPoint(const Offset(r, 0), radius: const Radius.circular(r))..lineTo(l, 0),
      Path()..moveTo(w - l, 0)..lineTo(w - r, 0)..arcToPoint(Offset(w, r), radius: const Radius.circular(r))..lineTo(w, l),
      Path()..moveTo(w, h - l)..lineTo(w, h - r)..arcToPoint(Offset(w - r, h), radius: const Radius.circular(r))..lineTo(w - l, h),
      Path()..moveTo(l, h)..lineTo(r, h)..arcToPoint(Offset(0, h - r), radius: const Radius.circular(r))..lineTo(0, h - l),
    ];
    for (final path in paths) {
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _Controls extends StatelessWidget {
  const _Controls({
    required this.canCapture,
    required this.capturing,
    required this.onCapture,
    required this.onGallery,
  });

  final bool canCapture;
  final bool capturing;
  final VoidCallback onCapture;
  final VoidCallback onGallery;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme.labelMedium?.copyWith(color: AppColors.powderBlue);
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 22),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.filledTonal(
                tooltip: 'Upload from gallery',
                iconSize: 26,
                style: IconButton.styleFrom(backgroundColor: AppColors.navySoft, foregroundColor: AppColors.white),
                onPressed: onGallery,
                icon: const Icon(Icons.photo_library_rounded),
              ),
              const SizedBox(height: 4),
              Text('Gallery', style: text),
            ],
          ),
          Semantics(
            button: true,
            enabled: canCapture,
            label: 'Take photo',
            child: GestureDetector(
              onTap: canCapture ? onCapture : null,
              child: Container(
                width: 78,
                height: 78,
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.white.withValues(alpha: canCapture ? 1 : 0.4), width: 4),
                ),
                child: Container(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: canCapture ? AppColors.white : AppColors.white.withValues(alpha: 0.4),
                  ),
                  child: capturing
                      ? const Padding(
                          padding: EdgeInsets.all(18),
                          child: CircularProgressIndicator(strokeWidth: 3, color: AppColors.deepNavy),
                        )
                      : const Icon(Icons.document_scanner_rounded, color: AppColors.deepNavy, size: 30),
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton.filledTonal(
                tooltip: 'Cancel',
                iconSize: 26,
                style: IconButton.styleFrom(backgroundColor: AppColors.navySoft, foregroundColor: AppColors.white),
                onPressed: () => Navigator.maybePop(context),
                icon: const Icon(Icons.close_rounded),
              ),
              const SizedBox(height: 4),
              Text('Cancel', style: text),
            ],
          ),
        ],
      ),
    );
  }
}

class _CameraUnavailable extends StatelessWidget {
  const _CameraUnavailable({
    required this.message,
    required this.onRetry,
    required this.onGallery,
    required this.onManual,
  });

  final String message;
  final VoidCallback onRetry;
  final VoidCallback onGallery;
  final VoidCallback onManual;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      color: AppColors.lightBackground,
      child: ListView(
        padding: const EdgeInsets.all(28),
        children: [
          const Center(child: MascotWidget(size: 110, mood: MascotMood.thinking)),
          const SizedBox(height: 18),
          Text('Camera unavailable', style: text.titleLarge, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          Text(message, style: text.bodyMedium, textAlign: TextAlign.center),
          const SizedBox(height: 22),
          CustomButton(label: 'Upload a photo', icon: Icons.photo_library_rounded, onPressed: onGallery),
          const SizedBox(height: 10),
          CustomButton(
            label: 'Type ingredients',
            icon: Icons.keyboard_rounded,
            variant: ButtonVariant.secondary,
            onPressed: onManual,
          ),
          const SizedBox(height: 10),
          CustomButton(label: 'Try the camera again', variant: ButtonVariant.ghost, onPressed: onRetry),
        ],
      ),
    );
  }
}
