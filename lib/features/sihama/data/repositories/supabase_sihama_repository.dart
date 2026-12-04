import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:sihama/features/diagnosis/domain/preliminary_diagnosis.dart';
import 'package:sihama/shared/domain/repositories/sihama_repository.dart';
import 'package:sihama/shared/models/sihama_models.dart';

/// Implementasi repositori SIHAMA yang mengakses Supabase dan penyimpanan media.
/// OOP: mengimplementasikan abstraksi repositori; komposisi melalui SupabaseClient.
class SupabaseSihamaRepository
    implements
        SihamaRepository,
        SihamaChatRepository,
        SihamaRealtimeRepository {
  SupabaseSihamaRepository(this._client);

  static const _bucket = 'sihama-media';
  final Map<String, RealtimeChannel> _realtimeChannels = {};
  static const _databaseToModelKeys = {
    'pengguna_id': 'user_id',
    'nama': 'name',
    'peran': 'role',
    'peran_akses': 'access_role',
    'wilayah': 'region',
    'telepon': 'phone',
    'alamat': 'address',
    'dibuat_pada': 'created_at',
    'pemilik_id': 'owner_id',
    'tanaman': 'crop',
    'lokasi': 'location',
    'deskripsi': 'description',
    'tanggal': 'date',
    'jalur_foto': 'photo_path',
    'rekomendasi': 'recommendation',
    'kategori': 'category',
    'deskripsi_singkat': 'short_description',
    'bagian_tanaman_terdampak': 'affected_plant_parts',
    'fase_pertumbuhan': 'growth_phase',
    'gejala_awal': 'first_symptoms',
    'penyebab_umum': 'typical_causes',
    'info_lanjutan': 'more_info',
    'dibuat_oleh': 'created_by',
    'harga': 'price',
    'stok': 'stock',
    'rincian': 'items',
    'total_harga': 'total',
    'jalur_bukti_transfer': 'transfer_proof_path',
    'pengirim_id': 'sender_id',
    'peran_pengirim': 'sender_role',
    'nama_pengirim': 'sender_name',
    'pesan': 'message',
    'dikirim_pada': 'sent_at',
    'slug_lama': 'legacy_slug',
    'penanganan_umum': 'general_treatment',
    'penyakit_id': 'disease_id',
    'penyuluh_id': 'adviser_id',
    'jalur_ikon': 'icon_path',
    'produk_id': 'medicine_id',
    'gejala_id': 'symptom_id',
    'pesanan_id': 'order_id',
    'nama_produk': 'product_name',
    'jumlah': 'quantity',
    'harga_satuan': 'unit_price',
    'nomor_sertifikasi': 'certification_number',
    'lembaga': 'institution',
    'nama_toko': 'shop_name',
    'legalitas': 'legality',
    'pelanggan_id': 'customer_id',
    'penjual_id': 'seller_id',
    'nama_pelanggan': 'customer_name',
    'telepon_pelanggan': 'customer_phone',
    'alamat_pengiriman': 'delivery_address',
    'laporan_id': 'report_id',
    'sudah_dibaca': 'status_read',
    'referensi_diagnosis': 'diagnosis_references',
    'penyakit': 'diseases',
    'gejala': 'symptoms',
    'penyakit_gejala': 'disease_symptoms',
    'laporan_gejala': 'report_symptoms',
    'penyakit_produk': 'disease_medicines',
    'rincian_pesanan': 'order_items',
  };
  final SupabaseClient _client;

  @override
  void subscribeToChanges({
    required String subscriptionId,
    required Set<String> tables,
    required void Function(String table) onChange,
    required void Function(bool connected, Object? error) onConnectionChanged,
  }) {
    var channel = _client.channel(subscriptionId);
    for (final table in tables) {
      channel = channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => onChange(table),
      );
    }
    _realtimeChannels[subscriptionId] = channel;
    channel.subscribe((status, error) {
      onConnectionChanged(status == RealtimeSubscribeStatus.subscribed, error);
    });
  }

  @override
  Future<void> unsubscribeFromChanges(String subscriptionId) async {
    final channel = _realtimeChannels.remove(subscriptionId);
    if (channel != null) await _client.removeChannel(channel);
  }

  final Map<String, Uint8List> _downloadedMedia = {};

  Map<String, Object?> _toModelValues(Map<String, Object?> values) => {
    for (final entry in values.entries)
      _databaseToModelKeys[entry.key] ?? entry.key: entry.value,
  };

  Map<String, Object?> _toDatabaseValues(Map<String, Object?> values) => {
    for (final entry in values.entries)
      _databaseToModelKeys.entries
              .firstWhere(
                (mapping) => mapping.value == entry.key,
                orElse: () => MapEntry(entry.key, entry.key),
              )
              .key:
          entry.value,
  };

  /// Mengosongkan cache media yang diunduh.
  void clearCachedMedia() => _downloadedMedia.clear();

  /// Mengambil ID akun aktif; operasi terlindungi memerlukan autentikasi.
  String get _userId {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) {
      throw StateError('Masuk ke akun SIHAMA sebelum mengakses data.');
    }
    return userId;
  }

  @override
  /// Inisialisasi tidak diperlukan karena Supabase dikelola di luar repositori.
  Future<void> initialize() async {}

  @override
  /// Mengambil laporan dan relasi gejala, lalu menghitung indikasi dari dataset.
  Future<List<CropReport>> getReports() async {
    final rowsFuture = (() async {
      return await _client
          .from('laporan')
          .select('*, laporan_gejala(gejala_id)')
          .order('tanggal', ascending: false);
    })();
    final referencesFuture = getDiagnosisReferences();
    final symptomsFuture = getSymptoms();
    await Future.wait<Object?>([rowsFuture, referencesFuture, symptomsFuture]);
    final rows = await rowsFuture;
    final references = await referencesFuture;
    final symptoms = await symptomsFuture;
    // Indikasi dihitung dari relasi yang dibaca, bukan disimpan sebagai kolom laporan.
    return Future.wait(
      rows.map((row) async {
        final values = _toModelValues(Map<String, Object?>.from(row));
        final linkedSymptoms =
            (values.remove('report_symptoms') as List<dynamic>)
                .map(
                  (link) => _toModelValues(
                    Map<String, Object?>.from(link as Map<String, dynamic>),
                  ),
                )
                .toList();
        values['diagnosis_reference_id'] = values.remove('disease_id');
        values['symptom_ids'] = linkedSymptoms
            .map((link) => (link as Map<String, dynamic>)['symptom_id'] as int)
            .toList();
        final photoPath = values.remove('photo_path') as String?;
        values['photo_bytes'] = await _download(photoPath);
        final report = CropReport.fromMap(values);
        return report.copyWith(
          preliminaryIndications: preliminaryIndications(
            selectedSymptomIds: report.symptomIds,
            symptoms: symptoms,
            references: references,
          ),
        );
      }),
    );
  }

  @override
  /// Membuat laporan, mengunggah foto opsional, lalu menyimpan relasi gejalanya.
  Future<void> createReport(CropReport report) async {
    final existing = await _client
        .from('laporan')
        .select('pemilik_id')
        .eq('id', report.id)
        .maybeSingle();
    if (existing != null) {
      if (existing['pemilik_id'] == _userId) return;
      throw StateError('ID laporan sudah digunakan.');
    }

    final photoPath = report.photoBytes == null
        ? null
        : _mediaPath('reports', report.id, report.photoBytes!);
    if (photoPath != null) {
      await _upload(photoPath, report.photoBytes!);
    }
    final values = _reportValues(report)
      ..['pemilik_id'] = _userId
      ..['jalur_foto'] = photoPath;
    try {
      await _client.from('laporan').insert(values);
      await _syncReportSymptoms(report.id, report.symptomIds);
    } catch (error, stackTrace) {
      // Jika penyimpanan data gagal, hapus media yang sempat diunggah.
      final duplicate = await _client
          .from('laporan')
          .select('pemilik_id')
          .eq('id', report.id)
          .maybeSingle();
      if (duplicate != null && duplicate['pemilik_id'] == _userId) {
        await _syncReportSymptoms(report.id, report.symptomIds);
        return;
      }
      await _removeAfterFailure(photoPath, error, stackTrace);
    }
  }

  @override
  /// Memperbarui laporan dan fotonya sambil mempertahankan pemilik data.
  Future<void> updateReport(CropReport report) async {
    final existing = await _client
        .from('laporan')
        .select('jalur_foto, pemilik_id')
        .eq('id', report.id)
        .maybeSingle();
    if (existing == null) throw StateError('Laporan tidak ditemukan.');
    final oldPhotoPath = existing['jalur_foto'] as String?;
    var photoPath = oldPhotoPath;
    final isOwner = existing['pemilik_id'] == _userId;
    String? uploadedPath;
    if (report.photoBytes != null && isOwner) {
      // Unggah dengan nama baru agar foto lama tetap tersedia bila pembaruan gagal.
      uploadedPath = _mediaPath(
        'reports',
        '${report.id}-${DateTime.now().microsecondsSinceEpoch}',
        report.photoBytes!,
      );
      await _upload(uploadedPath, report.photoBytes!);
      photoPath = uploadedPath;
    }
    final values = _reportValues(report)
      ..['pemilik_id'] = existing['pemilik_id']
      ..['penyuluh_id'] = isOwner ? report.adviserId : _userId
      ..['jalur_foto'] = photoPath;
    try {
      final updated = await _client
          .from('laporan')
          .update(values)
          .eq('id', report.id)
          .select('id');
      if (updated.isEmpty) throw StateError('Laporan tidak ditemukan.');
      await _syncReportSymptoms(report.id, report.symptomIds);
    } catch (error, stackTrace) {
      await _removeAfterFailure(uploadedPath, error, stackTrace);
    }
    if (uploadedPath != null) await _remove(oldPhotoPath);
  }

  @override
  /// Menghapus laporan dan membersihkan foto terkait dari bucket.
  Future<void> deleteReport(String id) async {
    final existing = await _client
        .from('laporan')
        .select('jalur_foto')
        .eq('id', id)
        .maybeSingle();
    if (existing == null) throw StateError('Laporan tidak ditemukan.');
    final photoPath = existing['jalur_foto'] as String?;
    final deleted = await _client
        .from('laporan')
        .delete()
        .eq('id', id)
        .select('id');
    if (deleted.isEmpty) throw StateError('Laporan tidak ditemukan.');
    await _remove(photoPath);
  }

  @override
  /// Mengambil diagnosis beserta relasi gejala dan obat.
  Future<List<DiagnosisReference>> getDiagnosisReferences() async {
    final rows = await _client
        .from('penyakit')
        .select(
          'id, slug_lama, nama, kategori, deskripsi, bagian_tanaman_terdampak, fase_pertumbuhan, gejala_awal, penyebab_umum, info_lanjutan, penyakit_gejala(gejala_id), penyakit_produk(produk_id)',
        )
        .order('kategori')
        .order('nama');
    return rows.map((row) {
      final values = _toModelValues(Map<String, Object?>.from(row))
        ..['slug'] = row['slug_lama']
        ..['short_description'] = row['deskripsi'];
      final medicineLinks = values.remove('disease_medicines') as List<dynamic>;
      final symptomLinks = values.remove('disease_symptoms') as List<dynamic>;
      values['symptom_ids'] = symptomLinks
          .map(
            (link) =>
                _toModelValues(
                      Map<String, Object?>.from(link as Map<String, dynamic>),
                    )['symptom_id']
                    as int,
          )
          .toList();
      values['medicine_ids'] = medicineLinks
          .map(
            (link) =>
                _toModelValues(
                      Map<String, Object?>.from(link as Map<String, dynamic>),
                    )['medicine_id']
                    as int,
          )
          .toList();
      return DiagnosisReference.fromMap(values);
    }).toList();
  }

  @override
  /// Mengambil daftar gejala yang diurutkan berdasarkan nama.
  Future<List<Symptom>> getSymptoms() async {
    final rows = await _client
        .from('gejala')
        .select('id, nama, jalur_ikon')
        .order('nama');
    return rows
        .map(
          (row) =>
              Symptom.fromMap(_toModelValues(Map<String, Object?>.from(row))),
        )
        .toList();
  }

  @override
  /// Membuat diagnosis lalu menyimpan relasi gejala dan obatnya.
  Future<void> createDiagnosisReference(DiagnosisReference reference) async {
    final inserted = await _client
        .from('penyakit')
        .insert(_diseaseValues(reference))
        .select('id')
        .single();
    final diseaseId = inserted['id'] as int;
    await _syncDiseaseSymptoms(diseaseId, reference);
    await _syncDiseaseMedicines(diseaseId, reference.medicineIds);
  }

  @override
  /// Memperbarui diagnosis yang ada dan menyegarkan relasi gejala serta obat.
  Future<void> updateDiagnosisReference(DiagnosisReference reference) async {
    final updated = await _client
        .from('penyakit')
        .update(_diseaseValues(reference)..remove('slug_lama'))
        .eq('slug_lama', reference.slug)
        .select('id');
    if (updated.isEmpty) {
      throw StateError('Referensi diagnosis tidak ditemukan.');
    }
    final diseaseId = updated.single['id'] as int;
    await _syncDiseaseSymptoms(diseaseId, reference);
    await _syncDiseaseMedicines(diseaseId, reference.medicineIds);
  }

  @override
  /// Menghapus diagnosis berdasarkan slug legacy.
  Future<void> deleteDiagnosisReference(String slug) async {
    final deleted = await _client
        .from('penyakit')
        .delete()
        .eq('slug_lama', slug)
        .select('id');
    if (deleted.isEmpty) {
      throw StateError('Referensi diagnosis tidak ditemukan.');
    }
  }

  @override
  /// Mengambil produk dan mengunduh foto yang belum tersedia di cache.
  Future<List<MarketProduct>> getProducts() async {
    final rows = await _client.from('produk').select().order('nama');
    return Future.wait(
      rows.map((row) async {
        final values = _toModelValues(Map<String, Object?>.from(row));
        values['is_owned_by_current_user'] = values['created_by'] == _userId;
        final photoPath = values.remove('photo_path') as String?;
        values['photo_bytes'] = await _download(photoPath);
        return MarketProduct.fromMap(values);
      }),
    );
  }

  @override
  /// Membuat produk, mengunggah foto opsional, dan membersihkan jika gagal.
  Future<int> createProduct(MarketProduct product) async {
    final values = _toDatabaseValues(product.toMap())
      ..remove('photo_bytes')
      ..['dibuat_oleh'] = _userId;
    final inserted = await _client
        .from('produk')
        .insert(values)
        .select('id')
        .single();
    final id = inserted['id'] as int;
    final bytes = product.photoBytes;
    if (bytes == null) return id;

    // Jika unggah atau pembaruan path foto gagal, batalkan data produk parsial.
    final photoPath = _mediaPath('products', '$id', bytes);
    try {
      await _upload(photoPath, bytes);
      final updated = await _client
          .from('produk')
          .update({'jalur_foto': photoPath})
          .eq('id', id)
          .select('id');
      if (updated.isEmpty) throw StateError('Produk tidak ditemukan.');
    } catch (error, stackTrace) {
      try {
        await _remove(photoPath);
        await _client.from('produk').delete().eq('id', id);
      } catch (cleanupError) {
        throw StateError(
          'Penambahan foto produk gagal: $error. Pembersihan juga gagal: $cleanupError',
        );
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
    return id;
  }

  @override
  /// Memperbarui produk dan mengganti foto tanpa menghapus salinan lama lebih awal.
  Future<void> updateProduct(MarketProduct product) async {
    final id = product.id;
    if (id == null) throw ArgumentError.value(id, 'product.id');
    final existing = await _client
        .from('produk')
        .select('jalur_foto')
        .eq('id', id)
        .maybeSingle();
    if (existing == null) throw StateError('Produk tidak ditemukan.');

    final oldPhotoPath = existing['jalur_foto'] as String?;
    var photoPath = oldPhotoPath;
    final bytes = product.photoBytes;
    String? uploadedPath;
    if (bytes != null) {
      uploadedPath = _mediaPath(
        'products',
        '$id-${DateTime.now().microsecondsSinceEpoch}',
        bytes,
      );
      await _upload(uploadedPath, bytes);
      photoPath = uploadedPath;
    }
    final values = _toDatabaseValues(product.toMap())
      ..remove('id')
      ..remove('photo_bytes')
      ..['jalur_foto'] = photoPath;
    try {
      final updated = await _client
          .from('produk')
          .update(values)
          .eq('id', id)
          .select('id');
      if (updated.isEmpty) throw StateError('Produk tidak ditemukan.');
    } catch (error, stackTrace) {
      await _removeAfterFailure(uploadedPath, error, stackTrace);
    }
    if (uploadedPath != null) await _remove(oldPhotoPath);
  }

  @override
  /// Menghapus produk dan foto terkait dari penyimpanan.
  Future<void> deleteProduct(int id) async {
    final existing = await _client
        .from('produk')
        .select('jalur_foto')
        .eq('id', id)
        .maybeSingle();
    if (existing == null) throw StateError('Produk tidak ditemukan.');
    final photoPath = existing['jalur_foto'] as String?;
    final deleted = await _client
        .from('produk')
        .delete()
        .eq('id', id)
        .select('id');
    if (deleted.isEmpty) throw StateError('Produk tidak ditemukan.');
    await _remove(photoPath);
  }

  @override
  /// Mengambil pesanan dan memuat byte bukti transfer bila tersedia.
  Future<List<MarketOrder>> getOrders() async {
    final rows = await _client
        .from('pesanan')
        .select(
          '*, rincian_pesanan(id, produk_id, nama_produk, jumlah, harga_satuan)',
        )
        .order('tanggal', ascending: false);
    return Future.wait(
      rows.map((row) async {
        final values = _toModelValues(Map<String, Object?>.from(row));
        final orderItems = values.remove('order_items') as List<dynamic>;
        final items = orderItems.map((item) {
          final row = _toModelValues(
            Map<String, Object?>.from(item as Map<String, dynamic>),
          );
          return {
            'product_id': row['medicine_id'] ?? 0,
            'product_name': row['product_name'],
            'quantity': row['quantity'],
            'unit_price': row['unit_price'],
          };
        }).toList();
        values['items'] = jsonEncode(items.isEmpty ? values['items'] : items);
        final proofPath = values.remove('transfer_proof_path') as String?;
        values['transfer_proof_bytes'] = await _download(proofPath);
        return MarketOrder.fromMap(values);
      }),
    );
  }

  @override
  /// Mengunggah bukti transfer lalu meminta server membuat pesanan secara atomik.
  Future<void> createOrder(MarketOrder order) async {
    if (order.items.isEmpty) {
      throw ArgumentError.value(order.items, 'order.items');
    }
    final proofBytes = order.transferProofBytes;
    if (proofBytes == null) {
      throw ArgumentError.value(
        proofBytes,
        'order.transferProofBytes',
        'Bukti transfer wajib diunggah.',
      );
    }
    final proofPath = _mediaPath('orders', order.id, proofBytes);
    await _upload(proofPath, proofBytes);
    try {
      await _client.rpc(
        'place_market_order',
        params: {
          'p_order_id': order.id,
          'p_report_id': order.reportId,
          'p_customer_name': order.customerName,
          'p_customer_phone': order.customerPhone,
          'p_delivery_address': order.deliveryAddress,
          'p_items': order.items
              .map(
                (item) => {
                  'product_id': item.productId,
                  'quantity': item.quantity,
                },
              )
              .toList(),
          'p_transfer_proof_path': proofPath,
        },
      );
    } catch (error, stackTrace) {
      // Rollback media unggahan jika transaksi pesanan di server ditolak.
      await _removeAfterFailure(proofPath, error, stackTrace);
    }
  }

  @override
  /// Meminta server memvalidasi dan memperbarui status pesanan.
  Future<void> updateOrder(MarketOrder order) async {
    await _client.rpc(
      'update_market_order_status',
      params: {'p_order_id': order.id, 'p_next_status': order.status},
    );
  }

  @override
  /// Mengambil profil akun aktif beserta detail sesuai peran aksesnya.
  Future<FarmerProfile?> getProfile() async {
    final row = await _client
        .from('profil_petani')
        .select('id, nama, peran, wilayah, telepon, alamat, peran_akses')
        .eq('pengguna_id', _userId)
        .maybeSingle();
    if (row == null) return null;
    final values = _toModelValues(Map<String, Object?>.from(row));
    if (values['access_role'] == 'penyuluh') {
      final details = await _client
          .from('profil_penyuluh')
          .select('nomor_sertifikasi, lembaga')
          .eq('pengguna_id', _userId)
          .maybeSingle();
      final profileDetails = details == null
          ? <String, Object?>{}
          : _toModelValues(Map<String, Object?>.from(details));
      values['certification'] = profileDetails['certification_number'] ?? '';
      values['institution'] = profileDetails['institution'] ?? '';
    } else if (values['access_role'] == 'mitra_toko') {
      final details = await _client
          .from('profil_toko')
          .select('nama_toko, legalitas')
          .eq('pengguna_id', _userId)
          .maybeSingle();
      final profileDetails = details == null
          ? <String, Object?>{}
          : _toModelValues(Map<String, Object?>.from(details));
      values['shop_name'] = profileDetails['shop_name'] ?? '';
      values['legality'] = profileDetails['legality'] ?? '';
    }
    return FarmerProfile.fromMap(values);
  }

  @override
  /// Membuat atau mengganti profil pengguna dan detail spesifik perannya.
  Future<void> createProfile(FarmerProfile profile) async {
    await _client
        .from('profil_petani')
        .upsert(
          _profileValues(profile)..['pengguna_id'] = _userId,
          onConflict: 'pengguna_id',
        );
    await _saveRoleProfile(profile);
  }

  @override
  /// Memperbarui profil pengguna aktif dan detail spesifik perannya.
  Future<void> updateProfile(FarmerProfile profile) async {
    final updated = await _client
        .from('profil_petani')
        .update(_profileValues(profile))
        .eq('pengguna_id', _userId)
        .select('id');
    if (updated.isEmpty) throw StateError('Profil tidak ditemukan.');
    await _saveRoleProfile(profile);
  }

  @override
  /// Menolak penghapusan langsung karena akun memerlukan verifikasi kata sandi.
  Future<void> deleteProfile(int id) => throw StateError(
    'Penghapusan profil $id harus melalui verifikasi kata sandi akun.',
  );

  @override
  /// Mengambil notifikasi dan membentuk judul dari laporan atau pesanan terkait.
  Future<List<SihamaNotification>> getNotifications() async {
    final rows = await _client
        .from('notifikasi')
        .select('id, laporan_id, pesanan_id, pesan, tanggal, sudah_dibaca')
        .order('tanggal', ascending: false)
        .order('id', ascending: false);
    final accountRows = await _client
        .from('notifikasi_akun')
        .select('id, pesan, dibuat_pada, sudah_dibaca')
        .order('dibuat_pada', ascending: false)
        .order('id', ascending: false);
    final notifications =
        rows.map((row) {
            final values = _toModelValues(Map<String, Object?>.from(row));
            final reportId = values['report_id'] as String?;
            final orderId = values['order_id'] as String?;
            return SihamaNotification(
              id: values['id'] as int,
              title: reportId == null
                  ? 'Pesanan $orderId'
                  : 'Laporan $reportId',
              message: values['message'] as String,
              date: DateTime.parse(values['date'] as String),
              reportId: reportId,
              orderId: orderId,
              isRead: values['status_read'] as bool,
            );
          }).toList()
          ..addAll(
            accountRows.map(
              (row) => SihamaNotification(
                id: -(row['id'] as int),
                title: 'Informasi akun',
                message: row['pesan'] as String,
                date: DateTime.parse(row['dibuat_pada'] as String),
                isRead: row['sudah_dibaca'] as bool,
                accountNotification: true,
              ),
            ),
          )
          ..sort((first, second) => second.date.compareTo(first.date));
    return notifications;
  }

  @override
  /// Menandai notifikasi sebagai sudah dibaca di Supabase.
  Future<void> markNotificationRead(int id) async {
    if (id < 0) {
      final updated = await _client
          .from('notifikasi_akun')
          .update({'sudah_dibaca': true})
          .eq('id', -id)
          .eq('pengguna_id', _userId)
          .select('id');
      if (updated.isEmpty) throw StateError('Notifikasi tidak ditemukan.');
      return;
    }

    final updated = await _client
        .from('notifikasi')
        .update({'sudah_dibaca': true})
        .eq('id', id)
        .select('id');
    if (updated.isEmpty) throw StateError('Notifikasi tidak ditemukan.');
  }

  /// Menyelaraskan ulang relasi gejala dari teks referensi diagnosis.
  Future<void> _syncDiseaseSymptoms(
    int diseaseId,
    DiagnosisReference reference,
  ) async {
    final names = reference.firstSymptoms
        .split(RegExp(r'[;\n,]+'))
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList();
    await _client.from('penyakit_gejala').delete().eq('penyakit_id', diseaseId);
    if (names.isEmpty) return;
    // Pastikan nama gejala tersedia sebelum mengambil ID untuk relasi.
    await _client
        .from('gejala')
        .upsert(
          names.map((name) => {'nama': name}).toList(),
          onConflict: 'nama',
        );
    final rows = await _client
        .from('gejala')
        .select('id')
        .inFilter('nama', names);
    await _client
        .from('penyakit_gejala')
        .insert(
          rows
              .map((row) => {'penyakit_id': diseaseId, 'gejala_id': row['id']})
              .toList(),
        );
  }

  /// Mengganti seluruh relasi obat yang terhubung ke penyakit.
  Future<void> _syncDiseaseMedicines(
    int diseaseId,
    List<int> medicineIds,
  ) async {
    await _client.from('penyakit_produk').delete().eq('penyakit_id', diseaseId);
    final uniqueIds = medicineIds.toSet();
    if (uniqueIds.isEmpty) return;
    await _client
        .from('penyakit_produk')
        .insert(
          uniqueIds
              .map(
                (medicineId) => {
                  'penyakit_id': diseaseId,
                  'produk_id': medicineId,
                },
              )
              .toList(),
        );
  }

  @override
  /// Mengambil pesan percakapan satu laporan berdasarkan waktu kirim.
  Future<List<ChatMessage>> getChatMessages(String reportId) async {
    final rows = await _client
        .from('pesan_percakapan')
        .select()
        .eq('laporan_id', reportId)
        .order('dikirim_pada')
        .order('id');
    return rows
        .map(
          (row) => ChatMessage.fromMap(
            _toModelValues(Map<String, Object?>.from(row)),
          ),
        )
        .toList();
  }

  @override
  /// Menyimpan pesan untuk akun aktif setelah mengabaikan teks kosong.
  Future<void> addChatMessage(ChatMessage message) async {
    final text = message.text.trim();
    if (text.isEmpty) return;
    await _client.from('pesan_percakapan').insert({
      'laporan_id': message.reportId,
      'pengirim_id': _userId,
      'peran_pengirim': message.senderRole,
      'nama_pengirim': message.senderName,
      'pesan': text,
      'dikirim_pada': message.sentAt.toIso8601String(),
    });
  }

  /// Memetakan atribut umum profil ke kolom Supabase.
  Map<String, Object?> _profileValues(FarmerProfile profile) => {
    'nama': profile.name,
    'peran': profile.role,
    'wilayah': profile.region,
    'telepon': profile.phone,
    'alamat': profile.address,
  };

  /// Menyelaraskan relasi gejala hanya jika daftar ID mengalami perubahan.
  Future<void> _syncReportSymptoms(
    String reportId,
    List<int> symptomIds,
  ) async {
    final existing = await _client
        .from('laporan_gejala')
        .select('gejala_id')
        .eq('laporan_id', reportId);
    final currentIds = existing.map((row) => row['gejala_id'] as int).toSet();
    final desiredIds = symptomIds.toSet();
    if (currentIds.length == desiredIds.length &&
        currentIds.containsAll(desiredIds)) {
      return;
    }

    // Tabel relasi diperbarui sebagai satu set agar tidak meninggalkan tautan lama.
    await _client.from('laporan_gejala').delete().eq('laporan_id', reportId);
    if (desiredIds.isNotEmpty) {
      await _client
          .from('laporan_gejala')
          .insert(
            desiredIds
                .map(
                  (symptomId) => {
                    'laporan_id': reportId,
                    'gejala_id': symptomId,
                  },
                )
                .toList(),
          );
    }
  }

  /// Memetakan laporan ke kolom Supabase dan mengubah nama FK diagnosis.
  Map<String, Object?> _reportValues(CropReport report) {
    final values = report.toMap()
      ..remove('photo_bytes')
      ..remove('symptom_ids');
    values.remove('preliminary_indications');
    values['disease_id'] = values.remove('diagnosis_reference_id');
    return _toDatabaseValues(values);
  }

  /// Memetakan atribut diagnosis ke kolom tabel penyakit.
  Map<String, Object?> _diseaseValues(DiagnosisReference reference) =>
      _toDatabaseValues({
        'legacy_slug': reference.slug,
        'name': reference.name,
        'category': reference.category,
        'description': reference.shortDescription,
        'general_treatment': reference.moreInfo,
        'affected_plant_parts': reference.affectedPlantParts,
        'growth_phase': reference.growthPhase,
        'first_symptoms': reference.firstSymptoms,
        'typical_causes': reference.typicalCauses,
        'more_info': reference.moreInfo,
      });

  /// Menyimpan detail profil tambahan sesuai peran akun yang tercatat di server.
  Future<void> _saveRoleProfile(FarmerProfile profile) async {
    final role = await _client
        .from('profil_petani')
        .select('peran_akses')
        .eq('pengguna_id', _userId)
        .single();
    if (role['peran_akses'] == 'penyuluh') {
      await _client.from('profil_penyuluh').upsert({
        'pengguna_id': _userId,
        'nomor_sertifikasi': profile.certification,
        'lembaga': profile.institution,
      });
    } else if (role['peran_akses'] == 'mitra_toko') {
      await _client.from('profil_toko').upsert({
        'pengguna_id': _userId,
        'nama_toko': profile.shopName,
        'legalitas': profile.legality,
      });
    }
  }

  /// Membentuk path media yang dipisahkan menurut folder, akun, dan ID.
  String _mediaPath(String folder, String id, Uint8List bytes) {
    final extension = _extensionFor(bytes);
    return '$folder/$_userId/$id$extension';
  }

  /// Mengenali format PNG atau JPEG dari signature byte file.
  String _extensionFor(Uint8List bytes) {
    if (bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      return '.png';
    }
    if (bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF) {
      return '.jpg';
    }
    throw const FormatException('Format foto harus JPG atau PNG.');
  }

  /// Memilih MIME type berdasarkan ekstensi path media.
  String _contentType(String path) =>
      path.endsWith('.png') ? 'image/png' : 'image/jpeg';

  /// Mengunggah media dan menyimpan byte-nya di cache lokal.
  Future<void> _upload(String path, Uint8List bytes) async {
    await _client.storage
        .from(_bucket)
        .uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            cacheControl: '3600',
            contentType: _contentType(path),
            upsert: true,
          ),
        );
    _downloadedMedia[path] = bytes;
  }

  /// Mengambil media dari cache atau mengunduhnya dari bucket.
  Future<Uint8List?> _download(String? path) async {
    if (path == null || path.isEmpty) return null;
    final cached = _downloadedMedia[path];
    if (cached != null) return cached;
    final bytes = await _client.storage.from(_bucket).download(path);
    _downloadedMedia[path] = bytes;
    return bytes;
  }

  /// Menghapus media dari bucket dan cache jika path tersedia.
  Future<void> _remove(String? path) async {
    if (path == null || path.isEmpty) return;
    await _client.storage.from(_bucket).remove([path]);
    _downloadedMedia.remove(path);
  }

  /// Membersihkan unggahan gagal, lalu meneruskan error awal beserta stack trace.
  Future<Never> _removeAfterFailure(
    String? path,
    Object error,
    StackTrace stackTrace,
  ) async {
    try {
      await _remove(path);
    } catch (cleanupError) {
      throw StateError(
        'Operasi Supabase gagal: $error. Pembersihan file juga gagal: $cleanupError',
      );
    }
    Error.throwWithStackTrace(error, stackTrace);
  }
}
