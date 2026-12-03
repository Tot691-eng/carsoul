import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

/// Политика конфиденциальности — текст как Android PrivacyPolicyScreen.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const String policyVersion = '1.0';
  static const String policyDate = '03.08.2026';
  static const String supportEmail = 'carsoul@ewaz-m.ru';

  @override
  Widget build(BuildContext context) {
    final bodyStyle = TextStyle(
      fontSize: 14,
      height: 1.45,
      color: HubTheme.textOf(context),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Политика конфиденциальности')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        children: [
          Text(
            'Политика конфиденциальности сервиса Car Soul',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Версия $policyVersion · дата публикации $policyDate\n'
            'Оператор: EWAZ-M · контакт: $supportEmail',
            style: TextStyle(
              fontSize: 13,
              color: HubTheme.mutedTextOf(context),
            ),
          ),
          const SizedBox(height: 20),
          _h(context, '1. Общие положения'),
          Text(
            'Настоящая Политика описывает, какие данные обрабатываются при использовании '
            'приложения Car Soul, сайта и связанных сервисов (далее — «Сервис»), '
            'в каких целях и на каких основаниях. Используя Сервис, вы подтверждаете, '
            'что ознакомились с этой Политикой.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '2. Какие данные мы обрабатываем'),
          Text(
            '• Учётные данные: адрес электронной почты, телефон, имя, хеш пароля.\n'
            '• Данные автомобиля: марка, модель, госномер, VIN, пробег, настройки сервиса, '
            'телематические показатели (при подключении устройства).\n'
            '• Данные, которые вы вводите сами: история обслуживаний, расходы, сообщения в чате.\n'
            '• Технические данные: идентификаторы для уведомлений, журналы ошибок, версия приложения.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '3. Цели обработки'),
          Text(
            '• Предоставление функций Сервиса: вход, чат, карта, сервис, уведомления.\n'
            '• Телематика и безопасность.\n'
            '• Поддержка пользователей, улучшение качества Сервиса, исполнение закона.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '4. Контакты'),
          Text(
            'По вопросам персональных данных: $supportEmail',
            style: bodyStyle,
          ),
        ],
      ),
    );
  }

  static Widget _h(BuildContext context, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          t,
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 15,
            color: HubTheme.textOf(context),
          ),
        ),
      );
}
