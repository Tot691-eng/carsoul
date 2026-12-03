/// Водитель для расчёта ОСАГО (может не совпадать с владельцем).
class OsagoDriverEntry {
  const OsagoDriverEntry({
    this.lastName = '',
    this.firstName = '',
    this.middleName = '',
    this.birthday = '',
    this.licenseSerial = '',
    this.licenseNumber = '',
    this.experienceDate = '',
    this.licenseDate = '',
  });

  final String lastName;
  final String firstName;
  final String middleName;
  final String birthday;
  final String licenseSerial;
  final String licenseNumber;
  final String experienceDate;
  final String licenseDate;

  bool get hasLicenseData =>
      licenseSerial.trim().isNotEmpty && licenseNumber.trim().isNotEmpty;

  bool get hasIdentity =>
      lastName.trim().isNotEmpty &&
      firstName.trim().isNotEmpty &&
      birthday.trim().isNotEmpty;

  Map<String, dynamic> toJson() => {
        'lastName': lastName,
        'firstName': firstName,
        'middleName': middleName,
        'birthday': birthday,
        'licenseSerial': licenseSerial,
        'licenseNumber': licenseNumber,
        'experienceDate': experienceDate,
        'licenseDate': licenseDate,
      };

  factory OsagoDriverEntry.fromJson(Map<String, dynamic> json) {
    String s(String k) => (json[k] ?? '').toString();
    return OsagoDriverEntry(
      lastName: s('lastName'),
      firstName: s('firstName'),
      middleName: s('middleName'),
      birthday: s('birthday'),
      licenseSerial: s('licenseSerial'),
      licenseNumber: s('licenseNumber'),
      experienceDate: s('experienceDate'),
      licenseDate: s('licenseDate'),
    );
  }

  OsagoDriverEntry copyWith({
    String? lastName,
    String? firstName,
    String? middleName,
    String? birthday,
    String? licenseSerial,
    String? licenseNumber,
    String? experienceDate,
    String? licenseDate,
  }) {
    return OsagoDriverEntry(
      lastName: lastName ?? this.lastName,
      firstName: firstName ?? this.firstName,
      middleName: middleName ?? this.middleName,
      birthday: birthday ?? this.birthday,
      licenseSerial: licenseSerial ?? this.licenseSerial,
      licenseNumber: licenseNumber ?? this.licenseNumber,
      experienceDate: experienceDate ?? this.experienceDate,
      licenseDate: licenseDate ?? this.licenseDate,
    );
  }
}
