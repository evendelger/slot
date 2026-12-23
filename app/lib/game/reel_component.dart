import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';

import '../domain/slot.dart';
import 'reel_motion.dart';
import 'symbol_atlas.dart';

/// Один барабан: окно в 3 ячейки, лента под ним движется по [motion].
class ReelComponent extends PositionComponent {
  ReelComponent({
    required List<SlotSymbol> strip,
    required this.atlas,
    required super.position,
    required super.size,
    this.rows = 3,
    super.priority,
  }) : _strip = strip,
       motion = ReelMotion(length: strip.length);

  final SymbolAtlas atlas;
  final ReelMotion motion;
  final int rows;

  /// Скорость, с которой символы рисуются размытыми, ячеек в секунду.
  static const blurSpeed = 9.0;

  List<SlotSymbol> _strip;

  /// Символ на линии выплат выигрышный: пульсирует и подсвечен.
  bool highlighted = false;

  /// Предвкушение: барабан крутится дольше остальных, рамка мерцает.
  bool anticipating = false;
  double _time = 0;

  static final _glowPaint = Paint();
  static final _framePaint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 5;

  List<SlotSymbol> get strip => _strip;

  set strip(List<SlotSymbol> value) {
    _strip = value;
    motion.length = value.length;
  }

  @override
  void update(double dt) {
    motion.update(dt);
    _time += dt;
  }

  @override
  void render(Canvas canvas) {
    final cellH = size.y / rows;
    final center = rows ~/ 2;
    final p = motion.position;
    final blurred = motion.velocity.abs() > blurSpeed;
    final symbolSize = min(size.x, cellH) * 0.84;
    final n = _strip.length;
    final resting = motion.phase == ReelPhase.idle;

    canvas
      ..save()
      ..clipRect(size.toRect());

    if (highlighted && resting) {
      final pulse = 0.5 + 0.5 * sin(_time * 6);
      _glowPaint.color = Color.fromRGBO(255, 214, 90, 0.25 + 0.3 * pulse);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(4, center * cellH + 4, size.x - 8, cellH - 8),
          const Radius.circular(12),
        ),
        _glowPaint,
      );
    }

    // Видны ячейки p − 1 .. p + 1 и частично соседние сверху и снизу.
    final first = p.floor() - center - 1;
    final last = p.floor() + center + 1;
    for (var k = first; k <= last; k++) {
      final top = (k - p + center) * cellH;
      final symbol = _strip[k % n];
      var s = symbolSize;
      if (highlighted && resting && k == p.round()) {
        s *= 1 + 0.06 * (1 + sin(_time * 6)); // пульс до 1,12
      }
      final dst = Rect.fromCenter(
        center: Offset(size.x / 2, top + cellH / 2),
        width: s,
        height: s,
      );
      atlas.render(canvas, symbol, dst, blurred: blurred);
    }
    canvas.restore();

    if (anticipating) {
      final pulse = 0.5 + 0.5 * sin(_time * 14);
      _framePaint.color = Color.fromRGBO(255, 200, 60, 0.5 + 0.5 * pulse);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          size.toRect().deflate(2.5),
          const Radius.circular(10),
        ),
        _framePaint,
      );
    }
  }
}
