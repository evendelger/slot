import 'dart:async';

import 'package:slot/data/local_store.dart';
import 'package:slot/data/slot_api.dart';
import 'package:slot/domain/slot.dart';
import 'package:slot/session/reels_view.dart';

const _s = SlotSymbol.seven, _l = SlotSymbol.lemon, _c = SlotSymbol.cherry;

/// Позиция 0 на всех лентах — три семёрки (×10), 1 — лимоны (0), 2 — вишни.
SlotConfig testConfig({List<int> bets = const [1, 5, 10, 50]}) => SlotConfig(
  strips: const [
    [_s, _l, _c],
    [_s, _l, _c],
    [_s, _l, _c],
  ],
  paytable: const [
    Pay(symbol: _s, count: 3, multiplier: 10),
    Pay(symbol: _c, count: 3, multiplier: 20),
    Pay(symbol: _c, count: 1, multiplier: 2),
  ],
  bets: bets,
);

/// Сервер в памяти: считает исход по [config], как Go-сервер.
class FakeApi implements SlotApi {
  FakeApi({SlotConfig? config, this.balance = 1000})
    : config = config ?? testConfig();

  SlotConfig config;
  int balance;

  /// Куда встанут барабаны в следующем спине.
  List<int> nextStops = const [1, 1, 1];

  /// Подменяет ответ на спин: бросить ошибку или вернуть своё.
  FutureOr<SpinResult> Function(String id, int bet)? onSpin;

  final spinCalls = <(String, int)>[];
  final _results = <String, SpinResult>{};
  var getSlotCalls = 0;

  @override
  Future<SlotConfig> getSlot() async {
    getSlotCalls++;
    return config;
  }

  @override
  Future<int> getWallet() async => balance;

  @override
  Future<int> resetWallet() async => balance = 1000;

  @override
  Future<SpinResult> spin(String id, int bet) async {
    spinCalls.add((id, bet));
    if (onSpin case final f?) return f(id, bet);
    return settle(id, bet);
  }

  /// Провести спин, как сервер: повтор id возвращает сохранённый результат.
  SpinResult settle(String id, int bet) => _results.putIfAbsent(id, () {
    final symbols = [
      for (var i = 0; i < nextStops.length; i++) config.strips[i][nextStops[i]],
    ];
    final mult = _multiplier(symbols);
    balance += bet * (mult - 1);
    return SpinResult(
      id: id,
      bet: bet,
      stops: nextStops,
      symbols: symbols,
      win: bet * mult,
      balance: balance,
    );
  });

  int _multiplier(List<SlotSymbol> symbols) {
    final reels = config.winningReels(symbols);
    if (reels == 0) return 0;
    return config.paytable
        .firstWhere((p) => p.symbol == symbols.first && p.count == reels)
        .multiplier;
  }
}

class MemoryLocalStore implements LocalStore {
  MemoryLocalStore({this.pendingSpin});

  @override
  String get clientId => 'test-client';

  @override
  PendingSpin? pendingSpin;

  @override
  Future<void> savePendingSpin(PendingSpin spin) async => pendingSpin = spin;

  @override
  Future<void> clearPendingSpin() async => pendingSpin = null;
}

/// Барабаны без анимации: записывают вызовы, Future завершаются сразу.
class FakeReels implements ReelsView {
  final calls = <String>[];
  List<List<SlotSymbol>>? strips;
  List<int>? stoppedAt;
  int? wonReels;
  bool? bigWin;

  /// Вызывается в момент остановки: проверить состояние контроллера.
  void Function()? onStop;

  @override
  void setStrips(List<List<SlotSymbol>> strips) {
    calls.add('setStrips');
    this.strips = strips;
  }

  @override
  void startSpin() => calls.add('start');

  @override
  Future<void> stopAt(List<int> stops) async {
    calls.add('stop');
    stoppedAt = stops;
    onStop?.call();
  }

  @override
  void hurry() => calls.add('hurry');

  @override
  Future<void> abort() async => calls.add('abort');

  @override
  Future<void> showWin({required int reels, required bool big}) async {
    calls.add('win');
    wonReels = reels;
    bigWin = big;
  }
}
