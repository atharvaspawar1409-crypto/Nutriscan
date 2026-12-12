import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show kDebugMode;

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/allergen_model.dart';
import '../models/scan_model.dart';
import '../utils/constants.dart';
import 'app_exception.dart';
import 'device_ocr_service.dart';
import 'product_service.dart';

/// Thrown when the photo isn't good enough to read. Carries tips to show the user.
class ImageQualityException extends AppException {
  const ImageQualityException(super.message, this.issues) : super(code: 'image_quality');

  final List<QualityIssue> issues;
}

typedef TokenProvider = Future<String> Function();

/// Talks to the NutriScan FastAPI backend. Every request carries the user's Supabase
/// access token; the backend verifies it and never trusts user ids sent by the app.
class ApiService {
  ApiService({required this.tokenProvider, http.Client? client, String? baseUrl})
      : _client = client ?? http.Client(),
        _baseUrl = (baseUrl ?? AppConfig.apiBaseUrl).replaceAll(RegExp(r'/+$'), '');

  final TokenProvider tokenProvider;
  final http.Client _client;
  final String _baseUrl;

  bool get isConfigured => _baseUrl.startsWith('http');

  /// True when the server reads photos with Claude vision (more accurate than reading on the
  /// phone). Learned from GET /health.
  bool serverReadsWithVision = false;

  Uri _uri(String path) => Uri.parse('$_baseUrl$path');

  void _ensureConfigured() {
    if (!isConfigured) {
      throw const AppException(
        'The scanning server address is not set up yet. See the setup guide (API_BASE_URL).',
        code: 'api_not_configured',
      );
    }
  }

  /// GET /health. Returns true when the server is reachable and OCR is available.
  Future<bool> checkHealth() async {
    if (!isConfigured) return false;
    try {
      final res = await _client.get(_uri('/health')).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return false;
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      serverReadsWithVision = body['vision_reader'] != null;
      return body['ocr_available'] == true;
    } catch (_) {
      return false;
    }
  }

  /// POST /api/scan/ocr with the label photo. The photo is processed in memory on the
  /// server and is not stored anywhere.
  Future<OcrResult> extractText(File image) async {
    _ensureConfigured();
    final token = await tokenProvider();
    final request = http.MultipartRequest('POST', _uri('/api/scan/ocr'))
      ..headers['Authorization'] = 'Bearer $token'
      ..files.add(await http.MultipartFile.fromPath('file', image.path, filename: 'label.jpg'));
    try {
      final streamed = await _client.send(request).timeout(AppDurations.ocrTimeout);
      final res = await http.Response.fromStream(streamed);
      return OcrResult.fromMap(_decode(res));
    } catch (e) {
      throw _wrap(e, 'We couldn\'t read the label. Please try again.');
    }
  }

  /// POST /api/scan/text with text the phone read itself. Only the text is sent, not the photo.
  /// The server fixes common misreads, finds the ingredient list and adds review warnings.
  Future<OcrResult> cleanDeviceText(DeviceOcrText local) async {
    _ensureConfigured();
    final token = await tokenProvider();
    try {
      final res = await _client
          .post(
            _uri('/api/scan/text'),
            headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
            body: jsonEncode({'text': local.text, 'confidence': local.confidence, 'engine': 'mlkit'}),
          )
          .timeout(AppDurations.networkTimeout);
      return OcrResult.fromMap(_decode(res));
    } catch (e) {
      throw _wrap(e, 'We couldn\'t read the label. Please try again.');
    }
  }

  /// POST /api/scan/analyze with the (user-reviewed) ingredient text.
  Future<AnalysisResult> analyze({
    required String text,
    required List<String> allergens,
    double? ocrConfidence,
    bool manualEntry = false,
    String? productName,
  }) async {
    _ensureConfigured();
    final token = await tokenProvider();
    try {
      final res = await _client
          .post(
            _uri('/api/scan/analyze'),
            headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
            body: jsonEncode({
              'text': text,
              'allergens': allergens,
              'ocr_confidence': ocrConfidence,
              'source': manualEntry ? 'manual' : 'ocr',
              if (productName != null && productName.trim().isNotEmpty) 'product_name': productName.trim(),
            }),
          )
          .timeout(AppDurations.networkTimeout);
      return AnalysisResult.fromMap(_decode(res));
    } catch (e) {
      throw _wrap(e, 'We couldn\'t analyse the ingredients. Please try again.');
    }
  }

  /// GET /api/alternatives: real products (from Open Food Facts) whose listed ingredients and
  /// allergen tags don't include any of [allergens].
  Future<AlternativesPage> findAlternatives({required String query, required List<String> allergens}) async {
    _ensureConfigured();
    final token = await tokenProvider();
    final uri = _uri('/api/alternatives').replace(queryParameters: {
      'q': query.trim(),
      'allergens': allergens.join(','),
    });
    try {
      final res = await _client
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 35)); // the server searches an outside database
      return AlternativesPage.fromMap(_decode(res));
    } catch (e) {
      throw _wrap(e, 'We couldn\'t look up alternatives. Please try again.');
    }
  }

  Map<String, dynamic> _decode(http.Response res) {
    Map<String, dynamic>? body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    } catch (_) {
      body = null;
    }
    if (res.statusCode >= 200 && res.statusCode < 300 && body != null) return body;

    final error = body?['error'] as Map<String, dynamic>?;
    final code = error?['code'] as String?;
    final message = error?['message'] as String?;
    if (res.statusCode == 401) throw AppException.sessionExpired;
    if (code == 'image_quality') {
      final issues = ((error?['details']?['issues'] as List?) ?? const [])
          .map((e) => QualityIssue.fromMap(Map<String, dynamic>.from(e as Map)))
          .toList();
      throw ImageQualityException(message ?? 'The photo is not clear enough to read.', issues);
    }
    if (res.statusCode >= 500) {
      throw AppException(message ?? 'The scanning server had a problem. Please try again shortly.',
          code: code ?? 'server_error', retryable: true);
    }
    throw AppException(message ?? 'The request could not be completed.', code: code);
  }

  AppException _wrap(Object e, String fallback) {
    if (e is AppException) return e;
    if (e is SocketException || e is http.ClientException) {
      // Debug builds talk to a server on the developer's laptop, so the usual cause is
      // the phone being on a different Wi-Fi. Release builds use a hosted server.
      return AppException(
        kDebugMode
            ? 'Can\'t reach the scanning server at ${AppConfig.apiBaseUrl}. Make sure your phone is on '
                'the same Wi-Fi as the laptop, and that the server is running.'
            : 'Can\'t reach the scanning server. Check your internet connection and try again.',
        code: 'backend_unreachable',
        retryable: true,
      );
    }
    return AppException.from(e, fallback: fallback);
  }
}
