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
      return file == null ? null : File(file.path);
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
            toolbarTitle: 'Crop the ingredient list',
            toolbarColor: AppColors.deepNavy,
            toolbarWidgetColor: AppColors.white,
            activeControlsWidgetColor: AppColors.primaryBlue,
            backgroundColor: AppColors.deepNavy,
            lockAspectRatio: false,
            initAspectRatio: CropAspectRatioPreset.original,
          ),
          IOSUiSettings(title: 'Crop the ingredient list', aspectRatioLockEnabled: false),
        ],
      );
      return cropped == null ? null : File(cropped.path);
    } catch (_) {
      throw const AppException('Could not open the crop tool. You can still continue without cropping.');
    }
  }
}
