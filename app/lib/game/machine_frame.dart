import 'dart:math';
import 'dart:ui';

import 'package:flame/components.dart';

/// Корпус автомата: золотая рамка и светлые окна барабанов. Под барабанами.
/// Краски с градиентами создаются один раз, а не в каждом кадре.
class MachineFrame extends PositionComponent {
  MachineFrame({required Vector2 size, required this.windows, super.priority})
    : _body = Paint()
        ..shader = Gradient.linear(Offset.zero, Offset(0, size.y), [
          const Color(0xFF3A2A14),
          const Color(0xFF1A1208),
        ]),
      _border = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..shader = Gradient.linear(
          Offset.zero,
          Offset(size.x, size.y),
          [
            const Color(0xFFF7E08A),
            const Color(0xFFD4A843),
            const Color(0xFF8A6418),
          ],
          [0, 0.5, 1],
        ),
      super(size: size);

  /// Окна барабанов в координатах мира.
  final List<Rect> windows;
  final Paint _body;
  final Paint _border;
  static final _cream = Paint()..color = const Color(0xFFF5F1E8);

  @override
  void render(Canvas canvas) {
    final body = RRect.fromRectAndRadius(
      size.toRect().deflate(2),
      const Radius.circular(26),
    );
    canvas
      ..drawRRect(body, _body)
      ..drawRRect(body, _border);
    for (final w in windows) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(w, const Radius.circular(10)),
        _cream,
      );
    }
  }
}

/// Затемнение у верхнего и нижнего края окон: барабан выглядит цилиндром.
/// Над барабанами.
class ReelShade extends Component {
  ReelShade({required List<Rect> windows, super.priority})
    : _bands = [
        for (final w in windows) ...[
          _band(
            Rect.fromLTWH(w.left, w.top, w.width, w.height * 0.22),
            down: true,
          ),
          _band(
            Rect.fromLTWH(
              w.left,
              w.bottom - w.height * 0.22,
              w.width,
              w.height * 0.22,
            ),
            down: false,
          ),
        ],
      ];

  final List<(Rect, Paint)> _bands;

  static (Rect, Paint) _band(Rect r, {required bool down}) => (
    r,
    Paint()
      ..shader = Gradient.linear(
        down ? r.topLeft : r.bottomLeft,
        down ? r.bottomLeft : r.topLeft,
        [const Color(0x88000000), const Color(0x00000000)],
      ),
  );

  @override
  void render(Canvas canvas) {
    for (final (rect, paint) in _bands) {
      canvas.drawRect(rect, paint);
    }
  }
}

/// Линия выплат через центр окон и стрелки по краям. При выигрыше светится.
class Payline extends Component {
  Payline({
    required this.lineY,
    required this.left,
    required this.right,
    super.priority,
  });

  final double lineY;
  final double left;
  final double right;

  bool glowing = false;
  double _time = 0;

  static final _line = Paint()
    ..color = const Color(0x99E8364F)
    ..strokeWidth = 3;
  static final _glow = Paint()
    ..strokeWidth = 12
    ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
  static final _arrow = Paint()..color = const Color(0xFFD4A843);

  @override
  void update(double dt) => _time += dt;

  @override
  void render(Canvas canvas) {
    final y = lineY;
    if (glowing) {
      final pulse = 0.5 + 0.5 * sin(_time * 6);
      _glow.color = Color.fromRGBO(255, 214, 90, 0.4 + 0.4 * pulse);
      canvas.drawLine(Offset(left, y), Offset(right, y), _glow);
    }
    canvas.drawLine(Offset(left, y), Offset(right, y), _line);
    const a = 9.0;
    canvas
      ..drawPath(
        Path()
          ..moveTo(left - a - 4, y - a)
          ..lineTo(left - 4, y)
          ..lineTo(left - a - 4, y + a)
          ..close(),
        _arrow,
      )
      ..drawPath(
        Path()
          ..moveTo(right + a + 4, y - a)
          ..lineTo(right + 4, y)
          ..lineTo(right + a + 4, y + a)
          ..close(),
        _arrow,
      );
  }
}
