import 'package:sihama/features/auth/domain/entities/sihama_role.dart';

/// Hasil submit autentikasi: peran saat berhasil masuk atau pesan lanjutan.
/// OOP: enkapsulasi data hasil dalam objek domain.
class AuthSubmissionResult {
  const AuthSubmissionResult({this.role, this.message});

  final SihamaRole? role;
  final String? message;
}

/// Kesalahan autentikasi terstruktur agar lapisan UI dapat menampilkan detailnya.
/// OOP: enkapsulasi pesan dan metadata kegagalan; mengimplementasikan [Exception].
class AuthFailure implements Exception {
  const AuthFailure({required this.message, this.code, this.statusCode});

  final String message;
  final String? code;
  final String? statusCode;

  /// Mengembalikan pesan yang aman ditampilkan sebagai representasi kesalahan.
  @override
  String toString() => message;
}
