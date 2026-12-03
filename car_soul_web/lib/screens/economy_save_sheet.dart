import 'package:flutter/material.dart';

import '../ui/hub_theme.dart';

Future<void> showEconomySaveSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) {
      Widget row(IconData icon, String title, String sub, VoidCallback onTap) {
        return ListTile(
          leading: Icon(icon, color: HubTheme.primary, size: 26),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text(sub),
          trailing: Icon(Icons.chevron_right, color: HubTheme.mutedTextOf(ctx)),
          onTap: () {
            Navigator.pop(ctx);
            onTap();
          },
        );
      }

      void open(String title, String body) {
        showDialog<void>(
          context: context,
          builder: (d) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(d),
                child: const Text('Закрыть'),
              ),
            ],
          ),
        );
      }

      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Давай экономить',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 17,
                    color: HubTheme.primary,
                  ),
                ),
              ),
            ),
            row(
              Icons.local_gas_station_outlined,
              'Заправки',
              'Цены рядом и выгодные предложения',
              () => open(
                'Заправки',
                'Открой Карту и найди АЗС рядом. Сравнение цен подтянем с сервера, как в Android.',
              ),
            ),
            row(
              Icons.shield_outlined,
              'ОСАГО и страховки',
              'Расчёт и продление полиса',
              () => open(
                'ОСАГО',
                'Оформление ОСАГО доступно из документов «Всё под рукой» и экономики — как в Android.',
              ),
            ),
            row(
              Icons.savings_outlined,
              'Экономия',
              'Советы по расходу и привычкам',
              () => open(
                'Экономия',
                'Смотри расход в Экономике и записывай заправки — Птичка подскажет, где сэкономить.',
              ),
            ),
          ],
        ),
      );
    },
  );
}
