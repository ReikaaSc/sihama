part of 'package:sihama/features/sihama/presentation/screens/sihama_shell.dart';

/// Menyediakan data awal laporan dan konteks untuk formulir penyuntingan.
/// OOP: pewarisan dari [StatefulWidget] dan komposisi dengan model laporan
/// serta referensi; implementasi tampilan polimorfik ada pada kelas State.
class _ReportFormDialog extends StatefulWidget {
  const _ReportFormDialog({
    required this.report,
    required this.role,
    required this.diagnoses,
    required this.symptoms,
  });

  final CropReport report;
  final SihamaRole role;
  final List<DiagnosisReference> diagnoses;
  final List<Symptom> symptoms;

  /// Membuat state formulir untuk menyimpan perubahan sementara.
  @override
  State<_ReportFormDialog> createState() => _ReportFormDialogState();
}

/// Mengelola isian, validasi, dan hasil penyuntingan laporan.
/// OOP: pewarisan dari [State], enkapsulasi melalui field privat, komposisi
/// dengan controller/model, dan polimorfisme lewat override lifecycle/build.
class _ReportFormDialogState extends State<_ReportFormDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _locationController = TextEditingController(
    text: widget.report.location,
  );
  late final _descriptionController = TextEditingController(
    text: widget.report.description,
  );
  late final _recommendationController = TextEditingController(
    text: widget.report.recommendation ?? '',
  );
  late String _crop = widget.report.crop;
  late String _status = widget.report.status;
  late int? _diagnosisReferenceId = widget.report.diagnosisReferenceId;
  late final Set<int> _selectedSymptomIds = {...widget.report.symptomIds};
  String? _diagnosis;

  /// Menentukan apakah formulir menampilkan kendali khusus penyuluh.
  bool get _isAdviser => widget.role == SihamaRole.penyuluh;

  /// Mengisi ID referensi lama dari nama diagnosis jika ID belum tersimpan.
  @override
  void initState() {
    super.initState();
    if (_diagnosisReferenceId == null && widget.report.diagnosis != null) {
      // Pemadanan ini menjaga kompatibilitas data laporan yang hanya menyimpan nama.
      for (final reference in widget.diagnoses) {
        if (reference.name == widget.report.diagnosis) {
          _diagnosisReferenceId = reference.id;
          break;
        }
      }
    }
    _diagnosis = widget.report.diagnosis;
  }

  /// Melepas controller ketika dialog tidak lagi digunakan.
  @override
  void dispose() {
    _locationController.dispose();
    _descriptionController.dispose();
    _recommendationController.dispose();
    super.dispose();
  }

  /// Menyusun isian laporan dan mengembalikan hasil setelah validasi berhasil.
  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit laporan'),
      content: SizedBox(
        width: 420,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (widget.report.crop != _unspecifiedCrop) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _crop,
                    decoration: _inputDecoration('Tanaman'),
                    items: const [
                      DropdownMenuItem(
                        value: 'Padi sawah',
                        child: Text('Padi sawah'),
                      ),
                      DropdownMenuItem(value: 'Padi', child: Text('Padi')),
                      DropdownMenuItem(value: 'Cabai', child: Text('Cabai')),
                      DropdownMenuItem(value: 'Tomat', child: Text('Tomat')),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _crop = value);
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _locationController,
                  decoration: _inputDecoration('Lokasi atau nama petak'),
                  validator: _requiredValue,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _descriptionController,
                  minLines: 3,
                  maxLines: 5,
                  decoration: _inputDecoration('Gejala tanaman'),
                  validator: _requiredValue,
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Checklist gejala yang terlihat',
                    // labelLarge diwariskan dari Theme/ColorScheme; warnanya
                    // tidak ditetapkan lokal oleh blok checklist ini.
                    style: Theme.of(context).textTheme.labelLarge,
                  ),
                ),
                if (widget.symptoms.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Belum ada referensi gejala untuk dipilih.',
                        style: TextStyle(color: _muted, fontSize: 12),
                      ),
                    ),
                  )
                else
                  ...widget.symptoms.map(
                    (symptom) => CheckboxListTile(
                      key: ValueKey('edit-report-symptom-${symptom.id}'),
                      value: _selectedSymptomIds.contains(symptom.id),
                      title: Text(
                        symptom.name,
                        style: const TextStyle(fontSize: 13),
                      ),
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      activeColor: _green,
                      onChanged: (selected) {
                        setState(() {
                          if (selected == true) {
                            _selectedSymptomIds.add(symptom.id);
                          } else {
                            _selectedSymptomIds.remove(symptom.id);
                          }
                        });
                      },
                    ),
                  ),
                const SizedBox(height: 12),
                if (_isAdviser) ...[
                  DropdownButtonFormField<int?>(
                    initialValue: _diagnosisReferenceId,
                    decoration: _inputDecoration('Diagnosis penyakit'),
                    items: [
                      const DropdownMenuItem<int?>(
                        value: null,
                        child: Text('Belum ditentukan'),
                      ),
                      ...widget.diagnoses.map(
                        (reference) => DropdownMenuItem<int?>(
                          value: reference.id,
                          child: Text(
                            reference.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (value) {
                      setState(() {
                        _diagnosisReferenceId = value;
                        _diagnosis = value == null
                            ? null
                            : widget.diagnoses
                                  .firstWhere(
                                    (reference) => reference.id == value,
                                  )
                                  .name;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _recommendationController,
                    minLines: 2,
                    maxLines: 4,
                    decoration: _inputDecoration('Rekomendasi penanganan'),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_isAdviser)
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: _inputDecoration('Status laporan'),
                    items: const [
                      DropdownMenuItem(
                        value: 'Diajukan',
                        child: Text('Diajukan'),
                      ),
                      DropdownMenuItem(
                        value: 'Ditinjau',
                        child: Text('Ditinjau'),
                      ),
                      DropdownMenuItem(
                        value: 'Selesai Ditinjau',
                        child: Text('Selesai Ditinjau'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) setState(() => _status = value);
                    },
                  )
                else
                  InputDecorator(
                    decoration: _inputDecoration('Status laporan'),
                    child: Text(_status),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (!_formKey.currentState!.validate()) return;
            Navigator.pop(
              context,
              CropReport(
                id: widget.report.id,
                crop: _crop,
                location: _locationController.text.trim(),
                description: _descriptionController.text.trim(),
                date: widget.report.date,
                status: _status,
                photoBytes: widget.report.photoBytes,
                diagnosis: _isAdviser ? _diagnosis : widget.report.diagnosis,
                diagnosisReferenceId: _isAdviser
                    ? _diagnosisReferenceId
                    : widget.report.diagnosisReferenceId,
                adviserId: widget.report.adviserId,
                symptomIds: _selectedSymptomIds.toList()..sort(),
                recommendation: _isAdviser
                    ? _recommendationController.text.trim()
                    : widget.report.recommendation,
              ),
            );
          },
          child: const Text('Simpan'),
        ),
      ],
    );
  }
}
