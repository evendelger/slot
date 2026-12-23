import 'dart:async';
import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';
import 'package:flame/game.dart';
import 'package:flame/particles.dart';
import 'package:flutter/services.dart';

import '../domain/slot.dart';
import '../session/reels_view.dart';
import 'machine_frame.dart';
import 'reel_component.dart';
import 'symbol_atlas.dart';

/// Игровая часть: барабаны, рамка, линия выплат, эффекты выигрыша.
/// Баланс, ставка и кнопки — Flutter-виджеты вокруг GameWidget.
///
/// Мир фиксированного размера [worldSize]: Flame масштабирует его в любое
/// место, которое ему отвели, с сохранением пропорций.
class SlotGame extends FlameGame implements ReelsView {
  SlotGame()
    : super(
        camera: CameraComponent.withFixedResolution(
          width: worldSize.x,
          height: worldSize.y,
        ),
      );

  static final worldSize = Vector2(520, 430);
  static const _padding = 20.0;
  static const _gap = 12.0;
  static const _rows = 3;

  /// Пауза между остановками соседних барабанов, секунд.
  static const stagger = 0.3;

  /// Сколько длится показ крупного выигрыша. Столько же идёт Lottie.
  static const bigWinDuration = Duration(milliseconds: 2500);

  /// Насколько дольше крутится последний барабан при предвкушении.
  static const anticipation = 1.1;

  /// Символы, ради которых стоит потянуть интригу: дорогие тройки.
  static const _anticipated = {SlotSymbol.seven, SlotSymbol.bar};

  late final SymbolAtlas _atlas;
  final _reels = <ReelComponent>[];
  List<List<SlotSymbol>>? _strips;
  MachineFrame? _frame;
  ReelShade? _shade;
  Payline? _payline;
  bool _hurried = false;

  /// Окна барабанов для их количества: ширина делится поровну.
  static List<Rect> _windows(int count) {
    final width = (worldSize.x - 2 * _padding - (count - 1) * _gap) / count;
    final height = worldSize.y - 2 * _padding;
    return [
      for (var i = 0; i < count; i++)
        Rect.fromLTWH(_padding + i * (width + _gap), _padding, width, height),
    ];
  }

  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Future<void> onLoad() async {
    camera.viewfinder.anchor = Anchor.topLeft;
    _atlas = await SymbolAtlas.create();
    if (_strips case final strips?) _build(strips);
  }

  @override
  void onRemove() {
    _atlas.dispose();
    super.onRemove();
  }

  // ReelsView.

  @override
  void setStrips(List<List<SlotSymbol>> strips) {
    _strips = strips;
    if (!isLoaded) return; // соберёт onLoad
    if (strips.length == _reels.length) {
      // То же число барабанов: меняем ленты на ходу, вращение не прерывается.
      for (var i = 0; i < strips.length; i++) {
        _reels[i].strip = strips[i];
      }
    } else {
      _build(strips);
    }
  }

  @override
  void startSpin() {
    _hurried = false;
    _payline?.glowing = false;
    for (final r in _reels) {
      r
        ..highlighted = false
        ..anticipating = false
        ..motion.start();
    }
  }

  @override
  Future<void> stopAt(List<int> stops) async {
    // При восстановлении спина ответ может прийти раньше, чем игра загрузилась.
    await loaded;
    assert(stops.length == _reels.length);
    final last = _reels.length - 1;
    final first = _reels.first.strip[stops.first];
    // Первые два барабана дали дорогую пару — последний крутится дольше.
    final anticipate =
        !_hurried &&
        _reels.length >= 3 &&
        _anticipated.contains(first) &&
        _reels[1].strip[stops[1]] == first;

    final landed = <Future<void>>[];
    for (var i = 0; i < _reels.length; i++) {
      final reel = _reels[i];
      var delay = _hurried ? i * 0.08 : i * stagger;
      if (anticipate && i == last) {
        delay += anticipation;
        reel.anticipating = true;
      }
      landed.add(
        reel.motion
            .stopAt(stops[i], delay: delay, brakeCells: _hurried ? 1 : null)
            .then((_) {
              reel.anticipating = false;
              HapticFeedback.lightImpact();
            }),
      );
    }
    await Future.wait(landed);
  }

  @override
  void hurry() {
    _hurried = true;
    for (var i = 0; i < _reels.length; i++) {
      _reels[i]
        ..anticipating = false
        ..motion.hurry(delay: i * 0.08);
    }
  }

  @override
  Future<void> abort() async {
    for (final r in _reels) {
      r.anticipating = false;
    }
    await Future.wait([for (final r in _reels) r.motion.abort()]);
  }

  @override
  Future<void> showWin({required int reels, required bool big}) async {
    for (var i = 0; i < _reels.length; i++) {
      _reels[i].highlighted = i < reels;
    }
    _payline?.glowing = true;
    if (big) showCoins();
    final done = Completer<void>();
    world.add(
      TimerComponent(
        period: big ? bigWinDuration.inMilliseconds / 1000 : 1.2,
        removeOnFinish: true,
        onTick: done.complete,
      ),
    );
    await done.future;
  }

  void _build(List<List<SlotSymbol>> strips) {
    for (final c in [..._reels, ?_frame, ?_shade, ?_payline]) {
      c.removeFromParent();
    }
    _reels.clear();
    final windows = _windows(strips.length);
    for (var i = 0; i < strips.length; i++) {
      _reels.add(
        ReelComponent(
          strip: strips[i],
          atlas: _atlas,
          rows: _rows,
          position: Vector2(windows[i].left, windows[i].top),
          size: Vector2(windows[i].width, windows[i].height),
          priority: 1,
        ),
      );
    }
    final lineY = _padding + (worldSize.y - 2 * _padding) / 2;
    world.addAll([
      _frame = MachineFrame(size: worldSize, windows: windows, priority: 0),
      ..._reels,
      _shade = ReelShade(windows: windows, priority: 2),
      _payline = Payline(
        lineY: lineY,
        left: windows.first.left,
        right: windows.last.right,
        priority: 3,
      ),
    ]);
  }

  /// Монеты из центра: крупный выигрыш или демо.
  void showCoins() {
    final rnd = Random();
    const colors = [Color(0xFFFFD54F), Color(0xFFFFB300), Color(0xFFFFF176)];
    world.add(
      ParticleSystemComponent(
        position: worldSize / 2,
        priority: 10,
        particle: Particle.generate(
          count: 70,
          lifespan: 1.8,
          generator: (i) {
            final angle = -pi / 2 + (rnd.nextDouble() - 0.5) * pi * 0.9;
            final speed = 260 + rnd.nextDouble() * 380;
            return AcceleratedParticle(
              acceleration: Vector2(0, 700),
              speed: Vector2(cos(angle), sin(angle)) * speed,
              child: CircleParticle(
                radius: 4 + rnd.nextDouble() * 5,
                paint: Paint()..color = colors[i % colors.length],
              ),
            );
          },
        ),
      ),
    );
  }
}
