import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:http/http.dart' as http;

/// Result of validating a Gemini API key against Gemini 2.5 Flash.
class ApiKeyValidationResult {
  final bool isValid;
  final String message;

  const ApiKeyValidationResult({
    required this.isValid,
    required this.message,
  });
}

/// Accessible exception thrown by [GeminiVisionService] with user-friendly text.
class GeminiServiceException implements Exception {
  final String userMessage;

  const GeminiServiceException(this.userMessage);

  @override
  String toString() => userMessage;
}

/// Stateless REST client for Google Gemini 2.5 Flash multimodal scene analysis.
class GeminiVisionService {
  static const String defaultModel = 'gemini-2.5-flash';
  static const String _model = defaultModel;
  static const String _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models/$_model:generateContent';

  static const String _systemPrompt =
      'You are Sensory-Pin, a concise visual assistant for a blind user. '
      'Describe the scene or answer the user\'s question in 1 to 2 clear, '
      'direct, spatial sentences using left, right, center, or ahead when helpful. '
      'Do not use markdown formatting, bullet points, or emojis.';

  final http.Client _client;

  GeminiVisionService({http.Client? client})
      : _client = client ?? http.Client();

  /// Validate a Gemini API key using a minimal request to gemini-2.5-flash.
  Future<ApiKeyValidationResult> validateApiKey(String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      return const ApiKeyValidationResult(
        isValid: false,
        message: 'Please enter a Gemini API key first.',
      );
    }

    try {
      final response = await _client
          .post(
            Uri.parse(_endpoint),
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': trimmed,
            },
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {'text': 'Reply with OK.'}
                  ]
                }
              ],
              'generationConfig': {'maxOutputTokens': 8},
            }),
          )
          .timeout(const Duration(seconds: 12));

      if (response.statusCode == 200) {
        return const ApiKeyValidationResult(
          isValid: true,
          message: 'API key is valid and connected to Gemini 2.5 Flash.',
        );
      }
      return ApiKeyValidationResult(
        isValid: false,
        message: _mapHttpError(response.statusCode, response.body),
      );
    } on SocketException {
      return const ApiKeyValidationResult(
        isValid: false,
        message: 'No internet connection. Connect to the internet to validate.',
      );
    } on TimeoutException {
      return const ApiKeyValidationResult(
        isValid: false,
        message: 'Validation timed out. Please try again.',
      );
    } catch (_) {
      return const ApiKeyValidationResult(
        isValid: false,
        message: 'Could not validate API key due to an unexpected network error.',
      );
    }
  }

  /// Send a JPEG camera frame and user question to Gemini 2.5 Flash.
  Future<String> analyzeImage({
    required String apiKey,
    required Uint8List jpegBytes,
    required String question,
    int? distanceMm,
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const GeminiServiceException(
        'Gemini API key is missing. Add it in Developer Mode → API Keys & Services.',
      );
    }
    if (jpegBytes.isEmpty) {
      throw const GeminiServiceException(
        'No camera image is available yet. Ensure the camera stream is active.',
      );
    }

    final distanceHint = (distanceMm != null && distanceMm > 0)
        ? ' (Optional LiDAR front distance reading: ${(distanceMm / 10.0).toStringAsFixed(0)} cm.)'
        : '';
    final promptText = '${question.trim()}$distanceHint';

    try {
      final response = await _client
          .post(
            Uri.parse(_endpoint),
            headers: {
              'Content-Type': 'application/json',
              'x-goog-api-key': trimmedKey,
            },
            body: jsonEncode({
              'system_instruction': {
                'parts': [
                  {'text': _systemPrompt}
                ]
              },
              'contents': [
                {
                  'parts': [
                    {'text': promptText},
                    {
                      'inline_data': {
                        'mime_type': 'image/jpeg',
                        'data': base64Encode(jpegBytes),
                      }
                    }
                  ]
                }
              ],
              'generationConfig': {
                'temperature': 0.3,
                'maxOutputTokens': 256,
              },
            }),
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode != 200) {
        throw GeminiServiceException(
          _mapHttpError(response.statusCode, response.body),
        );
      }

      final Map<String, dynamic> decoded =
          jsonDecode(response.body) as Map<String, dynamic>;
      final candidates = decoded['candidates'] as List<dynamic>?;
      if (candidates == null || candidates.isEmpty) {
        throw const GeminiServiceException(
          'Gemini did not return a description for this image. Please try again.',
        );
      }

      final content =
          candidates.first['content'] as Map<String, dynamic>?;
      final parts = content?['parts'] as List<dynamic>?;
      final text = parts
              ?.map((p) => (p as Map<String, dynamic>)['text'] as String? ?? '')
              .join(' ')
              .trim() ??
          '';

      if (text.isEmpty) {
        throw const GeminiServiceException(
          'Gemini returned an empty response. Please try asking again.',
        );
      }
      return text;
    } on GeminiServiceException {
      rethrow;
    } on SocketException {
      throw const GeminiServiceException(
        'You appear to be offline. Check your internet connection and try again.',
      );
    } on TimeoutException {
      throw const GeminiServiceException(
        'Gemini took too long to respond. Please try again.',
      );
    } catch (_) {
      throw const GeminiServiceException(
        'Unable to reach Gemini right now. Please try again.',
      );
    }
  }

  /// Convenience wrapper used by [AssistiveSessionScreen] for quick scene summaries.
  Future<String> describeScene({
    required String apiKey,
    Uint8List? imageBytes,
    int? distanceMm,
    List<String> detectedLabels = const [],
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const GeminiServiceException(
        'Room description unavailable. Configure your Gemini API key in Developer Mode → API Keys & Services.',
      );
    }

    if (imageBytes == null || imageBytes.isEmpty) {
      final distancePart = (distanceMm != null && distanceMm > 0)
          ? 'Nearest LiDAR obstacle reading is ${(distanceMm / 10.0).toStringAsFixed(0)} cm.'
          : 'No live camera snapshot or LiDAR distance reading is active.';
      final labelsPart = detectedLabels.isNotEmpty
          ? 'Detected nearby objects: ${detectedLabels.take(4).join(', ')}.'
          : '';
      return '$distancePart $labelsPart Start the camera stream for full room vision.'
          .trim();
    }

    final yoloContext = detectedLabels.isNotEmpty
        ? ' Local detector hints: ${detectedLabels.take(4).join(', ')}.'
        : '';
    return analyzeImage(
      apiKey: trimmedKey,
      jpegBytes: imageBytes,
      question:
          'Describe immediate path safety, doors or stairs, and nearby obstacles in front of me.$yoloContext',
      distanceMm: distanceMm,
    );
  }

  String _mapHttpError(int statusCode, String body) {
    final apiMessage = _extractErrorMessage(body);
    final detail = apiMessage != null ? ' $apiMessage' : '';

    if (statusCode == 400) {
      return 'Invalid Gemini request or API key (HTTP 400).$detail';
    }
    if (statusCode == 401 || statusCode == 403) {
      return 'Unauthorized Gemini API key (HTTP $statusCode). Check Profile Settings.$detail';
    }
    if (statusCode == 404) {
      return 'Gemini model "$_model" was not found (HTTP 404).$detail';
    }
    if (statusCode == 429) {
      return 'Gemini rate limit reached (HTTP 429). Please wait a moment and try again.$detail';
    }
    if (statusCode >= 500) {
      return 'Gemini service is temporarily unavailable (HTTP $statusCode). Please try again.';
    }
    return 'Gemini request failed (HTTP $statusCode).$detail';
  }

  String? _extractErrorMessage(String body) {
    if (body.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final error = decoded['error'];
        if (error is Map<String, dynamic>) {
          final msg = error['message'];
          if (msg is String && msg.trim().isNotEmpty) {
            return msg.trim();
          }
        }
      }
    } catch (_) {
      // Ignore malformed JSON error bodies
    }
    return null;
  }

  void dispose() {
    _client.close();
  }
}
