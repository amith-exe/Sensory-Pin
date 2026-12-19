import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// On-demand Gemini Room / Scene Describe client (#6) using `dart:io` [HttpClient]
/// so offline Flutter builds require no extra pub.dev packages.
class GeminiVisionService {
  static const String defaultModel = 'gemini-2.5-flash';

  final HttpClient Function()? httpClientFactory;

  GeminiVisionService({
    this.httpClientFactory,
  });

  /// Describe the current scene using [apiKey], optional JPEG [imageBytes],
  /// and optional LiDAR [distanceMm].
  Future<String> describeScene({
    required String apiKey,
    Uint8List? imageBytes,
    int? distanceMm,
    List<String> detectedLabels = const [],
  }) async {
    final trimmedKey = apiKey.trim();
    if (trimmedKey.isEmpty) {
      throw const GeminiServiceException(
        'Gemini API key not configured. Add it in Caretaker Setup.',
      );
    }

    final String distanceContext = (distanceMm != null && distanceMm > 0)
        ? 'Nearest LiDAR obstacle distance is ${(distanceMm / 10.0).toStringAsFixed(0)} cm.'
        : 'No LiDAR distance reading available.';
    final String yoloContext = detectedLabels.isNotEmpty
        ? 'Local detector hints: ${detectedLabels.take(4).join(', ')}.'
        : '';

    final String prompt =
        'You are an assistive spatial guide for a visually impaired user. '
        'Describe the room layout, doorways, clear walking path, and immediate hazards '
        'in 1 to 2 short, clear sentences. $distanceContext $yoloContext';

    final parts = <Map<String, dynamic>>[
      {'text': prompt},
      if (imageBytes != null && imageBytes.isNotEmpty)
        {
          'inlineData': {
            'mimeType': 'image/jpeg',
            'data': base64Encode(imageBytes),
          },
        },
    ];

    final uri = Uri.https(
      'generativelanguage.googleapis.com',
      '/v1beta/models/$defaultModel:generateContent',
      {'key': trimmedKey},
    );

    final client = (httpClientFactory ?? HttpClient.new)();
    client.connectionTimeout = const Duration(seconds: 12);

    try {
      final request = await client.postUrl(uri);
      request.headers.contentType = ContentType.json;
      request.write(
        jsonEncode({
          'contents': [
            {'parts': parts},
          ],
          'generationConfig': {
            'temperature': 0.2,
            'maxOutputTokens': 140,
          },
        }),
      );

      final response = await request.close();
      final body = await response.transform(utf8.decoder).join();

      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw GeminiServiceException(
          'Gemini API error (${response.statusCode}): ${_extractErrorMessage(body)}',
        );
      }

      final decoded = jsonDecode(body);
      final text = _extractCandidateText(decoded);
      if (text == null || text.trim().isEmpty) {
        throw const GeminiServiceException(
          'Gemini returned an empty scene description.',
        );
      }
      return text.trim();
    } on SocketException catch (e) {
      throw GeminiServiceException('Network unavailable for Gemini AI: $e');
    } on HttpException catch (e) {
      throw GeminiServiceException('HTTP error calling Gemini AI: $e');
    } finally {
      client.close(force: true);
    }
  }

  String? _extractCandidateText(dynamic decoded) {
    if (decoded is! Map) return null;
    final candidates = decoded['candidates'];
    if (candidates is! List || candidates.isEmpty) return null;
    final first = candidates.first;
    if (first is! Map) return null;
    final content = first['content'];
    if (content is! Map) return null;
    final parts = content['parts'];
    if (parts is! List) return null;
    final buffer = StringBuffer();
    for (final part in parts) {
      if (part is Map && part['text'] is String) {
        if (buffer.isNotEmpty) buffer.write(' ');
        buffer.write((part['text'] as String).trim());
      }
    }
    return buffer.toString();
  }

  String _extractErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map && decoded['error'] is Map) {
        final msg = decoded['error']['message'];
        if (msg is String && msg.isNotEmpty) return msg;
      }
    } catch (_) {}
    return 'Request failed';
  }
}

class GeminiServiceException implements Exception {
  final String message;

  const GeminiServiceException(this.message);

  @override
  String toString() => message;
}
