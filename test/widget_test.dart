import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:sihama/app.dart';
import 'package:sihama/features/auth/domain/entities/auth_submission_result.dart';
import 'package:sihama/features/auth/domain/entities/sihama_role.dart';
import 'package:sihama/features/auth/domain/repositories/auth_repository.dart';
import 'package:sihama/features/auth/presentation/screens/auth_screen.dart';
import 'package:sihama/features/auth/presentation/screens/password_recovery_screen.dart';
import 'package:sihama/features/diagnosis/data/datasources/diagnosis_dataset.dart';
import 'package:sihama/features/diagnosis/domain/preliminary_diagnosis.dart';
import 'package:sihama/features/reports/data/datasources/report_image.dart';
import 'package:sihama/features/sihama/presentation/screens/sihama_shell.dart';
import 'package:sihama/shared/domain/repositories/sihama_repository.dart';
import 'package:sihama/shared/models/sihama_models.dart';

void main() {
  // Pengujian widget/fungsional: auth screen shows logo and validates email before signup.
  testWidgets('auth screen shows logo and validates email before signup', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    await tester.pumpWidget(
      MaterialApp(home: AuthScreen(onAuthenticated: (_) {})),
    );
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.byType(Image), findsOneWidget);
    final registrationToggle = find.text('Belum punya akun? Daftar');
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.ensureVisible(registrationToggle);
    await tester.tap(registrationToggle);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(1), 'invalid-email');
    final submitButton = find.text('Daftar');
    await tester.ensureVisible(submitButton);
    await tester.tap(submitButton);
    await tester.pumpAndSettle();

    expect(find.text('Masukkan alamat email yang valid.'), findsOneWidget);
  });

  // Pengujian widget/fungsional: signed-in users can request a password recovery email.
  testWidgets('signed-in users can request a password recovery email', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final authRepository = _MemoryAuthRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: AuthScreen(authService: authRepository, onAuthenticated: (_) {}),
      ),
    );
    await tester.pumpAndSettle();

    final emailField = find.byType(TextFormField).at(0);
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.enterText(emailField, 'pelapor@example.id');
    final recoveryButton = find.byKey(const ValueKey('auth-forgot-password'));
    await tester.ensureVisible(recoveryButton);
    await tester.tap(recoveryButton);
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(authRepository.passwordResetEmails, ['pelapor@example.id']);
    expect(
      find.text(
        'Jika email terdaftar, tautan pemulihan kata sandi telah dikirim.',
      ),
      findsOneWidget,
    );
  });

  // Pengujian widget/fungsional: password recovery requires matching new passwords.
  testWidgets('password recovery requires matching new passwords', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final authRepository = _MemoryAuthRepository();
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: PasswordRecoveryScreen(
          authRepository: authRepository,
          onCompleted: () async {
            completed = true;
          },
          onCancel: () async {},
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.enterText(
      find.byKey(const ValueKey('recovery-password')),
      'new-pass-123',
    );
    await tester.enterText(
      find.byKey(const ValueKey('recovery-password-confirmation')),
      'different-pass',
    );
    final saveButton = find.widgetWithText(FilledButton, 'Simpan kata sandi');
    await tester.tap(saveButton);
    await tester.pumpAndSettle();
    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Konfirmasi kata sandi tidak cocok.'), findsOneWidget);
    expect(completed, isFalse);

    await tester.enterText(
      find.byKey(const ValueKey('recovery-password-confirmation')),
      'new-pass-123',
    );
    await tester.tap(saveButton);
    await tester.pumpAndSettle();

    expect(authRepository.updatedPassword, 'new-pass-123');
    expect(completed, isTrue);
  });

  // Pengujian widget/fungsional: diagnosis dataset parses all bundled records.
  testWidgets('diagnosis dataset parses all bundled records', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final references = await tester.runAsync(() async {
      final source = await rootBundle.loadString(DiagnosisDataset.assetPath);
      return DiagnosisDataset.parse(source);
    });
    // Aserti: memvalidasi hasil yang diharapkan.
    expect(references, isNotNull);
    final dataset = references!;
    final aphids = dataset.singleWhere(
      (reference) => reference.slug == 'blattlaeuse',
    );

    expect(dataset, hasLength(79));
    expect(aphids.name, isNot(contains('Aphid')));
    expect(aphids.category, 'Hama');
    expect(aphids.typicalCauses, contains('semut'));
    expect(dataset.map((reference) => reference.slug).toSet(), hasLength(79));
  });

  // Pengujian widget/fungsional: initial symptoms rank matching indications and skip unmatched data.
  test(
    'initial symptoms rank matching indications and skip unmatched data',
    () {
      // Persiapan: menyiapkan data, repository, atau keadaan widget.
      const symptoms = [
        Symptom(id: 1, name: 'Daun menguning'),
        Symptom(id: 2, name: 'Bercak cokelat'),
        Symptom(id: 3, name: 'Gejala tidak dikenal'),
      ];
      const references = [
        DiagnosisReference(
          slug: 'disease-a',
          name: 'Penyakit A',
          category: 'Penyakit',
          shortDescription: '',
          affectedPlantParts: '',
          growthPhase: '',
          firstSymptoms: 'Daun menguning; Bercak cokelat',
          typicalCauses: '',
          moreInfo: '',
          symptomIds: [1, 2],
        ),
        DiagnosisReference(
          slug: 'disease-b',
          name: 'Penyakit B',
          category: 'Penyakit',
          shortDescription: '',
          affectedPlantParts: '',
          growthPhase: '',
          firstSymptoms: 'Daun menguning',
          typicalCauses: '',
          moreInfo: '',
          symptomIds: [1],
        ),
      ];

      // Aserti: memvalidasi hasil yang diharapkan.
      expect(
        preliminaryIndications(
          selectedSymptomIds: [1, 2],
          symptoms: symptoms,
          references: references,
        ),
        ['Penyakit A'],
      );
      expect(
        preliminaryIndications(
          selectedSymptomIds: [3],
          symptoms: symptoms,
          references: references,
        ),
        isEmpty,
      );
      expect(
        preliminaryIndications(
          selectedSymptomIds: [],
          symptoms: symptoms,
          references: references,
        ),
        isEmpty,
      );
    },
  );

  // Pengujian widget/fungsional: adviser can add a persistent diagnosis reference.
  testWidgets('adviser can add a persistent diagnosis reference', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final repository = _MemoryRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: SihamaShell(repository: repository, role: SihamaRole.penyuluh),
      ),
    );
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.tap(find.text('Basis Data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah referensi'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'powdery-mildew');
    await tester.enterText(fields.at(1), 'Embun tepung');
    await tester.enterText(fields.at(2), 'Penyakit / jamur');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(repository.diagnosisReferences.single.name, 'Embun tepung');
  });

  testWidgets('diagnosis tab loads and refreshes only while visible', (
    WidgetTester tester,
  ) async {
    final repository = _MemoryRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: SihamaShell(repository: repository, role: SihamaRole.penyuluh),
      ),
    );
    await tester.pumpAndSettle();
    expect(repository.diagnosisReferenceReadCount, 0);

    await tester.tap(find.text('Basis Data'));
    await tester.pumpAndSettle();
    expect(repository.diagnosisReferenceReadCount, 1);

    await tester.tap(find.text('Notifikasi'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(repository.diagnosisReferenceReadCount, 1);
  });

  // Pengujian widget/fungsional: diagnosis dropdown searches symptoms and shows matching onset.
  testWidgets('diagnosis dropdown searches symptoms and shows matching onset', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final repository = _MemoryRepository();
    repository.diagnosisReferences.addAll(const [
      DiagnosisReference(
        slug: 'antraknosa',
        name: 'Antraknosa',
        category: 'Penyakit / jamur',
        shortDescription: 'Infeksi jamur pada tanaman.',
        affectedPlantParts: 'Daun dan batang',
        growthPhase: 'Semua fase',
        firstSymptoms: 'Bercak cokelat cekung pada daun.',
        typicalCauses: 'Kondisi lembap berkepanjangan.',
        moreInfo: '',
      ),
      DiagnosisReference(
        slug: 'kutu-daun',
        name: 'Kutu daun',
        category: 'Hama',
        shortDescription: 'Serangga kecil pada tunas.',
        affectedPlantParts: 'Tunas muda',
        growthPhase: 'Fase pertumbuhan',
        firstSymptoms: 'Kelompok serangga kecil di ujung tunas.',
        typicalCauses: 'Tanaman terinfeksi.',
        moreInfo: '',
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: SihamaShell(repository: repository, role: SihamaRole.penyuluh),
      ),
    );
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.tap(find.text('Padi sawah - Petak Utara'));
    await tester.pumpAndSettle();

    final diagnosisPicker = find.byKey(const ValueKey('diagnosis-picker'));
    await tester.ensureVisible(diagnosisPicker);
    await tester.tap(diagnosisPicker);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('diagnosis-search')),
      'cokelat',
    );
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Antraknosa'), findsOneWidget);
    expect(find.text('Kutu daun'), findsNothing);
    await tester.tap(find.text('Antraknosa'));
    await tester.pumpAndSettle();
    expect(find.text('Bercak cokelat cekung pada daun.'), findsOneWidget);

    await tester.ensureVisible(find.text('Kocide 54 WDG'));
    await tester.tap(find.text('Kocide 54 WDG'));
    await tester.pumpAndSettle();
    final recommendationField = find.byWidgetPredicate(
      (widget) =>
          widget is TextField &&
          widget.decoration?.hintText ==
              'Tulis rekomendasi yang akan diterima petani',
    );
    await tester.enterText(recommendationField, 'Pantau kelembapan tanaman.');
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Simpan Diagnosis'));
    await tester.pumpAndSettle();
    expect(repository.reports.first.diagnosis, 'Antraknosa');
    expect(
      repository.diagnosisReferences
          .singleWhere((reference) => reference.slug == 'antraknosa')
          .medicineIds,
      [1],
    );
  });

  // Pengujian widget/fungsional: reporter can search and select dataset initial symptoms.
  testWidgets('reporter can search and select dataset initial symptoms', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final repository = _MemoryRepository();
    repository.diagnosisReferences.addAll(const [
      DiagnosisReference(
        slug: 'antraknosa',
        name: 'Antraknosa',
        category: 'Penyakit / jamur',
        shortDescription: 'Infeksi jamur pada tanaman.',
        affectedPlantParts: 'Daun dan batang',
        growthPhase: 'Semua fase',
        firstSymptoms:
            'Bercak cokelat cekung pada daun; Daun menguning di ujung.',
        typicalCauses: 'Kondisi lembap berkepanjangan.',
        moreInfo: '',
      ),
      DiagnosisReference(
        slug: 'kutu-daun',
        name: 'Kutu daun',
        category: 'Hama',
        shortDescription: 'Serangga kecil pada tunas.',
        affectedPlantParts: 'Tunas muda',
        growthPhase: 'Fase pertumbuhan',
        firstSymptoms: 'Kelompok serangga kecil di ujung tunas.',
        typicalCauses: 'Tanaman terinfeksi.',
        moreInfo: '',
      ),
    ]);

    await tester.pumpWidget(SihamaApp(repository: repository));
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buat Laporan Sekarang'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-symptom-picker')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('symptom-search')),
      'menguning',
    );
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Daun menguning di ujung.'), findsOneWidget);
    expect(find.text('Bercak cokelat cekung pada daun'), findsNothing);
    expect(find.text('Kelompok serangga kecil di ujung tunas.'), findsNothing);
    await tester.tap(find.text('Daun menguning di ujung.'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terapkan gejala (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Daun menguning di ujung.'), findsOneWidget);
  });

  // Pengujian widget/fungsional: diagnosis detail stays left aligned on narrow screens.
  testWidgets('diagnosis detail stays left aligned on narrow screens', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    final repository = _MemoryRepository();
    repository.diagnosisReferences.add(
      const DiagnosisReference(
        slug: 'agas-jamur',
        name: 'Agas jamur (lalat hitam media tanam)',
        category: 'Hama',
        shortDescription: 'Lalat hitam kecil yang larvanya memakan rambut akar dan bahan organik di substrat yang lembap.',
        affectedPlantParts: 'Rambut akar; permukaan substrat',
        growthPhase: 'Semua fase; terutama saat substrat terus lembap',
        firstSymptoms:
            'Lalat hitam kecil beterbangan; pertumbuhan sedikit melambat',
        typicalCauses: 'Permukaan substrat terlalu lembap; bahan organik menjadi sumber makanan larva',
        moreInfo: 'https://plantclue.com/a-very-long-diagnosis-reference-url/',
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: SihamaShell(repository: repository, role: SihamaRole.penyuluh),
      ),
    );
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.tap(find.text('Basis Data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agas jamur (lalat hitam media tanam)'));
    await tester.pumpAndSettle();

    final labelPosition = tester.getTopLeft(
      find.text('Bagian tanaman terdampak'),
    );
    final valuePosition = tester.getTopLeft(find.text('Rambut akar'));
    // Aserti: memvalidasi hasil yang diharapkan.
    expect((labelPosition.dx - valuePosition.dx).abs(), lessThan(20));
    expect(tester.takeException(), isNull);

    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  // Pengujian widget/fungsional: report image validation accepts only supported image formats.
  test('report image validation accepts only supported image formats', () {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final png = ReportImage(name: 'plant.PNG', bytes: _samplePng);
    final jpeg = ReportImage(
      name: 'plant.jpeg',
      bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
    );
    final jpg = ReportImage(
      name: 'plant.jpg',
      bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xD9]),
    );

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(validateReportImage(png), isNull);
    expect(validateReportImage(jpeg), isNull);
    expect(validateReportImage(jpg), isNull);
    expect(
      validateReportImage(ReportImage(name: 'notes.pdf', bytes: _samplePng)),
      isNotNull,
    );
    expect(
      validateReportImage(
        ReportImage(
          name: 'fake.jpg',
          bytes: Uint8List.fromList([
            0x89,
            0x50,
            0x4E,
            0x47,
            0x0D,
            0x0A,
            0x1A,
            0x0A,
          ]),
        ),
      ),
      isNotNull,
    );
    expect(
      validateReportImage(
        ReportImage(
          name: 'large.png',
          bytes: Uint8List(maxReportImageBytes + 1),
        ),
      ),
      'Ukuran foto maksimal 5 MB.',
    );
  });

  // Pengujian widget/fungsional: report image bytes survive the repository map conversion.
  test('report image bytes survive the repository map conversion', () {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final report = CropReport(
      id: 'L-1001',
      crop: 'Padi',
      location: 'Petak Utara',
      description: 'Daun menguning',
      date: DateTime(2025, 5, 15),
      status: 'Diajukan',
      photoBytes: _samplePng,
    );

    final restored = CropReport.fromMap(report.toMap());
    // Aserti: memvalidasi hasil yang diharapkan.
    expect(restored.photoBytes, orderedEquals(_samplePng));
  });

  // Pengujian widget/fungsional: market order map conversion preserves item details and total.
  test('market order map conversion preserves item details and total', () {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final order = MarketOrder(
      id: 'P-1001',
      customerName: 'Budi Santoso',
      date: DateTime(2025, 5, 13),
      status: 'Dipesan',
      customerPhone: '08123456789',
      deliveryAddress: 'Jl. Raya Bogor No. 10',
      items: const [
        MarketOrderItem(
          productId: 2,
          productName: 'Nordox 56 WP',
          quantity: 2,
          unitPrice: 72000,
        ),
      ],
    );

    final restored = MarketOrder.fromMap(order.toMap());

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(restored.id, order.id);
    expect(restored.status, 'Dipesan');
    expect(restored.customerPhone, '08123456789');
    expect(restored.deliveryAddress, 'Jl. Raya Bogor No. 10');
    expect(restored.total, 144000);
    expect(restored.items.single.productName, 'Nordox 56 WP');
    expect(restored.items.single.quantity, 2);

    final oldMap = Map<String, Object?>.from(order.toMap())
      ..remove('customer_phone')
      ..remove('delivery_address');
    final restoredOldOrder = MarketOrder.fromMap(oldMap);
    expect(restoredOldOrder.customerPhone, isEmpty);
    expect(restoredOldOrder.deliveryAddress, isEmpty);
  });

  // Pengujian widget/fungsional: diagnosis reference map conversion preserves medicine relations.
  test('diagnosis reference map conversion preserves medicine relations', () {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    const reference = DiagnosisReference(
      slug: 'antraknosa',
      name: 'Antraknosa',
      category: 'Penyakit / jamur',
      shortDescription: 'Infeksi jamur pada tanaman.',
      affectedPlantParts: 'Daun',
      growthPhase: 'Semua fase',
      firstSymptoms: 'Bercak cokelat',
      typicalCauses: 'Kondisi lembap.',
      moreInfo: '',
      symptomIds: [4, 8],
      medicineIds: [2, 5],
    );

    final restored = DiagnosisReference.fromMap(reference.toMap());

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(restored.medicineIds, [2, 5]);
    expect(restored.symptomIds, [4, 8]);
  });

  // Pengujian widget/fungsional: SIHAMA navigation opens the requested sections.
  testWidgets('SIHAMA navigation opens the requested sections', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    await tester.pumpWidget(SihamaApp(repository: _MemoryRepository()));
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Budi Santoso'), findsOneWidget);
    expect(find.text('Laporan Terakhir'), findsOneWidget);
    expect(find.text('Buat Laporan Sekarang'), findsOneWidget);

    await tester.tap(find.byTooltip('Percakapan'));
    await tester.pumpAndSettle();
    expect(find.text('Percakapan'), findsOneWidget);
    expect(
      find.text('Belum ada pesan. Ketuk untuk memulai percakapan.'),
      findsOneWidget,
    );
    await tester.tap(find.byTooltip('Kembali'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Notifikasi'));
    await tester.pumpAndSettle();
    expect(find.text('Status Pesanan'), findsOneWidget);
    expect(find.text('Pesanan P-2201'), findsOneWidget);
    expect(find.textContaining('SIH-240618'), findsOneWidget);
    expect(find.textContaining('L-1042'), findsNothing);

    await tester.tap(find.text('Laporan'));
    await tester.pumpAndSettle();
    expect(find.text('Riwayat laporan'), findsOneWidget);
    expect(find.text('Padi sawah - Petak Utara'), findsOneWidget);
    await tester.tap(find.text('Selesai Ditinjau'));
    await tester.pumpAndSettle();
    expect(find.text('Belum ada laporan'), findsOneWidget);
    await tester.tap(find.text('Diajukan').first);
    await tester.pumpAndSettle();
    expect(find.text('Padi sawah - Petak Utara'), findsOneWidget);

    await tester.tap(find.text('AgriMarket'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Pemesanan akan tersedia setelah laporan tanaman selesai ditinjau.',
      ),
      findsOneWidget,
    );
    expect(find.text('Kocide 54 WDG'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'kocide');
    await tester.pumpAndSettle();
    expect(find.text('Kocide 54 WDG'), findsOneWidget);
    expect(find.text('Nordox 56 WP'), findsNothing);
    await tester.enterText(find.byType(TextField), '');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Profil'));
    await tester.pumpAndSettle();
    expect(find.text('Budi Santoso'), findsOneWidget);
    await tester.tap(find.byTooltip('Edit profil'));
    await tester.pumpAndSettle();
    final profileFields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(profileFields.at(0), 'Budi Santoso');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Budi Santoso'), findsOneWidget);

    expect(find.text('Budi Santoso'), findsOneWidget);
  });

  // Pengujian widget/fungsional: reporter sees report status as read-only when editing.
  testWidgets('reporter sees report status as read-only when editing', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    await tester.pumpWidget(SihamaApp(repository: _MemoryRepository()));
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Laporan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Padi sawah - Petak Utara'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ubah Gejala'));
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Status laporan'), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
  });

  // Pengujian widget/fungsional: chat composer hides the unavailable attachment action.
  testWidgets('chat composer hides the unavailable attachment action', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    await tester.pumpWidget(SihamaApp(repository: _MemoryRepository()));
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Percakapan'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.text('Belum ada pesan. Ketuk untuk memulai percakapan.'),
    );
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Tulis pesan...'), findsOneWidget);
    expect(find.byIcon(Icons.add_photo_alternate_outlined), findsNothing);
    expect(find.text('Ubah gejala'), findsNothing);
    await tester.enterText(find.byType(TextField).last, 'Pesan uji');
    await tester.tap(find.byIcon(Icons.send_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Pesan uji'), findsOneWidget);
    expect(find.textContaining('Pesan gagal disimpan'), findsNothing);
  });

  // Pengujian widget/fungsional: all roles show account identity and data-backed notifications.
  testWidgets('all roles show account identity and data-backed notifications', (
    WidgetTester tester,
  ) async {
    for (final role in SihamaRole.values.where(
      (role) => role != SihamaRole.admin,
    )) {
      // Persiapan: menyiapkan data, repository, atau keadaan widget.
      final repository = _MemoryRepository()
        ..profile = null
        ..orders.clear();
      if (role == SihamaRole.mitraToko) {
        repository.orders.add(
          MarketOrder(
            id: 'P-AKTUAL',
            customerName: 'Nama Akun Aktual',
            date: DateTime(2025, 6, 20, 10),
            status: 'Dipesan',
            items: const [],
          ),
        );
      }
      if (role == SihamaRole.pelapor) {
        repository.notifications.add(
          SihamaNotification(
            id: -1,
            title: 'Informasi akun',
            message: 'Laporan uji dihapus otomatis.',
            date: DateTime(2025, 6, 21),
            isRead: false,
            accountNotification: true,
          ),
        );
      }
      await tester.pumpWidget(
        MaterialApp(
          home: SihamaShell(
            key: ValueKey(role),
            repository: repository,
            role: role,
            userName: 'Nama Akun Aktual',
            userEmail: 'akun@example.com',
          ),
        ),
      );
      await tester.pumpAndSettle();

      if (role == SihamaRole.pelapor) {
        // Aserti: memvalidasi hasil yang diharapkan.
        expect(find.text('Nama Akun Aktual'), findsOneWidget);
      }
      // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
      await tester.tap(find.text('Notifikasi').last);
      await tester.pumpAndSettle();
      expect(find.text('L-1042'), findsNothing);
      expect(find.text('Ir. Siti Rahmawati'), findsNothing);
      expect(find.text('Stok produk menipis'), findsNothing);
      expect(find.text('Tandai dibaca'), findsNothing);
      expect(find.text('2'), findsNothing);
      if (role == SihamaRole.mitraToko) {
        expect(find.text('Pesanan P-AKTUAL perlu diproses'), findsOneWidget);
      }
      if (role == SihamaRole.pelapor) {
        expect(find.text('Laporan uji dihapus otomatis.'), findsOneWidget);
      }

      await tester.tap(find.text('Profil').last);
      await tester.pumpAndSettle();
      expect(find.text('Nama Akun Aktual'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('akun@example.com'), 200);
      expect(find.text('akun@example.com'), findsOneWidget);
    }
  });

  // Pengujian widget/fungsional: role-specific profile fields are saved for advisers and shops.
  testWidgets('role-specific profile fields are saved for advisers and shops', (
    WidgetTester tester,
  ) async {
    for (final role in [SihamaRole.penyuluh, SihamaRole.mitraToko]) {
      // Persiapan: menyiapkan data, repository, atau keadaan widget.
      final repository = _MemoryRepository()..profile = null;
      await tester.pumpWidget(
        MaterialApp(
          home: SihamaShell(
            key: ValueKey(role),
            repository: repository,
            role: role,
            userName: 'Akun ${role.label}',
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      final createProfileButton = find.ancestor(
        of: find.text('Buat profil'),
        matching: find.byType(FilledButton),
      );
      final profileList = find.ancestor(
        of: createProfileButton,
        matching: find.byType(ListView),
      );
      await tester.drag(profileList, const Offset(0, -350));
      await tester.pumpAndSettle();
      await tester.ensureVisible(createProfileButton);
      await tester.tap(createProfileButton);
      await tester.pumpAndSettle();

      final dialog = find.byType(AlertDialog);
      await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextFormField)).at(0),
        'Nama ${role.label}',
      );
      await tester.enterText(
        find.descendant(of: dialog, matching: find.byType(TextFormField)).at(2),
        'Bogor',
      );
      if (role == SihamaRole.penyuluh) {
        await tester.enterText(
          find.byKey(const ValueKey('profile-certification')),
          'SERT-123',
        );
        await tester.enterText(
          find.byKey(const ValueKey('profile-institution')),
          'Dinas Pertanian',
        );
      } else {
        await tester.enterText(
          find.byKey(const ValueKey('profile-shop-name')),
          'Toko Tani',
        );
        await tester.enterText(
          find.byKey(const ValueKey('profile-legality')),
          'NIB-456',
        );
      }
      await tester.tap(find.text('Simpan'));
      await tester.pumpAndSettle();

      // Aserti: memvalidasi hasil yang diharapkan.
      expect(repository.profile?.name, 'Nama ${role.label}');
      if (role == SihamaRole.penyuluh) {
        expect(repository.profile?.certification, 'SERT-123');
        expect(repository.profile?.institution, 'Dinas Pertanian');
      } else {
        expect(repository.profile?.shopName, 'Toko Tani');
        expect(repository.profile?.legality, 'NIB-456');
      }
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpAndSettle();
    }
  });

  // Pengujian widget/fungsional: registered name replaces the default profile name.
  testWidgets('registered name replaces the default profile name', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final repository = _MemoryRepository()
      ..profile = const FarmerProfile(
        name: 'Pengguna SIHAMA',
        role: 'Petani',
        region: '',
        phone: '',
        address: '',
      );
    await tester.pumpWidget(
      MaterialApp(
        home: SihamaShell(
          repository: repository,
          role: SihamaRole.pelapor,
          userName: 'Abian Terdaftar',
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.tap(find.text('Profil').last);
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Abian Terdaftar'), findsOneWidget);
    expect(find.text('Pengguna SIHAMA'), findsNothing);
  });

  // Pengujian widget/fungsional: refreshes shared account data every five seconds.
  testWidgets('refreshes shared account data every five seconds', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final repository = _MemoryRepository();
    await tester.pumpWidget(
      MaterialApp(
        home: SihamaShell(repository: repository, role: SihamaRole.pelapor),
      ),
    );
    await tester.pumpAndSettle();
    // Aserti: memvalidasi hasil yang diharapkan.
    expect(repository.reportReadCount, 1);

    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
    expect(repository.reportReadCount, greaterThan(1));
  });

  // Pengujian widget/fungsional: all account roles can open account deletion.
  testWidgets('all account roles can open account deletion', (
    WidgetTester tester,
  ) async {
    for (final role in SihamaRole.values.where(
      (role) => role != SihamaRole.admin,
    )) {
      // Persiapan: menyiapkan data, repository, atau keadaan widget.
      await tester.pumpWidget(
        MaterialApp(
          home: SihamaShell(
            key: ValueKey(role),
            repository: _MemoryRepository(),
            role: role,
            onDeleteAccount: (_) async {},
          ),
        ),
      );
      await tester.pumpAndSettle();
      // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
      await tester.tap(find.text('Profil').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Hapus akun'),
        200,
        scrollable: find.byType(Scrollable).first,
      );

      // Aserti: memvalidasi hasil yang diharapkan.
      expect(find.text('Hapus akun'), findsOneWidget);
    }
  });

  // Pengujian widget/fungsional: account deletion requires two confirmations, password, and five seconds.
  testWidgets(
    'account deletion requires two confirmations, password, and five seconds',
    (WidgetTester tester) async {
      // Persiapan: menyiapkan data, repository, atau keadaan widget.
      final repository = _MemoryRepository();
      var logoutCalled = false;
      await tester.pumpWidget(
        MaterialApp(
          home: SihamaShell(
            repository: repository,
            role: SihamaRole.pelapor,
            onLogout: () async => logoutCalled = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
      await tester.tap(find.text('Profil').last);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Hapus akun'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.text('Hapus akun'));
      await tester.pumpAndSettle();
      // Aserti: memvalidasi hasil yang diharapkan.
      expect(find.text('Langkah 1 dari 2'), findsOneWidget);

      await tester.tap(find.text('Lanjutkan'));
      await tester.pumpAndSettle();
      expect(find.text('Langkah 2 dari 2'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), 'password-uji');
      await tester.enterText(find.byType(TextFormField).at(1), 'HAPUS AKUN');

      final waitingButton = find.widgetWithText(FilledButton, 'Tunggu 5s');
      expect(waitingButton, findsOneWidget);
      expect(tester.widget<FilledButton>(waitingButton).onPressed, isNull);
      for (var second = 0; second < 5; second++) {
        await tester.pump(const Duration(seconds: 1));
      }

      final deleteButton = find.widgetWithText(FilledButton, 'Hapus akun');
      await tester.enterText(find.byType(TextFormField).at(1), 'HAPUS');
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      expect(find.text('Ketik HAPUS AKUN dengan tepat.'), findsOneWidget);
      expect(repository.profile, isNotNull);

      await tester.enterText(find.byType(TextFormField).at(1), 'HAPUS AKUN');
      await tester.tap(deleteButton);
      await tester.pumpAndSettle();
      expect(repository.profile, isNull);
      expect(logoutCalled, isTrue);
    },
  );

  // Pengujian widget/fungsional: product search filters by name, category, and clears.
  testWidgets('product search filters by name, category, and clears', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    await tester.pumpWidget(SihamaApp(repository: _MemoryRepository()));
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.tap(find.text('Mitra Toko'));
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Produk'));
    await tester.pumpAndSettle();

    final search = find.byKey(const ValueKey('market-product-search'));
    await tester.enterText(search, '  fungisida  ');
    await tester.pumpAndSettle();
    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Score 250 EC'), findsOneWidget);
    expect(find.text('Kocide 54 WDG'), findsNothing);

    await tester.enterText(search, 'kocide');
    await tester.pumpAndSettle();
    expect(find.text('Kocide 54 WDG'), findsOneWidget);
    expect(find.text('Nordox 56 WP'), findsNothing);

    await tester.tap(find.byTooltip('Hapus pencarian produk'));
    await tester.pumpAndSettle();
    expect(find.text('Nordox 56 WP'), findsOneWidget);
  });

  // Pengujian widget/fungsional: shop management list excludes products owned by other shops.
  testWidgets('shop management list excludes products owned by other shops', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final repository = _MemoryRepository();
    final otherShopProduct = repository.products.first;
    repository.products[0] = MarketProduct(
      id: otherShopProduct.id,
      name: otherShopProduct.name,
      category: otherShopProduct.category,
      price: otherShopProduct.price,
      stock: otherShopProduct.stock,
      createdBy: 'another-shop',
      isOwnedByCurrentUser: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: SihamaShell(repository: repository, role: SihamaRole.mitraToko),
      ),
    );
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.tap(find.text('Produk'));
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Kocide 54 WDG'), findsNothing);
    expect(find.text('Nordox 56 WP'), findsOneWidget);
  });

  testWidgets('empty shop explains how to add orderable products', (
    WidgetTester tester,
  ) async {
    final repository = _MemoryRepository()..products.clear();
    await tester.pumpWidget(
      MaterialApp(
        home: SihamaShell(repository: repository, role: SihamaRole.mitraToko),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Produk'));
    await tester.pumpAndSettle();

    expect(find.text('Toko belum memiliki produk'), findsOneWidget);
    expect(
      find.text('Tambahkan produk beserta stok agar pelapor dapat memesannya.'),
      findsOneWidget,
    );
    expect(find.text('Tambah produk'), findsOneWidget);
  });

  // Pengujian widget/fungsional: checkout cart cannot mix products from different shops.
  testWidgets('checkout cart cannot mix products from different shops', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final repository = _MemoryRepository();
    final report = repository.reports.first;
    repository.reports[0] = report.copyWith(status: 'Selesai Ditinjau');
    final otherShopProduct = repository.products[1];
    repository.products[1] = MarketProduct(
      id: otherShopProduct.id,
      name: otherShopProduct.name,
      category: otherShopProduct.category,
      price: otherShopProduct.price,
      stock: otherShopProduct.stock,
      createdBy: 'another-shop',
    );

    await tester.pumpWidget(SihamaApp(repository: repository));
    await tester.pumpAndSettle();
    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AgriMarket'));
    await tester.pumpAndSettle();

    final firstShopProduct = find.byTooltip(
      'Tambah Kocide 54 WDG ke keranjang',
    );
    await tester.ensureVisible(firstShopProduct);
    await tester.tap(firstShopProduct);
    await tester.pumpAndSettle();
    final secondShopProduct = find.byTooltip(
      'Tambah Nordox 56 WP ke keranjang',
    );
    await tester.ensureVisible(secondShopProduct);
    await tester.tap(secondShopProduct);
    await tester.pumpAndSettle();

    // Aserti: memvalidasi hasil yang diharapkan.
    expect(
      find.text('Satu pesanan hanya dapat berisi produk dari satu toko.'),
      findsOneWidget,
    );
    expect(find.textContaining('Lanjutkan pesanan (1)'), findsOneWidget);
  });

  // Pengujian widget/fungsional: AgriMarket groups diagnosis recommendations and tracks quantity.
  testWidgets(
    'AgriMarket groups diagnosis recommendations and tracks quantity',
    (WidgetTester tester) async {
      // Persiapan: menyiapkan data, repository, atau keadaan widget.
      final repository = _MemoryRepository();
      final report = repository.reports.first;
      repository.reports[0] = CropReport(
        id: report.id,
        crop: report.crop,
        location: report.location,
        description: report.description,
        date: report.date,
        status: 'Selesai Ditinjau',
        recommendation: 'Obat yang disarankan: Nordox 56 WP',
      );

      await tester.pumpWidget(SihamaApp(repository: repository));
      await tester.pumpAndSettle();
      // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
      await tester.ensureVisible(find.text('Masuk'));
      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('AgriMarket'));
      await tester.pumpAndSettle();

      // Aserti: memvalidasi hasil yang diharapkan.
      expect(find.text('Direkomendasikan'), findsNWidgets(2));
      expect(find.text('Nordox 56 WP'), findsOneWidget);
      expect(
        find.text(
          'Pemesanan akan tersedia setelah laporan tanaman selesai ditinjau.',
        ),
        findsNothing,
      );

      await tester.drag(find.byType(ListView).first, const Offset(0, -250));
      await tester.pumpAndSettle();
      final addToCart = find.byTooltip('Tambah Nordox 56 WP ke keranjang');
      await tester.ensureVisible(addToCart);
      await tester.tap(addToCart);
      await tester.pumpAndSettle();
      expect(find.textContaining('Lanjutkan pesanan (1)'), findsOneWidget);

      await tester.tap(find.byTooltip('Kurangi Nordox 56 WP dari keranjang'));
      await tester.pumpAndSettle();
      expect(find.text('Keranjang kosong'), findsOneWidget);
    },
  );

  // Pengujian widget/fungsional: Mitra Toko can create, edit, and delete products.
  testWidgets('Mitra Toko can create, edit, and delete products', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final repository = _MemoryRepository();
    var productImagePicked = false;
    await tester.pumpWidget(
      SihamaApp(
        repository: repository,
        imagePicker: () async {
          productImagePicked = true;
          return ReportImage(name: 'product.png', bytes: _samplePng);
        },
      ),
    );
    await tester.pumpAndSettle();

    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.tap(find.text('Mitra Toko'));
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Produk'));
    await tester.pumpAndSettle();
    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Produk & Stok'), findsOneWidget);

    await tester.tap(find.text('Tambah produk'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Produk'), findsOneWidget);
    final productFields = find.byType(TextFormField);
    await tester.enterText(productFields.at(0), 'Z-Pupuk uji');
    await tester.enterText(productFields.at(1), '12500');
    await tester.enterText(productFields.at(2), '12');
    await tester.enterText(productFields.at(3), 'Pupuk untuk uji produk.');
    final uploadPhoto = find.text('Unggah foto produk');
    await tester.drag(find.byType(ListView).last, const Offset(0, -240));
    await tester.pumpAndSettle();
    final imagePickerTarget = find.ancestor(
      of: uploadPhoto,
      matching: find.byType(InkWell),
    );
    await tester.ensureVisible(imagePickerTarget);
    await tester.tap(imagePickerTarget);
    await tester.pumpAndSettle();
    expect(productImagePicked, isTrue);
    await tester.tap(find.text('Simpan Produk'));
    await tester.pumpAndSettle();
    expect(find.text('Tambah Produk'), findsNothing);
    expect(
      repository.products.any((product) => product.name == 'Z-Pupuk uji'),
      isTrue,
    );
    await tester.scrollUntilVisible(
      find.text('Z-Pupuk uji'),
      240,
      scrollable: find
          .byWidgetPredicate(
            (widget) =>
                widget is Scrollable &&
                widget.axisDirection == AxisDirection.down,
          )
          .last,
    );
    await tester.pumpAndSettle();
    expect(find.text('Z-Pupuk uji'), findsOneWidget);
    expect(find.text('Stok 12 · Tersedia'), findsOneWidget);

    await tester.ensureVisible(find.text('Z-Pupuk uji'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Aksi produk').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit produk'));
    await tester.pumpAndSettle();
    expect(find.text('Ubah Produk'), findsOneWidget);
    final editProductFields = find.byType(TextFormField);
    await tester.enterText(editProductFields.at(0), 'Z-Pupuk diperbarui');
    await tester.tap(find.text('Simpan Perubahan'));
    await tester.pumpAndSettle();
    expect(find.text('Z-Pupuk diperbarui'), findsOneWidget);

    await tester.ensureVisible(find.text('Z-Pupuk diperbarui'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Aksi produk').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus produk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Z-Pupuk diperbarui'), findsNothing);
  });

  // Pengujian widget/fungsional: Penyuluh can access reports, disease references, and notifications.
  testWidgets(
    'Penyuluh can access reports, disease references, and notifications',
    (WidgetTester tester) async {
      // Persiapan: menyiapkan data, repository, atau keadaan widget.
      final repository = _MemoryRepository();
      repository.notifications.add(
        SihamaNotification(
          id: 1,
          title: 'Laporan SIH-240618 menunggu peninjauan',
          message: 'Laporan baru menunggu peninjauan.',
          date: DateTime(2025, 6, 18, 8, 24),
          reportId: 'SIH-240618',
        ),
      );
      final diagnosisReference = await tester.runAsync(() async {
        final source = await rootBundle.loadString(DiagnosisDataset.assetPath);
        return DiagnosisDataset.parse(source).singleWhere(
          (reference) => reference.name == 'Bercak daun bakteri / layu bakteri',
        );
      });
      repository.diagnosisReferences.add(diagnosisReference!);
      await tester.pumpWidget(SihamaApp(repository: repository));
      await tester.pumpAndSettle();

      // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
      await tester.tap(find.text('Penyuluh'));
      await tester.ensureVisible(find.text('Masuk'));
      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();
      // Aserti: memvalidasi hasil yang diharapkan.
      expect(find.text('Laporan Masuk'), findsWidgets);

      await tester.tap(find.text('Basis Data'));
      await tester.pumpAndSettle();
      expect(find.text('Basis Data Gejala-Penyakit'), findsOneWidget);
      expect(find.text('Bercak daun bakteri / layu bakteri'), findsOneWidget);

      await tester.tap(find.text('Notifikasi'));
      await tester.pumpAndSettle();
      expect(find.text('Notifikasi'), findsWidgets);
      expect(
        find.text('Laporan SIH-240618 menunggu peninjauan'),
        findsOneWidget,
      );
    },
  );

  // Pengujian widget/fungsional: reviewed report unlocks checkout and shop order processing.
  testWidgets('reviewed report unlocks checkout and shop order processing', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final repository = _MemoryRepository();
    final report = repository.reports.first;
    repository.reports[0] = CropReport(
      id: report.id,
      crop: report.crop,
      location: report.location,
      description: report.description,
      date: report.date,
      status: 'Selesai Ditinjau',
    );
    await tester.pumpWidget(
      SihamaApp(
        key: const ValueKey('reporter'),
        repository: repository,
        imagePicker: () async =>
            ReportImage(name: 'transfer.png', bytes: _samplePng),
      ),
    );
    await tester.pumpAndSettle();

    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AgriMarket'));
    await tester.pumpAndSettle();
    final addToCart = find.byTooltip('Tambah Kocide 54 WDG ke keranjang');
    await tester.ensureVisible(addToCart);
    await tester.tap(addToCart);
    await tester.pumpAndSettle();
    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.byType(AlertDialog), findsNothing);
    await tester.tap(find.textContaining('Lanjutkan pesanan'));
    await tester.pumpAndSettle();
    expect(find.text('Detail pesanan'), findsOneWidget);
    final reviewedReportSelector = find
        .byType(DropdownButtonFormField<String>)
        .first;
    await tester.ensureVisible(reviewedReportSelector);
    await tester.tap(reviewedReportSelector);
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(report.id).last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('checkout-phone')),
      '08123456789',
    );
    await tester.enterText(
      find.byKey(const ValueKey('checkout-address')),
      'Jl. Raya Bogor No. 10',
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -600));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('checkout-place-order')));
    await tester.pumpAndSettle();
    expect(find.text('Bukti transfer wajib diunggah.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('checkout-upload-proof')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('checkout-place-order')));
    await tester.pumpAndSettle();

    final placedOrder = repository.orders.first;
    expect(placedOrder.status, 'Dipesan');
    expect(placedOrder.reportId, report.id);
    expect(placedOrder.customerName, 'Budi Santoso');
    expect(placedOrder.customerPhone, '08123456789');
    expect(placedOrder.deliveryAddress, 'Jl. Raya Bogor No. 10');
    expect(placedOrder.transferProofBytes, isNotNull);
    expect(repository.products.first.stock, 41);
    expect(find.text('Penerima & alamat pengiriman'), findsOneWidget);
    expect(find.text('08123456789'), findsOneWidget);
    expect(find.text('Jl. Raya Bogor No. 10'), findsOneWidget);

    await tester.pumpWidget(
      SihamaApp(key: const ValueKey('shop'), repository: repository),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mitra Toko'));
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pesanan'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining(placedOrder.id));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -800));
    await tester.pumpAndSettle();
    expect(find.text('Penerima & alamat pengiriman'), findsOneWidget);
    expect(find.text('08123456789'), findsOneWidget);
    expect(find.text('Jl. Raya Bogor No. 10'), findsOneWidget);
    await tester.tap(find.text('Konfirmasi pesanan'));
    await tester.pumpAndSettle();

    expect(
      repository.orders
          .firstWhere((order) => order.id == placedOrder.id)
          .status,
      'Diproses',
    );
  });

  // Pengujian widget/fungsional: submitting a report adds it to history.
  testWidgets('submitting a report adds it to history', (
    WidgetTester tester,
  ) async {
    // Persiapan: menyiapkan data, repository, atau keadaan widget.
    final repository = _MemoryRepository();
    final existingReportCount = repository.reports.length;
    repository.reportCreateDelay = const Duration(seconds: 1);
    repository.diagnosisReferences.add(
      const DiagnosisReference(
        slug: 'bercak-cekung',
        name: 'Bercak cekung pada buah',
        category: 'Penyakit / jamur',
        shortDescription: 'Gejala berupa bercak cekung pada buah.',
        affectedPlantParts: 'Buah',
        growthPhase: 'Fase pembungaan',
        firstSymptoms: 'Bercak cekung pada buah',
        typicalCauses: 'Infeksi jamur.',
        moreInfo: '',
      ),
    );
    await tester.pumpWidget(
      SihamaApp(
        repository: repository,
        imagePicker: () async =>
            ReportImage(name: 'plant.png', bytes: _samplePng),
      ),
    );
    await tester.pumpAndSettle();

    // Aksi: melakukan interaksi pengguna atau memajukan keadaan widget.
    await tester.ensureVisible(find.text('Masuk'));
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buat Laporan Sekarang'));
    await tester.pumpAndSettle();
    // Aserti: memvalidasi hasil yang diharapkan.
    expect(find.text('Gejala yang terlihat (opsional)'), findsOneWidget);
    expect(find.text('Komoditas'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('report-symptom-picker')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('symptom-search')),
      'cekung',
    );
    await tester.pumpAndSettle();
    expect(find.text('Bercak cekung pada buah'), findsOneWidget);
    await tester.tap(find.text('Bercak cekung pada buah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terapkan gejala (1)'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Ambil atau pilih foto'));
    await tester.pumpAndSettle();
    expect(find.text('plant.png'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('report-notes')),
      'Daun terlihat bercak.',
    );
    await tester.enterText(
      find.byKey(const ValueKey('report-location')),
      'Petak Selatan',
    );
    final formList = find.byType(ListView).first;
    await tester.drag(formList, const Offset(0, -450));
    await tester.pumpAndSettle();
    final submitButton = find.byKey(const ValueKey('submit-report-button'));
    await tester.ensureVisible(submitButton);
    await tester.tap(submitButton);
    await tester.pump();
    expect(find.text('Mengirim laporan...'), findsOneWidget);
    expect(tester.widget<FilledButton>(submitButton).onPressed, isNull);
    expect(repository.reportCreateCallCount, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();

    expect(find.text('Laporan berhasil dikirim'), findsOneWidget);
    expect(repository.reports, hasLength(existingReportCount + 1));
    expect(repository.reports.first.symptomIds, [1]);
    await tester.tap(find.text('Lihat detail laporan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Laporan L-'), findsOneWidget);
    expect(
      find.textContaining(
        'Indikasi awal berdasarkan gejala dataset: Bercak cekung pada buah',
      ),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Riwayat laporan'), findsOneWidget);
    expect(find.text('Petak Selatan'), findsOneWidget);
    expect(
      find.textContaining('Indikasi awal: Bercak cekung pada buah'),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Image && widget.image is MemoryImage,
      ),
      findsWidgets,
    );

    await tester.tap(find.byTooltip('Aksi laporan').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Edit laporan'));
    await tester.pumpAndSettle();
    final symptomCheckbox = find.byKey(const ValueKey('edit-report-symptom-1'));
    await tester.ensureVisible(symptomCheckbox);
    expect(tester.widget<CheckboxListTile>(symptomCheckbox).value, isTrue);
    await tester.tap(symptomCheckbox);
    await tester.pumpAndSettle();
    final editReportFields = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(TextFormField),
    );
    await tester.enterText(editReportFields.at(0), 'Petak Revisi');
    await tester.tap(find.text('Simpan'));
    await tester.pumpAndSettle();
    expect(find.text('Petak Revisi'), findsOneWidget);
    expect(repository.reports.first.symptomIds, isEmpty);

    await tester.tap(find.byTooltip('Aksi laporan').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus laporan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hapus'));
    await tester.pumpAndSettle();
    expect(find.text('Petak Revisi'), findsNothing);
  });
}

// Data uji biner kecil untuk validasi foto dan laporan.
final _samplePng = Uint8List.fromList(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/rG0AAAAASUVORK5CYII=',
  ),
);

// Fake berorientasi objek: mengimplementasikan AuthRepository untuk menerapkan abstraksi dan polimorfisme in-memory.
class _MemoryAuthRepository implements AuthRepository {
  // State in-memory untuk merekam pemulihan kata sandi yang diminta.
  final List<String> passwordResetEmails = [];
  String? updatedPassword;

  // Implementasi fake dari anggota antarmuka autentikasi.
  @override
  String? get currentEmail => null;

  @override
  String? get currentName => null;

  // Mensimulasikan proses submit autentikasi untuk pengujian.
  @override
  Future<AuthSubmissionResult> submit({
    required bool registering,
    required String name,
    required String email,
    required String password,
  }) async => const AuthSubmissionResult(role: SihamaRole.pelapor);

  // Merekam permintaan pemulihan kata sandi pada fake autentikasi.
  @override
  Future<void> requestPasswordReset(String email) async {
    passwordResetEmails.add(email);
  }

  // Merekam kata sandi baru yang dikirim pengujian.
  @override
  Future<void> updatePassword(String password) async {
    updatedPassword = password;
  }

  // Menyediakan peran default pada fake autentikasi.
  @override
  Future<SihamaRole?> currentRole() async => SihamaRole.pelapor;

  @override
  Future<AuthAccountAccess?> currentAccountAccess() async =>
      const AuthAccountAccess(role: SihamaRole.pelapor, accountStatus: 'aktif');

  // Menangani keluar tanpa efek eksternal pada fake autentikasi.
  @override
  Future<void> signOut() async {}

  // Mensimulasikan penghapusan akun pada fake autentikasi.
  @override
  Future<void> deleteCurrentAccount(String password) async {}
}

// Fake berorientasi objek: mengimplementasikan SihamaRepository sebagai repositori in-memory untuk pengujian aplikasi.
class _MemoryRepository implements SihamaRepository {
  // State in-memory dan pengukur pemanggilan untuk mensimulasikan repositori SIHAMA.
  int reportReadCount = 0;
  int reportCreateCallCount = 0;
  int diagnosisReferenceReadCount = 0;
  Duration reportCreateDelay = Duration.zero;
  final notifications = <SihamaNotification>[];

  final reports = <CropReport>[
    CropReport(
      id: 'SIH-240618',
      crop: 'Padi sawah',
      location: 'Petak Utara',
      description: 'Daun menguning di beberapa bagian.',
      date: DateTime(2025, 6, 18, 8, 24),
      status: 'Diajukan',
    ),
  ];

  final diagnosisReferences = <DiagnosisReference>[];

  final products = <MarketProduct>[
    const MarketProduct(
      id: 1,
      name: 'Kocide 54 WDG',
      category: 'Bakterisida',
      price: 85000,
      stock: 42,
      createdBy: 'shop-owner',
      isOwnedByCurrentUser: true,
    ),
    const MarketProduct(
      id: 2,
      name: 'Nordox 56 WP',
      category: 'Bakterisida',
      price: 72000,
      stock: 4,
      createdBy: 'shop-owner',
      isOwnedByCurrentUser: true,
    ),
    const MarketProduct(
      id: 3,
      name: 'Score 250 EC',
      category: 'Fungisida',
      price: 142000,
      stock: 18,
      createdBy: 'shop-owner',
      isOwnedByCurrentUser: true,
    ),
    const MarketProduct(
      id: 4,
      name: 'Dithane M-45 80 WP',
      category: 'Fungisida',
      price: 68000,
      stock: 3,
      createdBy: 'shop-owner',
      isOwnedByCurrentUser: true,
    ),
  ];

  final orders = <MarketOrder>[
    MarketOrder(
      id: 'P-2201',
      customerName: 'Budi Santoso',
      date: DateTime(2025, 5, 13),
      status: 'Diproses',
      items: const [
        MarketOrderItem(
          productId: 2,
          productName: 'Nordox 56 WP',
          quantity: 2,
          unitPrice: 72000,
        ),
      ],
    ),
  ];

  FarmerProfile? profile = const FarmerProfile(
    name: 'Budi Santoso',
    role: 'Petani',
    region: 'Kabupaten Bogor',
    phone: '',
    address: '',
  );

  // Implementasi fake untuk tahap inisialisasi repositori.
  @override
  Future<void> initialize() async {}

  // Mengambil laporan uji beserta indikasi diagnosis awal.
  @override
  Future<List<CropReport>> getReports() async {
    reportReadCount++;
    final symptoms = await getSymptoms();
    return reports.map((report) {
      return report.copyWith(
        preliminaryIndications: preliminaryIndications(
          selectedSymptomIds: report.symptomIds,
          symptoms: symptoms,
          references: diagnosisReferences,
        ),
      );
    }).toList();
  }

  // Menyimpan laporan baru pada state in-memory.
  @override
  Future<void> createReport(CropReport report) async {
    reportCreateCallCount++;
    if (reportCreateDelay > Duration.zero) {
      await Future<void>.delayed(reportCreateDelay);
    }
    if (reports.any((existing) => existing.id == report.id)) return;
    reports.insert(0, report);
  }

  // Memperbarui laporan uji yang sudah ada.
  @override
  Future<void> updateReport(CropReport report) async {
    final index = reports.indexWhere((item) => item.id == report.id);
    if (index < 0) throw StateError('Report not found');
    reports[index] = report;
  }

  // Menghapus laporan uji berdasarkan id.
  @override
  Future<void> deleteReport(String id) async =>
      reports.removeWhere((item) => item.id == id);

  // Mengambil referensi diagnosis in-memory untuk pengujian.
  @override
  Future<List<DiagnosisReference>> getDiagnosisReferences() async {
    diagnosisReferenceReadCount++;
    return List.of(diagnosisReferences);
  }

  // Membentuk gejala uji dari referensi diagnosis yang tersimpan.
  @override
  Future<List<Symptom>> getSymptoms() async {
    final names = diagnosisReferences
        .expand((reference) => reference.firstSymptoms.split(';'))
        .map((name) => name.trim())
        .where((name) => name.isNotEmpty)
        .toSet()
        .toList();
    return List.generate(
      names.length,
      (index) => Symptom(id: index + 1, name: names[index]),
    );
  }

  // Menambah referensi diagnosis uji.
  @override
  Future<void> createDiagnosisReference(DiagnosisReference reference) async =>
      diagnosisReferences.add(reference);

  // Memperbarui referensi diagnosis uji.
  @override
  Future<void> updateDiagnosisReference(DiagnosisReference reference) async {
    final index = diagnosisReferences.indexWhere(
      (item) => item.slug == reference.slug,
    );
    if (index < 0) throw StateError('Diagnosis reference not found');
    diagnosisReferences[index] = reference;
  }

  // Menghapus referensi diagnosis uji berdasarkan slug.
  @override
  Future<void> deleteDiagnosisReference(String slug) async =>
      diagnosisReferences.removeWhere((item) => item.slug == slug);

  // Mengambil daftar produk uji.
  @override
  Future<List<MarketProduct>> getProducts() async => List.of(products);

  // Membuat produk uji dengan id baru.
  @override
  Future<int> createProduct(MarketProduct product) async {
    final id =
        products.fold<int>(0, (max, item) => item.id! > max ? item.id! : max) +
        1;
    products.add(
      MarketProduct(
        id: id,
        name: product.name,
        category: product.category,
        price: product.price,
        stock: product.stock,
        description: product.description,
        photoBytes: product.photoBytes,
        createdBy: product.createdBy ?? 'shop-owner',
        isOwnedByCurrentUser: true,
      ),
    );
    return id;
  }

  // Memperbarui produk uji pada state in-memory.
  @override
  Future<void> updateProduct(MarketProduct product) async {
    final index = products.indexWhere((item) => item.id == product.id);
    if (index < 0) throw StateError('Product not found');
    products[index] = product;
  }

  // Menghapus produk uji berdasarkan id.
  @override
  Future<void> deleteProduct(int id) async =>
      products.removeWhere((item) => item.id == id);

  // Mengambil daftar pesanan uji.
  @override
  Future<List<MarketOrder>> getOrders() async => List.of(orders);

  // Membuat pesanan uji sekaligus memvalidasi dan mengurangi stok.
  @override
  Future<void> createOrder(MarketOrder order) async {
    for (final item in order.items) {
      final index = products.indexWhere(
        (product) => product.id == item.productId,
      );
      if (index < 0 || products[index].stock < item.quantity) {
        throw StateError('Insufficient stock');
      }
    }
    for (final item in order.items) {
      final index = products.indexWhere(
        (product) => product.id == item.productId,
      );
      final product = products[index];
      products[index] = MarketProduct(
        id: product.id,
        name: product.name,
        category: product.category,
        price: product.price,
        stock: product.stock - item.quantity,
        createdBy: product.createdBy,
        isOwnedByCurrentUser: product.isOwnedByCurrentUser,
      );
    }
    orders.insert(0, order);
  }

  // Memperbarui status pesanan uji dan memproses aturan transisinya.
  @override
  Future<void> updateOrder(MarketOrder order) async {
    final index = orders.indexWhere((item) => item.id == order.id);
    if (index < 0) throw StateError('Order not found');
    final current = orders[index];
    if (current.status == order.status) return;
    final allowed = order.status == 'Dibatalkan'
        ? current.status == 'Dipesan' || current.status == 'Diproses'
        : switch (current.status) {
            'Dipesan' => order.status == 'Diproses',
            'Diproses' => order.status == 'Dikirim',
            'Dikirim' => order.status == 'Selesai',
            _ => false,
          };
    if (!allowed) throw StateError('Invalid order status transition');
    if (order.status == 'Dibatalkan') {
      for (final item in current.items) {
        final productIndex = products.indexWhere(
          (product) => product.id == item.productId,
        );
        if (productIndex < 0) continue;
        final product = products[productIndex];
        products[productIndex] = MarketProduct(
          id: product.id,
          name: product.name,
          category: product.category,
          price: product.price,
          stock: product.stock + item.quantity,
          createdBy: product.createdBy,
          isOwnedByCurrentUser: product.isOwnedByCurrentUser,
        );
      }
    }
    orders[index] = order;
  }

  // Mengambil profil petani dari state in-memory.
  @override
  Future<FarmerProfile?> getProfile() async => profile;

  // Membuat profil uji bila profil belum ada.
  @override
  Future<void> createProfile(FarmerProfile value) async {
    if (profile != null) throw StateError('Profile already exists');
    profile = value;
  }

  // Memperbarui profil uji.
  @override
  Future<void> updateProfile(FarmerProfile value) async => profile = value;

  // Menghapus profil uji dari state in-memory.
  @override
  Future<void> deleteProfile(int id) async => profile = null;

  // Membentuk notifikasi uji dari laporan dan pesanan.
  @override
  Future<List<SihamaNotification>> getNotifications() async {
    if (notifications.isNotEmpty) return List.of(notifications);
    final generated = <SihamaNotification>[];
    var id = 1;
    for (final report in reports) {
      generated.add(
        SihamaNotification(
          id: id++,
          title: 'Laporan ${report.id}',
          message: 'Status laporan diperbarui: ${report.status}',
          date: report.date,
          reportId: report.id,
        ),
      );
    }
    for (final order in orders.where((order) => order.status == 'Dipesan')) {
      generated.add(
        SihamaNotification(
          id: id++,
          title: 'Pesanan ${order.id} perlu diproses',
          message: 'Pesanan dari ${order.customerName} menunggu diproses.',
          date: order.date,
          orderId: order.id,
        ),
      );
    }
    return generated;
  }

  // Menandai notifikasi uji sebagai telah dibaca.
  @override
  Future<void> markNotificationRead(int id) async {
    final index = notifications.indexWhere(
      (notification) => notification.id == id,
    );
    if (index < 0) throw StateError('Notification not found');
    final notification = notifications[index];
    notifications[index] = SihamaNotification(
      id: notification.id,
      title: notification.title,
      message: notification.message,
      date: notification.date,
      reportId: notification.reportId,
      orderId: notification.orderId,
      isRead: true,
    );
  }
}
