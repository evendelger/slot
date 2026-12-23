import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../data/api_client.dart';
import '../data/local_store.dart';
import '../data/slot_api.dart';
import '../domain/retry.dart';
import '../domain/slot.dart';
import 'reels_view.dart';
import 'slot_state.dart';

/// Сценарий спина: сервер решает исход, барабаны его анимируют.
///
/// ```
/// SPIN → барабаны крутятся ─┬─ POST /api/spins {id, bet} (повторы с тем же id)
///                            └─ минимум [minSpin] вращения
///      → stopAt(stops) → баланс и выигрыш → подсветка
/// ```
class SlotController extends ValueNotifier<SlotState> {
  SlotController({
    required this._api,
    required this._store,
    required this._reels,
    String Function()? newId,
    this._sleep = realSleep,
    this.minSpin = const Duration(milliseconds: 700),
    this.retryDelays = const [
      Duration(milliseconds: 500),
      Duration(seconds: 1),
      Duration(seconds: 2),
    ],
    this.bigWinMultiplier = 25,
    this.autoplayPause = const Duration(milliseconds: 600),
  }) : _newId = newId ?? const Uuid().v4,
       super(const SlotLoading());

  final SlotApi _api;
  final LocalStore _store;
  final ReelsView _reels;
  final String Function() _newId;
  final Sleep _sleep;

  /// Барабаны крутятся не меньше этого, даже если сервер ответил мгновенно:
  /// иначе спин выглядит как дёрнувшаяся картинка.
  final Duration minSpin;
  final List<Duration> retryDelays;

  /// Выигрыш от стольких ставок — «BIG WIN».
  final int bigWinMultiplier;

  /// Пауза между спинами автоигры.
  final Duration autoplayPause;

  /// Номер текущего спина: устаревшие продолжения не трогают состояние.
  int _seq = 0;
  Completer<void>? _hurry;

  SlotReady get _ready => value as SlotReady;

  /// Ленты, баланс и, если приложение закрыли посреди спина, его результат.
  Future<void> load() async {
    if (value is SlotReady) return;
    value = const SlotLoading();
    final PendingSpin? pending;
    try {
      final [config as SlotConfig, balance as int] = await Future.wait<Object>([
        _api.getSlot(),
        _api.getWallet(),
      ], eagerError: true);
      _reels.setStrips(config.strips);
      pending = _store.pendingSpin;
      value = SlotReady(
        config: config,
        balance: balance,
        bet: pending?.bet ?? _defaultBet(config.bets, balance),
        hasPending: pending != null,
      );
    } on Object catch (e) {
      value = SlotLoadFailed(e);
      return;
    }
    // Сервер мог провести ставку, а игрок не увидел результат. Повтор
    // с тем же id вернёт сохранённый исход и не спишет ставку снова.
    if (pending != null) await _play(pending, recovered: true);
  }

  /// Новый спин или повтор незавершённого (после потери связи).
  Future<void> spin() async {
    if (value is! SlotReady || !_ready.canSpin) return;
    final pending = _store.pendingSpin;
    if (pending != null) return _play(pending);

    final spin = PendingSpin(id: _newId(), bet: _ready.bet);
    // Как в настоящих слотах: ставка уходит с баланса сразу.
    _beginSpin(balance: _ready.balance - spin.bet);
    // id сохраняется до запроса: если приложение закроют, пока запрос
    // в пути, при запуске спин будет доигран.
    await _store.savePendingSpin(spin);
    await _play(spin, begun: true);
  }

  /// Автоигра: [count] спинов подряд с текущей ставкой.
  Future<void> startAutoplay(int count) async {
    if (value is! SlotReady || _ready.autoLeft > 0) return;
    value = _ready.copyWith(autoLeft: count, autoWin: 0);
    while (value is SlotReady && _ready.autoLeft > 0) {
      // Серия не должна застревать на спине, который потерялся из-за сети.
      if (_ready.hasPending) await _store.clearPendingSpin();
      if (!_ready.canSpin) break;
      value = _ready.copyWith(autoLeft: _ready.autoLeft - 1);
      await spin();
      await _sleep(autoplayPause);
    }
    stopAutoplay();
  }

  /// Текущий спин доигрывается, новые не начинаются.
  void stopAutoplay() {
    if (value is SlotReady) value = _ready.copyWith(autoLeft: 0);
  }

  /// Кнопка STOP: барабаны встают сразу, как только известен результат.
  void quickStop() {
    if (value is! SlotReady || _ready.phase != SpinPhase.spinning) return;
    if (_hurry case final h? when !h.isCompleted) h.complete();
    _reels.hurry();
  }

  void setBet(int bet) {
    if (value is! SlotReady) return;
    final s = _ready;
    if (!s.canChangeBet || !s.config.bets.contains(bet)) return;
    value = s.copyWith(bet: bet);
  }

  Future<void> resetBalance() async {
    if (value is! SlotReady || _ready.phase == SpinPhase.spinning) return;
    try {
      final balance = await _api.resetWallet();
      value = _ready.copyWith(balance: balance, notice: () => null);
    } on Object catch (e) {
      _setNotice(
        Notice(NoticeKind.error, 'Не удалось сбросить баланс: ${_describe(e)}'),
      );
    }
  }

  void dismissNotice() {
    if (value is SlotReady) _setNotice(null);
  }

  void _beginSpin({int? balance, Notice? notice}) {
    _seq++;
    _hurry = Completer<void>();
    value = _ready.copyWith(
      balance: balance,
      phase: SpinPhase.spinning,
      lastWin: 0,
      bigWin: false,
      hasPending: true,
      notice: () => notice,
    );
    _reels.startSpin();
  }

  Future<void> _play(
    PendingSpin spin, {
    bool recovered = false,
    bool begun = false,
  }) async {
    if (!begun) {
      _beginSpin(notice: recovered ? const Notice(NoticeKind.recovered) : null);
    }
    final seq = _seq;
    final minSpinDone = _sleep(minSpin);

    final SpinResult result;
    try {
      result = await retry(
        () => _api.spin(spin.id, spin.bet),
        retryIf: isTransient,
        delays: retryDelays,
        sleep: _sleep,
        onRetry: (_, _) => _setNotice(const Notice(NoticeKind.retrying)),
      );
      await _ensureStripsMatch(result);
    } on Object catch (e) {
      await _onSpinError(e, spin);
      return;
    }

    await Future.any([minSpinDone, _hurry!.future]);
    // Ставка проведена, выигрыш покажем после остановки: иначе цифра
    // раскроет исход раньше барабанов.
    value = _ready.copyWith(
      balance: result.balance - result.win,
      autoWin: _ready.autoWin + result.win,
      notice: () => recovered ? _ready.notice : null,
    );
    await _reels.stopAt(result.stops);
    await _store.clearPendingSpin();

    final won = result.win > 0;
    value = _ready.copyWith(
      balance: result.balance,
      lastWin: result.win,
      bigWin: result.win >= result.bet * bigWinMultiplier,
      spinCount: _ready.spinCount + 1,
      phase: won ? SpinPhase.celebrating : SpinPhase.idle,
      hasPending: false,
    );
    if (!won) return;
    await _reels.showWin(
      reels: _ready.config.winningReels(result.symbols),
      big: _ready.bigWin,
    );
    // За время подсветки игрок мог начать новый спин.
    if (seq == _seq && _ready.phase == SpinPhase.celebrating) {
      value = _ready.copyWith(phase: SpinPhase.idle);
    }
  }

  /// Если сервер сменил ленты, барабаны встали бы не на те символы:
  /// перечитываем `GET /api/slot`.
  Future<void> _ensureStripsMatch(SpinResult result) async {
    if (_ready.config.matches(result)) return;
    final config = await retry(
      _api.getSlot,
      retryIf: isTransient,
      delays: retryDelays,
      sleep: _sleep,
    );
    _reels.setStrips(config.strips);
    value = _ready.copyWith(config: config);
    if (!config.matches(result)) {
      throw const FormatException('spin result does not match slot strips');
    }
  }

  Future<void> _onSpinError(Object e, PendingSpin spin) async {
    await _reels.abort();

    // Ответа нет: сервер мог провести ставку. id остаётся, SPIN повторит его.
    if (isTransient(e)) {
      value = _ready.copyWith(
        phase: SpinPhase.idle,
        notice: () => const Notice(NoticeKind.connectionLost),
      );
      return;
    }

    // Сервер ответил: спин не проведён (4xx) или проведён, но ответ
    // не разобрать. В обоих случаях повтор не нужен, баланс — с сервера.
    await _store.clearPendingSpin();
    if (e is ApiException && e.status == 401) {
      value = SlotLoadFailed(e);
      return;
    }

    final Notice notice;
    switch (e) {
      case ApiException(code: 'insufficient_funds'):
        notice = const Notice(NoticeKind.noFunds);
      case ApiException(code: 'bad_request'):
        // Скорее всего, на сервере сменились ставки.
        await _reloadConfig();
        notice = const Notice(
          NoticeKind.error,
          'Ставка недоступна, настройки слота обновлены',
        );
      default:
        debugPrint('spin ${spin.id} failed: $e');
        notice = Notice(NoticeKind.error, 'Спин не удался: ${_describe(e)}');
    }
    final balance = await _walletOrNull();
    value = _ready.copyWith(
      phase: SpinPhase.idle,
      balance: balance ?? _ready.balance + spin.bet,
      hasPending: false,
      notice: () => notice,
    );
  }

  Future<void> _reloadConfig() async {
    try {
      final config = await _api.getSlot();
      _reels.setStrips(config.strips);
      final bet = config.bets.contains(_ready.bet)
          ? _ready.bet
          : _defaultBet(config.bets, _ready.balance);
      value = _ready.copyWith(config: config, bet: bet);
    } on Object catch (e) {
      debugPrint('reload slot config: $e');
    }
  }

  Future<int?> _walletOrNull() async {
    try {
      return await _api.getWallet();
    } on Object {
      return null;
    }
  }

  void _setNotice(Notice? notice) =>
      value = _ready.copyWith(notice: () => notice);

  /// Ставка по умолчанию: около 1 % баланса, но не меньше минимальной.
  static int _defaultBet(List<int> bets, int balance) => bets.lastWhere(
    (b) => b <= max(balance ~/ 100, bets.first),
    orElse: () => bets.first,
  );

  static String _describe(Object e) => switch (e) {
    ApiException(:final status, :final code) => '$code ($status)',
    NetworkException() => 'нет связи с сервером',
    _ => e.toString(),
  };
}
