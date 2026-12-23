import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// Сервер ответил ошибкой в конверте `{"success": false, "code", "message"}`.
final class ApiException implements Exception {
  const ApiException(this.status, this.code, this.message);

  final int status;

  /// `insufficient_funds`, `id_conflict`, `bad_request`, `unauthorized`,
  /// `internal`; `bad_response` — тело не JSON (например, страница прокси).
  final String code;
  final String message;

  @override
  String toString() => 'ApiException($status $code: $message)';
}

/// Ответа нет: обрыв сети, таймаут, CORS. Сервер мог и не получить запрос,
/// и уже провести его — повторять можно только идемпотентные запросы.
final class NetworkException implements Exception {
  const NetworkException(this.cause);

  final Object cause;

  @override
  String toString() => 'NetworkException($cause)';
}

/// Повторять ли запрос: ответа нет или сервер упал (5xx).
/// 4xx — ошибка запроса, повтор вернёт то же самое.
bool isTransient(Object error) =>
    error is NetworkException || (error is ApiException && error.status >= 500);

/// HTTP-клиент Go-сервера: заголовки авторизации и разбор конверта.
final class ApiClient {
  ApiClient({
    required this.baseUrl,
    required this.token,
    required this.clientId,
    http.Client? client,
    this.timeout = const Duration(seconds: 5),
  }) : _client = client ?? http.Client();

  final Uri baseUrl;
  final String token;
  final String clientId;
  final Duration timeout;
  final http.Client _client;

  Future<Object?> get(String path) => _send('GET', path);

  Future<Object?> post(String path, [Object? body]) =>
      _send('POST', path, body);

  /// Возвращает `data` из конверта или бросает [ApiException] / [NetworkException].
  Future<Object?> _send(String method, String path, [Object? body]) async {
    final abort = Completer<void>();
    final timer = Timer(timeout, abort.complete);
    final req =
        http.AbortableRequest(
            method,
            baseUrl.resolve(path),
            abortTrigger: abort.future,
          )
          ..headers['Authorization'] = 'Bearer $token'
          ..headers['X-Client-Id'] = clientId;
    if (body != null) {
      req
        ..headers['Content-Type'] = 'application/json'
        ..body = jsonEncode(body);
    }

    final http.Response res;
    try {
      // abortTrigger рвёт соединение; timeout на весь запрос, вместе
      // с ожиданием заголовков, — страховка для клиентов без abort.
      Future<http.Response> roundTrip() async =>
          http.Response.fromStream(await _client.send(req));
      res = await roundTrip().timeout(timeout);
    } on http.ClientException catch (e) {
      throw NetworkException(e);
    } on TimeoutException catch (e) {
      throw NetworkException(e);
    } finally {
      timer.cancel();
    }

    final Map<String, Object?> envelope;
    try {
      envelope = (jsonDecode(utf8.decode(res.bodyBytes)) as Map)
          .cast<String, Object?>();
    } on Object {
      throw ApiException(
        res.statusCode,
        'bad_response',
        'HTTP ${res.statusCode}: not a JSON envelope',
      );
    }
    if (envelope['success'] == true && res.statusCode < 300) {
      return envelope['data'];
    }
    throw ApiException(
      res.statusCode,
      envelope['code'] as String? ?? 'unknown',
      envelope['message'] as String? ?? '',
    );
  }

  void close() => _client.close();
}
