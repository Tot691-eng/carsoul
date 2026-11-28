import 'package:car_soul_flutter/utils/command_delivery.dart';
import 'package:car_soul_flutter/utils/telemetry_link.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 10, 4, 12);

  group('telemetry link', () {
    test('свежая точка', () {
      final at = now.subtract(const Duration(minutes: 4));
      expect(
        TelemetryLink.classify(at, now: now),
        TelemetryLinkKind.fresh,
      );
      expect(
        TelemetryLink.homeStatus(
          movement: 'Припаркован',
          kind: TelemetryLinkKind.fresh,
          pointAt: at,
          now: now,
        ),
        'Припаркован',
      );
      expect(
        TelemetryLink.mapLabel(
          kind: TelemetryLinkKind.fresh,
          pointAt: at,
          now: now,
        ),
        'на связи',
      );
    });

    test('тишина трекера не попадает в текст аларма', () {
      final at = now.subtract(const Duration(hours: 3));
      final kind = TelemetryLink.classify(at, now: now);
      expect(kind, TelemetryLinkKind.quiet);
      final home = TelemetryLink.homeStatus(
        movement: 'Припаркован',
        kind: kind,
        pointAt: at,
        now: now,
      );
      expect(home, 'нет связи 3 ч');
      expect(home.contains('предупрежден'), isFalse);
    });

    test('нет точки', () {
      expect(
        TelemetryLink.classify(null, now: now),
        TelemetryLinkKind.unknown,
      );
      expect(
        TelemetryLink.homeStatus(
          movement: 'Едет',
          kind: TelemetryLinkKind.unknown,
          pointAt: null,
          now: now,
        ),
        'нет данных',
      );
    });

    test('порог 45 минут (стоянка XS / deep sleep)', () {
      expect(
        TelemetryLink.classify(
          now.subtract(const Duration(minutes: 45)),
          now: now,
        ),
        TelemetryLinkKind.fresh,
      );
      expect(
        TelemetryLink.classify(
          now.subtract(const Duration(minutes: 46)),
          now: now,
        ),
        TelemetryLinkKind.quiet,
      );
    });
  });

  group('command delivery', () {
    test('любая remote-команда срочная для доставки (в т.ч. новые скрипты)', () {
      expect(CommandDelivery.isUrgentRemoteCommand('start'), isTrue);
      expect(CommandDelivery.isUrgentRemoteCommand('lock'), isTrue);
      expect(CommandDelivery.isUrgentRemoteCommand('myscript42'), isTrue);
      expect(CommandDelivery.isUrgentRemoteCommand('dtm:out0=1'), isTrue);
      expect(CommandDelivery.isUrgentRemoteCommand(''), isFalse);
      expect(CommandDelivery.isUrgentRemoteCommand(null), isFalse);
    });

    test('очередь не выглядит как успех', () {
      final d = CommandDelivery.feedback(
        transportOk: true,
        reachedDevice: false,
        action: 'Запускаю прогрев.',
        fail: 'fail',
      );
      expect(d.tone, 'warning');
      expect(d.reachedDevice, isFalse);
      expect(d.text, contains('Ожидаем запуска'));
      expect(d.text, contains('отпишусь'));
      expect(d.text.contains('передано'), isFalse);
      expect(d.text.contains('дошла до блока'), isFalse);
    });

    test('подтверждение блока', () {
      final d = CommandDelivery.feedback(
        transportOk: true,
        reachedDevice: true,
        action: 'Глушу двигатель.',
        fail: 'fail',
      );
      expect(d.tone, 'joy');
      expect(d.text, contains('дошла до блока'));
    });

    test('транспортная ошибка', () {
      final d = CommandDelivery.feedback(
        transportOk: false,
        reachedDevice: false,
        action: 'Завожу.',
        fail: 'Не удалось отправить команду на блок.',
      );
      expect(d.tone, 'alert');
      expect(d.text, 'Не удалось отправить команду на блок.');
    });
  });
}
