import 'dart:convert';

import 'package:http/http.dart' as http;

final class GeminiException implements Exception {
  const GeminiException(this.status, this.message);

  /// 0 — ответа не было: обрыв, таймаут, DNS.
  final int status;
  final String message;

  bool get retriable => status == 0 || status == 429 || status >= 500;

  @override
  String toString() => 'Gemini API $status: $message';
}

/// Один запрос к Gemini с ответом по JSON-схеме.
///
/// 429, 5xx и обрывы повторяются. Если основная модель так и не ответила,
/// запрос уходит запасной.
final class Gemini {
  Gemini({
    required this.apiKey,
    required this.models,
    http.Client? client,
    this.retryDelays = const [Duration(seconds: 5), Duration(seconds: 15)],
  }) : _http = client ?? http.Client();

  final String apiKey;

  /// Основная модель и запасные, по порядку.
  final List<String> models;
  final List<Duration> retryDelays;
  final http.Client _http;

  /// Текст ответа и модель, которая ответила.
  Future<(String, String)> generateJson({
    required String system,
    required String prompt,
    required Map<String, Object?> schema,
  }) async {
    final body = jsonEncode({
      'systemInstruction': {
        'parts': [
          {'text': system},
        ],
      },
      'contents': [
        {
          'role': 'user',
          'parts': [
            {'text': prompt},
          ],
        },
      ],
      'generationConfig': {
        'responseMimeType': 'application/json',
        'responseSchema': schema,
      },
    });

    GeminiException? last;
    for (final model in models) {
      for (var attempt = 0; attempt <= retryDelays.length; attempt++) {
        try {
          return (await _post(model, body), model);
        } on GeminiException catch (e) {
          if (!e.retriable) rethrow;
          last = e;
        }
        if (attempt < retryDelays.length) {
          await Future<void>.delayed(retryDelays[attempt]);
        }
      }
    }
    throw last!;
  }

  Future<String> _post(String model, String body) async {
    final http.Response response;
    try {
      response = await _http
          .post(
            Uri.https(
              'generativelanguage.googleapis.com',
              '/v1beta/models/$model:generateContent',
            ),
            headers: {
              'content-type': 'application/json',
              'x-goog-api-key': apiKey,
            },
            body: body,
          )
          .timeout(const Duration(minutes: 2));
    } on Exception catch (e) {
      throw GeminiException(0, '$model: $e');
    }
    final text = utf8.decode(response.bodyBytes);
    if (response.statusCode != 200) {
      throw GeminiException(response.statusCode, text);
    }
    return _text(jsonDecode(text));
  }

  static String _text(Object? json) {
    if (json case {'candidates': [final Map<String, Object?> c, ...]}) {
      if (c case {'content': {'parts': final List<Object?> parts}}) {
        final text = [
          for (final p in parts)
            // Размышления модели — не часть ответа.
            if (p case {
              'text': final String t,
            } when (p as Map)['thought'] != true)
              t,
        ].join();
        if (text.isNotEmpty) return text;
      }
      throw GeminiException(200, 'пустой ответ: ${c['finishReason']}');
    }
    throw const GeminiException(200, 'нет candidates: запрос заблокирован');
  }

  void close() => _http.close();
}
