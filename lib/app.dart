import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:sihama/features/auth/data/repositories/supabase_auth_service.dart';
import 'package:sihama/features/auth/domain/entities/auth_submission_result.dart';
import 'package:sihama/features/auth/domain/entities/sihama_role.dart';
import 'package:sihama/features/auth/presentation/screens/auth_screen.dart';
import 'package:sihama/features/auth/presentation/screens/password_recovery_screen.dart';
import 'package:sihama/features/auth/domain/repositories/auth_repository.dart';
import 'package:sihama/core/constants/app_assets.dart';
import 'package:sihama/features/reports/data/datasources/report_image.dart';
import 'package:sihama/features/sihama/data/repositories/supabase_sihama_repository.dart';
import 'package:sihama/features/sihama/presentation/screens/sihama_shell.dart';
import 'package:sihama/features/admin/data/supabase_admin_repository.dart';

import 'core/theme/app_theme.dart';
import 'core/config/supabase_config.dart';
import 'shared/domain/repositories/sihama_repository.dart';

/// Widget akar yang mengatur sesi, autentikasi, dan tampilan utama SIHAMA.
/// OOP: pewarisan dari [StatefulWidget] dan komposisi widget serta repositori.
class SihamaApp extends StatefulWidget {
  const SihamaApp({super.key, this.repository, this.imagePicker});

  final SihamaRepository? repository;
  final ReportImagePicker? imagePicker;

  /// Membuat state privat untuk mengelola siklus hidup aplikasi.
  @override
  State<SihamaApp> createState() => _SihamaAppState();
}

/// Menyimpan status sesi dan merangkai layanan koneksi serta layar aplikasi.
/// OOP: enkapsulasi state dan komposisi layanan/repository.
class _SihamaAppState extends State<SihamaApp> {
  SihamaRole? _role;
  AuthAccountAccess? _accountAccess;
  final _scaffoldMessengerKey = GlobalKey<ScaffoldMessengerState>();
  InternetConnection? _internetConnection;
  StreamSubscription<InternetStatus>? _internetStatusSubscription;
  StreamSubscription<AuthState>? _authStateSubscription;
  InternetStatus? _internetStatus;
  late final bool _onlineMode = widget.repository == null;
  late final AuthRepository? _authService = _onlineMode
      ? SupabaseAuthService(Supabase.instance.client)
      : null;
  late final SihamaRepository _repository =
      widget.repository ?? SupabaseSihamaRepository(Supabase.instance.client);
  late final SupabaseAdminRepository? _adminRepository = _onlineMode
      ? SupabaseAdminRepository(Supabase.instance.client)
      : null;
  bool _checkingSession = true;
  bool _isPasswordRecovery = false;
  Object? _startupError;

  /// Menyiapkan listener autentikasi/koneksi dalam mode daring.
  @override
  void initState() {
    super.initState();
    if (_onlineMode) {
      // Pantau perubahan sesi dan jangkauan Supabase; mode demo melewati setup ini.
      _authStateSubscription = Supabase.instance.client.auth.onAuthStateChange
          .listen(_onAuthStateChanged);
      _internetConnection = InternetConnection.createInstance(
        checkInterval: const Duration(seconds: 5),
        useDefaultOptions: false,
        customCheckOptions: [
          InternetCheckOption(
            uri: Uri.parse(
              kIsWeb ? '${SupabaseConfig.url}/rest/v1' : SupabaseConfig.url,
              ),
            timeout: const Duration(seconds: 4),
            responseStatusFn: (response) =>
                response.statusCode >= 200 && response.statusCode < 500,
          ),
        ],
      );
      _internetStatusSubscription = _internetConnection!.onStatusChange.listen(
        _onInternetStatusChanged,
        onError: (Object error, StackTrace stackTrace) {
          if (!mounted) return;
          _scaffoldMessengerKey.currentState?.showSnackBar(
            SnackBar(
              content: Text('Status koneksi tidak dapat diperiksa: $error'),
              // Warna ini hanya untuk SnackBar galat koneksi pada layar akar.
              backgroundColor: Colors.deepOrange,
            ),
          );
        },
      );
      _restoreSession(showLoading: false);
    } else {
      _checkingSession = false;
    }
  }

  /// Memilih layar berdasarkan status pemulihan, autentikasi, dan peran.
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      scaffoldMessengerKey: _scaffoldMessengerKey,
      title: 'SIHAMA',
      debugShowCheckedModeBanner: false,
      // Tema diwariskan ke seluruh widget turunannya; palet file ini tidak diubah.
      theme: AppTheme.light,
      home: _checkingSession
          ? const _SihamaLoadingScreen()
          : _startupError != null
          ? _StartupErrorScreen(error: _startupError!, onRetry: _restoreSession)
          : _isPasswordRecovery
          ? PasswordRecoveryScreen(
              authRepository: _authService!,
              onCompleted: _completePasswordRecovery,
              onCancel: _cancelPasswordRecovery,
            )
          : _role == null
          ? AuthScreen(
              authService: _authService,
              onAuthenticated: (role) {
                if (_onlineMode) {
                  unawaited(_restoreSession(showLoading: false));
                } else {
                  setState(() {
                    _role = role;
                    _accountAccess = null;
                  });
                }
              },
            )
          : _onlineMode &&
                _accountAccess != null &&
                _accountAccess!.accountStatus != 'aktif'
          ? _AccountAccessNotice(
              access: _accountAccess!,
              onRefresh: () => _restoreSession(showLoading: false),
              onLogout: _logout,
            )
          : SihamaShell(
              key: ValueKey(_role),
              repository: _repository,
              adminRepository: _adminRepository,
              onAccountAccessChanged: () => _restoreSession(showLoading: false),
              imagePicker: widget.imagePicker,
              role: _role!,
              userName: _authService?.currentName,
              userEmail: _authService?.currentEmail,
              onDeleteAccount: _deleteAccount,
              onLogout: _logout,
            ),
    );
  }

  /// Memperbarui indikator koneksi dan memberi umpan balik setelah frame aktif.
  void _onInternetStatusChanged(InternetStatus status) {
    if (!mounted || status == _internetStatus) return;
    setState(() => _internetStatus = status);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final isConnected = status == InternetStatus.connected;
      _scaffoldMessengerKey.currentState
        ?..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Row(
              children: [
                Icon(
                  isConnected ? Icons.cloud_done_outlined : Icons.cloud_off,
                  color: Colors.white,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isConnected ? 'Terhubung ke layanan SIHAMA.' : 'SIHAMA tidak dapat dijangkau. Periksa koneksi internet.',
                  ),
                ),
              ],
            ),
            // Warna latar hanya membedakan status terhubung dan terputus pada pemberitahuan ini.
            backgroundColor: isConnected
                ? const Color(0xFF285E4D)
                : const Color(0xFF9B4038),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 4),
          ),
        );
    });
  }

  /// Memulihkan peran dari sesi Supabase dan menyimpan kegagalan untuk layar retry.
  Future<void> _restoreSession({bool showLoading = true}) async {
    if (showLoading && mounted) {
      setState(() {
        _checkingSession = true;
        _startupError = null;
      });
    }
    try {
      final access = await _authService!.currentAccountAccess();
      if (!mounted) return;
      setState(() {
        _accountAccess = access;
        _role = access?.role;
        _checkingSession = false;
        _startupError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _startupError = error;
        _checkingSession = false;
      });
    }
  }

  /// Mengarahkan UI sesuai peristiwa sesi autentikasi dari Supabase.
  void _onAuthStateChanged(AuthState state) {
    if (!mounted) return;
    if (state.event == AuthChangeEvent.passwordRecovery) {
      setState(() {
        _isPasswordRecovery = true;
        _role = null;
      });
    } else if (state.event == AuthChangeEvent.signedIn) {
      unawaited(_restoreSession(showLoading: false));
    } else if (state.event == AuthChangeEvent.signedOut) {
      _clearCachedMedia();
      setState(() {
        _isPasswordRecovery = false;
        _role = null;
        _accountAccess = null;
      });
    }
  }

  /// Menutup alur pemulihan kata sandi dan memuat kembali peran pengguna.
  Future<void> _completePasswordRecovery() async {
    final access = await _authService!.currentAccountAccess();
    if (!mounted) return;
    setState(() {
      _accountAccess = access;
      _role = access?.role;
      _isPasswordRecovery = false;
      _startupError = null;
    });
  }

  /// Membatalkan pemulihan dengan mengakhiri sesi lokal.
  Future<void> _cancelPasswordRecovery() async {
    await _authService?.signOut();
    if (!mounted) return;
    setState(() {
      _role = null;
      _isPasswordRecovery = false;
    });
  }

  /// Mengakhiri sesi dan membersihkan media lokal yang tersimpan.
  Future<void> _logout() async {
    await _authService?.signOut();
    _clearCachedMedia();
    if (mounted) {
      setState(() {
        _role = null;
        _accountAccess = null;
      });
    }
  }

  /// Menghapus akun melalui layanan autentikasi lalu mereset state pengguna.
  Future<void> _deleteAccount(String password) async {
    final authService = _authService;
    if (authService == null) {
      throw StateError('Penghapusan akun daring tidak tersedia.');
    }
    await authService.deleteCurrentAccount(password);
    _clearCachedMedia();
    if (mounted) {
      setState(() {
        _role = null;
        _accountAccess = null;
      });
    }
  }

  /// Mengosongkan cache media khusus repository Supabase.
  void _clearCachedMedia() {
    final repository = _repository;
    if (repository is SupabaseSihamaRepository) {
      repository.clearCachedMedia();
    }
  }

  /// Membatalkan listener dan koneksi saat state aplikasi dilepas.
  @override
  void dispose() {
    unawaited(_authStateSubscription?.cancel());
    unawaited(_internetStatusSubscription?.cancel());
    unawaited(_internetConnection?.dispose());
    super.dispose();
  }
}

/// Layar transisi saat sesi awal sedang diperiksa.
/// OOP: pewarisan dari [StatelessWidget] dan komposisi widget tampilan.
class _SihamaLoadingScreen extends StatelessWidget {
  const _SihamaLoadingScreen();

  /// Menampilkan identitas SIHAMA bersama indikator proses pemuatan.
  @override
  Widget build(BuildContext context) => Scaffold(
    // Warna berikut khusus latar, judul, indikator, dan teks layar pemuatan lokal.
    backgroundColor: const Color(0xFFF3F7F4),
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(
              AppAssets.logo,
              width: 180,
              height: 180,
              fit: BoxFit.contain,
            ),
            const SizedBox(height: 12),
            const Text(
              'SIHAMA',
              style: TextStyle(
                color: Color(0xFF173F2D),
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 24),
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(
                strokeWidth: 3,
                color: Color(0xFF285E4D),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'Menyiapkan aplikasi...',
              style: TextStyle(color: Color(0xFF68786F)),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Menampilkan kesalahan pemulihan sesi dan menyediakan aksi untuk mencoba lagi.
/// OOP: pewarisan dari [StatelessWidget] serta komposisi widget.
class _StartupErrorScreen extends StatelessWidget {
  const _StartupErrorScreen({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  /// Menyusun pesan kegagalan beserta tombol pemulihan sesi.
  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cloud_off_outlined, size: 40),
            const SizedBox(height: 12),
            const Text(
              'Tidak dapat memuat sesi SIHAMA',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            Text('$error', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ),
      ),
    ),
  );
}

class _AccountAccessNotice extends StatelessWidget {
  const _AccountAccessNotice({
    required this.access,
    required this.onRefresh,
    required this.onLogout,
  });

  final AuthAccountAccess access;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onLogout;

  @override
  Widget build(BuildContext context) {
    final isPending = access.accountStatus == 'menunggu_verifikasi';
    final title = isPending ? 'Verifikasi sedang ditinjau' : 'Akun nonaktif';
    final message = isPending
        ? access.notificationMessage ?? 'Akun Anda sedang menunggu verifikasi admin. Akses fitur SIHAMA akan tersedia setelah pengajuan ditinjau.'
        : access.notificationMessage ??
              'Akses akun Anda dinonaktifkan. Hubungi admin SIHAMA untuk informasi lebih lanjut.';
    return Scaffold(
      backgroundColor: const Color(0xFFF3F7F4),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 430),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.verified_user_outlined,
                      size: 38,
                      color: Color(0xFF285E4D),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      title,
                      style: const TextStyle(
                        color: Color(0xFF173F2D),
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(message),
                    if (access.requestedRole != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Peran yang diajukan: ${access.requestedRole == 'penyuluh' ? 'Penyuluh' : 'Mitra Toko'}',
                      ),
                    ],
                    if (access.rejectionReason != null &&
                        access.latestVerificationStatus == 'ditolak') ...[
                      const SizedBox(height: 12),
                      Text('Catatan admin: ${access.rejectionReason}'),
                    ],
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: onRefresh,
                        icon: const Icon(Icons.refresh_rounded),
                        label: const Text('Periksa status lagi'),
                      ),
                    ),
                    TextButton(
                      onPressed: onLogout,
                      child: const Text('Keluar dari akun'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
