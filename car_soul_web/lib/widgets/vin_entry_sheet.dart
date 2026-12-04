import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../session.dart';
import '../ui/hub_theme.dart';

/// Ввод VIN (17 символов); фото — `POST /onboarding/recognize-vin` (BROWSER_LIMIT без камеры).
Future<String?> showVinEntrySheet(
  BuildContext context, {
  int? carId,
}) async {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: HubTheme.panelOf(context),
    builder: (ctx) => _VinEntrySheet(carId: carId),
  );
}

class _VinEntrySheet extends StatefulWidget {
  const _VinEntrySheet({this.carId});

  final int? carId;

  @override
  State<_VinEntrySheet> createState() => _VinEntrySheetState();
}

class _VinEntrySheetState extends State<_VinEntrySheet> {
  final _controller = TextEditingController();
  bool _loading = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _saveAndClose() async {
    final vin = _controller.text.trim().toUpperCase();
    if (vin.length != 17) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('VIN должен содержать 17 символов')),
      );
      return;
    }
    if (widget.carId != null) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('car_${widget.carId}_vin', vin);
    }
    if (!mounted) return;
    Navigator.pop(context, vin);
  }

  Future<void> _pickPhoto() async {
    setState(() => _loading = true);
    final api = context.read<Session>().api;
    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (!mounted) return;
      final res = await api.recognizeVinFromBytes(
        bytes,
        filename: image.name,
      );
      final vin = (res['vin'] as String? ?? '').trim().toUpperCase();
      if (vin.length == 17) {
        _controller.text = vin;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('VIN распознан')),
          );
        }
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('VIN на фото не распознан. Введите вручную.'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Распознавание недоступно: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'VIN автомобиля',
            style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18),
          ),
          const SizedBox(height: 8),
          Text(
            '17 латинских букв и цифр. Можно загрузить фото таблички.',
            style: TextStyle(color: HubTheme.mutedTextOf(context), fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            maxLength: 17,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp(r'[A-Za-z0-9]')),
            ],
            decoration: const InputDecoration(
              labelText: 'VIN',
              counterText: '',
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() {}),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _loading ? null : _pickPhoto,
            icon: _loading
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.photo_outlined),
            label: const Text('Выбрать фото VIN'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saveAndClose,
            style: FilledButton.styleFrom(backgroundColor: HubTheme.primary),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
  }
}