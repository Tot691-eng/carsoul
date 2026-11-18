import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

const Locale kAppLocale = Locale('ru', 'RU');

const List<Locale> kAppSupportedLocales = [kAppLocale];

const List<LocalizationsDelegate<dynamic>> kAppLocalizationsDelegates = [
  GlobalMaterialLocalizations.delegate,
  GlobalWidgetsLocalizations.delegate,
  GlobalCupertinoLocalizations.delegate,
];

Future<DateTime?> showAppDatePicker({
  required BuildContext context,
  required DateTime initialDate,
  required DateTime firstDate,
  required DateTime lastDate,
}) {
  var initial = initialDate;
  if (initial.isBefore(firstDate)) initial = firstDate;
  if (initial.isAfter(lastDate)) initial = lastDate;
  return showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: firstDate,
    lastDate: lastDate,
    locale: kAppLocale,
  );
}

Future<TimeOfDay?> showAppTimePicker({
  required BuildContext context,
  required TimeOfDay initialTime,
}) {
  return showTimePicker(
    context: context,
    initialTime: initialTime,
    builder: (ctx, child) {
      return Localizations.override(
        context: ctx,
        locale: kAppLocale,
        child: child ?? const SizedBox.shrink(),
      );
    },
  );
}
