import 'package:car_soul_flutter/services/car_push_notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('shade title prefers the event over the car nickname', () {
    expect(
      CarPushNotificationService.shadeTitle(
        title: 'Солярис',
        summary: 'Пора менять масло',
      ),
      'Пора менять масло',
    );
    expect(
      CarPushNotificationService.shadeTitle(title: 'Солярис', summary: 'Сервис'),
      'Солярис',
    );
  });

  test('notification route matches the event', () {
    expect(CarPushNotificationService.routeFor(topic: 'service'), 'service');
    expect(CarPushNotificationService.routeFor(topic: 'garage'), 'garage');
    expect(CarPushNotificationService.routeFor(topic: 'osago'), 'osago');
    expect(CarPushNotificationService.routeFor(topic: 'settings'), 'settings');
    expect(
      CarPushNotificationService.routeFor(topic: 'chat', type: 'sos'),
      'map',
    );
    expect(CarPushNotificationService.routeFor(topic: 'map'), 'map');
    // Автоновости и смежные топики всегда в чат, не на карту.
    expect(CarPushNotificationService.routeFor(topic: 'news'), 'chat');
    expect(CarPushNotificationService.routeFor(topic: 'travel'), 'chat');
    expect(CarPushNotificationService.routeFor(topic: 'weekly'), 'chat');
    expect(CarPushNotificationService.routeFor(topic: 'weather'), 'chat');
    expect(CarPushNotificationService.routeFor(topic: 'events'), 'chat');
    expect(
      CarPushNotificationService.routeFor(
        topic: 'events',
        type: 'telemetry_alert',
      ),
      'chat',
    );
  });
}
