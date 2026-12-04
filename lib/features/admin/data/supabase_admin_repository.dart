import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:sihama/features/admin/domain/admin_models.dart';

class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository(this._client);

  static const _bucket = 'sihama-media';

  final SupabaseClient _client;

  @override
  Future<AdminDashboardSummary> getDashboardSummary() async {
    final result = _rows(await _client.rpc('admin_dashboard_summary'));
    if (result.isEmpty) throw StateError('Ringkasan admin tidak tersedia.');
    final row = result.first;
    return AdminDashboardSummary(
      totalAccounts: row['total_akun'] as int,
      pendingVerifications: row['verifikasi_menunggu'] as int,
      activeAccounts: row['akun_aktif'] as int,
      inactiveAccounts: row['akun_nonaktif'] as int,
    );
  }

  @override
  Future<List<AdminAccount>> getAccounts() async {
    final rows = _rows(await _client.rpc('admin_list_accounts'));
    return rows
        .map(
          (row) => AdminAccount(
            userId: row['pengguna_id'] as String,
            email: row['email'] as String? ?? '',
            name: row['nama'] as String? ?? 'Pengguna SIHAMA',
            role: row['peran_akses'] as String,
            status: row['status_akun'] as String,
            region: row['wilayah'] as String? ?? '',
            phone: row['telepon'] as String? ?? '',
            createdAt: DateTime.parse(row['dibuat_pada'] as String),
          ),
        )
        .toList();
  }

  @override
  Future<List<VerificationRequest>> getVerificationRequests() async {
    final rows = _rows(await _client.rpc('admin_list_verification_requests'));
    return rows.map((row) {
      final rawDocuments = row['dokumen'] as List? ?? const [];
      return VerificationRequest(
        id: row['id'] as String,
        userId: row['pengguna_id'] as String,
        email: row['email'] as String? ?? '',
        name: row['nama'] as String? ?? 'Pengguna SIHAMA',
        targetRole: row['peran_tujuan'] as String,
        status: row['status'] as String,
        details: _map(row['detail_pengajuan']),
        documents: rawDocuments.map((item) {
          final document = _map(item);
          return VerificationDocument(
            type: document['jenis'] as String,
            fileName: document['nama_berkas'] as String,
            path: document['jalur_berkas'] as String,
            mimeType: document['tipe_mime'] as String,
          );
        }).toList(),
        submittedAt: DateTime.parse(row['diajukan_pada'] as String),
        rejectionReason: row['alasan_penolakan'] as String?,
        reviewedAt: row['ditinjau_pada'] == null
            ? null
            : DateTime.parse(row['ditinjau_pada'] as String),
      );
    }).toList();
  }

  @override
  Future<List<AdminActivity>> getActivity() async {
    final rows = _rows(await _client.rpc('admin_list_activity'));
    return rows
        .map(
          (row) => AdminActivity(
            id: row['id'] as int,
            actorName: row['pelaku_nama'] as String,
            action: row['aksi'] as String,
            detail: _map(row['detail']),
            createdAt: DateTime.parse(row['dibuat_pada'] as String),
          ),
        )
        .toList();
  }

  @override
  Future<void> submitVerificationRequest({
    required String targetRole,
    required Map<String, Object?> details,
    required List<VerificationDocumentUpload> documents,
  }) async {
    final userId = _client.auth.currentUser?.id;
    if (userId == null) throw StateError('Sesi pengguna tidak ditemukan.');
    if (documents.isEmpty) {
      throw ArgumentError.value(documents, 'documents', 'Lampirkan dokumen.');
    }

    final token =
        '${DateTime.now().microsecondsSinceEpoch}-${Random.secure().nextInt(1 << 32)}';
    final uploadedPaths = <String>[];
    final documentPayload = <Map<String, String>>[];
    try {
      for (final document in documents) {
        final extension = _extension(document);
        final path = 'verifikasi/$userId/$token/${document.type}$extension';
        await _client.storage
            .from(_bucket)
            .uploadBinary(
              path,
              document.bytes,
              fileOptions: FileOptions(
                contentType: document.mimeType,
                upsert: false,
              ),
            );
        uploadedPaths.add(path);
        documentPayload.add({
          'jenis': document.type,
          'nama_berkas': document.fileName,
          'jalur_berkas': path,
          'tipe_mime': document.mimeType,
        });
      }

      await _client.rpc(
        'submit_verification_request',
        params: {
          'p_peran_tujuan': targetRole,
          'p_detail_pengajuan': details,
          'p_dokumen': documentPayload,
        },
      );
    } catch (error) {
      if (uploadedPaths.isNotEmpty) {
        try {
          await _client.storage.from(_bucket).remove(uploadedPaths);
        } catch (cleanupError) {
          throw StateError(
            'Pengajuan gagal ($error), dan berkas sementara gagal dibersihkan ($cleanupError).',
          );
        }
      }
      rethrow;
    }
  }

  @override
  Future<void> reviewVerification({
    required String requestId,
    required bool approved,
    String? rejectionReason,
  }) async {
    await _client.rpc(
      'admin_review_verification',
      params: {
        'p_permintaan_id': requestId,
        'p_keputusan': approved ? 'disetujui' : 'ditolak',
        'p_alasan': rejectionReason,
      },
    );
  }

  @override
  Future<void> setAccountStatus({
    required String userId,
    required String status,
    String? reason,
  }) async {
    await _client.rpc(
      'admin_set_account_status',
      params: {'p_pengguna_id': userId, 'p_status': status, 'p_alasan': reason},
    );
  }

  @override
  Future<String> createDocumentUrl(String path) =>
      _client.storage.from(_bucket).createSignedUrl(path, 300);

  String _extension(VerificationDocumentUpload document) {
    final extension = document.fileName.split('.').last.toLowerCase();
    final expectedMime = switch (extension) {
      'pdf' => 'application/pdf',
      'jpg' || 'jpeg' => 'image/jpeg',
      'png' => 'image/png',
      _ => null,
    };
    if (expectedMime == null || expectedMime != document.mimeType) {
      throw FormatException(
        'Format dokumen ${document.fileName} tidak didukung.',
      );
    }
    return '.$extension';
  }

  List<Map<String, Object?>> _rows(Object? value) {
    if (value is! List) {
      throw const FormatException('Respons admin tidak valid.');
    }
    return value.map((row) => Map<String, Object?>.from(row as Map)).toList();
  }

  Map<String, Object?> _map(Object? value) =>
      value is Map ? Map<String, Object?>.from(value) : const {};
}
