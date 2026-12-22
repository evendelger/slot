import '../domain/slot.dart';
import 'api_client.dart';

/// REST API слота. Интерфейс — чтобы контроллер тестировался на фейке.
abstract interface class SlotApi {
  Future<SlotConfig> getSlot();

  /// Баланс игрока. Кошелёк создаётся при первом обращении.
  Future<int> getWallet();

  /// Возвращает начальный баланс. Только для демо.
  Future<int> resetWallet();

  /// [id] — ключ идемпотентности: повтор с тем же id вернёт тот же
  /// результат и не спишет ставку второй раз.
  Future<SpinResult> spin(String id, int bet);
}

final class HttpSlotApi implements SlotApi {
  HttpSlotApi(this._client);

  final ApiClient _client;

  @override
  Future<SlotConfig> getSlot() async =>
      SlotConfig.fromJson(_object(await _client.get('/api/slot')));

  @override
  Future<int> getWallet() async => _balance(await _client.get('/api/wallet'));

  @override
  Future<int> resetWallet() async =>
      _balance(await _client.post('/api/wallet/reset'));

  @override
  Future<SpinResult> spin(String id, int bet) async => SpinResult.fromJson(
    _object(await _client.post('/api/spins', {'id': id, 'bet': bet})),
  );

  static int _balance(Object? data) =>
      (_object(data)['balance']! as num).toInt();

  static Map<String, Object?> _object(Object? data) =>
      (data! as Map).cast<String, Object?>();
}
