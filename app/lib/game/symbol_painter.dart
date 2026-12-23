import 'dart:math';
import 'dart:ui';

import '../domain/slot.dart';

/// Рисует символ в квадрате `size × size` с началом в (0, 0).
///
/// Символы нарисованы кодом, а не эмодзи и не шрифтом: так они одинаковы
/// на iOS и Web и не ждут загрузки шрифтов (CanvasKit тянет их с CDN).
/// Внутри всё в единичных координатах: 0..1.
void paintSymbol(Canvas canvas, SlotSymbol symbol, double size) {
  canvas
    ..save()
    ..scale(size);
  switch (symbol) {
    case SlotSymbol.cherry:
      _cherry(canvas);
    case SlotSymbol.lemon:
      _lemon(canvas);
    case SlotSymbol.orange:
      _orange(canvas);
    case SlotSymbol.plum:
      _plum(canvas);
    case SlotSymbol.bell:
      _bell(canvas);
    case SlotSymbol.bar:
      _bar(canvas);
    case SlotSymbol.seven:
      _seven(canvas);
  }
  canvas.restore();
}

Paint _fill(Color c) => Paint()..color = c;

Paint _stroke(Color c, double width) => Paint()
  ..color = c
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..strokeCap = StrokeCap.round
  ..strokeJoin = StrokeJoin.round;

/// Объём: радиальный градиент со светом слева сверху.
Paint _ball(Offset center, double radius, Color light, Color dark) => Paint()
  ..shader = Gradient.radial(
    center.translate(-radius * 0.35, -radius * 0.35),
    radius * 1.4,
    [light, dark],
  );

void _shine(Canvas c, Offset center, double radius) {
  c.drawCircle(
    center.translate(-radius * 0.4, -radius * 0.42),
    radius * 0.2,
    _fill(const Color(0xB3FFFFFF)),
  );
}

void _cherry(Canvas c) {
  final stem = _stroke(const Color(0xFF2E7D32), 0.045);
  c
    ..drawPath(
      Path()
        ..moveTo(0.34, 0.56)
        ..quadraticBezierTo(0.40, 0.32, 0.60, 0.18),
      stem,
    )
    ..drawPath(
      Path()
        ..moveTo(0.66, 0.60)
        ..quadraticBezierTo(0.64, 0.36, 0.60, 0.18),
      stem,
    )
    ..drawPath(
      Path()
        ..moveTo(0.60, 0.18)
        ..quadraticBezierTo(0.72, 0.04, 0.88, 0.14)
        ..quadraticBezierTo(0.74, 0.28, 0.60, 0.18),
      _fill(const Color(0xFF43A047)),
    );
  for (final (center, r) in [
    (const Offset(0.33, 0.68), 0.18),
    (const Offset(0.66, 0.72), 0.18),
  ]) {
    c
      ..drawCircle(
        center,
        r,
        _ball(center, r, const Color(0xFFFF6B6B), const Color(0xFFB71C1C)),
      )
      ..drawCircle(center, r, _stroke(const Color(0xFF7F0000), 0.02));
    _shine(c, center, r);
  }
}

void _lemon(Canvas c) {
  const center = Offset(0.5, 0.52);
  c
    ..save()
    ..translate(center.dx, center.dy)
    ..rotate(-pi / 12)
    ..translate(-center.dx, -center.dy);
  final body = Path()
    ..addOval(Rect.fromCenter(center: center, width: 0.66, height: 0.46))
    ..addOval(Rect.fromCircle(center: const Offset(0.16, 0.52), radius: 0.06))
    ..addOval(Rect.fromCircle(center: const Offset(0.84, 0.52), radius: 0.06));
  c
    ..drawPath(
      body,
      _ball(center, 0.33, const Color(0xFFFFF59D), const Color(0xFFF9A825)),
    )
    ..drawOval(
      Rect.fromCenter(center: center, width: 0.66, height: 0.46),
      _stroke(const Color(0xFFC49000), 0.02),
    );
  _shine(c, center, 0.26);
  c.restore();
}

void _orange(Canvas c) {
  const center = Offset(0.5, 0.56);
  const r = 0.32;
  c
    ..drawCircle(
      center,
      r,
      _ball(center, r, const Color(0xFFFFCC80), const Color(0xFFE65100)),
    )
    ..drawCircle(center, r, _stroke(const Color(0xFFA04000), 0.02))
    ..drawPath(
      Path()
        ..moveTo(0.50, 0.25)
        ..quadraticBezierTo(0.58, 0.08, 0.76, 0.12)
        ..quadraticBezierTo(0.66, 0.28, 0.50, 0.25),
      _fill(const Color(0xFF43A047)),
    )
    ..drawCircle(
      const Offset(0.50, 0.26),
      0.025,
      _fill(const Color(0xFF5D4037)),
    );
  _shine(c, center, r);
}

void _plum(Canvas c) {
  const center = Offset(0.5, 0.56);
  final oval = Rect.fromCenter(center: center, width: 0.56, height: 0.62);
  c
    ..drawLine(
      const Offset(0.50, 0.27),
      const Offset(0.56, 0.13),
      _stroke(const Color(0xFF5D4037), 0.04),
    )
    ..drawOval(
      oval,
      _ball(center, 0.31, const Color(0xFFCE93D8), const Color(0xFF4A148C)),
    )
    ..drawOval(oval, _stroke(const Color(0xFF2A0A4A), 0.02))
    ..drawPath(
      Path()
        ..moveTo(0.50, 0.28)
        ..quadraticBezierTo(0.40, 0.56, 0.50, 0.85),
      _stroke(const Color(0x66200040), 0.025),
    );
  _shine(c, center, 0.3);
}

void _bell(Canvas c) {
  final body = Path()
    ..moveTo(0.20, 0.72)
    ..cubicTo(0.28, 0.62, 0.22, 0.22, 0.50, 0.20)
    ..cubicTo(0.78, 0.22, 0.72, 0.62, 0.80, 0.72)
    ..close();
  final rim = RRect.fromLTRBR(
    0.14,
    0.68,
    0.86,
    0.78,
    const Radius.circular(0.05),
  );
  final gold = Paint()
    ..shader = Gradient.linear(
      const Offset(0.3, 0.2),
      const Offset(0.7, 0.8),
      [
        const Color(0xFFFFECB3),
        const Color(0xFFFFB300),
        const Color(0xFFB26A00),
      ],
      [0, 0.5, 1],
    );
  final outline = _stroke(const Color(0xFF7A4A00), 0.022);
  c
    ..drawCircle(const Offset(0.50, 0.84), 0.07, _fill(const Color(0xFFB26A00)))
    ..drawCircle(const Offset(0.50, 0.18), 0.05, gold)
    ..drawCircle(const Offset(0.50, 0.18), 0.05, outline)
    ..drawPath(body, gold)
    ..drawPath(body, outline)
    ..drawRRect(rim, gold)
    ..drawRRect(rim, outline)
    ..drawLine(
      const Offset(0.38, 0.32),
      const Offset(0.32, 0.60),
      _stroke(const Color(0x99FFFFFF), 0.04),
    );
}

void _bar(Canvas c) {
  final plate = RRect.fromLTRBR(
    0.06,
    0.28,
    0.94,
    0.72,
    const Radius.circular(0.08),
  );
  c
    ..drawRRect(
      plate,
      Paint()
        ..shader = Gradient.linear(
          const Offset(0, 0.28),
          const Offset(0, 0.72),
          [const Color(0xFF424242), const Color(0xFF0A0A0A)],
        ),
    )
    ..drawRRect(plate, _stroke(const Color(0xFFD4A843), 0.035));

  // Буквы штрихами: без шрифта, который на Web мог ещё не загрузиться.
  final ink = _stroke(const Color(0xFFFFFFFF), 0.05);
  const y0 = 0.38, y1 = 0.62, ym = 0.50, w = 0.17;

  const b = 0.18; // B
  c.drawPath(
    Path()
      ..moveTo(b, y1)
      ..lineTo(b, y0)
      ..lineTo(b + w * 0.55, y0)
      ..cubicTo(b + w, y0, b + w, ym, b + w * 0.55, ym)
      ..lineTo(b, ym)
      ..moveTo(b + w * 0.55, ym)
      ..cubicTo(b + w * 1.1, ym, b + w * 1.1, y1, b + w * 0.55, y1)
      ..lineTo(b, y1),
    ink,
  );

  const a = 0.415; // A
  c.drawPath(
    Path()
      ..moveTo(a, y1)
      ..lineTo(a + w / 2, y0)
      ..lineTo(a + w, y1)
      ..moveTo(a + w * 0.22, y0 + (y1 - y0) * 0.66)
      ..lineTo(a + w * 0.78, y0 + (y1 - y0) * 0.66),
    ink,
  );

  const r = 0.65; // R
  c.drawPath(
    Path()
      ..moveTo(r, y1)
      ..lineTo(r, y0)
      ..lineTo(r + w * 0.55, y0)
      ..cubicTo(r + w, y0, r + w, ym, r + w * 0.55, ym)
      ..lineTo(r, ym)
      ..moveTo(r + w * 0.4, ym)
      ..lineTo(r + w, y1),
    ink,
  );
}

void _seven(Canvas c) {
  final seven = Path()
    ..moveTo(0.22, 0.16)
    ..lineTo(0.80, 0.16)
    ..lineTo(0.80, 0.29)
    ..lineTo(0.52, 0.86)
    ..lineTo(0.34, 0.86)
    ..lineTo(0.62, 0.30)
    ..lineTo(0.22, 0.30)
    ..close();
  c
    ..drawPath(
      seven.shift(const Offset(0.025, 0.025)),
      _fill(const Color(0x55000000)),
    )
    ..drawPath(
      seven,
      Paint()
        ..shader = Gradient.linear(
          const Offset(0.3, 0.16),
          const Offset(0.6, 0.86),
          [const Color(0xFFFF6B6B), const Color(0xFFC62828)],
        ),
    )
    ..drawPath(seven, _stroke(const Color(0xFF5A0000), 0.03))
    ..drawLine(
      const Offset(0.27, 0.20),
      const Offset(0.74, 0.20),
      _stroke(const Color(0x88FFFFFF), 0.02),
    );
}
