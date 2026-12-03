import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../api_client.dart';
import '../session.dart';
import '../ui/hub_theme.dart';
import 'privacy_policy_screen.dart';

/// Заявка на расчёт КАСКО (mid-office email, не Polis КАСКО).
class KaskoRequestScreen extends StatefulWidget {
  final Map<String, dynamic> car;

  const KaskoRequestScreen({super.key, required this.car});

  @override
  State<KaskoRequestScreen> createState() => _KaskoRequestScreenState();
}

class _KaskoRequestScreenState extends State<KaskoRequestScreen> {
  static const _appVersionLabel = '1.0.17+19';

  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _fullName;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _city;
  late final TextEditingController _policyholder;
  late final TextEditingController _horsepower;
  late final TextEditingController _vehicleValue;
  late final TextEditingController _driversInfo;
  late final TextEditingController _prevInsurer;
  late final TextEditingController _creditInfo;
  late final TextEditingController _orgInn;
  late final TextEditingController _comment;

  String _coverage = 'Полное КАСКО';
  String _franchise = 'Без франшизы';
  String _clientType = 'fl';
  String _purpose = 'Личная';
  bool _busy = false;
  bool _sent = false;
  String? _refCode;

  static const _coverages = [
    'Полное КАСКО',
    'Ущерб + угон',
    'Только ущерб',
    'Только угон',
  ];

  static const _franchises = [
    'Без франшизы',
    '15 000 ₽',
    '30 000 ₽',
    '50 000 ₽',
    'Не знаю — подскажите',
  ];

  static const _purposes = [
    'Личная',
    'Такси',
    'Аренда',
    'Служебная',
    'Другое',
  ];

  String get _plate =>
      (widget.car['license_plate'] ?? widget.car['plate'] ?? '')
          .toString()
          .trim();

  String get _brand => (widget.car['brand'] ?? '').toString().trim();

  String get _model => (widget.car['model'] ?? '').toString().trim();

  int? get _year {
    final y = widget.car['year'];
    if (y is int) return y;
    return int.tryParse('$y');
  }

  String get _vin => (widget.car['vin'] ?? '').toString().trim();

  int get _mileage {
    final m = widget.car['current_mileage'] ?? widget.car['mileage'] ?? 0;
    if (m is int) return m;
    return int.tryParse('$m') ?? 0;
  }

  int? get _carId {
    final id = widget.car['id'];
    if (id is int) return id;
    return int.tryParse('$id');
  }

  String get _carLine {
    final parts = <String>[
      if (_brand.isNotEmpty || _model.isNotEmpty) '$_brand $_model'.trim(),
      if (_year != null) '$_year',
    ];
    return parts.isEmpty ? 'Автомобиль' : parts.join(' · ');
  }

  @override
  void initState() {
    super.initState();
    final session = context.read<Session>();
    final me = session.me;
    final name =
        (me?['full_name'] ?? me?['name'] ?? '').toString().trim();
    final mePhone =
        (me?['phone'] ?? me?['phone_number'] ?? '').toString().trim();
    final carPhone =
        (widget.car['phone_number'] ?? widget.car['phone'] ?? '')
            .toString()
            .trim();
    _fullName = TextEditingController(text: name);
    _policyholder = TextEditingController(text: name);
    _phone = TextEditingController(
      text: mePhone.isNotEmpty ? mePhone : carPhone,
    );
    _email = TextEditingController(
      text: (me?['email'] ?? '').toString().trim(),
    );
    _city = TextEditingController();
    _horsepower = TextEditingController();
    _vehicleValue = TextEditingController();
    _driversInfo = TextEditingController();
    _prevInsurer = TextEditingController();
    _creditInfo = TextEditingController(text: 'Не кредит');
    _orgInn = TextEditingController();
    _comment = TextEditingController();
  }

  @override
  void dispose() {
    _fullName.dispose();
    _phone.dispose();
    _email.dispose();
    _city.dispose();
    _policyholder.dispose();
    _horsepower.dispose();
    _vehicleValue.dispose();
    _driversInfo.dispose();
    _prevInsurer.dispose();
    _creditInfo.dispose();
    _orgInn.dispose();
    _comment.dispose();
    super.dispose();
  }

  bool _canSubmitApi(Session session) {
    final token = session.api.accessToken;
    if (token == null || token.isEmpty) return false;
    if (token == 'demo_token' || token == 'test2_token') return false;
    return session.isLoggedIn;
  }

  Future<void> _submit() async {
    if (_busy || _sent) return;
    if (!_formKey.currentState!.validate()) return;

    final session = context.read<Session>();
    if (!_canSubmitApi(session)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Войдите в аккаунт, чтобы отправить заявку. '
            'Или напишите на ${PrivacyPolicyScreen.supportEmail}',
          ),
        ),
      );
      return;
    }

    setState(() => _busy = true);
    try {
      final hp = int.tryParse(
        _horsepower.text.trim().replaceAll(RegExp(r'\D'), ''),
      );
      final value = int.tryParse(
        _vehicleValue.text
            .trim()
            .replaceAll(RegExp(r'\s'), '')
            .replaceAll('₽', ''),
      );
      final mileage = _mileage;
      final res = await session.api.sendKaskoRequest(
        fullName: _fullName.text.trim(),
        phone: _phone.text.trim(),
        email: _email.text.trim(),
        city: _city.text.trim(),
        ownerRegion: _city.text.trim(),
        plate: _plate,
        brand: _brand,
        model: _model,
        year: _year,
        vin: _vin,
        mileageKm: mileage > 0 ? mileage : null,
        horsepower: hp,
        vehicleValueRub: value,
        clientType: _clientType,
        orgInn: _orgInn.text.trim(),
        policyholderName: _policyholder.text.trim(),
        driversInfo: _driversInfo.text.trim(),
        previousKaskoInsurer: _prevInsurer.text.trim(),
        creditInfo: _creditInfo.text.trim(),
        purpose: _purpose,
        coverage: _coverage,
        franchise: _franchise,
        comment: _comment.text.trim(),
        carId: _carId,
        appVersion: _appVersionLabel,
      );
      if (!mounted) return;
      final ref = (res['ref_code'] ?? '').toString().trim();
      setState(() {
        _busy = false;
        _sent = true;
        _refCode = ref.isEmpty ? null : ref;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            e.message.trim().isEmpty
                ? 'Не удалось отправить заявку. Попробуйте позже.'
                : e.message,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      final msg = e.toString().replaceFirst('Exception: ', '').trim();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            msg.isEmpty
                ? 'Не удалось отправить заявку. Попробуйте позже.'
                : msg,
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final plate = _plate.toUpperCase();

    return Scaffold(
      appBar: AppBar(title: const Text('Заявка на КАСКО')),
      body: _sent
          ? _SuccessView(
              plate: plate,
              email: _email.text.trim(),
              refCode: _refCode,
              onDone: () => Navigator.of(context).pop(true),
            )
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                children: [
                  const _IntroBanner(),
                  const SizedBox(height: 16),
                  _CarSummaryCard(
                    title: _carLine,
                    plate: plate.isEmpty ? 'Госномер не указан' : plate,
                    mileage: _mileage,
                    vin: _vin,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Контакты',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _fullName,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'ФИО контакта',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Укажите ФИО'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _policyholder,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'ФИО страхователя или ООО',
                      border: OutlineInputBorder(),
                      helperText: 'На кого оформляем полис',
                    ),
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Укажите страхователя'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Тип клиента',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Физлицо'),
                        selected: _clientType == 'fl',
                        onSelected: (_) => setState(() => _clientType = 'fl'),
                      ),
                      ChoiceChip(
                        label: const Text('Юрлицо'),
                        selected: _clientType == 'ul',
                        onSelected: (_) => setState(() => _clientType = 'ul'),
                      ),
                    ],
                  ),
                  if (_clientType == 'ul') ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _orgInn,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'ИНН организации',
                        border: OutlineInputBorder(),
                      ),
                      validator: (v) {
                        if (_clientType != 'ul') return null;
                        final s = (v ?? '').trim();
                        if (s.length < 10) return 'Укажите ИНН';
                        return null;
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _phone,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp(r'[\d+\s\-()]')),
                    ],
                    decoration: const InputDecoration(
                      labelText: 'Телефон',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().length < 5)
                        ? 'Укажите телефон'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _email,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Email для расчёта',
                      border: OutlineInputBorder(),
                      helperText: 'Сюда автоматически придёт предложение',
                    ),
                    validator: (v) {
                      final s = (v ?? '').trim();
                      if (!s.contains('@') || s.length < 5) {
                        return 'Укажите корректный email';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _city,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(
                      labelText: 'Регион собственника',
                      hintText: 'Москва / МО / …',
                      border: OutlineInputBorder(),
                    ),
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Укажите регион'
                        : null,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Данные для расчёта',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: _horsepower,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Лошадиные силы',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _vehicleValue,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Стоимость авто, ₽',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _driversInfo,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Водители (дата рождения, стаж, КБМ)',
                      hintText: 'Иванов И.И., 12.03.1990, стаж с 2012, КБМ 0.85',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _prevInsurer,
                    decoration: const InputDecoration(
                      labelText: 'Предыдущая СК по КАСКО (если была)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _creditInfo,
                    decoration: const InputDecoration(
                      labelText: 'Кредит / лизинг',
                      hintText: 'Не кредит / банк … / лизинг',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Цель использования',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _purposes
                        .map(
                          (p) => ChoiceChip(
                            label: Text(p),
                            selected: _purpose == p,
                            onSelected: (_) => setState(() => _purpose = p),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Что хотите застраховать',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _coverages
                        .map(
                          (c) => ChoiceChip(
                            label: Text(c),
                            selected: _coverage == c,
                            onSelected: (_) => setState(() => _coverage = c),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Франшиза',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Чем выше франшиза — тем ниже цена полиса.',
                    style: TextStyle(
                      fontSize: 13,
                      color: HubTheme.mutedTextOf(context),
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _franchises
                        .map(
                          (f) => ChoiceChip(
                            label: Text(f),
                            selected: _franchise == f,
                            onSelected: (_) => setState(() => _franchise = f),
                          ),
                        )
                        .toList(),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _comment,
                    maxLines: 3,
                    maxLength: 2000,
                    decoration: const InputDecoration(
                      labelText: 'Пожелания к расчёту',
                      hintText: 'Срок, мультидрайв, особые условия…',
                      border: OutlineInputBorder(),
                      alignLabelWithHint: true,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Для оформления позже понадобятся: паспорт, СТС, ПТС/ЭПТС, '
                    'водительские права, предыдущий полис КАСКО (если есть).',
                    style: TextStyle(
                      fontSize: 12,
                      color: HubTheme.mutedTextOf(context),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Заявку автоматически передадим партнёру. '
                    'Расчёт придёт на ваш email — вручную ничего пересылать не нужно.',
                    style: TextStyle(
                      fontSize: 12,
                      color: HubTheme.mutedTextOf(context),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _busy ? null : _submit,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(48),
                    ),
                    child: _busy
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Отправить заявку на расчёт'),
                  ),
                ],
              ),
            ),
    );
  }
}

class _IntroBanner extends StatelessWidget {
  const _IntroBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primary.withValues(alpha: 0.12),
            scheme.tertiary.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Персональный расчёт КАСКО',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            'Оставьте заявку в приложении. Мы передадим её партнёру '
            'Polis Online и автоматически пришлём вам варианты на email.',
            style: TextStyle(
              fontSize: 14,
              height: 1.4,
              color: HubTheme.textOf(context),
            ),
          ),
          const SizedBox(height: 14),
          const _StepRow(n: '1', text: 'Заполняете контакты и пожелания'),
          const SizedBox(height: 6),
          const _StepRow(
            n: '2',
            text: 'Мы автоматически передаём заявку партнёру',
          ),
          const SizedBox(height: 6),
          const _StepRow(n: '3', text: 'Расчёт приходит вам на email'),
        ],
      ),
    );
  }
}

class _StepRow extends StatelessWidget {
  final String n;
  final String text;

  const _StepRow({required this.n, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.primary,
            shape: BoxShape.circle,
          ),
          child: Text(
            n,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onPrimary,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(text, style: const TextStyle(fontSize: 13, height: 1.35)),
          ),
        ),
      ],
    );
  }
}

class _CarSummaryCard extends StatelessWidget {
  final String title;
  final String plate;
  final int mileage;
  final String vin;

  const _CarSummaryCard({
    required this.title,
    required this.plate,
    required this.mileage,
    required this.vin,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context)
          .colorScheme
          .surfaceContainerHighest
          .withValues(alpha: 0.55),
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Icon(
              Icons.directions_car_outlined,
              size: 36,
              color: Theme.of(context).colorScheme.primary,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(plate, style: TextStyle(color: HubTheme.textOf(context))),
                  if (mileage > 0)
                    Text(
                      'Пробег ≈ $mileage км',
                      style: TextStyle(
                        fontSize: 12,
                        color: HubTheme.mutedTextOf(context),
                      ),
                    ),
                  if (vin.isNotEmpty)
                    Text(
                      'VIN: $vin',
                      style: TextStyle(
                        fontSize: 12,
                        color: HubTheme.mutedTextOf(context),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SuccessView extends StatelessWidget {
  final String plate;
  final String email;
  final String? refCode;
  final VoidCallback onDone;

  const _SuccessView({
    required this.plate,
    required this.email,
    required this.refCode,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          const Spacer(),
          Icon(Icons.check_circle_outline, size: 72, color: scheme.primary),
          const SizedBox(height: 16),
          Text(
            'Заявка отправлена',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          Text(
            plate.isEmpty
                ? 'Передали партнёру. Расчёт придёт на:\n$email'
                : 'Передали заявку на КАСКО для $plate.\nРасчёт придёт на:\n$email',
            style: TextStyle(
              fontSize: 15,
              height: 1.45,
              color: HubTheme.textOf(context),
            ),
            textAlign: TextAlign.center,
          ),
          if ((refCode ?? '').isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              'Номер заявки: [CS-KASKO-$refCode]',
              style: TextStyle(
                fontSize: 12,
                color: HubTheme.mutedTextOf(context),
              ),
              textAlign: TextAlign.center,
            ),
          ],
          const SizedBox(height: 8),
          Text(
            'Обычно отвечают в рабочие часы. Проверьте почту и «Спам».',
            style: TextStyle(
              fontSize: 13,
              color: HubTheme.mutedTextOf(context),
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
          const Spacer(),
          FilledButton(
            onPressed: onDone,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
            ),
            child: const Text('Готово'),
          ),
        ],
      ),
    );
  }
}