import 'package:material_ui/material_ui.dart';

import '../domain/slot.dart';
import '../game/symbol_painter.dart';

/// Символ барабана во Flutter-виджете: тот же рисунок, что в игре.
class SymbolIcon extends StatelessWidget {
  const SymbolIcon(this.symbol, {super.key, this.size = 32});

  final SlotSymbol symbol;
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: symbol.name,
    child: CustomPaint(
      size: Size.square(size),
      painter: _SymbolPainter(symbol),
    ),
  );
}

class _SymbolPainter extends CustomPainter {
  const _SymbolPainter(this.symbol);

  final SlotSymbol symbol;

  @override
  void paint(Canvas canvas, Size size) =>
      paintSymbol(canvas, symbol, size.shortestSide);

  @override
  bool shouldRepaint(_SymbolPainter old) => old.symbol != symbol;
}
