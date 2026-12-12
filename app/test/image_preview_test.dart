import 'dart:io';
import 'dart:math';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:mocktail/mocktail.dart';
import 'package:nutriscan/models/scan_model.dart';
import 'package:nutriscan/screens/image_preview_screen.dart';
import 'package:nutriscan/services/app_exception.dart';
import 'package:nutriscan/services/device_ocr_service.dart';

import 'helpers.dart';

const ocr = OcrResult(
  rawText: 'Ingredients: rice, salt',
  ingredientText: 'rice, salt',
  confidence: 92,
  headerFound: true,
  likelyIncomplete: false,
  warnings: [],
  notice: 'Review the text.',
);

const local = DeviceOcrText(text: 'Ingredients: rice, salt, sugar', confidence: 93, wordCount: 4);

TextLine line(String text, double? confidence) => TextLine(
      text: text,
      elements: const [],
      boundingBox: Rect.zero,
      recognizedLanguages: const [],
      cornerPoints: const <Point<int>>[],
      confidence: confidence,
      angle: 0,
    );

void main() {
  late TestHarness h;
  final image = File('label.jpg');

  setUpAll(() {
    registerFallbackValue(image);
    registerFallbackValue(local);
  });

  setUp(() {
    h = TestHarness();
    when(() => h.api.serverReadsWithVision).thenReturn(false);
    when(() => h.api.cleanDeviceText(any())).thenAnswer((_) async => ocr);
    when(() => h.api.extractText(any())).thenAnswer((_) async => ocr);
  });

  Future<void> readIngredients(WidgetTester tester) async {
    await h.pump(tester, ImagePreviewScreen(image: image));
    await tapVisible(tester, find.text('Read ingredients'));
    await settle(tester);
  }

  testWidgets('reads on the phone and sends only the text', (tester) async {
    when(() => h.deviceOcr.read(any())).thenAnswer((_) async => local);
    await readIngredients(tester);
    verify(() => h.api.cleanDeviceText(local)).called(1);
    verifyNever(() => h.api.extractText(any()));
  });

  testWidgets('sends the photo when the phone reads nothing', (tester) async {
    when(() => h.deviceOcr.read(any())).thenAnswer((_) async => null);
    await readIngredients(tester);
    verify(() => h.api.extractText(image)).called(1);
  });

  testWidgets('sends the photo when the server finds no text in the phone reading', (tester) async {
    when(() => h.deviceOcr.read(any())).thenAnswer((_) async => local);
    when(() => h.api.cleanDeviceText(any())).thenThrow(const AppException('none', code: 'no_text'));
    await readIngredients(tester);
    verify(() => h.api.extractText(image)).called(1);
  });

  testWidgets('uses the server reader when it has Claude vision', (tester) async {
    when(() => h.api.serverReadsWithVision).thenReturn(true);
    await readIngredients(tester);
    verifyNever(() => h.deviceOcr.read(any()));
    verify(() => h.api.extractText(image)).called(1);
  });

  test('drops junk lines and averages confidence', () {
    final result = DeviceOcrService.fromRecognized(RecognizedText(text: '', blocks: [
      TextBlock(
        text: '',
        lines: [line('Ingredients: Wheat flour,', 0.9), line('#@!~', 0.1), line('sugar, salt.', 0.8)],
        boundingBox: Rect.zero,
        recognizedLanguages: const [],
        cornerPoints: const <Point<int>>[],
      ),
    ]))!;
    expect(result.text, 'Ingredients: Wheat flour,\nsugar, salt.');
    expect(result.wordCount, 5);
    expect(result.confidence, closeTo(86, 1));
  });

  test('returns null when nothing was read', () {
    expect(DeviceOcrService.fromRecognized(RecognizedText(text: '', blocks: const [])), isNull);
  });
}
