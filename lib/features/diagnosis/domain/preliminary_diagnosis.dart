import 'package:sihama/shared/models/sihama_models.dart';

/// Menentukan indikasi dataset dengan jumlah gejala terpilih yang cocok terbanyak.
/// Hasil ini bersifat awal dan bukan diagnosis final.
/// Fungsi top-level ini memproses model yang diberikan, bukan konsep OOP.
List<String> preliminaryIndications({
  required List<int> selectedSymptomIds,
  required List<Symptom> symptoms,
  required List<DiagnosisReference> references,
}) {
  // Tanpa gejala yang dipilih, tidak ada dasar untuk membuat indikasi.
  if (selectedSymptomIds.isEmpty) return const [];

  // Pemetaan nama dipakai sebagai pembanding jika ID relasi dataset tidak lengkap.
  final symptomNames = {
    for (final symptom in symptoms) symptom.id: _normalize(symptom.name),
  };
  final selectedIds = selectedSymptomIds.toSet();

  // Hitung berapa gejala laporan yang cocok dengan setiap referensi penyakit.
  final matches = <({DiagnosisReference reference, int count})>[];
  for (final reference in references) {
    final referenceIds = reference.symptomIds.toSet();
    final referenceNames = _splitSymptoms(reference.firstSymptoms)
        .map(_normalize)
        .toSet();
    final matchedIds = selectedIds.where((id) {
      final selectedName = symptomNames[id];
      // Utamakan kecocokan ID; nama menjadi fallback untuk relasi lama/tidak lengkap.
      return referenceIds.contains(id) ||
          (selectedName != null && referenceNames.contains(selectedName));
    });
    final count = matchedIds.length;
    if (count > 0) matches.add((reference: reference, count: count));
  }
  if (matches.isEmpty) return const [];

  // Pertahankan semua penyakit dengan skor tertinggi agar hasil seri tidak disembunyikan.
  final strongestMatch = matches
      .map((match) => match.count)
      .reduce((first, second) => first > second ? first : second);
  return matches
      .where((match) => match.count == strongestMatch)
      .map((match) => match.reference.name)
      .toList()
    ..sort();
}

/// Memecah gejala dataset menjadi istilah yang bisa dibandingkan satu per satu.
/// Fungsi top-level ini bukan konsep OOP.
List<String> _splitSymptoms(String value) => value
    .split(RegExp(r'[;\n,]+'))
    .map((symptom) => symptom.trim())
    .where((symptom) => symptom.isNotEmpty)
    .toList();

/// Menyamakan kapitalisasi dan spasi agar perbandingan nama gejala konsisten.
/// Fungsi top-level ini bukan konsep OOP.
String _normalize(String value) =>
    value.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
