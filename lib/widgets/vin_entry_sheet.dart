import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../providers/auth_provider.dart';
import '../services/api_service.dart';

/// Ввод VIN текстом или с камеры (как в онбординге).
Future<String?> showVinEntrySheet(BuildContext context, {int? carId}) async {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _VinEntrySheet(carId: carId),
  );
}

class _VinEntrySheet extends StatefulWidget {
  final int? carId;

  const _VinEntrySheet({this.carId});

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

  Future<bool> _ensureCameraAccess() async {
    final status = await Permission.camera.request();
    if (status.isGranted) return true;
    if (!mounted) return false;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Нужен доступ к камере. Разрешите в настройках телефона.'),
      ),
    );
    return false;
  }

  Future<void> _recognizePath(String path) async {
    final api = Provider.of<AuthProvider>(context, listen: false).apiService;
    final res = await api.recognizeVinFromPhoto(path);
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
        const SnackBar(content: Text('VIN на фото не распознан. Введите вручную.')),
      );
    }
  }

  Future<void> _scanVin({required ImageSource source}) async {
    if (source == ImageSource.camera) {
      final ok = await _ensureCameraAccess();
      if (!ok) return;
    }
    setState(() => _loading = true);
    try {
      final picker = ImagePicker();
      final image = await picker.pickImage(source: source, imageQuality: 85);
      if (image == null) return;
      await _recognizePath(image.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(ApiService.userMessage(e))),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'VIN автомобиля',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Укажите VIN (17 символов) — он нужен для расчёта ОСАГО. '
            'Можно ввести вручную, сфотографировать табличку или выбрать фото.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            decoration: const InputDecoration(
              labelText: 'VIN (17 символов)',
              border: OutlineInputBorder(),
            ),
            textCapitalization: TextCapitalization.characters,
            maxLength: 17,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _loading ? null : () => _scanVin(source: ImageSource.camera),
            icon: _loading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.photo_camera_outlined),
            label: const Text('Сфотографировать VIN'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _loading ? null : () => _scanVin(source: ImageSource.gallery),
            icon: const Icon(Icons.photo_outlined),
            label: const Text('Выбрать фото из галереи'),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saveAndClose,
            child: const Text('Сохранить VIN'),
          ),
        ],
      ),
    );
  }
}
