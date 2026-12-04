import 'package:material_ui/material_ui.dart';

import 'package:sihama/features/auth/domain/repositories/auth_repository.dart';

/// Layar untuk menetapkan kata sandi baru setelah tautan pemulihan diverifikasi.
/// OOP: pewarisan dari [StatefulWidget] dan komposisi repositori/UI.
class PasswordRecoveryScreen extends StatefulWidget {
  const PasswordRecoveryScreen({
    super.key,
    required this.authRepository,
    required this.onCompleted,
    required this.onCancel,
  });

  final AuthRepository authRepository;
  final Future<void> Function() onCompleted;
  final Future<void> Function() onCancel;

  /// Membuat state yang mengelola formulir kata sandi baru.
  @override
  State<PasswordRecoveryScreen> createState() => _PasswordRecoveryScreenState();
}

/// Mengenkapsulasi input dan status pengiriman kata sandi baru.
/// OOP: enkapsulasi state formulir dan komposisi kontrol UI.
class _PasswordRecoveryScreenState extends State<PasswordRecoveryScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmationController = TextEditingController();
  bool _isSubmitting = false;

  /// Melepas controller formulir saat layar dibuang.
  @override
  void dispose() {
    _passwordController.dispose();
    _confirmationController.dispose();
    super.dispose();
  }

  /// Menampilkan formulir dengan validasi dan status proses simpan.
  @override
  Widget build(BuildContext context) => Scaffold(
    // Warna berikut hanya mengubah latar dan teks pada layar pemulihan kata sandi.
    backgroundColor: const Color(0xFFF7F9F6),
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 430),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Buat kata sandi baru',
                    style: TextStyle(
                      color: Color(0xFF173F2D),
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Tautan email telah diverifikasi. Masukkan kata sandi baru '
                    'untuk akun SIHAMA Anda.',
                    style: TextStyle(color: Color(0xFF68786F), height: 1.4),
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    key: const ValueKey('recovery-password'),
                    controller: _passwordController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Kata sandi baru',
                    ),
                    validator: (value) => (value ?? '').length < 6
                        ? 'Kata sandi minimal 6 karakter.'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    key: const ValueKey('recovery-password-confirmation'),
                    controller: _confirmationController,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Ulangi kata sandi baru',
                    ),
                    validator: (value) =>
                        value != _passwordController.text
                        ? 'Konfirmasi kata sandi tidak cocok.'
                        : null,
                  ),
                  const SizedBox(height: 22),
                  FilledButton(
                    onPressed: _isSubmitting ? null : _submit,
                    child: _isSubmitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Simpan kata sandi'),
                  ),
                  TextButton(
                    onPressed: _isSubmitting ? null : widget.onCancel,
                    child: const Text('Batalkan pemulihan'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// Memvalidasi kecocokan kata sandi lalu menyimpan melalui repository.
  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    // Pemeriksaan mounted mencegah akses context setelah layar dilepas saat menunggu.
    try {
      await widget.authRepository.updatePassword(_passwordController.text);
      await widget.onCompleted();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Gagal memperbarui kata sandi: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}
