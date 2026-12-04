import 'package:sihama/features/auth/domain/entities/auth_submission_result.dart';
import 'package:sihama/features/auth/domain/entities/sihama_role.dart';

/// Kontrak domain untuk operasi autentikasi tanpa mengikat UI ke penyedia tertentu.
/// OOP: abstraksi melalui antarmuka; implementasi dapat dipertukarkan (polimorfisme).
abstract interface class AuthRepository {
  /// Email akun yang sedang aktif, bila tersedia.
  String? get currentEmail;

  /// Nama akun aktif dari profil autentikasi, bila tersedia.
  String? get currentName;

  /// Mendaftar atau masuk sesuai [registering], lalu mengembalikan hasil autentikasi.
  Future<AuthSubmissionResult> submit({
    required bool registering,
    required String name,
    required String email,
    required String password,
  });

  /// Meminta pengiriman tautan reset kata sandi.
  Future<void> requestPasswordReset(String email);

  /// Mengganti kata sandi pada sesi pemulihan yang aktif.
  Future<void> updatePassword(String password);

  /// Memuat peran akun aktif; `null` bila tidak ada sesi.
  Future<SihamaRole?> currentRole();

  /// Memuat peran dan status akun untuk menentukan akses aplikasi.
  Future<AuthAccountAccess?> currentAccountAccess();

  /// Mengakhiri sesi aktif.
  Future<void> signOut();

  /// Memverifikasi kata sandi lalu meminta penghapusan akun aktif.
  Future<void> deleteCurrentAccount(String password);
}
