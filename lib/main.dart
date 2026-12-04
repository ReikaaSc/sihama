import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/supabase_config.dart';
import 'core/security/supabase_secure_session_storage.dart';

/// Menyiapkan layanan Supabase lalu menjalankan widget akar aplikasi.
/// Fungsi top-level ini adalah bootstrap, bukan penerapan konsep OOP.
Future<void> main() async {
  // Siapkan Flutter sebelum memanggil plugin Supabase yang berjalan secara async.
  WidgetsFlutterBinding.ensureInitialized();
  // Hubungkan klien ke project Supabase menggunakan URL dan publishable key aplikasi.
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
    authOptions: FlutterAuthClientOptions(
      // Simpan sesi login lokal dengan penyimpanan aman agar dapat dipulihkan.
      localStorage: SupabaseSecureSessionStorage(
        supabaseUrl: SupabaseConfig.url,
      ),
      // Simpan verifier PKCE yang diperlukan untuk menyelesaikan alur autentikasi.
      pkceAsyncStorage: SupabaseSecurePkceStorage(),
    ),
  );
  // Jalankan aplikasi setelah layanan Supabase siap digunakan.
  runApp(const SihamaApp());
}
