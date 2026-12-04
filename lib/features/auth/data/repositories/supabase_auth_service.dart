import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:sihama/core/config/supabase_config.dart';
import 'package:sihama/features/auth/domain/entities/auth_submission_result.dart';
import 'package:sihama/features/auth/domain/entities/sihama_role.dart';
import 'package:sihama/features/auth/domain/repositories/auth_repository.dart';

/// Implementasi autentikasi SIHAMA yang mendelegasikan operasi ke Supabase.
/// OOP: merealisasikan abstraksi [AuthRepository] (polimorfisme) dan mengomposisi klien.
class SupabaseAuthService implements AuthRepository {
  SupabaseAuthService(this._client);

  final SupabaseClient _client;

  /// Mengambil email pengguna saat ini dari sesi Supabase.
  @override
  String? get currentEmail => _client.auth.currentUser?.email;

  /// Mengambil nama lengkap dari metadata pengguna jika tidak kosong.
  @override
  String? get currentName {
    final value = _client.auth.currentUser?.userMetadata?['full_name'];
    return value is String && value.trim().isNotEmpty ? value.trim() : null;
  }

  /// Memverifikasi ulang kata sandi sebelum meminta fungsi penghapusan akun.
  @override
  Future<void> deleteCurrentAccount(String password) async {
    final user = _client.auth.currentUser;
    final email = user?.email;
    if (user == null || email == null || email.isEmpty) {
      throw StateError('Tidak ada akun email yang sedang masuk.');
    }
    if (password.trim().isEmpty) {
      throw ArgumentError.value(password, 'password', 'Wajib diisi.');
    }

    final response = await _client.auth.signInWithPassword(
      email: email,
      password: password,
    );
    if (response.user?.id != user.id) {
      throw StateError('Verifikasi kata sandi gagal untuk akun ini.');
    }

    // Penghapusan dilakukan server-side; sesi lokal ditutup setelah fungsi berhasil.
    await _client.functions.invoke('delete-account');
    await _client.auth.signOut(scope: SignOutScope.local);
  }

  /// Meminta email reset dengan URI pengalihan aplikasi dan membungkus galat Auth.
  @override
  Future<void> requestPasswordReset(String email) async {
    try {
      await _client.auth.resetPasswordForEmail(
        email,
        redirectTo: SupabaseConfig.authRedirectUrl,
      );
    } on AuthException catch (error) {
      throw AuthFailure(
        message: error.message,
        code: error.code,
        statusCode: error.statusCode,
      );
    }
  }

  /// Memperbarui kata sandi pengguna pada sesi yang sedang aktif.
  @override
  Future<void> updatePassword(String password) async {
    try {
      await _client.auth.updateUser(UserAttributes(password: password));
    } on AuthException catch (error) {
      throw AuthFailure(
        message: error.message,
        code: error.code,
        statusCode: error.statusCode,
      );
    }
  }

  /// Menjalankan pendaftaran atau login dan mengembalikan peran akun.
  @override
  Future<AuthSubmissionResult> submit({
    required bool registering,
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      if (registering) {
        // Pendaftaran menyimpan nama pada metadata dan menunggu konfirmasi email bila perlu.
        final response = await _client.auth.signUp(
          email: email,
          password: password,
          emailRedirectTo: SupabaseConfig.authRedirectUrl,
          data: {'full_name': name.trim()},
        );
        if (response.session == null) {
          return const AuthSubmissionResult(
            message: 'Akun berhasil dibuat. Periksa email untuk mengonfirmasi akun, lalu masuk.',
          );
        }
      } else {
        await _client.auth.signInWithPassword(email: email, password: password);
      }
    } on AuthException catch (error) {
      throw AuthFailure(
        message: error.message,
        code: error.code,
        statusCode: error.statusCode,
      );
    }

    return AuthSubmissionResult(role: await currentRole());
  }

  /// Memuat profil peran dari basis data berdasarkan pengguna sesi aktif.
  @override
  Future<SihamaRole?> currentRole() async {
    final access = await currentAccountAccess();
    return access?.role;
  }

  /// Memuat status akun serta status pengajuan verifikasi terakhir.
  @override
  Future<AuthAccountAccess?> currentAccountAccess() async {
    final user = _client.auth.currentUser;
    if (user == null) return null;
    final profile = await _client
        .from('profil_petani')
        .select('peran_akses, status_akun')
        .eq('pengguna_id', user.id)
        .maybeSingle();
    if (profile == null) {
      throw StateError(
        'Profil akun belum tersedia. Jalankan SQL setup SIHAMA di Supabase.',
      );
    }
    final verification = await _client
        .from('permintaan_verifikasi')
        .select('status, peran_tujuan, alasan_penolakan')
        .eq('pengguna_id', user.id)
        .order('diajukan_pada', ascending: false)
        .limit(1)
        .maybeSingle();
    final notification = await _client
        .from('notifikasi_akun')
        .select('pesan')
        .eq('pengguna_id', user.id)
        .order('dibuat_pada', ascending: false)
        .limit(1)
        .maybeSingle();
    return AuthAccountAccess(
      role: SihamaRole.fromAccessRole(profile['peran_akses'] as String),
      accountStatus: profile['status_akun'] as String,
      latestVerificationStatus: verification?['status'] as String?,
      requestedRole: verification?['peran_tujuan'] as String?,
      rejectionReason: verification?['alasan_penolakan'] as String?,
      notificationMessage: notification?['pesan'] as String?,
    );
  }

  /// Mendelegasikan proses keluar ke Supabase.
  @override
  Future<void> signOut() => _client.auth.signOut();
}
