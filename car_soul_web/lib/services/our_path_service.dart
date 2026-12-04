import '../local_store.dart';
import 'virtual_odometer_service.dart';

class OurPathMonth {
  const OurPathMonth({
    required this.year,
    required this.month,
    required this.km,
    required this.refuels,
    required this.liters,
    required this.spendRub,
    required this.daysDriven,
  });

  final int year;
  final int month;
  final int km;
  final int refuels;
  final double liters;
  final int spendRub;
  final int daysDriven;

  bool get isEmpty => km == 0 && refuels == 0 && spendRub == 0;

  String get title {
    const names = [
      'Январь',
      'Февраль',
      'Март',
      'Апрель',
      'Май',
      'Июнь',
      'Июль',
      'Август',
      'Сентябрь',
      'Октябрь',
      'Ноябрь',
      'Декабрь',
    ];
    return '${names[month - 1]} $year';
  }
}

class _Acc {
  int km = 0;
  int refuels = 0;
  double liters = 0;
  int spendRub = 0;
  int daysDriven = 0;
}

/// Агрегация «Наш путь» из ledger одометра + LocalStore expenses.
class OurPathService {
  OurPathService._();

  static DateTime? _parseDate(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final iso = DateTime.tryParse(raw);
    if (iso != null) return iso;
    final m = RegExp(r'^(\d{1,2})\.(\d{1,2})\.(\d{4})$').firstMatch(raw.trim());
    if (m == null) return null;
    final d = int.tryParse(m.group(1)!);
    final mo = int.tryParse(m.group(2)!);
    final y = int.tryParse(m.group(3)!);
    if (d == null || mo == null || y == null) return null;
    return DateTime(y, mo, d);
  }

  static Future<List<OurPathMonth>> load(int carId) async {
    if (carId <= 0) return const [];
    final ledger = await VirtualOdometerService.readDailyKmLedger(carId);
    final expenses = await LocalStore.loadExpenses(carId);
    final refuels = await LocalStore.loadRefuels(carId);
    final byMonth = <(int, int), _Acc>{};
    _Acc acc((int, int) k) => byMonth.putIfAbsent(k, _Acc.new);

    for (final e in ledger.entries) {
      final a = acc((e.key.year, e.key.month));
      a.km += e.value;
      if (e.value > 0) a.daysDriven += 1;
    }

    for (final m in refuels) {
      final d = _parseDate(m['date']?.toString());
      if (d == null) continue;
      final a = acc((d.year, d.month));
      a.refuels += 1;
      final lit = m['liters'];
      a.liters += lit is num ? lit.toDouble() : double.tryParse('$lit') ?? 0;
      final amountRaw = m['amount'];
      final amount = amountRaw is num
          ? amountRaw.round()
          : int.tryParse('$amountRaw') ?? 0;
      if (amount > 0) a.spendRub += amount;
    }

    for (final m in expenses) {
      final d = _parseDate(m['date']?.toString());
      if (d == null) continue;
      // Уже учтено через refuel ledger.
      if (m['refuel_id'] != null) continue;
      final a = acc((d.year, d.month));
      final cat = (m['category'] ?? '').toString();
      final amountRaw = m['amountRub'] ?? m['amount'];
      final amount = amountRaw is num
          ? amountRaw.round()
          : int.tryParse('$amountRaw') ?? 0;
      if (cat == 'fuel' || cat == 'топливо') {
        a.refuels += 1;
        final lit = m['liters'] ?? m['volumeLiters'];
        final liters = lit is num ? lit.toDouble() : double.tryParse('$lit') ?? 0;
        a.liters += liters;
        if (amount > 0) a.spendRub += amount;
      } else if (amount > 0) {
        a.spendRub += amount;
      }
    }

    final keys = byMonth.keys.toList()
      ..sort((a, b) =>
          a.$1 != b.$1 ? b.$1.compareTo(a.$1) : b.$2.compareTo(a.$2));
    return [
      for (final k in keys)
        OurPathMonth(
          year: k.$1,
          month: k.$2,
          km: byMonth[k]!.km,
          refuels: byMonth[k]!.refuels,
          liters: byMonth[k]!.liters,
          spendRub: byMonth[k]!.spendRub,
          daysDriven: byMonth[k]!.daysDriven,
        ),
    ].where((m) => !m.isEmpty).toList();
  }
}
