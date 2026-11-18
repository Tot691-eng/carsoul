import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import '../models/onboarding_state.dart';
import '../providers/auth_provider.dart';
import '../services/virtual_odometer_service.dart';
import '../utils/constants.dart';
import 'login_screen.dart';

/// Экран onboarding с диалогом AI
class OnboardingScreen extends StatefulWidget {
  final int? carId;
  final int? cargonomicaId;

  const OnboardingScreen({
    super.key,
    this.carId,
    this.cargonomicaId,
  });

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final TextEditingController _answerController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final ImagePicker _imagePicker = ImagePicker();

  OnboardingState? _onboardingState;
  bool _isLoading = false;
  bool _isSending = false;
  String? _errorMessage;
  final List<({String text, bool isBot})> _localHistoryMessages = [];
  final Set<int> _hiddenQuestionSteps = <int>{};
  /// Поля, заполненные с фото — не дублируем вопрос в истории.
  final Set<String> _hiddenQuestionKeys = <String>{};

  // OCR: распознавание текста на документах (Android+iOS, офлайн).
  final TextRecognizer _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

  static const Map<String, String> _personalityTypeLabels = {
    'careful': 'Заботливый',
    'humor': 'Юмористический',
    'attentive': 'Внимательный',
    'energetic': 'Энергичный',
    'calm': 'Спокойный',
  };

  Future<bool> _ensureCameraPermission() async {
    // image_picker (камера) требует runtime-разрешение на `camera`.
    // Без этого pickImage может вернуть null или кинуть ошибку, и кнопка "ничего не делает".
    final status = await Permission.camera.request();
    return status.isGranted;
  }

  static const List<String> _questionsOrder = <String>[
    'brand',
    'model',
    'generation',
    'year',
    'nickname',
    'engine',
    'mileage',
    'vin',
    'owner_name',
    'personality_type',
  ];

  String? _questionKeyForStep(int step) {
    if (step < 0) return null;
    if (step >= _questionsOrder.length) return null;
    return _questionsOrder[step];
  }

  /// Первый незаполненный ключ — как на сервере onboarding.
  String? _firstMissingKey(Map<String, dynamic> collected) {
    for (final k in _questionsOrder) {
      final v = collected[k];
      if (v == null || v.toString().trim().isEmpty) return k;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _startOnboarding();
  }

  Future<void> _autoAdvanceIfAlreadyKnown() async {
    if (!mounted || _onboardingState == null || _onboardingState!.isComplete) return;
    if (widget.carId == null) return;
    final apiService = Provider.of<AuthProvider>(context, listen: false).apiService;
    final isDemoOrTest = apiService.token == 'demo_token' || apiService.token == 'test2_token';
    if (isDemoOrTest) return;

    final prefs = await SharedPreferences.getInstance();
    final carKeyPrefix = 'car_${widget.carId}_';

    for (var i = 0; i < 24; i++) {
      if (!mounted || _onboardingState == null || _onboardingState!.isComplete) return;
      final key = _firstMissingKey(_onboardingState!.collectedData);
      if (key == null) return;
      final fromPrefs = prefs.getString('$carKeyPrefix$key')?.trim();
      if (fromPrefs != null && fromPrefs.isNotEmpty) {
        _hiddenQuestionKeys.add(key);
        await _answerQuestion(fromPrefs);
        continue;
      }
      return;
    }
  }

  Future<void> _hydratePrefsFromServerCar() async {
    if (widget.carId == null) return;
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    if (api.token == 'demo_token' || api.token == 'test2_token') return;
    try {
      final car = await api.getCarById(widget.carId!);
      final prefs = await SharedPreferences.getInstance();
      final p = 'car_${widget.carId}_';
      void put(String k, dynamic v) {
        if (v == null) return;
        final s = v.toString().trim();
        if (s.isEmpty) return;
        prefs.setString('$p$k', s);
      }

      put('brand', car['brand']);
      put('model', car['model']);
      if (car['generation'] != null) put('generation', car['generation']);
      put('year', car['year']?.toString());
      put('vin', car['vin']);
      put('license_plate', car['license_plate']);
      put('nickname', car['nickname']);
      put('engine', car['engine_code']);
      final cm = car['current_mileage'];
      if (cm is num && cm.toInt() > 0) {
        put('mileage', cm.toInt().toString());
      }
      put('personality_type', car['personality_type']);
    } catch (_) {}
  }

  @override
  void dispose() {
    _answerController.dispose();
    _scrollController.dispose();
    _textRecognizer.close();
    super.dispose();
  }

  static String _normalizeOcrText(String s) {
    return s
        .replaceAll('\u00A0', ' ')
        .replaceAll('\n', ' ')
        .replaceAll('\r', ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static String _latinizePlateChars(String s) {
    // OCR часто даёт латиницу вместо кириллицы в госномере РФ.
    const map = <String, String>{
      'A': 'А',
      'B': 'В',
      'C': 'С',
      'E': 'Е',
      'H': 'Н',
      'K': 'К',
      'M': 'М',
      'O': 'О',
      'P': 'Р',
      'T': 'Т',
      'X': 'Х',
      'Y': 'У',
    };
    final out = StringBuffer();
    for (final ch in s.toUpperCase().split('')) {
      out.write(map[ch] ?? ch);
    }
    return out.toString();
  }

  static String _normalizeVinCandidate(String s) {
    // VIN: 17 символов, без I/O/Q. Частые OCR ошибки: O↔0, I↔1, Q↔0.
    final up = s.toUpperCase().replaceAll(' ', '');
    final cleaned = up.replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return cleaned
        .replaceAll('I', '1')
        .replaceAll('O', '0')
        .replaceAll('Q', '0');
  }

  static String? _extractVin(String text) {
    final t = _normalizeOcrText(text).toUpperCase();
    final vinRegex = RegExp(r'([A-HJ-NPR-Z0-9]{17})');
    for (final m in vinRegex.allMatches(t)) {
      final raw = m.group(1);
      if (raw == null) continue;
      final cand = _normalizeVinCandidate(raw);
      if (cand.length == 17 && !cand.contains(RegExp(r'[IOQ]'))) return cand;
    }
    return null;
  }

  static String? _extractPlateRu(String text) {
    // А123ВС77 / А123ВС777
    final t = _latinizePlateChars(_normalizeOcrText(text));
    final plateRegex = RegExp(
      r'([АВЕКМНОРСТУХ])\s*([0-9]{3})\s*([АВЕКМНОРСТУХ]{2})\s*([0-9]{2,3})',
    );
    final m = plateRegex.firstMatch(t);
    if (m == null) return null;
    return '${m.group(1)}${m.group(2)}${m.group(3)}${m.group(4)}';
  }

  static ({String? brand, String? model, int? year}) _extractBrandModelYear(String text) {
    // Эвристика: пытаемся найти значения после ключей. На СТС/ПТС часто срабатывает.
    final t = text.replaceAll('\r', '\n');
    String? findAfterKey(List<String> keys) {
      final lower = t.toLowerCase();
      for (final k in keys) {
        final idx = lower.indexOf(k);
        if (idx == -1) continue;
        final slice = t.substring(idx + k.length);
        final line = slice.split('\n').first.replaceAll(':', ' ').trim();
        final cleaned = line.replaceAll(RegExp(r'\s+'), ' ').trim();
        if (cleaned.length >= 2 && cleaned.length <= 40) return cleaned;
      }
      return null;
    }

    final brand = findAfterKey(['марка', 'make']);
    final model = findAfterKey(['модель', 'model']);

    int? year;
    final yearMatch = RegExp(r'\b(19\d{2}|20\d{2})\b').firstMatch(text);
    if (yearMatch != null) {
      final y = int.tryParse(yearMatch.group(1) ?? '');
      if (y != null && y >= 1980 && y <= DateTime.now().year + 1) year = y;
    }

    return (brand: brand, model: model, year: year);
  }

  Future<Map<String, String>> _recognizeDocsLocal(String imagePath) async {
    final input = InputImage.fromFilePath(imagePath);
    final result = await _textRecognizer.processImage(input);
    final fullText = result.text;
    final out = <String, String>{};

    final vin = _extractVin(fullText);
    if (vin != null && vin.isNotEmpty) out['vin'] = vin;

    final plate = _extractPlateRu(fullText);
    if (plate != null && plate.isNotEmpty) out['license_plate'] = plate;

    final bm = _extractBrandModelYear(fullText);
    if (bm.brand != null && bm.brand!.isNotEmpty) out['brand'] = bm.brand!;
    if (bm.model != null && bm.model!.isNotEmpty) out['model'] = bm.model!;
    if (bm.year != null) out['year'] = bm.year!.toString();

    return out;
  }

  Future<void> _showRecognizedDocsDialog({required Map<String, String> fields}) async {
    if (fields.isEmpty || !mounted) return;
    final selected = <String, bool>{
      'vin': fields['vin'] != null,
      'license_plate': fields['license_plate'] != null,
      'brand': fields['brand'] != null,
      'model': fields['model'] != null,
      'year': fields['year'] != null,
    };

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Распознано с документов'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (fields['vin'] != null)
                  CheckboxListTile(
                    value: selected['vin'] ?? false,
                    onChanged: (v) => setLocal(() => selected['vin'] = v == true),
                    title: Text('VIN: ${fields['vin']}'),
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                  ),
                if (fields['license_plate'] != null)
                  CheckboxListTile(
                    value: selected['license_plate'] ?? false,
                    onChanged: (v) => setLocal(() => selected['license_plate'] = v == true),
                    title: Text('Госномер: ${fields['license_plate']}'),
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                  ),
                if (fields['brand'] != null)
                  CheckboxListTile(
                    value: selected['brand'] ?? false,
                    onChanged: (v) => setLocal(() => selected['brand'] = v == true),
                    title: Text('Марка: ${fields['brand']}'),
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                  ),
                if (fields['model'] != null)
                  CheckboxListTile(
                    value: selected['model'] ?? false,
                    onChanged: (v) => setLocal(() => selected['model'] = v == true),
                    title: Text('Модель: ${fields['model']}'),
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                  ),
                if (fields['year'] != null)
                  CheckboxListTile(
                    value: selected['year'] ?? false,
                    onChanged: (v) => setLocal(() => selected['year'] = v == true),
                    title: Text('Год: ${fields['year']}'),
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                  ),
                const SizedBox(height: 6),
                const Text(
                  'Нажмите «Применить», и я сразу заполню данные и пропущу повторные вопросы по ним.',
                  style: TextStyle(color: Colors.black54),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Отмена')),
            FilledButton(onPressed: () => Navigator.of(ctx).pop(true), child: const Text('Применить')),
          ],
        ),
      ),
    );

    if (confirm != true || !mounted) return;

    final toApply = <String, String>{};
    for (final k in ['vin', 'license_plate', 'brand', 'model', 'year']) {
      if ((selected[k] ?? false) && fields[k] != null && fields[k]!.trim().isNotEmpty) {
        toApply[k] = fields[k]!.trim();
      }
    }
    if (toApply.isEmpty) return;

    for (final k in toApply.keys) {
      _hiddenQuestionKeys.add(k);
    }

    // Заполняем локально сразу, и авто-ответами пропускаем вопросы.
    await _applyRecognizedFieldsToOnboarding(toApply);
  }

  String _formatRecognizedFieldsForChat(Map<String, String> fields) {
    final rows = <String>[];
    void add(String label, String key) {
      final v = fields[key];
      if (v == null || v.trim().isEmpty) return;
      rows.add('$label: ${v.trim()}');
    }

    add('VIN', 'vin');
    add('Госномер', 'license_plate');
    add('Марка', 'brand');
    add('Модель', 'model');
    add('Год', 'year');

    return rows.isEmpty ? 'Данных не распознано.' : rows.join('\n');
  }

  Future<void> _applyRecognizedFieldsToOnboarding(Map<String, String> fields) async {
    // Пишем в чат: чтобы пользователь видел, что именно применилось,
    // и диалог продолжался "как переписка".
    if (mounted) {
      setState(() {
        _localHistoryMessages.add((text: 'С документов считала данные и заполнила анкету:', isBot: true));
        _localHistoryMessages.add((text: _formatRecognizedFieldsForChat(fields), isBot: false));
      });
      _scrollToBottom();
    }

    // 1) Сразу сохраняем локально — это "первоначальные данные".
    if (widget.carId != null) {
      final prefs = await SharedPreferences.getInstance();
      final carKeyPrefix = 'car_${widget.carId}_';
      if (fields['brand'] != null) await prefs.setString('${carKeyPrefix}brand', fields['brand']!);
      if (fields['model'] != null) await prefs.setString('${carKeyPrefix}model', fields['model']!);
      if (fields['year'] != null) await prefs.setString('${carKeyPrefix}year', fields['year']!);
      if (fields['vin'] != null) await prefs.setString('${carKeyPrefix}vin', fields['vin']!);
      if (fields['license_plate'] != null) {
        await prefs.setString('${carKeyPrefix}license_plate', fields['license_plate']!);
      }
    }

    // 2) Автоответы только после приветствия (step >= 0), иначе сначала ответьте на вопрос в тексте приветствия.
    if ((_onboardingState?.step ?? 0) >= 0) {
      await _autoAdvanceIfAlreadyKnown();
    }
  }

  /// Начать onboarding (для demo/test2 — локальный сценарий без API, чтобы не было «Неверный токен»)
  Future<void> _startOnboarding() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final apiService = Provider.of<AuthProvider>(context, listen: false).apiService;
    final isDemoOrTest = apiService.token == 'demo_token' || apiService.token == 'test2_token';

    if (isDemoOrTest) {
      // Демо/тест: не вызываем API, показываем один приветственный шаг и сразу завершаем
      if (!mounted) return;
      setState(() {
        _onboardingState = OnboardingState(
          carId: widget.carId,
          step: -1,
          collectedData: {},
          questions: ['Добро пожаловать в Car Soul!'],
          currentQuestion:
              'Привет! Для демо onboarding не требует сервера. Попробуешь сфотографировать документы или можем начинать опрос? Напиши что угодно, чтобы продолжить.',
          isComplete: false,
        );
        _isLoading = false;
      });
      _scrollToBottom();
      return;
    }

    try {
      final response = await apiService.startOnboarding(
        carId: widget.carId,
        cargonomicaId: widget.cargonomicaId,
      );

      if (!mounted) return;
      setState(() {
        _onboardingState = OnboardingState.fromJson(response);
        _isLoading = false;
      });

      _scrollToBottom();
      await _hydratePrefsFromServerCar();
      await _autoAdvanceIfAlreadyKnown();
    } catch (e) {
      if (mounted) setState(() {
        _errorMessage = 'Ошибка: $e';
        _isLoading = false;
      });
    }
  }

  /// Ответить на вопрос (для demo/test2 — один шаг и завершение без API)
  Future<void> _answerQuestion(String answer) async {
    if (_onboardingState == null) return;

    final apiService = Provider.of<AuthProvider>(context, listen: false).apiService;
    final isDemoOrTest = apiService.token == 'demo_token' || apiService.token == 'test2_token';

    if (isDemoOrTest) {
      setState(() {
        _onboardingState = OnboardingState(
          carId: widget.carId,
          step: 1,
          collectedData: {'welcome': answer.trim().isEmpty ? 'ok' : answer.trim()},
          questions: _onboardingState!.questions,
          currentQuestion: 'Готово!',
          isComplete: true,
        );
        _isSending = false;
        _answerController.clear();
      });
      _scrollToBottom();
      await _saveCollectedDataLocally();
      Future.delayed(const Duration(milliseconds: 800), () {
        if (mounted) Navigator.of(context).pop(true);
      });
      return;
    }

    if (answer.trim().isEmpty) return;

    setState(() {
      _isSending = true;
      _errorMessage = null;
    });

    try {
      final response = await apiService.answerOnboardingQuestion(
        carId: widget.carId,
        questionId: _onboardingState!.step,
        answer: answer.trim(),
      );

      if (!mounted) return;
      setState(() {
        _onboardingState = OnboardingState.fromJson(response);
        _isSending = false;
        _answerController.clear();
      });

      _scrollToBottom();

      if (_onboardingState!.isComplete) {
        await _saveCollectedDataLocally();
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) Navigator.of(context).pop(true);
        });
      } else {
        await _autoAdvanceIfAlreadyKnown();
      }
    } catch (e) {
      if (mounted) setState(() {
        _errorMessage = 'Ошибка: $e';
        _isSending = false;
      });
    }
  }

  /// Сохранить собранные данные локально (SharedPreferences)
  Future<void> _saveCollectedDataLocally() async {
    if (widget.carId == null || _onboardingState == null) return;

    final prefs = await SharedPreferences.getInstance();
    final data = _onboardingState!.collectedData;

    final carKeyPrefix = 'car_${widget.carId}_';

    if (data['mileage'] != null) {
      final mileageStr = data['mileage'].toString();
      final mileage = int.tryParse(mileageStr);
      if (mileage != null) {
        await VirtualOdometerService.setManualBaseMileage(
          carId: widget.carId!,
          baseMileage: mileage,
        );
      }
    }

    if (data['brand'] != null) {
      await prefs.setString('${carKeyPrefix}brand', data['brand'].toString());
    }
    if (data['model'] != null) {
      await prefs.setString('${carKeyPrefix}model', data['model'].toString());
    }
    if (data['generation'] != null) {
      await prefs.setString('${carKeyPrefix}generation', data['generation'].toString());
    }
    if (data['year'] != null) {
      await prefs.setString('${carKeyPrefix}year', data['year'].toString());
    }
    if (data['vin'] != null) {
      await prefs.setString('${carKeyPrefix}vin', data['vin'].toString());
    }
    if (data['owner_name'] != null) {
      await prefs.setString(
        '$carKeyPrefix${AppConstants.ownerNameSuffix}',
        data['owner_name'].toString(),
      );
    }
  }

  /// Распознать VIN из фото
  Future<void> _recognizeVinFromPhoto() async {
    try {
      final hasPermission = await _ensureCameraPermission();
      if (!hasPermission) {
        if (mounted) {
          setState(() {
            _errorMessage = 'Нет доступа к камере. Разрешите доступ, чтобы сфотографировать документы.';
          });
        }
        return;
      }

      final XFile? image = await _imagePicker.pickImage(
        source: ImageSource.camera,
        imageQuality: 80,
      );

      if (image == null) return;

      setState(() {
        _isSending = true;
        _errorMessage = null;
      });

      // 1) Сначала пробуем локальный OCR (офлайн, быстро, Android+iOS).
      final local = await _recognizeDocsLocal(image.path);
      if (local.isNotEmpty) {
        if (mounted) {
          setState(() {
            _errorMessage = null;
            _isSending = false;
          });
        }
        await _showRecognizedDocsDialog(fields: local);
        return;
      }

      // 2) Фоллбек: серверный распознаватель VIN.
      final apiService = Provider.of<AuthProvider>(context, listen: false).apiService;
      final response = await apiService.recognizeVinFromPhoto(image.path);
      final vin = response['vin'] as String? ?? '';

      if (vin.isNotEmpty) {
        if (mounted) {
          setState(() {
            _answerController.text = vin;
            _errorMessage = null;
            _isSending = false;
          });
        }
      } else {
        setState(() {
          _errorMessage = 'Не удалось распознать данные с фото. Попробуйте еще раз или введите вручную.';
          _isSending = false;
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Ошибка распознавания: $e';
        _isSending = false;
      });
    }
  }

  /// Прокрутить вниз
  void _scrollToBottom() {
    Future.delayed(const Duration(milliseconds: 100), () {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  /// Отправить ответ
  void _sendAnswer() {
    final answer = _answerController.text.trim();
    if (answer.isNotEmpty) {
      _answerQuestion(answer);
    }
  }

  /// Пропустить onboarding и заполнить данные позже
  Future<void> _skipOnboarding() async {
    if (widget.carId != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('is_first_launch_${widget.carId}', false);
    }
    if (mounted) {
      Navigator.of(context).pop(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Знакомство с автомобилем'),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Выход',
            onPressed: () async {
              final confirmed = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Выход'),
                  content: const Text('Выйти из аккаунта?'),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(false),
                      child: const Text('Отмена'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(ctx).pop(true),
                      child: const Text('Выйти'),
                    ),
                  ],
                ),
              );
              if (confirmed != true || !context.mounted) return;
              await Provider.of<AuthProvider>(context, listen: false).logout();
              if (!context.mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                MaterialPageRoute(builder: (context) => const LoginScreen()),
                (route) => false,
              );
            },
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _onboardingState == null
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (_errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Text(
                            _errorMessage!,
                            style: TextStyle(color: Theme.of(context).colorScheme.primary),
                            textAlign: TextAlign.center,
                          ),
                        ),
                      ElevatedButton(
                        onPressed: _startOnboarding,
                        child: const Text('Начать заново'),
                      ),
                    ],
                  ),
                )
              : Column(
                  children: [
                    // История диалога + текущий вопрос (без дублирования)
                    Expanded(
                      child: ListView(
                        controller: _scrollController,
                        padding: const EdgeInsets.all(16.0),
                        children: [
                          ..._buildHistoryMessages(),
                          _buildMessage(
                            _onboardingState!.currentQuestion ?? 'Привет!',
                            isBot: true,
                          ),
                        ],
                      ),
                    ),

                    // Сообщение об ошибке
                    if (_errorMessage != null)
                      Container(
                        padding: const EdgeInsets.all(8.0),
                        color: Theme.of(context).colorScheme.primary.withOpacity(0.1),
                        child: Text(
                          _errorMessage!,
                          style: TextStyle(color: Theme.of(context).colorScheme.primary),
                          textAlign: TextAlign.center,
                        ),
                      ),

                    // Поле ввода
                    if (!_onboardingState!.isComplete)
                      Container(
                        padding: const EdgeInsets.all(8.0),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 4,
                              offset: const Offset(0, -2),
                            ),
                          ],
                        ),
                        child: Column(
                          children: [
                            // Кнопка для фотографирования документов (ПТС/СТС)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8.0),
                              child: OutlinedButton.icon(
                                onPressed: _isSending ? null : _recognizeVinFromPhoto,
                                icon: const Icon(Icons.camera_alt),
                                label: const Text('Сфотографировать документы (ПТС/СТС)'),
                              ),
                            ),

                            if (_firstMissingKey(_onboardingState!.collectedData) ==
                                'personality_type') ...[
                              // Выбор характера машины — строго из поддерживаемых вариантов (чтобы не было зацикливания).
                              Align(
                                alignment: Alignment.centerLeft,
                                child: Text(
                                  'Выберите характер',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: Theme.of(context).colorScheme.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: _personalityTypeLabels.entries.map((e) {
                                  return FilledButton.tonal(
                                    onPressed: _isSending ? null : () => _answerQuestion(e.key),
                                    child: Text(e.value),
                                  );
                                }).toList(),
                              ),
                            ] else ...[
                              // Поле ввода
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: _answerController,
                                      decoration: InputDecoration(
                                        hintText: 'Введите ответ...',
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(24),
                                        ),
                                        contentPadding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        ),
                                      ),
                                      enabled: !_isSending,
                                      onSubmitted: (_) => _sendAnswer(),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  IconButton(
                                    onPressed: _isSending ? null : _sendAnswer,
                                    icon: _isSending
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(strokeWidth: 2),
                                          )
                                        : const Icon(Icons.send),
                                    color: Theme.of(context).colorScheme.primary,
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 8),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: _isSending ? null : _skipOnboarding,
                                child: const Text('Заполню позже'),
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      // Onboarding завершен
                      Container(
                        padding: const EdgeInsets.all(16.0),
                        color: Colors.red.shade50,
                        child: Column(
                          children: [
                            Icon(Icons.check_circle, color: Colors.red.shade700, size: 48),
                            const SizedBox(height: 8),
                            Text(
                              _onboardingState!.currentQuestion ?? 'Спасибо! Теперь я знаю всё о себе.',
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 16),
                            ElevatedButton(
                              onPressed: () => Navigator.of(context).pop(true),
                              child: const Text('Начать использовать приложение'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
    );
  }

  /// Построить сообщение в чате
  Widget _buildMessage(String text, {required bool isBot}) {
    return Align(
      alignment: isBot ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4.0, horizontal: 8.0),
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
        decoration: BoxDecoration(
          color: isBot
              ? Colors.grey.shade200
              : Theme.of(context).colorScheme.primaryContainer,
          borderRadius: BorderRadius.circular(16.0),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isBot)
              Row(
                children: [
                  Icon(
                    Icons.directions_car,
                    size: 16,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    'Автомобиль',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            const SizedBox(height: 4),
            Text(
              text,
              style: TextStyle(
                fontSize: 16,
                color: isBot ? Colors.black87 : Colors.white,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Построить историю диалога (предыдущие вопросы и ответы)
  List<Widget> _buildHistoryMessages() {
    final List<Widget> items = [];
    final questions = _onboardingState?.questions ?? [];
    final collected = _onboardingState?.collectedData ?? const <String, dynamic>{};

    // Локальные сообщения (например, результат OCR) — до основного диалога.
    for (final m in _localHistoryMessages) {
      items.add(_buildMessage(m.text, isBot: m.isBot));
    }

    // Берём все вопросы, КРОМЕ последнего (текущего)
    final historyLength = questions.isNotEmpty ? questions.length - 1 : 0;

    for (var i = 0; i < historyLength; i++) {
      if (_hiddenQuestionSteps.contains(i)) continue;
      final question = questions[i];
      if (i == 0) {
        items.add(_buildMessage(question, isBot: true));
        continue;
      }
      final key = _questionKeyForStep(i - 1);
      if (key != null && _hiddenQuestionKeys.contains(key)) {
        continue;
      }
      final dynamic raw = key == null ? null : collected[key];
      final String? answer = raw == null ? null : raw.toString();

      items.add(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildMessage(question, isBot: true),
            if (answer != null && answer.isNotEmpty) _buildMessage(answer, isBot: false),
          ],
        ),
      );
    }

    return items;
  }
}
