/// Модель слота: символы, таблица выплат, результат спина.
///
/// Всё приходит с сервера. Клиент не решает исход, но повторяет расчёт
/// линии выплат, чтобы знать, какие барабаны подсветить.
library;

/// Символ на ленте. Имена совпадают с сервером (`internal/slot/classic.go`).
enum SlotSymbol {
  cherry,
  lemon,
  orange,
  plum,
  bell,
  bar,
  seven;

  static SlotSymbol parse(Object? name) {
    for (final s in values) {
      if (s.name == name) return s;
    }
    throw FormatException('unknown symbol: $name');
  }
}

/// Строка таблицы выплат: [count] символов [symbol] подряд с первого
/// барабана платят [multiplier] ставок.
final class Pay {
  const Pay({
    required this.symbol,
    required this.count,
    required this.multiplier,
  });

  factory Pay.fromJson(Map<String, Object?> json) => Pay(
    symbol: SlotSymbol.parse(json['symbol']),
    count: _int(json['count']),
    multiplier: _int(json['multiplier']),
  );

  final SlotSymbol symbol;
  final int count;
  final int multiplier;
}

/// Описание слота из `GET /api/slot`.
final class SlotConfig {
  const SlotConfig({
    required this.strips,
    required this.paytable,
    required this.bets,
  });

  factory SlotConfig.fromJson(Map<String, Object?> json) {
    final strips = [
      for (final strip in _list(json['strips']))
        [for (final s in _list(strip)) SlotSymbol.parse(s)],
    ];
    final bets = [for (final b in _list(json['bets'])) _int(b)];
    if (strips.isEmpty || strips.any((s) => s.isEmpty) || bets.isEmpty) {
      throw const FormatException('slot config: empty strips or bets');
    }
    return SlotConfig(
      strips: strips,
      paytable: [
        for (final p in _list(json['paytable'])) Pay.fromJson(_map(p)),
      ],
      bets: bets,
    );
  }

  /// Ленты барабанов слева направо.
  final List<List<SlotSymbol>> strips;
  final List<Pay> paytable;

  /// Разрешённые ставки по возрастанию.
  final List<int> bets;

  /// Совпадают ли ленты с результатом спина. Если нет, сервер сменил
  /// ленты, и барабаны встали бы не на те символы.
  bool matches(SpinResult r) {
    if (r.stops.length != strips.length || r.symbols.length != strips.length) {
      return false;
    }
    for (var i = 0; i < strips.length; i++) {
      final stop = r.stops[i];
      if (stop < 0 ||
          stop >= strips[i].length ||
          strips[i][stop] != r.symbols[i]) {
        return false;
      }
    }
    return true;
  }

  /// Сколько барабанов с первого дали выигрыш: 0 — проигрыш. Повторяет
  /// `Machine.evaluate` на сервере: платит самая дорогая строка таблицы,
  /// которую покрывает серия одинаковых символов.
  int winningReels(List<SlotSymbol> symbols) {
    if (symbols.isEmpty) return 0;
    var run = 1;
    while (run < symbols.length && symbols[run] == symbols[0]) {
      run++;
    }
    Pay? best;
    for (final p in paytable) {
      if (p.symbol == symbols[0] &&
          p.count <= run &&
          (best == null || p.multiplier > best.multiplier)) {
        best = p;
      }
    }
    return best?.count ?? 0;
  }
}

/// Ответ `POST /api/spins`.
final class SpinResult {
  const SpinResult({
    required this.id,
    required this.bet,
    required this.stops,
    required this.symbols,
    required this.win,
    required this.balance,
  });

  factory SpinResult.fromJson(Map<String, Object?> json) => SpinResult(
    id: json['id'] as String,
    bet: _int(json['bet']),
    stops: [for (final s in _list(json['stops'])) _int(s)],
    symbols: [for (final s in _list(json['symbols'])) SlotSymbol.parse(s)],
    win: _int(json['win']),
    balance: _int(json['balance']),
  );

  final String id;
  final int bet;

  /// Позиция остановки на каждой ленте: индекс символа на линии выплат.
  final List<int> stops;
  final List<SlotSymbol> symbols;

  /// Выигрыш в кредитах, 0 — проигрыш.
  final int win;

  /// Баланс после спина, с выигрышем.
  final int balance;
}

// JSON-числа на Web могут прийти как double: приводим явно.
int _int(Object? v) => switch (v) {
  final int i => i,
  final num n when n == n.truncate() => n.toInt(),
  _ => throw FormatException('expected integer, got $v'),
};

List<Object?> _list(Object? v) => v is List
    ? v.cast<Object?>()
    : throw FormatException('expected list, got $v');

Map<String, Object?> _map(Object? v) => v is Map
    ? v.cast<String, Object?>()
    : throw FormatException('expected object, got $v');
