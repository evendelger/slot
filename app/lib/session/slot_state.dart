import '../domain/slot.dart';

sealed class SlotState {
  const SlotState();
}

/// Загружаем ленты и баланс.
final class SlotLoading extends SlotState {
  const SlotLoading();
}

final class SlotLoadFailed extends SlotState {
  const SlotLoadFailed(this.error);

  final Object error;
}

enum SpinPhase {
  idle,

  /// Барабаны крутятся или останавливаются.
  spinning,

  /// Подсветка выигрыша. Новый спин её прерывает.
  celebrating,
}

enum NoticeKind {
  /// Запрос спина не прошёл, повторяем с тем же id.
  retrying,

  /// Повторы кончились. Спин мог пройти на сервере: SPIN повторит тот же id.
  connectionLost,

  /// Сервер ответил 409.
  noFunds,

  /// После перезапуска доигран незавершённый спин.
  recovered,
  error,
}

final class Notice {
  const Notice(this.kind, [this.message = '']);

  final NoticeKind kind;
  final String message;
}

final class SlotReady extends SlotState {
  const SlotReady({
    required this.config,
    required this.balance,
    required this.bet,
    this.phase = SpinPhase.idle,
    this.lastWin = 0,
    this.bigWin = false,
    this.spinCount = 0,
    this.hasPending = false,
    this.autoLeft = 0,
    this.autoWin = 0,
    this.notice,
  });

  final SlotConfig config;

  /// Баланс на экране. Во время спина ставка уже вычтена, выигрыш ещё нет.
  final int balance;
  final int bet;
  final SpinPhase phase;

  /// Выигрыш последнего спина, 0 — не было.
  final int lastWin;

  /// Крупный ли он. Считается от ставки спина: ставку на экране можно
  /// сменить, пока выигрыш ещё подсвечен.
  final bool bigWin;

  /// Сколько спинов показано: ключ для анимации счётчика выигрыша.
  final int spinCount;

  /// Есть спин, который сервер мог провести, а игрок ещё не видел.
  /// Тогда SPIN повторяет его, а не делает новый.
  final bool hasPending;

  /// Сколько спинов осталось в автоигре, 0 — она не идёт.
  final int autoLeft;

  /// Сумма выигрышей за серию автоигры.
  final int autoWin;
  final Notice? notice;

  bool get canSpin =>
      phase != SpinPhase.spinning && (hasPending || balance >= bet);

  bool get canChangeBet => phase != SpinPhase.spinning && !hasPending;

  SlotReady copyWith({
    SlotConfig? config,
    int? balance,
    int? bet,
    SpinPhase? phase,
    int? lastWin,
    bool? bigWin,
    int? spinCount,
    bool? hasPending,
    int? autoLeft,
    int? autoWin,
    Notice? Function()? notice,
  }) => SlotReady(
    config: config ?? this.config,
    balance: balance ?? this.balance,
    bet: bet ?? this.bet,
    phase: phase ?? this.phase,
    lastWin: lastWin ?? this.lastWin,
    bigWin: bigWin ?? this.bigWin,
    spinCount: spinCount ?? this.spinCount,
    hasPending: hasPending ?? this.hasPending,
    autoLeft: autoLeft ?? this.autoLeft,
    autoWin: autoWin ?? this.autoWin,
    notice: notice != null ? notice() : this.notice,
  );
}
