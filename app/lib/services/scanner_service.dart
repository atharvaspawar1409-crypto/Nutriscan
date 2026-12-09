import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

import '../theme/app_colors.dart';
import 'app_exception.dart';

/// Gallery picking and crop/rotate. The live camera itself lives in ScannerScreen.
class ScannerService {
  ScannerService({ImagePicker? picker, ImageCropper? cropper})
      : _picker = picker ?? ImagePicker(),
        _cropper = cropper ?? ImageCropper();

  final ImagePicker _picker;
  final ImageCropper _cropper;

  /// Photos this scan created in the app's private cache (camera shot, gallery copy, crop).
  final Set<String> _temporary = {};

  /// Remembers a photo file so it can be deleted when the scan flow ends.
  File track(File file) {
    // Only files inside the app's own cache are ours to delete, never the user's gallery originals.
    if (file.path.replaceAll(r'\', '/').contains('/cache/')) _temporary.add(file.path);
    return file;
  }

  /// Deletes every tracked photo. Called when the user leaves the scanner, so label photos
  /// never stay on the phone after the scan (only the text and result are saved, if chosen).
  Future<void> deleteTemporaryImages() async {
    final paths = _temporary.toList();
    _temporary.clear();
    for (final path in paths) {
      try {
        final file = File(path);
        if (await file.exists()) await file.delete();
      } catch (_) {
        // A file that can't be deleted now lives in the cache, which Android may clear itself.
      }
    }
  }

  /// Returns null when the user cancels.
  Future<File?> pickFromGallery() async {
    try {
      final file = await _picker.pickImage(
        source: ImageSource.gallery,
        maxWidth: 3000,
        maxHeight: 3000,
        imageQuality: 92,
        requestFullMetadata: false,
      );
      return file == null ? null : track(File(file.path));
    } on PlatformException catch (e) {
      if (e.code.contains('denied') || e.code.contains('permission')) {
        throw const AppException(
          'NutriScan needs permission to open your photos. You can allow it in your phone\'s Settings.',
          code: 'gallery_permission_denied',
        );
      }
      throw const AppException('Could not open your gallery. Please try again.');
    }
  }

  /// Opens the crop & rotate editor. Returns null when the user cancels.
  Future<File?> cropAndRotate(File image) async {
    try {
      final cropped = await _cropper.cropImage(
        sourcePath: image.path,
        maxWidth: 3000,
        maxHeight: 3000,
        compressQuality: 92,
        uiSettings: [
          AndroidUiSettings(
            toolbarTitle: 'Drag the corners around the ingredients',
            toolbarColor: AppColors.deepNavy,
            toolbarWidgetColor: AppColors.white,
            activeControlsWidgetColor: AppColors.primaryBlue,
            backgroundColor: AppColors.deepNavy,
            lockAspectRatio: false,
            // Drag any corner or edge freely, so a long, thin ingredient line can be cropped tightly.
            freeStyleCropEnabled: true,
            initAspectRatio: CropAspectRatioPreset.original,
          ),
          IOSUiSettings(title: 'Crop the ingredient list', aspectRatioLockEnabled: false),
        ],
      );
      return cropped == null ? null : track(File(cropped.path));
    } catch (_) {
      throw const AppException('Could not open the crop tool. You can still continue without cropping.');
    }
  }
}
