/// Запись о расходе по категории (ручной ввод)
class ExpenseEntry {
  final String id;
  final String categoryId; // fuel, insurance, parking, toll_roads, taxes, fines, maintenance
  final String date; // dd.MM.yyyy
  final int amountRub;
  final String? note;
  // Доп. поля (используем для страховки)
  final String? insurer;
  final String? policyNumber;
  final String? policyValidFrom; // dd.MM.yyyy
  final String? policyValidTo; // dd.MM.yyyy
  final String? policyFilePath; // локальный путь к PDF/фото

  ExpenseEntry({
    required this.id,
    required this.categoryId,
    required this.date,
    required this.amountRub,
    this.note,
    this.insurer,
    this.policyNumber,
    this.policyValidFrom,
    this.policyValidTo,
    this.policyFilePath,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'categoryId': categoryId,
        'date': date,
        'amountRub': amountRub,
        'note': note,
        'insurer': insurer,
        'policyNumber': policyNumber,
        'policyValidFrom': policyValidFrom,
        'policyValidTo': policyValidTo,
        'policyFilePath': policyFilePath,
      };

  static ExpenseEntry fromJson(Map<String, dynamic> json) => ExpenseEntry(
        id: json['id'] as String? ?? '',
        categoryId: json['categoryId'] as String? ?? '',
        date: json['date'] as String? ?? '',
        amountRub: (json['amountRub'] is int)
            ? json['amountRub'] as int
            : int.tryParse(json['amountRub']?.toString() ?? '') ?? 0,
        note: json['note'] as String?,
        insurer: json['insurer'] as String?,
        policyNumber: json['policyNumber'] as String?,
        policyValidFrom: json['policyValidFrom'] as String?,
        policyValidTo: json['policyValidTo'] as String?,
        policyFilePath: json['policyFilePath'] as String?,
      );
}
