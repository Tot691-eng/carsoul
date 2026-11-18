import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';
import '../services/car_speech_personality.dart';
import '../services/car_speech_service.dart';
import '../services/car_voice_wave.dart';
import '../services/car_voice_choice.dart';
import '../services/continuous_call_ear.dart';
import '../utils/constants.dart';

/// Компактный выбор голоса. Списки скрыты, пока владелец не нажмёт «Изменить голос».
class VoiceSettingsCard extends StatefulWidget {
  const VoiceSettingsCard({super.key});

  @override
  State<VoiceSettingsCard> createState() => _VoiceSettingsCardState();
}

class _VoiceSettingsCardState extends State<VoiceSettingsCard> {
  static const _sampleFemale =
      'Привет, я твой автомобиль и готова к поездке.';
  static const _sampleMale =
      'Привет, я твой автомобиль и готов к поездке.';
  static const _sampleNeutral =
      'Привет, я твой автомобиль и говорю этим голосом.';

  final CarSpeechService _speech = CarSpeechService();
  String _id = 'phone';
  String _genderRaw = '';
  int _carId = 0;
  bool _ready = false;
  bool _open = false;
  bool _playing = false;
  String? _previewId;
  int _previewGen = 0;
  bool _moodAdapt = true;
  bool? _sileroReady;
  String? _gapNotice;
  VoiceEngineKind _browse = VoiceEngineKind.device;
  List<CarVoiceOption> _deviceVoices = const [];
  int _loadGen = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route?.isCurrent == true) {
      unawaited(_load(keepOpen: _open));
    }
  }

  Future<void> _load({bool keepOpen = false}) async {
    final gen = ++_loadGen;
    final prefs = await SharedPreferences.getInstance();
    final carId = prefs.getInt(AppConstants.selectedCarIdKey) ?? 0;
    final gender = (prefs.getString('car_${carId}_car_gender') ?? '').trim();
    final deviceVoices = await _speech.deviceVoiceOptions();
    final aligned = await CarVoiceChoice.alignStoredVoice(
      carId: carId,
      genderRaw: gender,
      deviceVoices: deviceVoices,
    );
    var sileroReady = _sileroReady ?? false;
    if (mounted && _sileroReady == null) {
      try {
        final data = await context.read<AuthProvider>().apiService.get('/ai/voices');
        final voices = data['voices'];
        sileroReady = voices is List &&
            voices.any((item) => item is Map && item['engine'] == 'silero');
      } catch (_) {
        sileroReady = false;
      }
    }
    if (!mounted || gen != _loadGen) return;
    if (_ready &&
        keepOpen &&
        _carId == carId &&
        _genderRaw == gender &&
        _id == aligned.voiceId &&
        _deviceVoices.length == deviceVoices.length) {
      return;
    }
    setState(() {
      _carId = carId;
      _genderRaw = gender;
      _deviceVoices = deviceVoices;
      _id = aligned.voiceId;
      _gapNotice = aligned.gap ? aligned.notice : null;
      _browse = CarVoiceChoice.engineOf(aligned.voiceId);
      _sileroReady = sileroReady;
      _moodAdapt = prefs.getBool(CarSpeechPersonality.moodAdaptPrefKey) ?? true;
      _ready = true;
      if (!keepOpen) _open = false;
    });
  }

  String? get _persona => CarVoiceChoice.explicitPersona(_genderRaw);

  Future<void> _select(String id) async {
    _previewGen++;
    CarSpeechService.suppressNonPreview = false;
    CarVoiceWave.instance.idle();
    await _speech.stop();
    if (!mounted) return;
    setState(() {
      _id = id;
      _gapNotice = null;
      _open = false;
      _playing = false;
      _previewId = null;
    });
    await CarVoiceChoice.save(id, carId: _carId, persona: _persona);
  }

  Future<String> _sampleText(String id) async {
    final persona = _persona;
    final timbre = CarVoiceChoice.timbreOf(id);
    if (timbre == 'male' || persona == 'male') return _sampleMale;
    if (timbre == 'female' || persona == 'female') return _sampleFemale;
    return _sampleNeutral;
  }

  Future<void> _preview(String id) async {
    final gen = ++_previewGen;
    CarSpeechService.suppressNonPreview = true;
    final stopOnly = _playing && _previewId == id;
    final ear = ContinuousCallEar.instance;
    final pauseEar = ear.isRunning;
    if (pauseEar) await ear.pause();
    await _speech.stop();
    if (stopOnly) {
      if (!mounted || gen != _previewGen) return;
      setState(() {
        _playing = false;
        _previewId = null;
      });
      if (pauseEar) await ear.resume();
      if (!mounted || gen != _previewGen) return;
      CarSpeechService.suppressNonPreview = false;
      CarVoiceWave.instance.idle();
      return;
    }
    if (!mounted || gen != _previewGen) return;
    final api = context.read<AuthProvider>().apiService;
    setState(() {
      _playing = true;
      _previewId = id;
    });
    final persona = _persona;
    final carFemale = persona == null ? _genderRaw != 'male' : persona != 'male';
    var ok = false;
    try {
      ok = await _speech.speak(
        await _sampleText(id),
        api: api,
        female: carFemale,
        carId: _carId,
        voiceId: id,
        allowDeviceFallback: false,
        preview: true,
      );
    } catch (_) {
      ok = false;
    }
    if (!mounted || gen != _previewGen) return;
    setState(() {
      _playing = false;
      _previewId = null;
    });
    if (pauseEar) await ear.resume();
    if (!mounted || gen != _previewGen) return;
    CarSpeechService.suppressNonPreview = false;
    CarVoiceWave.instance.idle();
    if (ok) return;
    final silero = CarVoiceChoice.engineOf(id) == VoiceEngineKind.silero;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          silero
              ? 'Голос CarSoul на сервере ещё не включён. Голос телефона при этом остаётся доступен.'
              : 'Не удалось прослушать этот голос телефона.',
        ),
      ),
    );
  }

  @override
  void dispose() {
    _previewGen++;
    CarSpeechService.suppressNonPreview = false;
    final speech = _speech;
    unawaited(speech.stop().whenComplete(speech.dispose));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final title = CarVoiceChoice.titleOf(_id, _deviceVoices);
    final source = CarVoiceChoice.sourceLabel(_id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              leading: Icon(Icons.record_voice_over_outlined, color: cs.primary),
              title: const Text('Голос моего автомобиля'),
              subtitle: Text(
                _gapNotice ?? '$source · $title',
                maxLines: 3,
              ),
              trailing: TextButton(
                onPressed: _ready
                    ? () => setState(() {
                          _open = !_open;
                          _browse = CarVoiceChoice.engineOf(_id);
                        })
                    : null,
                child: Text(_open ? 'Свернуть' : 'Изменить голос'),
              ),
            ),
            if (!_ready) const LinearProgressIndicator(),
            if (_ready) _mannerTile(),
            if (_open) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                child: Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('Голос телефона'),
                      selected: _browse == VoiceEngineKind.device,
                      onSelected: (_) =>
                          setState(() => _browse = VoiceEngineKind.device),
                    ),
                    ChoiceChip(
                      label: const Text('Голос CarSoul'),
                      selected: _browse == VoiceEngineKind.silero,
                      onSelected: (_) =>
                          setState(() => _browse = VoiceEngineKind.silero),
                    ),
                  ],
                ),
              ),
              if (_browse == VoiceEngineKind.silero && _sileroReady == false)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Text(
                    'Серверные голоса пока не запущены. Их можно выбрать, '
                    'но прослушивание скажет об этом прямо и не подменит голос телефона.',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ),
              ..._sections(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _mannerTile() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 12),
          title: const Text('Манера речи автомобиля'),
          subtitle: Text(
            _moodAdapt
                ? 'Стандарт CarSoul. Характер остаётся своим, настроение меняет подачу.'
                : 'Характер остаётся своим. Настроение на голос сейчас не влияет.',
          ),
          value: _moodAdapt,
          onChanged: (value) async {
            setState(() => _moodAdapt = value);
            final prefs = await SharedPreferences.getInstance();
            await prefs.setBool(CarSpeechPersonality.moodAdaptPrefKey, value);
          },
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () async {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool(CarSpeechPersonality.moodAdaptPrefKey, true);
              if (!mounted) return;
              setState(() => _moodAdapt = true);
            },
            child: const Text('Вернуть стандартные параметры'),
          ),
        ),
      ],
    );
  }

  List<Widget> _sections() {
    final persona = _persona;
    final active = _voicesForBrowse(persona);
    final oppositePersona = persona == 'male'
        ? 'female'
        : persona == 'female'
            ? 'male'
            : null;
    final opposite = oppositePersona == null
        ? const <CarVoiceOption>[]
        : CarVoiceChoice.voicesFor(
            persona: oppositePersona,
            engine: _browse,
            deviceVoices: _deviceVoices,
          );
    return [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Text('Доступные голоса', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      if (active.isEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            CarVoiceChoice.gapNotice(
              engine: _browse,
              persona: persona ?? 'female',
            ),
            style: const TextStyle(fontSize: 13),
          ),
        ),
      for (final option in active) _tile(option, enabled: true),
      if (opposite.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            oppositePersona == 'male' ? 'Мужские голоса' : 'Женские голоса',
            style: const TextStyle(fontWeight: FontWeight.w600, color: Colors.grey),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 2, 16, 4),
          child: Text(
            oppositePersona == 'male'
                ? 'Станут доступны при выборе мужского пола автомобиля.'
                : 'Станут доступны при выборе женского пола автомобиля.',
            style: const TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
        for (final option in opposite) _tile(option, enabled: false),
      ],
    ];
  }

  List<CarVoiceOption> _voicesForBrowse(String? persona) {
    if (persona == null) {
      if (_browse == VoiceEngineKind.silero) {
        return CarVoiceChoice.sileroOptions;
      }
      return [
        ...CarVoiceChoice.phonePresets,
        ..._deviceVoices,
      ];
    }
    final matched = CarVoiceChoice.voicesFor(
      persona: persona,
      engine: _browse,
      deviceVoices: _deviceVoices,
    );
    if (_browse == VoiceEngineKind.silero) return matched;
    final unknown = [
      for (final option in _deviceVoices)
        if (CarVoiceChoice.timbreOf(option.id) == null) option,
    ];
    return [...matched, ...unknown];
  }

  Widget _tile(CarVoiceOption option, {required bool enabled}) {
    final selected = enabled && option.id == _id;
    final tile = ListTile(
      dense: true,
      enabled: enabled,
      selected: selected,
      title: Text(option.title),
      subtitle: Text(option.subtitle),
      onTap: !enabled ? null : () => unawaited(_select(option.id)),
      leading: Icon(
        selected ? Icons.check_circle : Icons.circle_outlined,
        color: enabled ? null : Colors.grey,
      ),
      trailing: enabled
          ? IconButton(
              tooltip: _playing && _previewId == option.id
                  ? 'Остановить'
                  : 'Прослушать',
              onPressed: _ready ? () => unawaited(_preview(option.id)) : null,
              icon: Icon(
                _playing && _previewId == option.id
                    ? Icons.stop_rounded
                    : Icons.play_arrow_rounded,
              ),
            )
          : const Icon(Icons.volume_off_outlined, color: Colors.grey),
    );
    if (enabled) return tile;
    return Opacity(opacity: 0.45, child: tile);
  }
}
