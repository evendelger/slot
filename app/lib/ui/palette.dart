import 'package:material_ui/material_ui.dart';

/// Цвета из DESIGN.md.
abstract final class Palette {
  static const bgTop = Color(0xFF0E1024);
  static const bgBottom = Color(0xFF1B1F3B);
  static const gold = Color(0xFFD4A843);
  static const goldLight = Color(0xFFF7E08A);
  static const spinA = Color(0xFFFF7A3C);
  static const spinB = Color(0xFFE8364F);
  static const text = Color(0xFFF5F1E8);
  static const textDim = Color(0x99F5F1E8);
  static const panel = Color(0x1AFFFFFF);
}

/// 1040 → «1 040» (узкий неразрывный пробел между разрядами).
String formatCredits(int value) {
  final digits = value.abs().toString();
  final buf = StringBuffer(value < 0 ? '−' : '');
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) buf.write('\u202F');
    buf.write(digits[i]);
  }
  return buf.toString();
}
