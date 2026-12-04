import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:sihama/features/admin/domain/admin_models.dart';
import 'package:sihama/shared/domain/repositories/sihama_repository.dart';
import 'package:sihama/shared/models/sihama_models.dart';

const _adminForest = Color(0xFF173F2D);
const _adminGreen = Color(0xFF285E4D);
const _adminMuted = Color(0xFF68786F);
const _adminSurface = Color(0xFFF3F7F4);
const _maxVerificationFileBytes = 5 * 1024 * 1024;

class AdminPanel extends StatefulWidget {
  const AdminPanel({
    super.key,
    required this.repository,
    required this.userName,
    required this.userEmail,
    required this.onLogout,
    this.realtimeRepository,
  });

  final AdminRepository repository;
  final String userName;
  final String? userEmail;
  final Future<void> Function()? onLogout;
  final SihamaRealtimeRepository? realtimeRepository;

  @override
  State<AdminPanel> createState() => _AdminPanelState();
}

class _AdminPanelState extends State<AdminPanel> with WidgetsBindingObserver {
  final _realtimeSubscriptionId =
      'sihama-admin-${DateTime.now().microsecondsSinceEpoch}';
  static const _realtimeTables = <String>{
    'profil_petani',
    'permintaan_verifikasi',
    'dokumen_verifikasi',
    'log_aktivitas',
  };

  int _selectedIndex = 0;
  bool _loading = true;
  Object? _loadError;
  bool _realtimeConnected = false;
  bool _isAppInForeground = true;
  bool _hasShownRealtimeFallback = false;
  bool _hasShownRefreshError = false;
  Timer? _refreshTimer;
  Timer? _realtimeRefreshTimer;
  Future<void>? _activeLoad;
  AdminDashboardSummary? _summary;
  List<AdminAccount> _accounts = const [];
  List<VerificationRequest> _requests = const [];
  List<AdminActivity> _activity = const [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
    _startRealtimeWatch();
    _startRefreshTimer();
  }

  void _startRealtimeWatch() {
    widget.realtimeRepository?.subscribeToChanges(
      subscriptionId: _realtimeSubscriptionId,
      tables: _realtimeTables,
      onChange: (_) {
        if (!_isAppInForeground || !mounted) return;
        _realtimeRefreshTimer?.cancel();
        _realtimeRefreshTimer = Timer(
          const Duration(milliseconds: 300),
          () => unawaited(_load(showLoading: false)),
        );
      },
      onConnectionChanged: (connected, error) {
        if (!mounted) return;
        _realtimeConnected = connected;
        if (connected) {
          _hasShownRealtimeFallback = false;
          _stopRefreshTimer();
          unawaited(_load(showLoading: false));
        } else {
          _startRefreshTimer();
          if (error != null && !_hasShownRealtimeFallback) {
            _hasShownRealtimeFallback = true;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Realtime admin tidak tersedia; penyegaran 5 detik digunakan. $error',
                ),
              ),
            );
          }
        }
      },
    );
  }

  void _startRefreshTimer() {
    if (_realtimeConnected || !_isAppInForeground) return;
    _refreshTimer ??= Timer.periodic(
      const Duration(seconds: 5),
      (_) => unawaited(_load(showLoading: false)),
    );
  }

  void _stopRefreshTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isAppInForeground = state == AppLifecycleState.resumed;
    if (_isAppInForeground) {
      _startRefreshTimer();
      unawaited(_load(showLoading: false));
    } else {
      _stopRefreshTimer();
      _realtimeRefreshTimer?.cancel();
      _realtimeRefreshTimer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopRefreshTimer();
    _realtimeRefreshTimer?.cancel();
    final realtimeRepository = widget.realtimeRepository;
    if (realtimeRepository != null) {
      unawaited(
        realtimeRepository
            .unsubscribeFromChanges(_realtimeSubscriptionId)
            .catchError((Object error) {
              debugPrint('Gagal menghentikan Realtime admin: $error');
            }),
      );
    }
    super.dispose();
  }

  Future<void> _load({
    bool showLoading = true,
    bool refreshAfterPending = false,
  }) async {
    final pendingLoad = _activeLoad;
    if (pendingLoad != null) {
      await pendingLoad;
      if (!refreshAfterPending || !mounted) return;
      if (identical(_activeLoad, pendingLoad)) _activeLoad = null;
    }

    final load = _performLoad(showLoading: showLoading);
    _activeLoad = load;
    try {
      await load;
    } finally {
      if (identical(_activeLoad, load)) _activeLoad = null;
    }
  }

  Future<void> _performLoad({required bool showLoading}) async {
    if (showLoading) {
      setState(() {
        _loading = true;
        _loadError = null;
      });
    }
    try {
      final summaryFuture = widget.repository.getDashboardSummary();
      final accountsFuture = widget.repository.getAccounts();
      final requestsFuture = widget.repository.getVerificationRequests();
      final activityFuture = widget.repository.getActivity();
      await Future.wait<Object?>([
        summaryFuture,
        accountsFuture,
        requestsFuture,
        activityFuture,
      ]);
      final summary = await summaryFuture;
      final accounts = await accountsFuture;
      final requests = await requestsFuture;
      final activity = await activityFuture;
      if (!mounted) return;
      setState(() {
        _summary = summary;
        _accounts = accounts;
        _requests = requests;
        _activity = activity;
        _loading = false;
        _loadError = null;
      });
      _hasShownRefreshError = false;
    } catch (error) {
      if (!mounted) return;
      if (showLoading) {
        setState(() {
          _loadError = error;
          _loading = false;
        });
      } else if (!_hasShownRefreshError) {
        _hasShownRefreshError = true;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Pembaruan panel admin gagal: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final titles = [
      'Dashboard',
      'Verifikasi akun',
      'Manajemen akun',
      'Aktivitas',
    ];
    return Scaffold(
      backgroundColor: _adminSurface,
      appBar: AppBar(
        backgroundColor: _adminSurface,
        foregroundColor: _adminForest,
        titleSpacing: 20,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'SIHAMA',
              style: TextStyle(
                color: _adminGreen,
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.1,
              ),
            ),
            Text(
              titles[_selectedIndex],
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Muat ulang',
            onPressed: _loading ? null : _load,
            icon: const Icon(Icons.refresh_rounded),
          ),
          PopupMenuButton<String>(
            tooltip: 'Menu admin',
            onSelected: (value) async {
              if (value == 'logout') await widget.onLogout?.call();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'logout', child: Text('Keluar')),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _loadError != null
          ? _AdminError(error: _loadError!, onRetry: _load)
          : IndexedStack(
              index: _selectedIndex,
              children: [
                _AdminDashboardTab(
                  userName: widget.userName,
                  summary: _summary!,
                  requests: _requests,
                  activity: _activity.take(4).toList(),
                  onOpenRequest: _openRequest,
                  onOpenVerifications: () => setState(() => _selectedIndex = 1),
                ),
                _VerificationListTab(requests: _requests, onOpen: _openRequest),
                _AccountsTab(
                  accounts: _accounts,
                  onChangeStatus: _changeAccountStatus,
                ),
                _ActivityTab(activity: _activity),
              ],
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) =>
            setState(() => _selectedIndex = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard_rounded),
            label: 'Beranda',
          ),
          NavigationDestination(
            icon: Icon(Icons.fact_check_outlined),
            selectedIcon: Icon(Icons.fact_check_rounded),
            label: 'Verifikasi',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline_rounded),
            selectedIcon: Icon(Icons.people_rounded),
            label: 'Akun',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_rounded),
            label: 'Aktivitas',
          ),
        ],
      ),
    );
  }

  Future<void> _openRequest(VerificationRequest request) async {
    final reviewed = await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => _VerificationDetailScreen(
          request: request,
          repository: widget.repository,
        ),
      ),
    );
    if (reviewed == true) await _load();
  }

  Future<void> _changeAccountStatus(AdminAccount account) async {
    final nextStatus = account.status == 'aktif' ? 'nonaktif' : 'aktif';
    String? reason;
    if (nextStatus == 'nonaktif') {
      reason = await _askForReason(
        context,
        title: 'Nonaktifkan akun',
        prompt: 'Tuliskan alasan penonaktifan akun ini.',
      );
      if (reason == null) return;
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Aktifkan kembali akun?'),
          content: Text('Akun ${account.name} akan dapat menggunakan SIHAMA.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Aktifkan'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    try {
      await widget.repository.setAccountStatus(
        userId: account.userId,
        status: nextStatus,
        reason: reason,
      );
      await _load();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Status akun gagal diperbarui: $error')),
      );
    }
  }
}

class _AdminDashboardTab extends StatelessWidget {
  const _AdminDashboardTab({
    required this.userName,
    required this.summary,
    required this.requests,
    required this.activity,
    required this.onOpenRequest,
    required this.onOpenVerifications,
  });

  final String userName;
  final AdminDashboardSummary summary;
  final List<VerificationRequest> requests;
  final List<AdminActivity> activity;
  final ValueChanged<VerificationRequest> onOpenRequest;
  final VoidCallback onOpenVerifications;

  @override
  Widget build(BuildContext context) {
    final pending = requests.where((request) => request.status == 'menunggu');
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      children: [
        Text(
          'Selamat pagi, $userName',
          style: const TextStyle(
            color: _adminForest,
            fontSize: 19,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Ringkasan aktivitas dan verifikasi SIHAMA.',
          style: TextStyle(color: _adminMuted),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _MetricCard(
              title: 'Total akun',
              value: summary.totalAccounts,
              icon: Icons.people_alt_outlined,
              color: const Color(0xFFE7F2ED),
            ),
            _MetricCard(
              title: 'Menunggu verifikasi',
              value: summary.pendingVerifications,
              icon: Icons.hourglass_top_rounded,
              color: const Color(0xFFFFF3D8),
            ),
            _MetricCard(
              title: 'Akun aktif',
              value: summary.activeAccounts,
              icon: Icons.verified_user_outlined,
              color: const Color(0xFFE6F1E8),
            ),
            _MetricCard(
              title: 'Akun nonaktif',
              value: summary.inactiveAccounts,
              icon: Icons.person_off_outlined,
              color: const Color(0xFFFBEAE8),
            ),
          ],
        ),
        const SizedBox(height: 22),
        _SectionTitle(
          title: 'Perlu ditinjau',
          actionLabel: 'Lihat semua',
          onAction: onOpenVerifications,
        ),
        const SizedBox(height: 8),
        if (pending.isEmpty)
          const _EmptyAdminCard(
            message: 'Tidak ada pengajuan verifikasi yang menunggu.',
          )
        else
          ...pending
              .take(3)
              .map(
                (request) => _VerificationCard(
                  request: request,
                  onTap: () => onOpenRequest(request),
                ),
              ),
        const SizedBox(height: 20),
        const _SectionTitle(title: 'Aktivitas terbaru'),
        const SizedBox(height: 8),
        if (activity.isEmpty)
          const _EmptyAdminCard(message: 'Belum ada aktivitas admin.')
        else
          ...activity.map((item) => _ActivityCard(activity: item)),
      ],
    );
  }
}

class _VerificationListTab extends StatefulWidget {
  const _VerificationListTab({required this.requests, required this.onOpen});

  final List<VerificationRequest> requests;
  final ValueChanged<VerificationRequest> onOpen;

  @override
  State<_VerificationListTab> createState() => _VerificationListTabState();
}

class _VerificationListTabState extends State<_VerificationListTab> {
  String _filter = 'menunggu';

  @override
  Widget build(BuildContext context) {
    final requests = widget.requests
        .where((request) => _filter == 'semua' || request.status == _filter)
        .toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      children: [
        const _AdminHeading(
          title: 'Verifikasi akun',
          subtitle: 'Tinjau kelengkapan dokumen sebelum menyetujui peran.',
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          children: [
            for (final option in const [
              ('menunggu', 'Menunggu'),
              ('disetujui', 'Disetujui'),
              ('ditolak', 'Ditolak'),
              ('semua', 'Semua'),
            ])
              ChoiceChip(
                label: Text(option.$2),
                selected: _filter == option.$1,
                onSelected: (_) => setState(() => _filter = option.$1),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (requests.isEmpty)
          const _EmptyAdminCard(message: 'Tidak ada pengajuan pada filter ini.')
        else
          ...requests.map(
            (request) => _VerificationCard(
              request: request,
              onTap: () => widget.onOpen(request),
            ),
          ),
      ],
    );
  }
}

class _AccountsTab extends StatefulWidget {
  const _AccountsTab({required this.accounts, required this.onChangeStatus});

  final List<AdminAccount> accounts;
  final ValueChanged<AdminAccount> onChangeStatus;

  @override
  State<_AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends State<_AccountsTab> {
  final _searchController = TextEditingController();
  String _filter = 'semua';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchController.text.trim().toLowerCase();
    final accounts = widget.accounts.where((account) {
      final matchesStatus = _filter == 'semua' || account.status == _filter;
      final matchesText =
          account.name.toLowerCase().contains(query) ||
          account.email.toLowerCase().contains(query) ||
          account.role.toLowerCase().contains(query);
      return matchesStatus && matchesText;
    }).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
      children: [
        const _AdminHeading(
          title: 'Manajemen akun',
          subtitle: 'Cari akun dan atur status aksesnya.',
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _searchController,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Cari nama, email, atau peran',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [
            for (final option in const [
              ('semua', 'Semua'),
              ('aktif', 'Aktif'),
              ('nonaktif', 'Nonaktif'),
            ])
              ChoiceChip(
                label: Text(option.$2),
                selected: _filter == option.$1,
                onSelected: (_) => setState(() => _filter = option.$1),
              ),
          ],
        ),
        const SizedBox(height: 10),
        if (accounts.isEmpty)
          const _EmptyAdminCard(message: 'Tidak ada akun yang cocok.')
        else
          ...accounts.map(
            (account) => _AccountCard(
              account: account,
              onChangeStatus: () => widget.onChangeStatus(account),
            ),
          ),
      ],
    );
  }
}

class _ActivityTab extends StatelessWidget {
  const _ActivityTab({required this.activity});

  final List<AdminActivity> activity;

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
    children: [
      const _AdminHeading(
        title: 'Log aktivitas',
        subtitle: 'Riwayat pengajuan dan tindakan admin terbaru.',
      ),
      const SizedBox(height: 12),
      if (activity.isEmpty)
        const _EmptyAdminCard(message: 'Belum ada aktivitas.')
      else
        ...activity.map((item) => _ActivityCard(activity: item)),
    ],
  );
}

class _VerificationDetailScreen extends StatefulWidget {
  const _VerificationDetailScreen({
    required this.request,
    required this.repository,
  });

  final VerificationRequest request;
  final AdminRepository repository;

  @override
  State<_VerificationDetailScreen> createState() =>
      _VerificationDetailScreenState();
}

class _VerificationDetailScreenState extends State<_VerificationDetailScreen> {
  bool _reviewing = false;
  final Map<String, String> _documentUrls = {};

  @override
  Widget build(BuildContext context) {
    final request = widget.request;
    final detail = request.details;
    return Scaffold(
      backgroundColor: _adminSurface,
      appBar: AppBar(
        title: const Text('Detail verifikasi'),
        backgroundColor: _adminSurface,
        foregroundColor: _adminForest,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          _WhiteCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  request.name,
                  style: const TextStyle(
                    color: _adminForest,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(request.email, style: const TextStyle(color: _adminMuted)),
                const SizedBox(height: 12),
                _StatusBadge(status: request.status),
                const SizedBox(height: 14),
                _InfoLine(
                  label: 'Peran diajukan',
                  value: _roleLabel(request.targetRole),
                ),
                _InfoLine(
                  label: 'Waktu pengajuan',
                  value: _formatDate(request.submittedAt),
                ),
                if (detail['nomor_sertifikasi'] != null)
                  _InfoLine(
                    label: 'Nomor sertifikasi',
                    value: '${detail['nomor_sertifikasi']}',
                  ),
                if (detail['lembaga'] != null)
                  _InfoLine(label: 'Lembaga', value: '${detail['lembaga']}'),
                if (detail['nama_toko'] != null)
                  _InfoLine(
                    label: 'Nama toko',
                    value: '${detail['nama_toko']}',
                  ),
                if (detail['legalitas'] != null)
                  _InfoLine(
                    label: 'Legalitas usaha',
                    value: '${detail['legalitas']}',
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const _AdminHeading(
            title: 'Dokumen',
            subtitle: 'Berkas privat. Tautan berlaku selama lima menit.',
          ),
          const SizedBox(height: 8),
          if (request.documents.isEmpty)
            const _EmptyAdminCard(message: 'Tidak ada dokumen terlampir.')
          else
            ...request.documents.map(_documentCard),
          if (request.status == 'ditolak' &&
              request.rejectionReason != null) ...[
            const SizedBox(height: 12),
            _WhiteCard(
              child: Text('Alasan penolakan: ${request.rejectionReason}'),
            ),
          ],
          if (request.status == 'menunggu') ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: _reviewing ? null : () => _review(approved: true),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: const Text('Setujui pengajuan'),
              style: FilledButton.styleFrom(
                backgroundColor: _adminGreen,
                minimumSize: const Size.fromHeight(50),
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _reviewing ? null : () => _review(approved: false),
              icon: const Icon(Icons.cancel_outlined),
              label: const Text('Tolak pengajuan'),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF9B4038),
                minimumSize: const Size.fromHeight(50),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _documentCard(VerificationDocument document) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: _WhiteCard(
      child: Row(
        children: [
          Icon(
            document.mimeType == 'application/pdf'
                ? Icons.picture_as_pdf_outlined
                : Icons.image_outlined,
            color: _adminGreen,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_documentLabel(document.type)),
                Text(
                  document.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _adminMuted, fontSize: 12),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () => _openDocument(document),
            child: const Text('Lihat'),
          ),
        ],
      ),
    ),
  );

  Future<void> _openDocument(VerificationDocument document) async {
    try {
      final url =
          _documentUrls[document.path] ??
          await widget.repository.createDocumentUrl(document.path);
      _documentUrls[document.path] = url;
      final opened = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Dokumen tidak dapat dibuka.')),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Gagal membuka dokumen: $error')));
    }
  }

  Future<void> _review({required bool approved}) async {
    String? reason;
    if (!approved) {
      reason = await _askForReason(
        context,
        title: 'Tolak pengajuan',
        prompt:
            'Tuliskan alasan penolakan agar pemohon dapat memperbaiki dokumen.',
      );
      if (reason == null) return;
    } else {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Setujui verifikasi?'),
          content: Text(
            'Peran akun akan diubah menjadi ${_roleLabel(widget.request.targetRole)}.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Periksa lagi'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Setujui'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    setState(() => _reviewing = true);
    try {
      await widget.repository.reviewVerification(
        requestId: widget.request.id,
        approved: approved,
        rejectionReason: reason,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _reviewing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Pengajuan gagal ditinjau: $error')),
      );
    }
  }
}

class VerificationRequestScreen extends StatefulWidget {
  const VerificationRequestScreen({
    super.key,
    required this.repository,
    required this.profile,
  });

  final AdminRepository repository;
  final FarmerProfile? profile;

  @override
  State<VerificationRequestScreen> createState() =>
      _VerificationRequestScreenState();
}

class _VerificationRequestScreenState extends State<VerificationRequestScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _certificationController = TextEditingController(
    text: widget.profile?.certification ?? '',
  );
  late final _institutionController = TextEditingController(
    text: widget.profile?.institution ?? '',
  );
  late final _shopNameController = TextEditingController(
    text: widget.profile?.shopName ?? '',
  );
  late final _legalityController = TextEditingController(
    text: widget.profile?.legality ?? '',
  );
  String _targetRole = 'penyuluh';
  final Map<String, VerificationDocumentUpload> _documents = {};
  bool _submitting = false;
  String? _fileError;

  List<(String, String)> get _requiredDocuments => _targetRole == 'penyuluh'
      ? const [
          ('sertifikat_kompetensi', 'Sertifikat kompetensi penyuluh'),
          ('surat_penugasan', 'Surat penugasan'),
        ]
      : const [('legalitas_usaha', 'Dokumen legalitas usaha (NIB/SIUP)')];

  @override
  void dispose() {
    _certificationController.dispose();
    _institutionController.dispose();
    _shopNameController.dispose();
    _legalityController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: _adminSurface,
    appBar: AppBar(
      title: const Text('Ajukan verifikasi'),
      backgroundColor: _adminSurface,
      foregroundColor: _adminForest,
    ),
    body: Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
        children: [
          const _AdminHeading(
            title: 'Pengajuan peran',
            subtitle:
                'Akun akan menunggu pemeriksaan admin setelah dokumen dikirim.',
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: _targetRole,
            decoration: _requestDecoration('Peran yang diajukan'),
            items: const [
              DropdownMenuItem(value: 'penyuluh', child: Text('Penyuluh')),
              DropdownMenuItem(value: 'mitra_toko', child: Text('Mitra Toko')),
            ],
            onChanged: _submitting
                ? null
                : (value) {
                    if (value == null) return;
                    setState(() {
                      _targetRole = value;
                      _documents.clear();
                      _fileError = null;
                    });
                  },
          ),
          const SizedBox(height: 12),
          if (_targetRole == 'penyuluh') ...[
            TextFormField(
              controller: _certificationController,
              decoration: _requestDecoration('Nomor sertifikasi'),
              validator: _required,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _institutionController,
              decoration: _requestDecoration('Lembaga / instansi'),
              validator: _required,
            ),
          ] else ...[
            TextFormField(
              controller: _shopNameController,
              decoration: _requestDecoration('Nama toko'),
              validator: _required,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _legalityController,
              decoration: _requestDecoration('Nomor legalitas usaha'),
              validator: _required,
            ),
          ],
          const SizedBox(height: 18),
          const Text(
            'Dokumen pendukung',
            style: TextStyle(
              color: _adminForest,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'PDF, JPG, atau PNG; maksimal 5 MB per file.',
            style: TextStyle(color: _adminMuted),
          ),
          const SizedBox(height: 10),
          for (final document in _requiredDocuments)
            _documentPicker(document.$1, document.$2),
          if (_fileError != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                _fileError!,
                style: const TextStyle(color: Color(0xFF9B4038)),
              ),
            ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _submitting ? null : _submit,
            style: FilledButton.styleFrom(
              backgroundColor: _adminForest,
              minimumSize: const Size.fromHeight(50),
            ),
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Kirim untuk ditinjau'),
          ),
        ],
      ),
    ),
  );

  Widget _documentPicker(String type, String label) {
    final document = _documents[type];
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: _WhiteCard(
        child: Row(
          children: [
            const Icon(Icons.attach_file_rounded, color: _adminGreen),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label),
                  Text(
                    document?.fileName ?? 'Belum ada berkas',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _adminMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: document == null ? 'Pilih dokumen' : 'Ganti dokumen',
              onPressed: _submitting ? null : () => _pickDocument(type, label),
              icon: Icon(
                document == null
                    ? Icons.upload_file_rounded
                    : Icons.check_circle,
                color: _adminGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDocument(String type, String label) async {
    try {
      final result = await FilePicker.pickFiles(
        dialogTitle: 'Pilih $label',
        type: FileType.custom,
        allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      );
      if (result.isEmpty) return;
      final file = result.first;
      final size = await file.length();
      if (size != null && size > _maxVerificationFileBytes) {
        throw const FormatException('Ukuran dokumen maksimal 5 MB.');
      }
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw const FormatException('File tidak dapat dibaca.');
      }
      if (bytes.length > _maxVerificationFileBytes) {
        throw const FormatException('Ukuran dokumen maksimal 5 MB.');
      }
      final extension = file.extension?.toLowerCase();
      final mimeType = _mimeType(extension, bytes);
      if (mimeType == null) {
        throw const FormatException(
          'Isi file bukan PDF, JPG, atau PNG yang valid.',
        );
      }
      setState(() {
        _documents[type] = VerificationDocumentUpload(
          type: type,
          fileName: file.name,
          mimeType: mimeType,
          bytes: bytes,
        );
        _fileError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _fileError = '$error');
    }
  }

  String? _mimeType(String? extension, List<int> bytes) {
    final isPdf =
        bytes.length >= 5 &&
        bytes[0] == 0x25 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x44 &&
        bytes[3] == 0x46 &&
        bytes[4] == 0x2D;
    final isPng =
        bytes.length >= 8 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47 &&
        bytes[4] == 0x0D &&
        bytes[5] == 0x0A &&
        bytes[6] == 0x1A &&
        bytes[7] == 0x0A;
    final isJpeg =
        bytes.length >= 3 &&
        bytes[0] == 0xFF &&
        bytes[1] == 0xD8 &&
        bytes[2] == 0xFF;
    return switch (extension) {
      'pdf' when isPdf => 'application/pdf',
      'png' when isPng => 'image/png',
      'jpg' || 'jpeg' when isJpeg => 'image/jpeg',
      _ => null,
    };
  }

  String? _required(String? value) =>
      value == null || value.trim().isEmpty ? 'Wajib diisi.' : null;

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final required = _requiredDocuments;
    if (required.any((document) => !_documents.containsKey(document.$1))) {
      setState(() => _fileError = 'Lengkapi semua dokumen wajib.');
      return;
    }
    setState(() {
      _submitting = true;
      _fileError = null;
    });
    try {
      final details = _targetRole == 'penyuluh'
          ? <String, Object?>{
              'nomor_sertifikasi': _certificationController.text.trim(),
              'lembaga': _institutionController.text.trim(),
            }
          : <String, Object?>{
              'nama_toko': _shopNameController.text.trim(),
              'legalitas': _legalityController.text.trim(),
            };
      await widget.repository.submitVerificationRequest(
        targetRole: _targetRole,
        details: details,
        documents: required
            .map((document) => _documents[document.$1]!)
            .toList(),
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _fileError = 'Pengajuan gagal dikirim: $error';
      });
    }
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
    required this.color,
  });

  final String title;
  final int value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: (MediaQuery.sizeOf(context).width - 46) / 2,
    child: _WhiteCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: color,
            child: Icon(icon, size: 18, color: _adminGreen),
          ),
          const SizedBox(height: 10),
          Text(
            '$value',
            style: const TextStyle(
              color: _adminForest,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(title, style: const TextStyle(color: _adminMuted, fontSize: 12)),
        ],
      ),
    ),
  );
}

class _VerificationCard extends StatelessWidget {
  const _VerificationCard({required this.request, required this.onTap});

  final VerificationRequest request;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: _WhiteCard(
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: const Color(0xFFE7F2ED),
              child: Text(
                _initials(request.name),
                style: const TextStyle(
                  color: _adminForest,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    request.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(
                    '${_roleLabel(request.targetRole)} · ${request.documents.length} dokumen',
                    style: const TextStyle(color: _adminMuted, fontSize: 12),
                  ),
                  Text(
                    _formatDate(request.submittedAt),
                    style: const TextStyle(color: _adminMuted, fontSize: 11),
                  ),
                ],
              ),
            ),
            _StatusBadge(status: request.status),
          ],
        ),
      ),
    ),
  );
}

class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.account, required this.onChangeStatus});

  final AdminAccount account;
  final VoidCallback onChangeStatus;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: _WhiteCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                backgroundColor: const Color(0xFFE7F2ED),
                child: Text(
                  _initials(account.name),
                  style: const TextStyle(
                    color: _adminForest,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      account.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      account.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: _adminMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              _StatusBadge(status: account.status),
            ],
          ),
          const Divider(height: 20),
          Row(
            children: [
              Expanded(child: Text(_roleLabel(account.role))),
              TextButton(
                onPressed: onChangeStatus,
                child: Text(
                  account.status == 'aktif' ? 'Nonaktifkan' : 'Aktifkan',
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _ActivityCard extends StatelessWidget {
  const _ActivityCard({required this.activity});

  final AdminActivity activity;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: _WhiteCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.history_rounded, color: _adminGreen),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_activityLabel(activity.action)),
                const SizedBox(height: 3),
                Text(
                  '${activity.actorName} · ${_formatDate(activity.createdAt)}',
                  style: const TextStyle(color: _adminMuted, fontSize: 12),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _AdminHeading extends StatelessWidget {
  const _AdminHeading({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        title,
        style: const TextStyle(
          color: _adminForest,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 4),
      Text(subtitle, style: const TextStyle(color: _adminMuted)),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title, this.actionLabel, this.onAction});

  final String title;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            color: _adminForest,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      if (actionLabel != null)
        TextButton(onPressed: onAction, child: Text(actionLabel!)),
    ],
  );
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'aktif' || 'disetujui' => const Color(0xFF256C4A),
      'menunggu' || 'menunggu_verifikasi' => const Color(0xFF9A6B18),
      'nonaktif' || 'ditolak' => const Color(0xFF9B4038),
      _ => _adminMuted,
    };
    final label = switch (status) {
      'aktif' => 'Aktif',
      'nonaktif' => 'Nonaktif',
      'menunggu' || 'menunggu_verifikasi' => 'Menunggu',
      'disetujui' => 'Disetujui',
      'ditolak' => 'Ditolak',
      _ => status,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _WhiteCard extends StatelessWidget {
  const _WhiteCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );
}

class _EmptyAdminCard extends StatelessWidget {
  const _EmptyAdminCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => _WhiteCard(
    child: Text(message, style: const TextStyle(color: _adminMuted)),
  );
}

class _AdminError extends StatelessWidget {
  const _AdminError({required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.cloud_off_outlined, color: _adminGreen, size: 38),
          const SizedBox(height: 12),
          const Text(
            'Data panel admin gagal dimuat.',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text('$error', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
        ],
      ),
    ),
  );
}

class _InfoLine extends StatelessWidget {
  const _InfoLine({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 135,
          child: Text(label, style: const TextStyle(color: _adminMuted)),
        ),
        Expanded(child: Text(value)),
      ],
    ),
  );
}

InputDecoration _requestDecoration(String label) => InputDecoration(
  labelText: label,
  filled: true,
  fillColor: Colors.white,
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide.none,
  ),
);

Future<String?> _askForReason(
  BuildContext context, {
  required String title,
  required String prompt,
}) async {
  final controller = TextEditingController();
  final formKey = GlobalKey<FormState>();
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Form(
        key: formKey,
        child: TextFormField(
          controller: controller,
          minLines: 2,
          maxLines: 4,
          decoration: InputDecoration(hintText: prompt),
          validator: (value) => value == null || value.trim().isEmpty
              ? 'Alasan wajib diisi.'
              : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          onPressed: () {
            if (formKey.currentState!.validate()) {
              Navigator.pop(context, controller.text.trim());
            }
          },
          child: const Text('Lanjutkan'),
        ),
      ],
    ),
  );
  controller.dispose();
  return result;
}

String _roleLabel(String role) => switch (role) {
  'pelapor' => 'Pelapor',
  'penyuluh' => 'Penyuluh',
  'mitra_toko' => 'Mitra Toko',
  'admin' => 'Admin',
  _ => role,
};

String _documentLabel(String type) => switch (type) {
  'sertifikat_kompetensi' => 'Sertifikat kompetensi penyuluh',
  'surat_penugasan' => 'Surat penugasan',
  'legalitas_usaha' => 'Dokumen legalitas usaha',
  _ => type,
};

String _activityLabel(String action) => switch (action) {
  'mengajukan_verifikasi' => 'Mengajukan verifikasi akun',
  'menyetujui_verifikasi' => 'Menyetujui pengajuan verifikasi',
  'menolak_verifikasi' => 'Menolak pengajuan verifikasi',
  'menonaktifkan_akun' => 'Menonaktifkan akun',
  'mengaktifkan_akun' => 'Mengaktifkan kembali akun',
  _ => action,
};

String _initials(String value) {
  final parts = value
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty);
  return parts.take(2).map((part) => part[0].toUpperCase()).join();
}

String _formatDate(DateTime value) {
  final local = value.toLocal();
  final date =
      '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  final time =
      '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  return '$date · $time';
}
