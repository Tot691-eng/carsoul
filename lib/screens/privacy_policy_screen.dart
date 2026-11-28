import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../utils/constants.dart';
import '../ui/hub_theme.dart';

/// Политика конфиденциальности Car Soul (in-app).
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const String policyVersion = '1.0';
  static const String policyDate = '03.08.2026';

  @override
  Widget build(BuildContext context) {
    final bodyStyle = TextStyle(
      fontSize: 14,
      height: 1.45,
      color: HubTheme.textOf(context),
    );
    final webUrl = AppConstants.privacyPolicyUrl.trim();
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
            'Оператор: EWAZ-M · контакт: ${AppConstants.supportEmail}',
            style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
          ),
          if (webUrl.isNotEmpty) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () async {
                  final uri = Uri.tryParse(webUrl);
                  if (uri == null) return;
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                },
                icon: const Icon(Icons.open_in_new, size: 18),
                label: const Text('Открыть на сайте'),
              ),
            ),
          ],
          const SizedBox(height: 20),
          _h(context, '1. Общие положения'),
          Text(
            'Настоящая Политика описывает, какие данные обрабатываются при использовании '
            'мобильного приложения Car Soul, сайта и связанных сервисов (далее — «Сервис»), '
            'в каких целях и на каких основаниях. Используя Сервис, вы подтверждаете, '
            'что ознакомились с этой Политикой.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '2. Какие данные мы обрабатываем'),
          Text(
            '• Учётные данные: адрес электронной почты, телефон, имя, хеш пароля.\n'
            '• Данные автомобиля: марка, модель, госномер, VIN, пробег, настройки сервиса, '
            'телематические показатели (координаты, скорость, напряжение и др. — при подключении устройства).\n'
            '• Данные, которые вы вводите сами: история обслуживаний, расходы, сообщения в чате, '
            'черновики форм.\n'
            '• Данные для расчёта ОСАГО (при использовании раздела): ФИО, дата рождения, адрес, '
            'паспортные данные, данные СТС и водительского удостоверения, контакты — только после '
            'вашего согласия на обработку персональных данных.\n'
            '• Технические данные: идентификаторы устройства для push-уведомлений, журналы ошибок, '
            'версия приложения.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '3. Цели обработки'),
          Text(
            '• Предоставление функций Сервиса: вход, чат с ассистентом, карта, сервис, уведомления.\n'
            '• Телематика и безопасность: статусы движения, предупреждения по АКБ, перемещению и др.\n'
            '• Расчёт предложений ОСАГО через партнёрский API (Polis.online) — только по вашему запросу '
            'и согласию.\n'
            '• Поддержка пользователей, улучшение качества Сервиса, исполнение закона.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '4. Правовые основания'),
          Text(
            'Обработка осуществляется на основании ст. 6 Федерального закона № 152-ФЗ «О персональных данных»: '
            'исполнение договора (пользовательское соглашение / оферта), согласие субъекта персональных данных '
            '(в том числе для ОСАГО), законные интересы оператора в части безопасности и поддержки — '
            'в пределах, не нарушающих права пользователей.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '5. Передача третьим лицам'),
          Text(
            'Мы можем передавать данные:\n'
            '• провайдерам инфраструктуры (хостинг, Object Storage, push-уведомления, AI-шлюз) — '
            'в объёме, необходимом для работы Сервиса;\n'
            '• партнёру Polis.online — только данные формы ОСАГО после вашего согласия и действия «Рассчитать»;\n'
            '• по требованию закона уполномоченным органам.\n'
            'Мы не продаём персональные данные.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '6. Хранение и защита'),
          Text(
            'Данные хранятся на защищённых серверах и в локальном хранилище устройства '
            '(например, черновики форм и согласия). Срок хранения — пока действует учётная запись '
            'и/или пока это нужно для целей обработки, если иной срок не установлен законом. '
            'Применяем организационные и технические меры защиты.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '7. Согласие на обработку (ОСАГО и иные формы)'),
          Text(
            'Перед отправкой персональных данных для расчёта ОСАГО вы отдельно подтверждаете согласие '
            'на их обработку и передачу партнёру. Факт согласия (дата, версия политики, user id) '
            'сохраняется в приложении и может быть сохранён на сервере. '
            'Вы можете отозвать согласие, обратившись на ${AppConstants.supportEmail}; '
            'отзыв может ограничить работу соответствующей функции.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '8. Ваши права'),
          Text(
            'Вы вправе запросить доступ, уточнение, блокирование или удаление персональных данных, '
            'а также отозвать согласие — направив обращение на ${AppConstants.supportEmail}. '
            'Также вы можете удалить локальные данные приложения на устройстве.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '9. Файлы cookie и аналитика'),
          Text(
            'Веб-страницы (лендинг) могут использовать технические cookie, необходимые для работы сайта. '
            'Подробности сторонних счётчиков, если они появятся, будут указаны дополнительно на сайте.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '10. Изменения Политики'),
          Text(
            'Мы можем обновлять Политику. Актуальная версия всегда доступна в приложении '
            '(Настройки → Политика конфиденциальности). Существенные изменения, затрагивающие ОСАГО, '
            'потребуют повторного согласия при следующем расчёте.',
            style: bodyStyle,
          ),
          const SizedBox(height: 16),
          _h(context, '11. Контакты'),
          Text(
            'По вопросам персональных данных: ${AppConstants.supportEmail}\n'
            'Сервис Car Soul / EWAZ-M',
            style: bodyStyle,
          ),
        ],
      ),
    );
  }

  static Widget _h(BuildContext context, String t) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(
        t,
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}
