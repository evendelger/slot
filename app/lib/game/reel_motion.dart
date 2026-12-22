import 'dart:async';
import 'dart:math';

enum ReelPhase { idle, accelerating, spinning, stopping }

/// Движение одного барабана. Чистая математика без Flame: тестируется
/// без рендера, а `ReelComponent` только рисует [position].
///
/// [position] — дробный индекс символа в центре окна (на линии выплат).
/// Ячейка выше показывает символ `position − 1`, ниже — `position + 1`.
/// Лента едет вниз: при вращении [position] убывает.
///
/// Остановка устроена как в настоящих слотах. Когда пора тормозить,
/// барабан «подклеивает» в ленту нужный участок: сдвигает [position] на целое
/// число ячеек так, что через [brakeCells] ячеек на линии окажется `stop`.
/// На полной скорости символы размыты, подмену не видно, а сетка ячеек
/// не сдвигается. Тормозной путь и время торможения всегда одинаковы,
/// и барабан встаёт сразу, а не ждёт, пока нужный символ доедет по кругу.
/// Последние [brakeCells] ячеек и окно 3 × 3 — настоящая лента с сервера.
class ReelMotion {
  ReelMotion({
    required int length,
    this.maxSpeed = 24,
    this.accelDuration = 0.3,
    this.windUp = 0.15,
    this.windUpDuration = 0.2,
    this.brakeCells = 3,
    this.overshoot = 1.0,
    int start = 0,
  }) : assert(length > 0),
       _length = length,
       _base = start.toDouble();

  /// Скорость вращения, ячеек в секунду.
  final double maxSpeed;

  /// За сколько секунд барабан разгоняется до [maxSpeed].
  final double accelDuration;

  /// «Замах»: на старте лента чуть поднимается вверх, на столько ячеек.
  final double windUp;
  final double windUpDuration;

  /// Тормозной путь в целых ячейках; плюс дробная часть до сетки.
  final int brakeCells;

  /// Параметр easeOutBack: насколько барабан проскакивает цель и
  /// возвращается. 1,0 — на 3,7 % тормозного пути (~0,13 ячейки).
  final double overshoot;

  int _length;

  /// Позиция = (base − travel) mod length. travel растёт непрерывно,
  /// base меняется только на целые числа (подклейка ленты).
  double _base;
  double _travel = 0;
  double _velocity = 0;

  ReelPhase _phase = ReelPhase.idle;
  double _phaseTime = 0;
  double _phaseTravel = 0;

  // Торможение.
  double _brakeDistance = 0;
  double _brakeDuration = 0;
  int _brakeStop = 0;
  bool _splice = false;

  // Отложенная остановка: ждём [_brakeDelay] секунд вращения.
  _BrakeRequest? _request;
  Completer<void>? _landed;

  ReelPhase get phase => _phase;

  int get length => _length;

  /// Пройденный путь в ячейках с начала спина. Непрерывен, подклейка его
  /// не меняет; сбрасывается при остановке.
  double get travel => _travel;

  /// Скорость, ячеек в секунду. Положительная — лента едет вниз.
  double get velocity => _velocity;

  /// Индекс символа на линии выплат, в [0, length).
  double get position {
    final p = (_base - _travel) % _length;
    return p == _length ? 0 : p;
  }

  /// Индекс, на котором стоит барабан. Только в [ReelPhase.idle].
  int get restingIndex => position.round() % _length;

  /// Длина ленты сменилась (сервер обновил ленты). Позиция сохраняется
  /// по модулю новой длины.
  set length(int value) {
    assert(value > 0);
    if (value == _length) return;
    _base = (_base - _travel) % value + _travel;
    _length = value;
  }

  void start() {
    _request = null;
    _phase = ReelPhase.accelerating;
    _phaseTime = 0;
    _phaseTravel = _travel;
  }

  /// Остановиться так, чтобы на линии оказался символ [stop].
  /// [delay] — сколько ещё секунд крутиться перед торможением.
  /// Future завершается, когда барабан встал.
  Future<void> stopAt(int stop, {double delay = 0, int? brakeCells}) {
    assert(stop >= 0 && stop < _length);
    return _requestBrake(
      _BrakeRequest(
        stop: stop,
        delay: delay,
        cells: brakeCells ?? this.brakeCells,
        splice: true,
      ),
    );
  }

  /// Остановиться на ближайшей ячейке, без подклейки.
  Future<void> abort() => _requestBrake(
    const _BrakeRequest(stop: null, delay: 0, cells: 1, splice: false),
  );

  /// Сократить ожидание до торможения: кнопка STOP.
  void hurry({double delay = 0}) {
    if (_request case final r?) {
      _request = r.copyWith(delay: min(r.delay, delay));
    }
  }

  Future<void> _requestBrake(_BrakeRequest request) {
    if (_phase == ReelPhase.idle) {
      // Не крутится: abort уже выполнен, а stopAt на месте — тоже.
      if (request.stop == null || request.stop == restingIndex) {
        return Future.value();
      }
      start();
    }
    final landed = _landed ??= Completer<void>();
    if (_phase == ReelPhase.stopping) return landed.future; // уже тормозит
    _request = request;
    return landed.future;
  }

  void update(double dt) {
    var left = dt;
    // Цикл — чтобы большой dt (вкладка была в фоне) прошёл через все фазы.
    while (left > 1e-9 && _phase != ReelPhase.idle) {
      left = switch (_phase) {
        ReelPhase.accelerating => _accelerate(left),
        ReelPhase.spinning => _spin(left),
        ReelPhase.stopping => _brake(left),
        ReelPhase.idle => 0,
      };
    }
  }

  double _accelerate(double dt) {
    // Остаток кадра — только если фаза кончилась: иначе погрешность float
    // оставила бы «пыль» вроде 1e-17, и цикл в update не закончился бы.
    final left = _phaseTime + dt - accelDuration;
    final t = left >= 0 ? accelDuration : _phaseTime + dt;
    _phaseTime = t;
    final u = t / accelDuration;
    // Скорость по smoothstep: v = vMax·(3u² − 2u³), путь — её интеграл.
    // Замах — sin²: в начале и в конце его скорость нулевая, рывка нет.
    final wind = t < windUpDuration
        ? windUp * pow(sin(pi * t / windUpDuration), 2)
        : 0.0;
    final windSpeed = t < windUpDuration
        ? windUp * pi / windUpDuration * sin(2 * pi * t / windUpDuration)
        : 0.0;
    _travel =
        _phaseTravel +
        maxSpeed * accelDuration * (u * u * u - u * u * u * u / 2) -
        wind;
    _velocity = maxSpeed * (3 * u * u - 2 * u * u * u) - windSpeed;
    if (t >= accelDuration) {
      _phase = ReelPhase.spinning;
      _velocity = maxSpeed;
    }
    return max(left, 0);
  }

  double _spin(double dt) {
    if (_request case final r?) {
      if (r.delay <= 0) {
        _beginBrake(r);
        return dt;
      }
      final used = min(dt, r.delay);
      _request = r.copyWith(delay: r.delay - used);
      _travel += maxSpeed * used;
      return dt - used;
    }
    _travel += maxSpeed * dt;
    return 0;
  }

  void _beginBrake(_BrakeRequest r) {
    _request = null;
    final v = max(_velocity, 1.0);
    final current = _base - _travel;
    // До сетки: путь кончается на целой позиции.
    final frac = current - current.floorToDouble();
    _brakeDistance = r.cells + frac;
    final landing = (current - _brakeDistance).round();
    final stop = r.stop;
    if (r.splice && stop != null) {
      // Сдвиг base на целое число ячеек: сетка та же, символы другие.
      _base += ((stop - landing) % _length).toDouble();
      _brakeStop = stop;
    } else {
      _brakeStop = landing % _length;
    }
    _splice = r.splice;
    // Начальная скорость кривой = D·k/T, где k = f'(0) = overshoot + 3.
    // Берём T = k·D/v, тогда скорость на стыке не прыгает.
    _brakeDuration = (overshoot + 3) * _brakeDistance / v;
    _phase = ReelPhase.stopping;
    _phaseTime = 0;
    _phaseTravel = _travel;
  }

  double _brake(double dt) {
    final left = _phaseTime + dt - _brakeDuration;
    final t = left >= 0 ? _brakeDuration : _phaseTime + dt;
    _phaseTime = t;
    final u = t / _brakeDuration;
    _travel = _phaseTravel + _brakeDistance * _easeOutBack(u);
    _velocity = _brakeDistance / _brakeDuration * _easeOutBackSlope(u);
    if (left >= 0) _land();
    return max(left, 0);
  }

  void _land() {
    // Ровно на индексе, без накопленной ошибки float.
    _base = _brakeStop.toDouble();
    _travel = 0;
    _velocity = 0;
    _phase = ReelPhase.idle;
    _splice = false;
    final landed = _landed;
    _landed = null;
    landed?.complete();
  }

  /// Была ли подклейка в текущем торможении. Для отладки и тестов.
  bool get spliced => _splice;

  // easeOutBack: f(u) = 1 + (c+1)(u−1)³ + c(u−1)².
  double _easeOutBack(double u) {
    final x = u - 1;
    return 1 + (overshoot + 1) * x * x * x + overshoot * x * x;
  }

  double _easeOutBackSlope(double u) {
    final x = u - 1;
    return 3 * (overshoot + 1) * x * x + 2 * overshoot * x;
  }
}

final class _BrakeRequest {
  const _BrakeRequest({
    required this.stop,
    required this.delay,
    required this.cells,
    required this.splice,
  });

  /// null — встать на ближайшей ячейке.
  final int? stop;
  final double delay;
  final int cells;
  final bool splice;

  _BrakeRequest copyWith({double? delay}) => _BrakeRequest(
    stop: stop,
    delay: delay ?? this.delay,
    cells: cells,
    splice: splice,
  );
}
