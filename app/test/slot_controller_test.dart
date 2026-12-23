import 'package:flutter_test/flutter_test.dart';
import 'package:slot/data/api_client.dart';
import 'package:slot/data/local_store.dart';
import 'package:slot/domain/slot.dart';
import 'package:slot/session/slot_controller.dart';
import 'package:slot/session/slot_state.dart';

import 'fakes.dart';

void main() {
  late FakeApi api;
  late MemoryLocalStore store;
  late FakeReels reels;
  late SlotController c;
  late List<SlotState> states;
  var ids = 0;

  SlotController controller() => SlotController(
    api: api,
    store: store,
    reels: reels,
    newId: () => 'spin-${++ids}',
    sleep: (_) async {},
  )..addListener(() => states.add(c.value));

  setUp(() {
    api = FakeApi();
    store = MemoryLocalStore();
    reels = FakeReels();
    states = [];
    ids = 0;
    c = controller();
  });

  SlotReady ready() => c.value as SlotReady;

  test('load: ленты в барабаны, баланс, ставка около 1 % баланса', () async {
    await c.load();
    expect(ready().balance, 1000);
    expect(ready().bet, 10);
    expect(reels.strips, api.config.strips);
  });

  test('ставка по умолчанию не меньше минимальной', () async {
    api.balance = 30;
    await c.load();
    expect(ready().bet, 1);
  });

  group('spin', () {
    setUp(() async => c.load());

    test('проигрыш: ставка списана сразу, барабаны встают на stops', () async {
      api.nextStops = [1, 1, 1];
      int? balanceWhileStopping;
      reels.onStop = () => balanceWhileStopping = ready().balance;

      await c.spin();

      expect(reels.calls, ['setStrips', 'start', 'stop']);
      expect(reels.stoppedAt, [1, 1, 1]);
      expect(balanceWhileStopping, 990);
      expect(ready().balance, 990);
      expect(ready().lastWin, 0);
      expect(ready().phase, SpinPhase.idle);
      expect(store.pendingSpin, isNull);
    });

    test('выигрыш показывается только после остановки', () async {
      api.nextStops = [0, 0, 0]; // три семёрки ×10
      int? balanceWhileStopping;
      reels.onStop = () => balanceWhileStopping = ready().balance;

      await c.spin();

      expect(balanceWhileStopping, 990, reason: 'до остановки — без выигрыша');
      expect(ready().balance, 1090);
      expect(ready().lastWin, 100);
      expect(reels.wonReels, 3);
      expect(reels.bigWin, isFalse);
      expect(
        states.map((s) => (s as SlotReady).phase),
        contains(SpinPhase.celebrating),
      );
      expect(ready().phase, SpinPhase.idle);
    });

    test('id сохраняется до отправки запроса', () async {
      PendingSpin? saved;
      api.onSpin = (id, bet) {
        saved = store.pendingSpin;
        return api.settle(id, bet);
      };
      await c.spin();
      expect(saved?.id, 'spin-1');
      expect(saved?.bet, 10);
    });

    test('сбой сети: повтор с тем же id, ставка не списана дважды', () async {
      var failures = 2;
      api.onSpin = (id, bet) {
        if (failures-- > 0) throw const NetworkException('offline');
        return api.settle(id, bet);
      };

      await c.spin();

      expect(api.spinCalls, [('spin-1', 10), ('spin-1', 10), ('spin-1', 10)]);
      expect(
        states.whereType<SlotReady>().map((s) => s.notice?.kind),
        contains(NoticeKind.retrying),
      );
      expect(ready().notice, isNull);
      expect(ready().balance, 990);
    });

    test(
      'повторы кончились: id остаётся, SPIN повторяет тот же спин',
      () async {
        api.onSpin = (_, _) =>
            throw const ApiException(500, 'internal', 'db down');

        await c.spin();

        expect(api.spinCalls, hasLength(4)); // попытка и 3 повтора
        expect(reels.calls.last, 'abort');
        expect(ready().notice?.kind, NoticeKind.connectionLost);
        expect(ready().hasPending, isTrue);
        expect(ready().balance, 990, reason: 'ставка могла пройти');
        expect(store.pendingSpin?.id, 'spin-1');

        api.onSpin = null;
        await c.spin();

        expect(api.spinCalls.last, ('spin-1', 10));
        expect(store.pendingSpin, isNull);
        expect(ready().hasPending, isFalse);
        expect(ready().balance, 990);
      },
    );

    test('409: id сброшен, баланс с сервера, предложение сбросить', () async {
      api.onSpin = (_, _) => throw const ApiException(
        409,
        'insufficient_funds',
        'insufficient funds',
      );
      api.balance = 7;

      await c.spin();

      expect(api.spinCalls, hasLength(1), reason: '4xx не повторяем');
      expect(reels.calls.last, 'abort');
      expect(ready().notice?.kind, NoticeKind.noFunds);
      expect(ready().balance, 7);
      expect(store.pendingSpin, isNull);
    });

    test('400: перечитываем настройки слота, ставка подстраивается', () async {
      api.onSpin = (_, _) => throw const ApiException(
        400,
        'bad_request',
        'bet must be one of [1 5]',
      );
      api.config = testConfig(bets: [1, 5]);

      await c.spin();

      expect(ready().config.bets, [1, 5]);
      expect(ready().bet, 5);
      expect(ready().notice?.kind, NoticeKind.error);
    });

    test('401: экран ошибки', () async {
      api.onSpin = (_, _) =>
          throw const ApiException(401, 'unauthorized', 'unauthorized');
      await c.spin();
      expect(c.value, isA<SlotLoadFailed>());
    });

    test('ленты на сервере сменились: перечитываем их до остановки', () async {
      // В позиции 0 теперь лимон, а клиент думает, что семёрка.
      const l = SlotSymbol.lemon, ch = SlotSymbol.cherry;
      api.config = SlotConfig(
        strips: const [
          [l, ch],
          [l, ch],
          [l, ch],
        ],
        paytable: api.config.paytable,
        bets: api.config.bets,
      );
      api.nextStops = [0, 0, 0];

      await c.spin();

      expect(api.getSlotCalls, 2);
      expect(reels.calls, ['setStrips', 'start', 'setStrips', 'stop']);
      expect(ready().config.strips.first, hasLength(2));
    });

    test('STOP торопит барабаны', () async {
      api.onSpin = (id, bet) {
        c.quickStop();
        return api.settle(id, bet);
      };
      await c.spin();
      expect(reels.calls, containsAllInOrder(['start', 'hurry', 'stop']));
    });

    test(
      'ставку нельзя сменить во время спина и при незавершённом спине',
      () async {
        c.value = ready().copyWith(phase: SpinPhase.spinning);
        c.setBet(50);
        expect(ready().bet, 10);
        c.value = ready().copyWith(phase: SpinPhase.idle, hasPending: true);
        c.setBet(50);
        expect(ready().bet, 10);
        c.value = ready().copyWith(hasPending: false);
        c.setBet(50);
        expect(ready().bet, 50);
      },
    );

    test('автоигра: серия спинов, у каждого свой id', () async {
      api.nextStops = [0, 0, 0];
      await c.startAutoplay(3);
      expect(api.spinCalls, [('spin-1', 10), ('spin-2', 10), ('spin-3', 10)]);
      expect(ready().autoLeft, 0);
      expect(ready().autoWin, 300);
      expect(ready().balance, 1270);
    });

    test('автоигру можно остановить', () async {
      api.onSpin = (id, bet) {
        c.stopAutoplay();
        return api.settle(id, bet);
      };
      await c.startAutoplay(10);
      expect(api.spinCalls, hasLength(1));
      expect(ready().autoLeft, 0);
    });

    test('крупный выигрыш', () async {
      api.nextStops = [2, 2, 2]; // три вишни ×20 < 25
      await c.spin();
      expect(reels.bigWin, isFalse);

      final big = SlotController(
        api: api,
        store: store,
        reels: reels,
        sleep: (_) async {},
        bigWinMultiplier: 20,
      );
      await big.load();
      await big.spin();
      expect(reels.bigWin, isTrue);
      expect((big.value as SlotReady).bigWin, isTrue);

      // Ставку сменили после выигрыша: он остаётся крупным.
      big.setBet(50);
      expect((big.value as SlotReady).bigWin, isTrue);
      api.nextStops = [1, 1, 1];
      await big.spin();
      expect((big.value as SlotReady).bigWin, isFalse);
    });
  });

  test(
    'перезапуск посреди спина: результат доигрывается с тем же id',
    () async {
      api.nextStops = [0, 0, 0];
      api.settle('lost', 10); // сервер провёл спин, ответ потерялся
      store.pendingSpin = const PendingSpin(id: 'lost', bet: 10);

      await c.load();

      expect(api.spinCalls, [('lost', 10)]);
      expect(reels.stoppedAt, [0, 0, 0]);
      expect(
        states.whereType<SlotReady>().map((s) => s.notice?.kind),
        contains(NoticeKind.recovered),
      );
      expect(ready().balance, 1090);
      expect(ready().lastWin, 100);
      expect(store.pendingSpin, isNull);
    },
  );

  test('без средств спин не начинается', () async {
    api.balance = 5;
    await c.load();
    c.setBet(50);
    expect(ready().canSpin, isFalse);
    await c.spin();
    expect(api.spinCalls, isEmpty);
    expect(reels.calls, ['setStrips']);
  });

  test('ошибка загрузки', () async {
    final failing = SlotController(
      api: _FailingApi(),
      store: store,
      reels: reels,
      sleep: (_) async {},
    );
    await failing.load();
    expect(failing.value, isA<SlotLoadFailed>());
  });
}

class _FailingApi extends FakeApi {
  @override
  Future<SlotConfig> getSlot() async => throw const NetworkException('offline');
}
