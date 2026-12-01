import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Kontrak abstrak penyimpanan key-value yang dipakai oleh adaptor Supabase.
/// OOP: abstraksi memisahkan kebutuhan penyimpanan dari implementasinya.
abstract interface class SecureKeyValueStorage {
  /// Membaca nilai untuk [key], atau `null` bila tidak ditemukan.
  Future<String?> read(String key);

  /// Memeriksa keberadaan [key] tanpa membaca nilainya.
  Future<bool> containsKey(String key);

  /// Menyimpan [value] secara aman pada [key].
  Future<void> write(String key, String value);

  /// Menghapus nilai pada [key].
  Future<void> delete(String key);
}

/// Adaptor konkret ke [FlutterSecureStorage] untuk memenuhi kontrak key-value.
/// OOP: implementasi abstraksi, enkapsulasi plugin, dan komposisi.
class FlutterSecureKeyValueStorage implements SecureKeyValueStorage {
  FlutterSecureKeyValueStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  /// Membaca nilai rahasia dari penyimpanan perangkat.
  @override
  Future<String?> read(String key) => _storage.read(key: key);

  /// Memeriksa apakah nilai tersimpan.
  @override
  Future<bool> containsKey(String key) => _storage.containsKey(key: key);

  /// Menulis nilai ke penyimpanan perangkat.
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  /// Menghapus nilai dari penyimpanan perangkat.
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Menyediakan penyimpanan sesi Supabase yang terenkripsi dan kompatibel migrasi.
/// OOP: pewarisan dari [LocalStorage] serta komposisi adaptor key-value.
class SupabaseSecureSessionStorage extends LocalStorage {
  SupabaseSecureSessionStorage({
    required String supabaseUrl,
    SecureKeyValueStorage? storage,
  }) : _sessionKey = _sessionKeyFor(supabaseUrl),
       _storage = storage ?? FlutterSecureKeyValueStorage();

  final String _sessionKey;
  final SecureKeyValueStorage _storage;

  /// Memindahkan sesi lama dari preferensi biasa saat inisialisasi.
  @override
  Future<void> initialize() async {
    await _readAndMigrateLegacy(_sessionKey, _storage);
  }

  /// Memeriksa apakah token sesi tersimpan secara aman.
  @override
  Future<bool> hasAccessToken() => _storage.containsKey(_sessionKey);

  /// Membaca token sesi.
  @override
  Future<String?> accessToken() => _storage.read(_sessionKey);

  /// Menyimpan representasi sesi ke penyimpanan aman.
  @override
  Future<void> persistSession(String persistSessionString) =>
      _storage.write(_sessionKey, persistSessionString);

  /// Menghapus sesi dari penyimpanan lama maupun penyimpanan aman.
  @override
  Future<void> removePersistedSession() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(_sessionKey);
    await _storage.delete(_sessionKey);
  }

  /// Membentuk key sesi berdasarkan referensi proyek pada URL Supabase.
  static String _sessionKeyFor(String supabaseUrl) {
    final uri = Uri.tryParse(supabaseUrl);
    final projectRef = uri?.host.split('.').first;
    if (projectRef == null || projectRef.isEmpty) {
      throw ArgumentError.value(supabaseUrl, 'supabaseUrl', 'Invalid URL');
    }
    return 'sb-$projectRef-auth-token';
  }
}

/// Adaptor penyimpanan aman untuk token PKCE Supabase.
/// OOP: pewarisan dari [GotrueAsyncStorage] dan komposisi penyimpanan key-value.
class SupabaseSecurePkceStorage extends GotrueAsyncStorage {
  SupabaseSecurePkceStorage({SecureKeyValueStorage? storage})
    : _storage = storage ?? FlutterSecureKeyValueStorage();

  final SecureKeyValueStorage _storage;

  /// Membaca token PKCE sekaligus memigrasikan nilai lama bila diperlukan.
  @override
  Future<String?> getItem({required String key}) =>
      _readAndMigrateLegacy(key, _storage);

  /// Menghapus token PKCE dari preferensi lama dan penyimpanan aman.
  @override
  Future<void> removeItem({required String key}) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
    await _storage.delete(key);
  }

  /// Menulis token ke penyimpanan aman lalu menghapus salinan lama.
  @override
  Future<void> setItem({required String key, required String value}) async {
    await _storage.write(key, value);
    final preferences = await SharedPreferences.getInstance();
    await preferences.remove(key);
  }
}

/// Membaca nilai lama, menyalinnya ke penyimpanan aman, lalu menghapus salinan lama.
/// Fungsi top-level ini adalah helper prosedural, bukan metode OOP.
Future<String?> _readAndMigrateLegacy(
  String key,
  SecureKeyValueStorage storage,
) async {
  final preferences = await SharedPreferences.getInstance();
  final legacyValue = preferences.getString(key);
  final secureValue = await storage.read(key);
  if (legacyValue != null) {
    // Jangan menimpa nilai aman yang mungkin sudah lebih baru dengan nilai lama.
    if (secureValue == null) {
      await storage.write(key, legacyValue);
    }
    await preferences.remove(key);
  }
  return secureValue ?? legacyValue;
}
