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
  });
}
