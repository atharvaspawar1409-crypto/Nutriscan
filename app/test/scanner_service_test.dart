import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nutriscan/services/scanner_service.dart';

void main() {
  late Directory root;

  setUp(() => root = Directory.systemTemp.createTempSync('nutriscan_test'));
  tearDown(() => root.deleteSync(recursive: true));

  File makeFile(String relative) {
    final file = File('${root.path}/$relative')..createSync(recursive: true);
    file.writeAsBytesSync([1, 2, 3]);
    return file;
  }

  test('photos in the app cache are deleted when the scan flow ends', () async {
    final service = ScannerService();
    final shot = service.track(makeFile('cache/CAP123.jpg'));
    final crop = service.track(makeFile('cache/cropped_1.jpg'));

    await service.deleteTemporaryImages();

    expect(shot.existsSync(), isFalse);
    expect(crop.existsSync(), isFalse);
  });

  test("files outside the app cache (the user's own gallery) are never deleted", () async {
    final service = ScannerService();
    final original = service.track(makeFile('Pictures/IMG_001.jpg'));

    await service.deleteTemporaryImages();

    expect(original.existsSync(), isTrue);
  });

  test('deleting twice or after a file is already gone does not throw', () async {
    final service = ScannerService();
    final shot = service.track(makeFile('cache/CAP9.jpg'));
    shot.deleteSync();

    await service.deleteTemporaryImages();
    await service.deleteTemporaryImages();
  });
}
