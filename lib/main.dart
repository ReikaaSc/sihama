import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/supabase_config.dart';
import 'core/security/supabase_secure_session_storage.dart';

/// Menyiapkan layanan Supabase lalu menjalankan widget akar aplikasi.
/// Fungsi top-level ini adalah bootstrap, bukan penerapan konsep OOP.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    publishableKey: SupabaseConfig.publishableKey,
    authOptions: FlutterAuthClientOptions(
      localStorage: SupabaseSecureSessionStorage(
        supabaseUrl: SupabaseConfig.url,
      ),
      pkceAsyncStorage: SupabaseSecurePkceStorage(),
    ),
  );
  runApp(const SihamaApp());
}
