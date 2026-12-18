import 'package:hive/hive.dart';

/// Local presentation choices. Keys include the library id so one series
/// never changes playback, navigation or typography for the next one.
class ReadingProfile {
  const ReadingProfile(this.scope);
  factory ReadingProfile.series(String medium, int? id) =>
      ReadingProfile('$medium.${id ?? 'default'}');

  final String scope;
  static Box<dynamic>? _storage;
  static bool get available => _storage?.isOpen == true;
  static Future<void> initialize() async {
    try {
      _storage = await Hive.openBox<dynamic>('reading_profiles_v1');
    } catch (_) {
      // Corrupt or read-only preferences must not prevent opening the library.
      _storage = null;
    }
  }

  T get<T>(String key, T fallback) {
    if (_storage?.isOpen != true) return fallback;
    final raw = _storage?.get('$scope.$key');
    return raw is T ? raw : fallback;
  }

  Future<void> set(String key, Object? value) async {
    if (value == null) {
      await _storage?.delete('$scope.$key');
    } else {
      await _storage?.put('$scope.$key', value);
    }
  }
}
