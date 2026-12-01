import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sihama/core/security/supabase_secure_session_storage.dart';

// Titik masuk pengujian mandiri; fungsi ini bukan bagian model OOP aplikasi.
void main() {
  const sessionKey = 'sb-project-ref-auth-token';
  const projectUrl = 'https://project-ref.supabase.co';

  // Persiapan global binding agar SharedPreferences dapat digunakan pada pengujian.
  TestWidgetsFlutterBinding.ensureInitialized();

  // Pengujian mandiri/non-OOP: migrates a persisted session into secure storage.
  test('migrates a persisted session into secure storage', () async {
    // Persiapan: menyiapkan nilai SharedPreferences dan penyimpanan uji.
    SharedPreferences.setMockInitialValues({sessionKey: 'legacy-session'});
    final secureStorage = _MemorySecureStorage();
    final storage = SupabaseSecureSessionStorage(
      supabaseUrl: projectUrl,
      storage: secureStorage,
    );

    // Aksi: menjalankan migrasi atau operasi penyimpanan.
    await storage.initialize();

    final preferences = await SharedPreferences.getInstance();
    // Aserti: memvalidasi hasil migrasi atau pemindahan data.
    expect(await storage.accessToken(), 'legacy-session');
    expect(await storage.hasAccessToken(), isTrue);
    expect(preferences.getString(sessionKey), isNull);
  });

  // Pengujian mandiri/non-OOP: keeps secure session when migrating and removes legacy copy.
  test('keeps secure session when migrating and removes legacy copy', () async {
    // Persiapan: menyiapkan nilai SharedPreferences dan penyimpanan uji.
    SharedPreferences.setMockInitialValues({sessionKey: 'legacy-session'});
    final secureStorage = _MemorySecureStorage()
      ..values[sessionKey] = 'secure-session';
    final storage = SupabaseSecureSessionStorage(
      supabaseUrl: projectUrl,
      storage: secureStorage,
    );

    // Aksi: menjalankan migrasi atau operasi penyimpanan.
    await storage.initialize();

    final preferences = await SharedPreferences.getInstance();
    // Aserti: memvalidasi hasil migrasi atau pemindahan data.
    expect(await storage.accessToken(), 'secure-session');
    expect(preferences.getString(sessionKey), isNull);
  });

  // Pengujian mandiri/non-OOP: persists and removes sessions from secure storage.
  test('persists and removes sessions from secure storage', () async {
    // Persiapan: menyiapkan nilai SharedPreferences dan penyimpanan uji.
    SharedPreferences.setMockInitialValues({});
    final secureStorage = _MemorySecureStorage();
    final storage = SupabaseSecureSessionStorage(
      supabaseUrl: projectUrl,
      storage: secureStorage,
    );

    // Aksi: menjalankan migrasi atau operasi penyimpanan.
    await storage.persistSession('new-session');
    // Aserti: memvalidasi hasil migrasi atau pemindahan data.
    expect(await storage.accessToken(), 'new-session');
    expect(await storage.hasAccessToken(), isTrue);

    await storage.removePersistedSession();
    expect(await storage.accessToken(), isNull);
    expect(await storage.hasAccessToken(), isFalse);
  });

  // Pengujian mandiri/non-OOP: migrates PKCE verifiers into secure storage.
  test('migrates PKCE verifiers into secure storage', () async {
    // Persiapan: menyiapkan nilai SharedPreferences dan penyimpanan uji.
    const verifierKey = 'supabase-auth-code-verifier';
    SharedPreferences.setMockInitialValues({verifierKey: 'legacy-verifier'});
    final secureStorage = _MemorySecureStorage();
    final storage = SupabaseSecurePkceStorage(storage: secureStorage);

    // Aserti: memvalidasi hasil migrasi atau pemindahan data.
    expect(await storage.getItem(key: verifierKey), 'legacy-verifier');

    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getString(verifierKey), isNull);
    expect(secureStorage.values[verifierKey], 'legacy-verifier');
  });
}

// Fake berorientasi objek: implementasi in-memory dari SecureKeyValueStorage untuk menunjukkan abstraksi dan polimorfisme.
class _MemorySecureStorage implements SecureKeyValueStorage {
  // Penyimpanan pasangan kunci-nilai dalam memori untuk skenario uji.
  final Map<String, String> values = {};

  // Implementasi fake untuk membaca nilai berdasarkan kunci.
  @override
  Future<String?> read(String key) async => values[key];

  // Implementasi fake untuk mengecek keberadaan kunci.
  @override
  Future<bool> containsKey(String key) async => values.containsKey(key);

  // Implementasi fake untuk menulis pasangan kunci-nilai.
  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  // Implementasi fake untuk menghapus nilai berdasarkan kunci.
  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}
