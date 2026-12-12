import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Text read from a photo on the phone itself.
class DeviceOcrText {
  const DeviceOcrText({required this.text, required this.confidence, required this.wordCount});

  final String text;

  /// Average recognition confidence, 0-100, or null when the platform doesn't report it.
  final double? confidence;
  final int wordCount;
}

/// Reads label text on the phone with Google ML Kit (free, offline, nothing leaves the
/// phone for this step). Returns null when it can't read anything useful, so the caller
/// can fall back to the server reader.
class DeviceOcrService {
  DeviceOcrService([this._recognizer]);

  TextRecognizer? _recognizer;

  /// Lines ML Kit is this unsure of are usually packaging graphics, not text.
  static const double minLineConfidence = 0.35;

  Future<DeviceOcrText?> read(File image) async {
    try {
      final recognizer = _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
      final result = await recognizer.processImage(InputImage.fromFilePath(image.path));
      return fromRecognized(result);
    } catch (_) {
      // ML Kit unavailable or failed on this photo: let the server read it instead.
      return null;
    }
  }

  /// Turns ML Kit's blocks and lines into plain text in reading order, dropping junk lines.
  static DeviceOcrText? fromRecognized(RecognizedText result) {
    final lines = <String>[];
    var weighted = 0.0;
    var weight = 0;
    var anyConfidence = false;
    for (final block in result.blocks) {
      for (final line in block.lines) {
        final text = line.text.trim();
        if (text.isEmpty) continue;
        final conf = line.confidence;
        if (conf != null) {
          anyConfidence = true;
          if (conf < minLineConfidence) continue;
          weighted += conf * text.length;
          weight += text.length;
        }
        lines.add(text);
      }
    }
    if (lines.isEmpty) return null;
    final text = lines.join('\n');
    final words = text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;
    return DeviceOcrText(
      text: text,
      confidence: anyConfidence && weight > 0 ? (100 * weighted / weight).clamp(0, 100).toDouble() : null,
      wordCount: words,
    );
  }

  Future<void> close() async => _recognizer?.close();
}
