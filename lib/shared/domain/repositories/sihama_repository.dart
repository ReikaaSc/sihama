import 'package:sihama/shared/models/sihama_models.dart';

/// Kontrak akses data SIHAMA agar sumber data dapat saling dipertukarkan.
/// OOP: abstraksi melalui antarmuka.
abstract interface class SihamaChatRepository {
  /// Mengambil pesan percakapan untuk satu laporan.
  Future<List<ChatMessage>> getChatMessages(String reportId);

  /// Menyimpan satu pesan percakapan.
  Future<void> addChatMessage(ChatMessage message);
}

/// Kemampuan opsional untuk menerima perubahan tabel dari Supabase Realtime.
abstract interface class SihamaRealtimeRepository {
  /// Berlangganan ke perubahan pada tabel yang diminta.
  void subscribeToChanges({
    required String subscriptionId,
    required Set<String> tables,
    required void Function(String table) onChange,
    required void Function(bool connected, Object? error) onConnectionChanged,
  });

  /// Menghentikan langganan berdasarkan ID.
  Future<void> unsubscribeFromChanges(String subscriptionId);
}

/// Kontrak operasi data utama yang dapat diterapkan oleh berbagai sumber data.
/// OOP: abstraksi; implementasinya mendukung polimorfisme.
abstract interface class SihamaRepository {
  /// Menyiapkan sumber data sebelum operasi lain dilakukan.
  Future<void> initialize();

  /// Mengambil seluruh laporan.
  Future<List<CropReport>> getReports();

  /// Menambahkan laporan baru.
  Future<void> createReport(CropReport report);

  /// Menyimpan perubahan laporan.
  Future<void> updateReport(CropReport report);

  /// Menghapus laporan berdasarkan ID.
  Future<void> deleteReport(String id);

  /// Mengambil referensi penyakit untuk diagnosis.
  Future<List<DiagnosisReference>> getDiagnosisReferences();

  /// Mengambil daftar gejala yang tersedia.
  Future<List<Symptom>> getSymptoms();

  /// Menambahkan referensi diagnosis.
  Future<void> createDiagnosisReference(DiagnosisReference reference);

  /// Memperbarui referensi diagnosis.
  Future<void> updateDiagnosisReference(DiagnosisReference reference);

  /// Menghapus referensi diagnosis berdasarkan slug.
  Future<void> deleteDiagnosisReference(String slug);

  /// Mengambil daftar produk pasar.
  Future<List<MarketProduct>> getProducts();

  /// Menambahkan produk dan mengembalikan ID-nya.
  Future<int> createProduct(MarketProduct product);

  /// Memperbarui data produk.
  Future<void> updateProduct(MarketProduct product);

  /// Menghapus produk berdasarkan ID.
  Future<void> deleteProduct(int id);

  /// Mengambil daftar pesanan.
  Future<List<MarketOrder>> getOrders();

  /// Membuat pesanan baru.
  Future<void> createOrder(MarketOrder order);

  /// Memperbarui status atau data pesanan.
  Future<void> updateOrder(MarketOrder order);

  /// Mengambil profil pengguna aktif jika tersedia.
  Future<FarmerProfile?> getProfile();

  /// Membuat profil pengguna.
  Future<void> createProfile(FarmerProfile profile);

  /// Memperbarui profil pengguna.
  Future<void> updateProfile(FarmerProfile profile);

  /// Menghapus profil berdasarkan ID.
  Future<void> deleteProfile(int id);

  /// Mengambil notifikasi yang tersedia bagi pengguna.
  Future<List<SihamaNotification>> getNotifications();

  /// Menandai notifikasi sebagai sudah dibaca.
  Future<void> markNotificationRead(int id);
}
