enum CarDocumentKind { osago, kasko, license, sts, pts }

class CarDocumentField {
  final String key;
  final String label;

  const CarDocumentField(this.key, this.label);
}

extension CarDocumentKindX on CarDocumentKind {
  String get id {
    switch (this) {
      case CarDocumentKind.osago:
        return 'osago';
      case CarDocumentKind.kasko:
        return 'kasko';
      case CarDocumentKind.license:
        return 'license';
      case CarDocumentKind.sts:
        return 'sts';
      case CarDocumentKind.pts:
        return 'pts';
    }
  }

  String get title {
    switch (this) {
      case CarDocumentKind.osago:
        return 'ОСАГО';
      case CarDocumentKind.kasko:
        return 'КАСКО';
      case CarDocumentKind.license:
        return 'Права';
      case CarDocumentKind.sts:
        return 'СТС';
      case CarDocumentKind.pts:
        return 'ПТС';
    }
  }

  List<CarDocumentField> get fields {
    switch (this) {
      case CarDocumentKind.osago:
      case CarDocumentKind.kasko:
        return const [
          CarDocumentField('insurer', 'Страховая'),
          CarDocumentField('number', 'Номер полиса'),
          CarDocumentField('validFrom', 'Действует с (дд.мм.гггг)'),
          CarDocumentField('validTo', 'Действует по (дд.мм.гггг)'),
          CarDocumentField('note', 'Комментарий'),
        ];
      case CarDocumentKind.license:
        return const [
          CarDocumentField('number', 'Серия и номер'),
          CarDocumentField('issuedAt', 'Дата выдачи (дд.мм.гггг)'),
          CarDocumentField('validTo', 'Действует до (дд.мм.гггг)'),
          CarDocumentField('categories', 'Категории'),
          CarDocumentField('note', 'Комментарий'),
        ];
      case CarDocumentKind.sts:
        return const [
          CarDocumentField('number', 'Серия и номер'),
          CarDocumentField('issuedAt', 'Дата выдачи (дд.мм.гггг)'),
          CarDocumentField('owner', 'Собственник'),
          CarDocumentField('plate', 'Госномер'),
          CarDocumentField('vin', 'VIN'),
          CarDocumentField('note', 'Комментарий'),
        ];
      case CarDocumentKind.pts:
        return const [
          CarDocumentField('number', 'Серия и номер'),
          CarDocumentField('issuedAt', 'Дата выдачи (дд.мм.гггг)'),
          CarDocumentField('owner', 'Собственник'),
          CarDocumentField('vin', 'VIN'),
          CarDocumentField('note', 'Комментарий'),
        ];
    }
  }

  static CarDocumentKind? fromId(String id) {
    switch (id) {
      case 'osago':
        return CarDocumentKind.osago;
      case 'kasko':
        return CarDocumentKind.kasko;
      case 'license':
        return CarDocumentKind.license;
      case 'sts':
        return CarDocumentKind.sts;
      case 'pts':
        return CarDocumentKind.pts;
      default:
        return null;
    }
  }
}

class CarDocument {
  final CarDocumentKind kind;
  final Map<String, String> fields;
  final String? filePath;
  final String? fileName;

  const CarDocument({
    required this.kind,
    this.fields = const {},
    this.filePath,
    this.fileName,
  });

  bool get isEmpty {
    final hasText = fields.values.any((v) => v.trim().isNotEmpty);
    final hasFile = (filePath ?? '').trim().isNotEmpty;
    return !hasText && !hasFile;
  }

  String get subtitle {
    final number = (fields['number'] ?? '').trim();
    final insurer = (fields['insurer'] ?? '').trim();
    final until = (fields['validTo'] ?? '').trim();
    final parts = <String>[];
    if (insurer.isNotEmpty) parts.add(insurer);
    if (number.isNotEmpty) parts.add(number);
    if (until.isNotEmpty) parts.add('до $until');
    if ((fileName ?? '').trim().isNotEmpty) parts.add(fileName!.trim());
    if (parts.isEmpty) return 'Не заполнено';
    return parts.join(' · ');
  }

  Map<String, dynamic> toJson() => {
        'kind': kind.id,
        'fields': fields,
        'filePath': filePath,
        'fileName': fileName,
      };

  static CarDocument fromJson(Map<String, dynamic> json) {
    final kind = CarDocumentKindX.fromId('${json['kind'] ?? ''}') ??
        CarDocumentKind.osago;
    final rawFields = json['fields'];
    final fields = <String, String>{};
    if (rawFields is Map) {
      for (final e in rawFields.entries) {
        fields['${e.key}'] = '${e.value ?? ''}';
      }
    }
    return CarDocument(
      kind: kind,
      fields: fields,
      filePath: json['filePath']?.toString(),
      fileName: json['fileName']?.toString(),
    );
  }
}
