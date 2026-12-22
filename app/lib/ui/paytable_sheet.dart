import 'package:material_ui/material_ui.dart';

import '../domain/slot.dart';
import 'palette.dart';
import 'symbol_icon.dart';

/// Таблица выплат с сервера, с суммами для текущей ставки.
Future<void> showPaytable(
  BuildContext context,
  SlotConfig config,
  int bet,
) => showModalBottomSheet<void>(
  context: context,
  backgroundColor: Palette.bgBottom,
  showDragHandle: true,
  isScrollControlled: true,
  builder: (context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Таблица выплат', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Одинаковые символы подряд с левого барабана на центральной линии. '
            'Суммы — для ставки ${formatCredits(bet)}.',
            style: const TextStyle(color: Palette.textDim),
          ),
          const SizedBox(height: 16),
          for (final p in config.paytable)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Row(
                children: [
                  for (var i = 0; i < config.strips.length; i++)
                    Opacity(
                      opacity: i < p.count ? 1 : 0.15,
                      child: SymbolIcon(p.symbol, size: 36),
                    ),
                  const Spacer(),
                  Text(
                    '×${p.multiplier}',
                    style: const TextStyle(color: Palette.textDim),
                  ),
                  SizedBox(
                    width: 88,
                    child: Text(
                      formatCredits(p.multiplier * bet),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Palette.goldLight,
                        fontWeight: FontWeight.w700,
                        fontSize: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  ),
);
