import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:slot/data/api_client.dart';
import 'package:slot/data/slot_api.dart';
import 'package:slot/domain/slot.dart';

HttpSlotApi _api(
  MockClientHandler handler, {
  Duration timeout = const Duration(seconds: 5),
}) => HttpSlotApi(
  ApiClient(
    baseUrl: Uri.parse('http://server:8080'),
    token: 'dev',
    clientId: 'player',
    client: MockClient(handler),
    timeout: timeout,
  ),
);

http.Response _ok(Object data) =>
    http.Response(jsonEncode({'success': true, 'data': data}), 200);

void main() {
  test('заголовки авторизации и тело спина', () async {
    late http.Request sent;
    final api = _api((req) async {
      sent = req;
      return _ok({
        'id': 's1',
        'bet': 10,
        'stops': [14, 21, 9],
        'symbols': ['seven', 'bell', 'seven'],
        'win': 0,
        'balance': 990,
      });
    });

    final r = await api.spin('s1', 10);

    expect(sent.method, 'POST');
    expect(sent.url.toString(), 'http://server:8080/api/spins');
    expect(sent.headers['Authorization'], 'Bearer dev');
    expect(sent.headers['X-Client-Id'], 'player');
    expect(jsonDecode(sent.body), {'id': 's1', 'bet': 10});
    expect(r.stops, [14, 21, 9]);
    expect(r.symbols, [SlotSymbol.seven, SlotSymbol.bell, SlotSymbol.seven]);
    expect(r.win, 0);
    expect(r.balance, 990);
  });

  test('GET /api/slot', () async {
    final api = _api(
      (_) async => _ok({
        'strips': [
          ['cherry', 'lemon'],
          ['bar', 'seven'],
        ],
        'paytable': [
          {'symbol': 'seven', 'count': 3, 'multiplier': 300},
        ],
        'bets': [1, 5, 10, 50],
      }),
    );
    final config = await api.getSlot();
    expect(config.strips[1], [SlotSymbol.bar, SlotSymbol.seven]);
    expect(config.paytable.single.multiplier, 300);
    expect(config.bets, [1, 5, 10, 50]);
  });

  test('ошибка в конверте → ApiException с кодом', () async {
    final api = _api(
      (_) async => http.Response(
        jsonEncode({
          'success': false,
          'code': 'insufficient_funds',
          'message': 'insufficient funds',
        }),
        409,
      ),
    );
    await expectLater(
      api.spin('s1', 10),
      throwsA(
        isA<ApiException>()
            .having((e) => e.status, 'status', 409)
            .having((e) => e.code, 'code', 'insufficient_funds'),
      ),
    );
  });

  test(
    'не JSON (страница прокси) → bad_response, временная ошибка при 5xx',
    () async {
      final api = _api(
        (_) async => http.Response('<html>Bad Gateway</html>', 502),
      );
      final error = await api.getWallet().then<Object?>(
        (_) => null,
        onError: (Object e) => e,
      );
      expect(
        error,
        isA<ApiException>().having((e) => e.code, 'code', 'bad_response'),
      );
      expect(isTransient(error!), isTrue);
    },
  );

  test('обрыв сети → NetworkException', () async {
    final api = _api(
      (_) async => throw http.ClientException('connection refused'),
    );
    await expectLater(api.getWallet(), throwsA(isA<NetworkException>()));
  });

  test('таймаут → NetworkException', () async {
    final api = _api(
      (_) => Completer<http.Response>().future, // сервер молчит
      timeout: const Duration(milliseconds: 50),
    );
    await expectLater(api.getWallet(), throwsA(isA<NetworkException>()));
  });

  test('isTransient: 4xx не повторяем', () {
    expect(
      isTransient(const ApiException(409, 'insufficient_funds', '')),
      isFalse,
    );
    expect(isTransient(const ApiException(500, 'internal', '')), isTrue);
    expect(isTransient(const NetworkException('x')), isTrue);
  });
}
