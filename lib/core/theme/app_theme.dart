import 'package:material_ui/material_ui.dart';

/// Menyediakan tema terang aplikasi yang dipasang oleh widget root SIHAMA.
/// Tema ini menjadi nilai default bagi widget yang membaca Theme/ColorScheme.
/// OOP: konfigurasi statis; bukan model domain atau penerapan konsep OOP.
abstract final class AppTheme {
  static final ThemeData light = ThemeData(
    // Aktifkan komponen dan gaya bawaan Material 3.
    useMaterial3: true,
    // Bangun ColorScheme semantik (mis. primary, secondary, dan surface)
    // dari seed hijau #25833E; hanya widget yang memakai ColorScheme ikut.
    // Warna yang ditulis langsung di widget atau token palet SIHAMA terpisah.
    colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF25833E)),
    // Latar default Scaffold (#F3F7F4) jika halaman tidak memberi warna sendiri.
    // Mengubahnya tidak menimpa backgroundColor yang diatur eksplisit di halaman.
    scaffoldBackgroundColor: const Color(0xFFF3F7F4),
  );
}
