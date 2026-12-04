import 'car_documents_expiry.dart';
import 'car_documents_store.dart';

/// Hub / insights: единая точка для подсказок по документам (severity из [CarDocumentsExpiry]).
class CarDocumentsHintService {
  CarDocumentsHintService._();

  static Future<CarDocumentExpiryStatus?> loadStatus(int carId) async {
    if (carId <= 0) return null;
    final docs = await CarDocumentsStore.load(carId);
    return CarDocumentsExpiry.nearestStatus(docs);
  }

  static Future<String?> softHintText(int carId) async {
    if (carId <= 0) return null;
    final docs = await CarDocumentsStore.load(carId);
    return CarDocumentsExpiry.softHint(docs);
  }
}