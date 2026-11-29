import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:car_soul_flutter/models/chat_message.dart';
import 'package:car_soul_flutter/models/feed_meta.dart';
import 'package:car_soul_flutter/services/car_care_engine.dart';
import 'package:car_soul_flutter/services/car_feed_service.dart';
import 'package:car_soul_flutter/services/car_habit_analyzer.dart';
import 'package:car_soul_flutter/services/car_memory_service.dart';
import 'package:car_soul_flutter/services/chat_persistence_service.dart';
import 'package:car_soul_flutter/services/engine_run_state.dart';

EngineEvidence ev({
  double? v,
  bool? ign,
  double? speed,
  bool motion = false,
  required DateTime at,
}) =>
    EngineEvidence(
      voltageV: v,
      ignitionOn: ign,
      speedKmh: speed,
      motionConfirmed: motion,
      observedAt: at,
    );

void main() {
  group('Двигатель: статус по данным машины', () {
    final t0 = DateTime(2026, 11, 28, 8, 0, 0);

    test('после команды — «завожу», а не «запущен»', () {
      final s = EngineRunLogic.startCommand(ev(v: 12.4, at: t0), t0);
      expect(s.phase, EngineRunPhase.starting);
      final d = EngineRunLogic.display(s, ev(v: 12.4, at: t0), t0);
      expect(d.status, contains('завожу'));
      expect(d.status, isNot(contains('запущен')));
    });

    test('старая точка телематики запуск не подтверждает', () {
      final s = EngineRunLogic.startCommand(ev(v: 12.4, at: t0), t0);
      // Точка снята до команды, хотя напряжение высокое.
      final old = ev(v: 14.2, at: t0.subtract(const Duration(seconds: 30)));
      final (next, tr) =
          EngineRunLogic.advance(s, old, t0.add(const Duration(seconds: 20)));
      expect(next.phase, EngineRunPhase.starting);
      expect(tr, isNull);
    });

    test('рост напряжения → «двигатель запущен», кнопка «Заглушить»', () {
      final s = EngineRunLogic.startCommand(ev(v: 12.4, at: t0), t0);
      final now = t0.add(const Duration(seconds: 40));
      final e = ev(v: 14.1, at: now);
      final (next, tr) = EngineRunLogic.advance(s, e, now);
      expect(next.phase, EngineRunPhase.running);
      expect(tr, EngineRunTransition.confirmedRunning);
      final d = EngineRunLogic.display(next, e, now);
      expect(d.title, 'Заглушить двигатель');
      expect(d.status, contains('двигатель запущен'));
      expect(d.tapStops, isTrue);
    });

    test('заглох: напряжение упало → «заглушен», кнопка «Запуск»', () {
      final s = EngineRunLogic.startCommand(ev(v: 12.4, at: t0), t0);
      final t1 = t0.add(const Duration(seconds: 40));
      final (run, _) = EngineRunLogic.advance(s, ev(v: 14.1, at: t1), t1);
      final t2 = t1.add(const Duration(minutes: 12));
      final e = ev(v: 12.5, at: t2);
      final (next, tr) = EngineRunLogic.advance(run, e, t2);
      expect(next.phase, EngineRunPhase.idle);
      expect(tr, EngineRunTransition.stalled);
      final d = EngineRunLogic.display(next, e, t2);
      expect(d.title, 'Запуск двигателя');
      expect(d.status, contains('заглушен'));
      expect(d.tapStops, isFalse);
    });

    test('машина поехала → снова «Запуск», без реплики', () {
      final s = EngineRunLogic.startCommand(ev(v: 12.4, at: t0), t0);
      final t1 = t0.add(const Duration(seconds: 40));
      final (run, _) = EngineRunLogic.advance(s, ev(v: 14.1, at: t1), t1);
      final t2 = t1.add(const Duration(minutes: 5));
      final e = ev(v: 14.2, speed: 32, at: t2);
      final (next, tr) = EngineRunLogic.advance(run, e, t2);
      expect(next.phase, EngineRunPhase.idle);
      expect(tr, EngineRunTransition.droveOff);
      expect(EngineRunLogic.transitionText(tr!, e), isNull);
      final d = EngineRunLogic.display(next, e, t2);
      expect(d.title, 'Запуск двигателя');
      expect(d.tapStops, isFalse);
    });

    test('после поездки и стоянки — «Запуск двигателя»', () {
      final t2 = t0.add(const Duration(hours: 1));
      final d = EngineRunLogic.display(
        EngineRunSession.idle,
        ev(v: 12.6, ign: false, speed: 0, at: t2),
        t2,
      );
      expect(d.title, 'Запуск двигателя');
      expect(d.status, contains('заглушен'));
    });

    test('нет данных — держим «завожу», запуск не утверждаем', () {
      final s = EngineRunLogic.startCommand(EngineEvidence.none, t0);
      final t1 = t0.add(const Duration(minutes: 10));
      final (next, tr) = EngineRunLogic.advance(s, EngineEvidence.none, t1);
      expect(next.phase, EngineRunPhase.starting);
      expect(tr, isNull);
      final d = EngineRunLogic.display(next, EngineEvidence.none, t1);
      expect(d.status, contains('завожу'));
      // Через полчаса без единой точки ожидание снимается.
      final t2 = t0.add(const Duration(minutes: 31));
      final (end, tr2) = EngineRunLogic.advance(s, EngineEvidence.none, t2);
      expect(end.phase, EngineRunPhase.idle);
      expect(tr2, EngineRunTransition.noData);
      final d2 = EngineRunLogic.display(end, EngineEvidence.none, t2);
      expect(d2.status, isNot(contains('запущен')));
    });

    test('напряжение не выросло → «не завелась»', () {
      final s = EngineRunLogic.startCommand(ev(v: 12.4, at: t0), t0);
      final t1 = t0.add(const Duration(minutes: 4));
      final (next, tr) = EngineRunLogic.advance(s, ev(v: 12.3, at: t1), t1);
      expect(next.phase, EngineRunPhase.idle);
      expect(tr, EngineRunTransition.notStarted);
    });

    test('команда «заглушить» подтверждается падением напряжения', () {
      final s = EngineRunLogic.stopCommand(t0);
      final t1 = t0.add(const Duration(seconds: 30));
      final (next, tr) = EngineRunLogic.advance(s, ev(v: 12.5, at: t1), t1);
      expect(next.phase, EngineRunPhase.idle);
      expect(tr, EngineRunTransition.stopped);
    });

    test('сессия переживает перезапуск приложения', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final s = EngineRunLogic.startCommand(ev(v: 12.4, at: t0), t0);
      await EngineRunStore.save(prefs, 7, s);
      final back = EngineRunStore.load(prefs, 7);
      expect(back.phase, EngineRunPhase.starting);
      expect(back.baselineV, 12.4);
      await EngineRunStore.save(prefs, 7, EngineRunSession.idle);
      expect(EngineRunStore.load(prefs, 7).phase, EngineRunPhase.idle);
    });
  });

  group('Память автомобиля', () {
    CarMemoryFact fact(
      String key,
      String value, {
      MemoryStatus status = MemoryStatus.confirmed,
      String source = MemorySource.ownerStory,
    }) =>
        CarMemoryFact(
          id: CarMemoryService.newId(),
          key: key,
          category: MemoryKey.categoryOf(key),
          title: MemoryKey.title(key),
          value: value,
          source: source,
          status: status,
        );

    test('наблюдение не затирает слова владельца', () {
      final m = CarMemory();
      expect(m.upsert(fact(MemoryKey.departureWeekday, 'около 08:00')), isTrue);
      final changed = m.upsert(fact(
        MemoryKey.departureWeekday,
        'около 09:30',
        status: MemoryStatus.observed,
        source: MemorySource.trips,
      ));
      expect(changed, isFalse);
      expect(m.byKey(MemoryKey.departureWeekday)!.value, 'около 08:00');
    });

    test('догадки и подтверждённое разделены', () {
      final m = CarMemory()
        ..upsert(fact(MemoryKey.purchasedAt, 'март 2019'))
        ..upsert(fact(
          MemoryKey.weekendTrips,
          'часто выбираемся подальше',
          status: MemoryStatus.observed,
          source: MemorySource.trips,
        ));
      expect(m.trusted.map((f) => f.key), [MemoryKey.purchasedAt]);
      expect(m.guesses.map((f) => f.key), [MemoryKey.weekendTrips]);
    });

    test('память разных машин не смешивается и переживает сохранение', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final a = CarMemory()..upsert(fact(MemoryKey.purchasedAt, 'март 2019'));
      await CarMemoryService.save(prefs, 1, a);
      expect(CarMemoryService.load(prefs, 2).facts, isEmpty);
      final back = CarMemoryService.load(prefs, 1);
      expect(back.byKey(MemoryKey.purchasedAt)!.value, 'март 2019');
      expect(back.byKey(MemoryKey.purchasedAt)!.status, MemoryStatus.confirmed);
    });

    test('очистка чата не трогает память', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final a = CarMemory()..upsert(fact(MemoryKey.purchasedAt, 'март 2019'));
      await CarMemoryService.save(prefs, 1, a);
      await ChatPersistenceService.clearForCar(prefs, 1);
      expect(CarMemoryService.load(prefs, 1).has(MemoryKey.purchasedAt), isTrue);
    });

    test('рассказ: ответ ИИ разбирается по известным полям', () {
      final raw = '```json\n${jsonEncode({
            'facts': [
              {'key': 'purchased_at', 'value': 'март 2019', 'confidence': 0.9},
              {'key': 'bought_new', 'value': 'с пробегом'},
              {'key': 'favorite_color', 'value': 'красный'},
              {'key': 'main_use', 'value': ''},
            ],
          })}\n```';
      final draft = CarMemoryService.parseStoryJson(raw);
      final keys = draft.map((d) => d.key).toSet();
      expect(keys, contains(MemoryKey.purchasedAt));
      expect(keys, contains(MemoryKey.boughtNew));
      // Пустое значение не берём; незнакомое поле — только заметка на подтверждение.
      expect(keys, isNot(contains(MemoryKey.mainUse)));
      expect(keys, isNot(contains('favorite_color')));
      expect(keys.where((k) => k.startsWith('note:')).length, 1);
      expect(CarMemoryService.parseStoryJson('не знаю'), isEmpty);
    });

    test('рассказ не сохраняется без подтверждения', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final draft = CarMemoryService.parseStoryLocally(
        'Купил тебя в 2019 году с пробегом, я второй владелец',
      );
      expect(draft, isNotEmpty);
      await CarMemoryService.saveDraft(prefs, 3, draft);
      // До «Всё верно» в памяти пусто.
      expect(CarMemoryService.load(prefs, 3).facts, isEmpty);
      final n = await CarMemoryService.commitDraft(prefs: prefs, carId: 3);
      expect(n, greaterThan(0));
      final m = CarMemoryService.load(prefs, 3);
      expect(m.trusted, isNotEmpty);
      expect(
        m.trusted.every((f) => f.source == MemorySource.ownerStory),
        isTrue,
      );
    });

    test('в подсказке для ИИ догадка не выдаётся за факт', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final m = CarMemory()
        ..upsert(fact(
          MemoryKey.departureWeekday,
          'около 08:10',
          status: MemoryStatus.observed,
          source: MemorySource.trips,
        ));
      await CarMemoryService.save(prefs, 4, m);
      final ctx = CarMemoryService.contextMap(prefs, 4);
      expect(ctx['confirmed'], isEmpty);
      expect((ctx['guesses'] as List).length, 1);
      expect(ctx['purchase_known'], isFalse);
    });
  });

  group('Привычки по поездкам', () {
    // Понедельник, 2 ноября 2026.
    final monday = DateTime(2026, 11, 2);
    const homeLat = 55.7500, homeLon = 37.6000;
    const workLat = 55.8000, workLon = 37.7000;

    List<TripFact> commute({int days = 12}) {
      final out = <TripFact>[];
      for (var i = 0; i < days; i++) {
        final d = monday.add(Duration(days: i));
        if (d.weekday >= 6) continue;
        out.add(TripFact(
          id: 'a$i',
          start: DateTime(d.year, d.month, d.day, 8, 5 + (i % 3) * 5),
          end: DateTime(d.year, d.month, d.day, 8, 45),
          km: 12,
          startLat: homeLat + (i % 2) * 0.0003,
          startLon: homeLon,
          endLat: workLat,
          endLon: workLon + (i % 2) * 0.0003,
        ));
        out.add(TripFact(
          id: 'b$i',
          start: DateTime(d.year, d.month, d.day, 18, 30),
          end: DateTime(d.year, d.month, d.day, 19, 10),
          km: 12,
          startLat: workLat,
          startLon: workLon,
          endLat: homeLat,
          endLon: homeLon,
        ));
      }
      return out;
    }

    test('дом, работа и время выезда находятся по реальным поездкам', () {
      final f = CarHabitAnalyzer.analyze(
        commute(),
        now: monday.add(const Duration(days: 13)),
      );
      expect(f.home, isNotNull);
      expect(f.work, isNotNull);
      expect(
        CarHabitAnalyzer.distanceM(f.home!.lat, f.home!.lon, homeLat, homeLon),
        lessThan(200),
      );
      expect(
        CarHabitAnalyzer.distanceM(f.work!.lat, f.work!.lon, workLat, workLon),
        lessThan(200),
      );
      final minute = f.weekdayDepartureMinute;
      expect(minute, isNotNull);
      expect(minute! >= 8 * 60 && minute <= 8 * 60 + 20, isTrue);
    });

    test('по двум поездкам выводов нет', () {
      final f = CarHabitAnalyzer.analyze(
        commute(days: 1),
        now: monday.add(const Duration(days: 2)),
      );
      expect(f.home, isNull);
      expect(f.work, isNull);
      expect(f.weekdayDepartureMinute, isNull);
    });

    test('прогрев на месте поездкой не считается', () {
      final f = CarHabitAnalyzer.analyze(
        [
          TripFact(start: monday.add(const Duration(hours: 8)), km: 0.0),
          TripFact(start: monday.add(const Duration(hours: 9)), km: 0.1),
        ],
        now: monday.add(const Duration(days: 1)),
      );
      expect(f.totalTrips, 0);
    });

    test('поездка телефона и трекера в одно время считается один раз', () {
      final t = DateTime(2026, 11, 3, 8, 0);
      final merged = CarHabitAnalyzer.merge(
        [TripFact(start: t, km: 10, source: 'telemetry', id: 't1')],
        [
          TripFact(start: t.add(const Duration(minutes: 2)), km: 9.8, id: 'p1'),
          TripFact(start: t.add(const Duration(hours: 5)), km: 4, id: 'p2'),
        ],
      );
      expect(merged.length, 2);
    });

    test('наблюдение пишется в память как OBSERVED', () {
      final f = CarHabitAnalyzer.analyze(
        commute(),
        now: monday.add(const Duration(days: 13)),
      );
      final m = CarMemory();
      expect(CarCareEngine.observe(f, m), isTrue);
      final dep = m.byKey(MemoryKey.departureWeekday);
      expect(dep, isNotNull);
      expect(dep!.status, MemoryStatus.observed);
      expect(m.trusted, isEmpty);
    });

    test('владелец запретил анализ — ничего не запоминаем', () {
      final f = CarHabitAnalyzer.analyze(
        commute(),
        now: monday.add(const Duration(days: 13)),
      );
      final m = CarMemory(settings: const MemorySettings(analyzeTrips: false));
      expect(CarCareEngine.observe(f, m), isFalse);
      expect(m.facts, isEmpty);
    });
  });

  group('Забота: частота и честность', () {
    Future<CareContext> ctx(
      SharedPreferences prefs, {
      CarMemory? memory,
      DateTime? now,
      bool canRemoteStart = false,
      double? tempC,
      HabitFindings? findings,
    }) async {
      return CareContext(
        carId: 5,
        carName: 'Птичка',
        nickname: 'Птичка',
        female: true,
        prefs: prefs,
        memory: memory ?? CarMemory(),
        now: now ?? DateTime(2026, 11, 3, 12, 0),
        hasTracker: true,
        canRemoteStart: canRemoteStart,
        driving: false,
        findings: findings,
        places: const [],
        tempC: tempC,
      );
    }

    test('приветствие в начале поездки не повторяется подряд', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime(2026, 11, 3, 12, 0);
      final e = CarEvent(CarEventType.tripStarted, carId: 5, source: 'phone');
      final first = await CarCareEngine.handle(e, await ctx(prefs, now: now));
      expect(first, isNotNull);
      expect(first!.topic, FeedTopic.care);
      final second = await CarCareEngine.handle(
        e,
        await ctx(prefs, now: now.add(const Duration(minutes: 20))),
      );
      expect(second, isNull);
    });

    test('знакомство предлагается не больше трёх раз', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final e = CarEvent(
        CarEventType.acquaintanceDue,
        carId: 5,
        source: 'memory',
      );
      var sent = 0;
      for (var i = 0; i < 8; i++) {
        final now = DateTime(2026, 11, 3, 12, 0).add(Duration(days: 8 * i));
        final msg = await CarCareEngine.handle(e, await ctx(prefs, now: now));
        if (msg != null) sent++;
      }
      expect(sent, lessThanOrEqualTo(3));
      expect(sent, greaterThan(0));
    });

    test('знакомство не предлагается, если владелец отложил', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime(2026, 11, 3, 12, 0);
      final m = CarMemory()
        ..acquaintance = AcquaintanceState(
          mode: 'later',
          snoozeUntil: now.add(const Duration(days: 5)),
        );
      final msg = await CarCareEngine.handle(
        CarEvent(CarEventType.acquaintanceDue, carId: 5, source: 'memory'),
        await ctx(prefs, memory: m, now: now),
      );
      expect(msg, isNull);
    });

    test('запуск перед выездом — только кнопкой и только по подтверждённой привычке',
        () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      // Вторник, 07:50; выезд около 08:10.
      final now = DateTime(2026, 11, 3, 7, 50);
      final e = CarEvent(
        CarEventType.departureApproaching,
        carId: 5,
        source: 'memory',
      );
      CarMemory withDeparture(MemoryStatus st) => CarMemory()
        ..upsert(CarMemoryFact(
          id: 'd',
          key: MemoryKey.departureWeekday,
          category: MemoryCategory.habits,
          title: MemoryKey.title(MemoryKey.departureWeekday),
          value: 'около 08:10',
          source: st == MemoryStatus.confirmed
              ? MemorySource.ownerAnswer
              : MemorySource.trips,
          status: st,
          data: const {'minute': 490},
        ));

      // Привычка лишь замечена — машина не действует по догадке.
      final guess = await CarCareEngine.handle(
        e,
        await ctx(
          prefs,
          memory: withDeparture(MemoryStatus.observed),
          now: now,
          canRemoteStart: true,
          tempC: -12,
        ),
      );
      expect(guess, isNull);

      final msg = await CarCareEngine.handle(
        e,
        await ctx(
          prefs,
          memory: withDeparture(MemoryStatus.confirmed),
          now: now,
          canRemoteStart: true,
          tempC: -12,
        ),
      );
      expect(msg, isNotNull);
      expect(msg!.actionType, CareActions.remoteStart);
    });

    test('без дистанционного запуска кнопка запуска не показывается', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final now = DateTime(2026, 11, 3, 7, 50);
      final m = CarMemory()
        ..upsert(CarMemoryFact(
          id: 'd',
          key: MemoryKey.departureWeekday,
          category: MemoryCategory.habits,
          title: MemoryKey.title(MemoryKey.departureWeekday),
          value: 'около 08:10',
          source: MemorySource.ownerAnswer,
          status: MemoryStatus.confirmed,
          data: const {'minute': 490},
        ));
      final msg = await CarCareEngine.handle(
        CarEvent(CarEventType.departureApproaching, carId: 5, source: 'memory'),
        await ctx(prefs, memory: m, now: now, tempC: -15),
      );
      expect(msg?.actionType, isNot(CareActions.remoteStart));
      expect(msg?.actionType2, isNot(CareActions.remoteStart));
    });

    test('владелец отключил заботу — реплик нет', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final m = CarMemory(settings: const MemorySettings(dailyCare: false));
      final msg = await CarCareEngine.handle(
        CarEvent(CarEventType.tripStarted, carId: 5, source: 'phone'),
        await ctx(prefs, memory: m),
      );
      expect(msg, isNull);
    });
  });

  group('Лента главного экрана', () {
    final now = DateTime(2026, 11, 28, 12, 0);

    ChatMessage ai(
      String text, {
      Duration ago = const Duration(minutes: 10),
      String? topic,
      String? type,
      DateTime? expiresAt,
    }) =>
        ChatMessage(
          id: 'id${text.hashCode}',
          text: text,
          isUserMessage: false,
          timestamp: now.subtract(ago),
          topic: topic,
          feedType: type,
          expiresAt: expiresAt,
        );

    test('пост ленты — то же сообщение чата', () {
      final m = ai('Заправка подорожала на 2 ₽.', topic: FeedTopic.economy);
      final posts = CarFeedService.build(messages: [m], now: now);
      expect(posts, isNotEmpty);
      expect(posts.first.messageId, m.id);
      expect(posts.first.topic, FeedTopic.economy);
      expect(posts.first.header, 'Деньги и расход');
    });

    test('тревога идёт первой и не листается сама', () {
      final posts = CarFeedService.build(
        messages: [ai('Привет!')],
        alertText: 'Низкое напряжение АКБ',
        now: now,
      );
      expect(posts.first.id, 'alarm');
      expect(posts.first.critical, isTrue);
      expect(posts.first.showFor, Duration.zero);
    });

    test('просроченный пост в ленту не попадает', () {
      final old = ai(
        'Сегодня акция на мойке.',
        ago: const Duration(hours: 5),
        topic: FeedTopic.news,
        expiresAt: now.subtract(const Duration(hours: 1)),
      );
      final fresh = ai('Доброе утро!', topic: FeedTopic.care);
      final posts = CarFeedService.build(messages: [old, fresh], now: now);
      expect(posts.any((p) => p.messageId == old.id), isFalse);
      expect(posts.any((p) => p.messageId == fresh.id), isTrue);
    });

    test('пост, на который ответили, больше не показывается', () {
      final asked = ai(
        'Это твоя работа?',
        ago: const Duration(hours: 2),
        topic: FeedTopic.habits,
        type: FeedType.interaction,
      )..reaction = 'confirmed';
      final last = ai('Хорошей дороги!', topic: FeedTopic.care);
      final posts = CarFeedService.build(messages: [asked, last], now: now);
      expect(posts.any((p) => p.messageId == asked.id), isFalse);
    });

    test('погода определяется как «окружающий мир»', () {
      expect(
        CarFeedService.inferTopic(
          ChatMessage.ai('Завтра гололёд и снег, выезжай заранее.'),
        ),
        FeedTopic.world,
      );
    });

    test('offline/SIM про двигатель — «Управление», не «О чём попросить»', () {
      expect(
        CarFeedService.inferTopic(
          ChatMessage.ai(
            'Экстренная команда не уйдёт по интернету: блок не на связи, '
            'а номер SIM трекера в карточке машины не указан. Добавьте номер SIM.',
          ),
        ),
        FeedTopic.control,
      );
      expect(
        FeedTopic.label(FeedTopic.control),
        'Управление',
      );
      // «шины» — needs; «машины» не должно ложно цеплять «шин».
      expect(
        CarFeedService.inferTopic(
          ChatMessage.ai('Пора менять шины — износ высокий.'),
        ),
        FeedTopic.needs,
      );
    });

    test('время показа зависит от длины, критичное — до прочтения', () {
      expect(FeedTiming.showFor('Короткая реплика.').inSeconds, inInclusiveRange(5, 7));
      expect(
        FeedTiming.showFor('а' * 120).inSeconds,
        inInclusiveRange(10, 15),
      );
      expect(FeedTiming.showFor('а' * 300).inSeconds, inInclusiveRange(15, 20));
      expect(
        FeedTiming.showFor('Тревога', type: FeedType.criticalWarning),
        Duration.zero,
      );
    });

    test('метки ленты сохраняются вместе с сообщением', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final m = ChatMessage.ai(
        'Мы проехали 300 км.',
        topic: FeedTopic.trips,
        feedType: FeedType.memory,
        source: 'telemetry',
        eventKey: 'trip:1',
      )
        ..shownCount = 2
        ..reaction = 'confirmed';
      final key = ChatPersistenceService.storageKeyForCar(9);
      await ChatPersistenceService.save(prefs, key, [m]);
      final back = await ChatPersistenceService.loadForCar(prefs, 9);
      expect(back, isNotNull);
      expect(back!.single.topic, FeedTopic.trips);
      expect(back.single.feedType, FeedType.memory);
      expect(back.single.eventKey, 'trip:1');
      expect(back.single.shownCount, 2);
      expect(back.single.reaction, 'confirmed');
    });
  });
}
