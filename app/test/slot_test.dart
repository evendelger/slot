import 'package:flutter_test/flutter_test.dart';
import 'package:slot/domain/slot.dart';

import 'fakes.dart';

const _c = SlotSymbol.cherry, _l = SlotSymbol.lemon, _s = SlotSymbol.seven;

void main() {
  final config = testConfig();

  group('winningReels — как Machine.evaluate на сервере', () {
    test('три семёрки', () => expect(config.winningReels([_s, _s, _s]), 3));
    test(
      'три вишни платят как три, а не как одна',
      () => expect(config.winningReels([_c, _c, _c]), 3),
    );
    test(
      'вишня на первом барабане',
      () => expect(config.winningReels([_c, _l, _l]), 1),
    );
    test(
      'две вишни без строки ×2 — платит одна',
      () => expect(config.winningReels([_c, _c, _l]), 1),
    );
    test(
      'серия не с первого барабана — проигрыш',
      () => expect(config.winningReels([_l, _s, _s]), 0),
    );
    test(
      'две семёрки без строки — проигрыш',
      () => expect(config.winningReels([_s, _s, _l]), 0),
    );
  });

  test('matches: результат совпадает с лентами', () {
    SpinResult r(List<int> stops, List<SlotSymbol> symbols) => SpinResult(
      id: 'x',
      bet: 1,
      stops: stops,
      symbols: symbols,
      win: 0,
      balance: 0,
    );
    expect(config.matches(r([0, 1, 2], [_s, _l, _c])), isTrue);
    expect(config.matches(r([0, 1, 2], [_s, _l, _l])), isFalse);
    expect(
      config.matches(r([0, 1, 5], [_s, _l, _c])),
      isFalse,
      reason: 'stop за пределами ленты',
    );
    expect(
      config.matches(r([0, 1], [_s, _l])),
      isFalse,
      reason: 'не все барабаны',
    );
  });

  test('неизвестный символ — FormatException', () {
    expect(() => SlotSymbol.parse('diamond'), throwsFormatException);
  });

  test('числа из JSON на Web приходят как double', () {
    final r = SpinResult.fromJson({
      'id': 'x',
      'bet': 10.0,
      'stops': [1.0, 2.0, 3.0],
      'symbols': ['seven', 'seven', 'seven'],
      'win': 0.0,
      'balance': 990.0,
    });
    expect(r.stops, [1, 2, 3]);
    expect(r.balance, 990);
  });
}
