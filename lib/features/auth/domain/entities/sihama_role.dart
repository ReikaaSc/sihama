/// The role associated with a SIHAMA account.
/// OOP: enum merangkum himpunan peran dan perilaku pemetaan terkait.
enum SihamaRole {
  pelapor('Pelapor', 'budi@sihama.id'),
  penyuluh('Penyuluh', 'siti@sihama.id'),
  mitraToko('Mitra Toko', 'tanimakmur@sihama.id'),
  admin('Admin', '');

  const SihamaRole(this.label, this.demoEmail);

  final String label;
  final String demoEmail;

  /// Menghasilkan nilai peran baku yang dipakai oleh layanan akses.
  String get accessRole => switch (this) {
    SihamaRole.pelapor => 'pelapor',
    SihamaRole.penyuluh => 'penyuluh',
    SihamaRole.mitraToko => 'mitra_toko',
    SihamaRole.admin => 'admin',
  };

  /// Mengubah nilai peran tersimpan menjadi enum atau menolak nilai tak dikenal.
  static SihamaRole fromAccessRole(String value) => switch (value) {
    'pelapor' => SihamaRole.pelapor,
    'penyuluh' => SihamaRole.penyuluh,
    'mitra_toko' => SihamaRole.mitraToko,
    'admin' => SihamaRole.admin,
    _ => throw FormatException('Peran SIHAMA tidak dikenal: $value'),
  };
}
