import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../session.dart';
import '../ui/hub_theme.dart';
import '../utils/feature_flags.dart';
import 'economy_fuel_deals_screen.dart';
import 'economy_insurance_deals_screen.dart';
import 'economy_savings_screen.dart';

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

      Map<String, dynamic>? requireCar() {
        final car = context.read<Session>().selectedCar;
        if (car == null) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Сначала выберите автомобиль')),
          );
          return null;
        }
        return car;
      }

      void openFuel() {
        final car = requireCar();
        if (car == null) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EconomyFuelDealsScreen(car: car),
          ),
        );
      }

      void openInsurance() {
        final car = requireCar();
        if (car == null) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EconomyInsuranceDealsScreen(car: car),
          ),
        );
      }

      void openSavings() {
        final car = requireCar();
        if (car == null) return;
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EconomySavingsScreen(car: car),
          ),
        );
      }

      final showFuel = FeatureFlags.showEconomyFuelDeals(context);
      final showSavings = FeatureFlags.showEconomySavings(context);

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
            if (showFuel)
              row(
                Icons.local_gas_station_outlined,
                'Заправки',
                'АЗС рядом (до 15 км)',
                openFuel,
              ),
            row(
              Icons.shield_outlined,
              'ОСАГО и страховки',
              'Расчёт и продление полиса',
              openInsurance,
            ),
            if (showSavings)
              row(
                Icons.savings_outlined,
                'Экономия',
                'Диаграмма расходов и ориентир выгоды',
                openSavings,
              ),
          ],
        ),
      );
    },
  );
}
