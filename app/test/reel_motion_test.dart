import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:slot/game/reel_motion.dart';

/// Кадры неровные: обычно 60 FPS, иногда просадка, редко — вкладка в фоне.
double _dt(Random rnd) => switch (rnd.nextInt(20)) {
  0 => 0.25,
  < 4 => 1 / 30,
  _ => 1 / 60,
};

void _runUntilIdle(ReelMotion m, double Function() dt) {
  for (var i = 0; m.phase != ReelPhase.idle; i++) {
    expect(i, lessThan(10000), reason: 'барабан не остановился');
    m.update(dt());
  }
}

void main() {
  test('1000 случайных спинов: барабан встаёт ровно на stop', () {
    final rnd = Random(42);
    for (var i = 0; i < 1000; i++) {
      final n = 5 + rnd.nextInt(30);
      final m = ReelMotion(length: n, start: rnd.nextInt(n))..start();

      // Ответ сервера приходит в случайный момент, даже во время разгона.
      final responseAt = rnd.nextDouble() * 2;
      for (var t = 0.0; t < responseAt;) {
        final dt = _dt(rnd);
        m.update(dt);
        t += dt;
      }
      final stop = rnd.nextInt(n);
      m.stopAt(stop, delay: rnd.nextDouble() * 1.5);
      _runUntilIdle(m, () => _dt(rnd));

      expect(m.position, stop.toDouble(), reason: 'n=$n stop=$stop');
      expect(m.restingIndex, stop);
      expect(m.velocity, 0);
    }
  });

  test('скорость без рывков: разгон, вращение, торможение', () {
    const dt = 1 / 240;
    for (final stop in [0, 7, 13, 19]) {
      final m = ReelMotion(length: 20)..start();
      final travel = <double>[];
      void step() {
        m.update(dt);
        if (m.phase != ReelPhase.idle) travel.add(m.travel);
      }

      for (var i = 0; i < 240; i++) {
        step();
      }
      m.stopAt(stop);
      while (m.phase != ReelPhase.idle) {
        step();
      }

      // Ускорение — вторая разность пути. Рывок скорости на v за кадр дал бы
      // ускорение v/dt: для 24 ячеек/с — 5760 ячеек/с².
      var maxAccel = 0.0;
      for (var i = 2; i < travel.length; i++) {
        final a = (travel[i] - 2 * travel[i - 1] + travel[i - 2]) / (dt * dt);
        maxAccel = max(maxAccel, a.abs());
      }
      expect(maxAccel, lessThan(400), reason: 'stop=$stop');
      expect(m.position, stop.toDouble());
    }
  });

  test('торможение всегда одной длины: барабан не ждёт оборота', () {
    final m = ReelMotion(length: 25);
    final brake = (m.overshoot + 3) * (m.brakeCells + 1) / m.maxSpeed;
    for (var stop = 0; stop < 25; stop++) {
      m
        ..start()
        ..update(1); // разогнался
      m.stopAt(stop);
      var t = 0.0;
      while (m.phase != ReelPhase.idle) {
        m.update(1 / 120);
        t += 1 / 120;
      }
      expect(t, lessThanOrEqualTo(brake + 1 / 120), reason: 'stop=$stop');
      expect(m.restingIndex, stop);
    }
  });

  test('задержка остановки отсчитывается от запроса', () {
    final m = ReelMotion(length: 25)
      ..start()
      ..update(1);
    m.stopAt(3, delay: 0.5);
    m.update(0.49);
    expect(m.phase, ReelPhase.spinning);
    m.update(0.02);
    expect(m.phase, ReelPhase.stopping);
  });

  test('hurry сокращает задержку', () {
    final m = ReelMotion(length: 25)
      ..start()
      ..update(1);
    m.stopAt(3, delay: 5);
    m.hurry();
    m.update(1 / 60);
    expect(m.phase, ReelPhase.stopping);
  });

  test('abort: на ближайшей целой ячейке', () {
    final m = ReelMotion(length: 25)
      ..start()
      ..update(0.77);
    m.abort();
    _runUntilIdle(m, () => 1 / 60);
    expect(m.position, m.position.roundToDouble());
  });

  test('Future остановки завершается после остановки', () async {
    final m = ReelMotion(length: 10)..start();
    var landed = false;
    final f = m.stopAt(4).then((_) => landed = true);
    m.update(0.5);
    await Future<void>.delayed(Duration.zero);
    expect(landed, isFalse);
    _runUntilIdle(m, () => 1 / 60);
    await f;
    expect(landed, isTrue);
  });

  test('stopAt на стоящем барабане: прокрутка до нужного символа', () async {
    final m = ReelMotion(length: 10, start: 2);
    final f = m.stopAt(2);
    expect(m.phase, ReelPhase.idle, reason: 'уже стоит на 2');
    await f;
    final g = m.stopAt(6);
    _runUntilIdle(m, () => 1 / 60);
    await g;
    expect(m.restingIndex, 6);
  });

  test('смена длины ленты на ходу сохраняет позицию по модулю', () {
    final m = ReelMotion(length: 25)
      ..start()
      ..update(1);
    m.length = 23;
    expect(m.position, inInclusiveRange(0, 23));
    m.stopAt(22);
    _runUntilIdle(m, () => 1 / 60);
    expect(m.restingIndex, 22);
  });
}
