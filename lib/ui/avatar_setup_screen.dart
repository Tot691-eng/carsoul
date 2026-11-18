import 'dart:io';



import 'package:flutter/material.dart';

import 'package:image_picker/image_picker.dart';



import '../models/car.dart';

import '../services/avatar_generation_service.dart';

import '../services/avatar_manager.dart';



/// Экран создания / перегенерации мультяшного аватара машины.

class AvatarSetupScreen extends StatefulWidget {

  const AvatarSetupScreen({super.key, required this.car});



  final Car car;



  @override

  State<AvatarSetupScreen> createState() => _AvatarSetupScreenState();

}



class _AvatarSetupScreenState extends State<AvatarSetupScreen> {

  final _picker = ImagePicker();

  bool _generating = false;

  bool _saving = false;

  String? _previewMood;

  Map<String, File>? _previewFiles;

  String? _error;



  @override

  void initState() {

    super.initState();

    _loadExistingPreview();

  }



  Future<void> _loadExistingPreview() async {

    final calm = await AvatarManager.getMoodAvatarPath(widget.car.id, 'calm');

    if (!mounted || calm == null) return;

    setState(() {

      _previewMood = 'calm';

      _previewFiles = {'calm': File(calm)};

    });

  }



  Future<void> _generate({

    File? imageFile,

    bool preferWebReference = false,

  }) async {

    setState(() {

      _error = null;

      _generating = true;

    });

    try {

      final files = await AvatarGenerationService.generateMoodAvatars(

        carId: widget.car.id,

        car: widget.car,

        imageFile: imageFile,

        preferWebReference: preferWebReference,

      );

      if (!mounted) return;

      setState(() {

        _previewFiles = files;

        _previewMood = 'calm';

        _generating = false;

      });

    } catch (e) {
      if (!mounted) return;
      setState(() {
        _generating = false;
        final detail = e.toString().replaceFirst('Bad state: ', '');
        _error = preferWebReference
            ? 'Интернет: $detail'
            : 'Фото: $detail';
      });
    }

  }



  Future<void> _pickAndGenerate(ImageSource source) async {

    final xfile = await _picker.pickImage(

      source: source,

      maxWidth: 1600,

      maxHeight: 1600,

      imageQuality: 92,

    );

    if (xfile == null) return;

    await _generate(imageFile: File(xfile.path));

  }



  Future<void> _save() async {

    final files = _previewFiles;

    if (files == null || files.isEmpty) return;

    setState(() => _saving = true);

    try {

      for (final e in files.entries) {

        await AvatarManager.saveMoodAvatarPath(

          widget.car.id,

          e.key,

          e.value.path,

        );

      }

      await AvatarManager.markGenerated(widget.car.id);

      AvatarManager.evictCache(widget.car.id);

      if (!mounted) return;

      Navigator.of(context).pop(true);

    } catch (e) {

      if (!mounted) return;

      setState(() {

        _saving = false;

        _error = 'Ошибка сохранения: $e';

      });

    }

  }



  Future<void> _deleteAvatar() async {

    await AvatarManager.clearAvatar(widget.car.id);

    AvatarManager.evictCache(widget.car.id);

    if (!mounted) return;

    setState(() {

      _previewFiles = null;

      _previewMood = null;

    });

    ScaffoldMessenger.of(context).showSnackBar(

      const SnackBar(content: Text('Мультяшный аватар удалён')),

    );

  }



  Future<void> _showSourceSheet() async {

    await showModalBottomSheet<void>(

      context: context,

      showDragHandle: true,

      builder: (ctx) => SafeArea(

        child: Column(

          mainAxisSize: MainAxisSize.min,

          children: [

            ListTile(

              leading: const Icon(Icons.photo_camera_outlined),

              title: const Text('Сфотографировать машину'),

              onTap: () {

                Navigator.pop(ctx);

                _pickAndGenerate(ImageSource.camera);

              },

            ),

            ListTile(

              leading: const Icon(Icons.photo_library_outlined),

              title: const Text('Выбрать из галереи'),

              onTap: () {

                Navigator.pop(ctx);

                _pickAndGenerate(ImageSource.gallery);

              },

            ),

            ListTile(

              leading: const Icon(Icons.travel_explore_outlined),

              title: const Text('По модели из интернета'),

              subtitle: Text(

                '${widget.car.brand} ${widget.car.model}'.trim(),

              ),

              onTap: () {

                Navigator.pop(ctx);

                _generate(preferWebReference: true);

              },

            ),

          ],

        ),

      ),

    );

  }



  @override

  Widget build(BuildContext context) {

    final theme = Theme.of(context);

    final mood = _previewMood;

    String? previewPath;

    if (mood != null && _previewFiles != null) {

      previewPath = _previewFiles![mood]?.path;

    }

    final carName = widget.car.nickname.trim().isNotEmpty

        ? widget.car.nickname.trim()

        : widget.car.getDisplayName();



    return Scaffold(

      appBar: AppBar(

        title: const Text('Аватар машины'),

        actions: [

          if (_previewFiles != null)

            IconButton(

              tooltip: 'Удалить аватар',

              onPressed: _generating || _saving ? null : _deleteAvatar,

              icon: const Icon(Icons.delete_outline),

            ),

        ],

      ),

      body: ListView(

        padding: const EdgeInsets.all(20),

        children: [

          Text(

            'Создайте мультяшный аватар для $carName в стиле «Тачки». '
            'Берётся фото вашей модели (своё или из Wikipedia) — силуэт машины '
            'остаётся вашим, поверх рисуются глаза и выражение настроения.',

            style: theme.textTheme.bodyMedium,

          ),

          const SizedBox(height: 20),

          AspectRatio(

            aspectRatio: 1,

            child: DecoratedBox(

              decoration: BoxDecoration(

                color: theme.colorScheme.surfaceContainerHighest,

                borderRadius: BorderRadius.circular(16),

                border: Border.all(

                  color: theme.colorScheme.outline.withOpacity(0.25),

                ),

              ),

              child: ClipRRect(

                borderRadius: BorderRadius.circular(16),

                child: _generating

                    ? const Center(

                        child: Column(

                          mainAxisSize: MainAxisSize.min,

                          children: [

                            CircularProgressIndicator(),

                            SizedBox(height: 12),

                            Text('Генерация аватара…'),

                          ],

                        ),

                      )

                    : previewPath != null

                        ? Image.file(

                            File(previewPath),

                            fit: BoxFit.contain,

                            gaplessPlayback: true,

                          )

                        : Center(

                            child: Icon(

                              Icons.directions_car_outlined,

                              size: 72,

                              color: theme.colorScheme.primary.withOpacity(0.55),

                            ),

                          ),

              ),

            ),

          ),

          if (_previewFiles != null && _previewFiles!.length > 1) ...[

            const SizedBox(height: 12),

            SingleChildScrollView(

              scrollDirection: Axis.horizontal,

              child: Row(

                children: AvatarManager.moodKeys.map((mood) {

                  final selected = _previewMood == mood;

                  return Padding(

                    padding: const EdgeInsets.only(right: 8),

                    child: ChoiceChip(

                      label: Text(_moodLabel(mood)),

                      selected: selected,

                      onSelected: (_) => setState(() => _previewMood = mood),

                    ),

                  );

                }).toList(),

              ),

            ),

          ],

          if (_error != null) ...[

            const SizedBox(height: 12),

            Text(

              _error!,

              style: TextStyle(color: theme.colorScheme.error),

            ),

          ],

          const SizedBox(height: 20),

          FilledButton.icon(

            onPressed: _generating || _saving ? null : _showSourceSheet,

            icon: const Icon(Icons.auto_awesome),

            label: Text(

              _previewFiles == null ? 'Создать аватар' : 'Пересоздать аватар',

            ),

          ),

          if (_previewFiles == null) ...[

            const SizedBox(height: 10),

            OutlinedButton.icon(

              onPressed: _generating || _saving

                  ? null

                  : () => _generate(preferWebReference: true),

              icon: const Icon(Icons.travel_explore_outlined),

              label: const Text('По модели из интернета'),

            ),

          ],

          if (_previewFiles != null) ...[

            const SizedBox(height: 10),

            FilledButton(

              onPressed: _generating || _saving ? null : _save,

              child: _saving

                  ? const SizedBox(

                      width: 22,

                      height: 22,

                      child: CircularProgressIndicator(strokeWidth: 2),

                    )

                  : const Text('Сохранить'),

            ),

          ],

        ],

      ),

    );

  }



  String _moodLabel(String mood) {

    return switch (mood) {

      'joyful' => 'Радость',

      'calm' => 'Спокойствие',

      'tired' => 'Усталость',

      'alert' => 'Тревога',

      'sleepy' => 'Сон',

      _ => mood,

    };

  }

}


