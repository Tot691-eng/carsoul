import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/car.dart';
import 'avatar_manager.dart';
import 'cartoon_avatar_builder.dart';

/// Создание мультяшного аватара из PNG-иллюстраций + цвет машины.
class AvatarGenerationService {
  AvatarGenerationService._();

  static Future<Map<String, File>> generateMoodAvatars({
    required int carId,
    required Car car,
    File? imageFile,
    bool preferWebReference = false,
  }) {
    return CartoonAvatarBuilder.buildForCar(
      carId: carId,
      car: car,
      imageFile: imageFile,
      preferWebReference: preferWebReference,
    );
  }

  static Future<File?> generateAvatar({
    required int carId,
    required Car car,
    File? imageFile,
    bool preferWebReference = false,
  }) async {
    final map = await generateMoodAvatars(
      carId: carId,
      car: car,
      imageFile: imageFile,
      preferWebReference: preferWebReference,
    );
    return map['calm'];
  }
}
