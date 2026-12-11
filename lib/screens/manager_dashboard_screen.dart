import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../models/attendance_config.dart';
import '../models/attendance_record.dart';
import '../models/user_account.dart';
import '../services/auth_storage_service.dart';
import '../services/pin_auth_service.dart';
import '../services/scanner_service.dart';
import '../services/sync_service.dart';

class ManagerDashboardScreen extends StatefulWidget {
  final UserAccount currentUser;
  final ValueChanged<UserAccount>? onCurrentUserUpdated;

  const ManagerDashboardScreen({
    super.key,
    required this.currentUser,
    this.onCurrentUserUpdated,
  });

  @override
  State<ManagerDashboardScreen> createState() => _ManagerDashboardScreenState();
}

class _ManagerDashboardScreenState extends State<ManagerDashboardScreen> {
  final _storage = AuthStorageService();
  final _syncService = SyncService();

  bool _isLoading = true;
  List<AttendanceRecord> _records = [];
  List<UserAccount> _accounts = [];
  List<PinAnomalyReport> _anomalies = [];
  AttendanceConfig _config = const AttendanceConfig();
  String _selectedFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    final results = await Future.wait([
      _storage.getAttendanceRecords(),
      _storage.getAllAccounts(),
      _storage.getConfig(),
      _syncService.detectPinAnomalies(),
    ]);
    if (!mounted) return;
    setState(() {
      _records = results[0] as List<AttendanceRecord>;
      _accounts = results[1] as List<UserAccount>;
      _config = results[2] as AttendanceConfig;
      _anomalies = results[3] as List<PinAnomalyReport>;
      _isLoading = false;
    });
  }

  Future<void> _updateConfig(AttendanceConfig updated) async {
    await _storage.saveConfig(updated);
    await _loadAll();
  }

  Future<void> _syncNow({bool forceOnline = false}) async {
    final res = await _syncService.syncPendingRecords(forceOnline: forceOnline);
    await _loadAll();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.isOnline ? Colors.green : Colors.orange,
      ),
    );
  }

  Future<void> _showCreateAccountDialog() async {
    final usernameCtrl = TextEditingController();
    final passwordCtrl = TextEditingController(text: '123456');
    final fullNameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    final deptCtrl = TextEditingController(text: 'Phòng Kỹ thuật');
    final pinCtrl = TextEditingController(text: '1234');
    String selectedRole = 'Nhân viên';
    bool requireDual = false;
    String? errorMsg;

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Thêm tài khoản mới'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: fullNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Họ và tên *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: usernameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Tên đăng nhập *',
                    hintText: 'vd: nv006 hoặc ql002',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Mã nhân sự / thẻ NV *',
                    hintText: 'vd: NV2026_06',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(
                    labelText: 'Vai trò',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(value: 'Nhân viên', child: Text('Nhân viên')),
                    DropdownMenuItem(value: 'Sinh viên', child: Text('Sinh viên')),
                    DropdownMenuItem(value: 'Giảng viên', child: Text('Giảng viên')),
                    DropdownMenuItem(value: 'Quản lý', child: Text('Quản lý')),
                  ],
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() => selectedRole = val);
                    }
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: deptCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Phòng ban / Lớp',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: passwordCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Mật khẩu *',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: pinCtrl,
                        keyboardType: TextInputType.number,
                        maxLength: 4,
                        decoration: const InputDecoration(
                          labelText: 'PIN 4 số *',
                          counterText: '',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bật Bảo mật kép (Face + PIN)'),
                  value: requireDual,
                  onChanged: (v) => setDialogState(() => requireDual = v),
                ),
                if (errorMsg != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      errorMsg!,
                      style: TextStyle(
                        color: Theme.of(ctx).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () async {
                if (fullNameCtrl.text.trim().isEmpty ||
                    usernameCtrl.text.trim().isEmpty ||
                    codeCtrl.text.trim().isEmpty ||
                    passwordCtrl.text.trim().isEmpty) {
                  setDialogState(() {
                    errorMsg = 'Vui lòng điền đầy đủ các trường có dấu *.';
                  });
                  return;
                }
                if (!PinAuthService.isValidPinFormat(pinCtrl.text)) {
                  setDialogState(() {
                    errorMsg = 'Mã PIN phải gồm đúng 4 chữ số.';
                  });
                  return;
                }
                try {
                  await _storage.createAccount(
                    username: usernameCtrl.text,
                    password: passwordCtrl.text,
                    fullName: fullNameCtrl.text,
                    studentCode: codeCtrl.text,
                    role: selectedRole,
                    department: deptCtrl.text,
                    pin4Digits: pinCtrl.text,
                    requireDualFactor: requireDual,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  setDialogState(() {
                    errorMsg = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              },
              child: const Text('Tạo tài khoản'),
            ),
          ],
        ),
      ),
    );

    usernameCtrl.dispose();
    passwordCtrl.dispose();
    fullNameCtrl.dispose();
    codeCtrl.dispose();
    deptCtrl.dispose();
    pinCtrl.dispose();

    if (created == true) {
      await _loadAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Đã tạo tài khoản mới thành công!'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  Future<void> _showResetPinDialog(UserAccount account) async {
    final pinCtrl = TextEditingController();
    String? errorMsg;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Đặt lại PIN — ${account.fullName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Mã PIN mới (4 chữ số)',
                  border: OutlineInputBorder(),
                ),
              ),
              if (errorMsg != null)
                Text(
                  errorMsg!,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () async {
                if (!PinAuthService.isValidPinFormat(pinCtrl.text)) {
                  setDialogState(() {
                    errorMsg = 'Mã PIN phải gồm đúng 4 chữ số.';
                  });
                  return;
                }
                final updated = await _storage.updateUserPin(
                  user: account,
                  newPin: pinCtrl.text,
                );
                if (updated.username == widget.currentUser.username) {
                  widget.onCurrentUserUpdated?.call(updated);
                }
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Lưu mã PIN'),
            ),
          ],
        ),
      ),
    );
    pinCtrl.dispose();

    if (saved == true) {
      await _loadAll();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Đã cập nhật mã PIN (SHA-256) cho ${account.fullName}.',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  void _showEmployeeCardQrDialog(UserAccount account) {
    final payload = ScannerService.buildEmployeeCardPayload(
      account.studentCode,
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Thẻ QR — ${account.fullName}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            QrImageView(
              data: payload,
              size: 210,
              backgroundColor: Colors.white,
            ),
            const SizedBox(height: 10),
            Text(
              '${account.studentCode} • ${account.role}',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'Quét mã này ở Tầng 1 để định danh tự động',
              textAlign: TextAlign.center,
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  void _showContextJsonDialog(AttendanceRecord record) {
    final prettyJson = const JsonEncoder.withIndent('  ').convert(
      record.toApiJson(),
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gói dữ liệu Context Binding (JSON)'),
        content: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade900,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              prettyJson,
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: Colors.greenAccent,
              ),
            ),
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Bảng điều khiển Quản lý'),
          actions: [
            IconButton(
              tooltip: 'Làm mới dữ liệu',
              icon: const Icon(Icons.refresh),
              onPressed: _loadAll,
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.analytics_outlined), text: 'Giám sát'),
              Tab(icon: Icon(Icons.groups_outlined), text: 'Nhân sự'),
              Tab(icon: Icon(Icons.tune_outlined), text: 'Cấu hình'),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _buildMonitoringTab(),
                  _buildAccountsTab(),
                  _buildSettingsTab(),
                ],
              ),
      ),
    );
  }

  Widget _buildMonitoringTab() {
    final total = _records.length;
    final faceCount = _records
        .where((r) => r.verifyMethod == AttendanceRecord.verifyFaceId)
        .length;
    final pinCount = _records
        .where((r) => r.verifyMethod == AttendanceRecord.verifyPin4Digits)
        .length;
    final dualCount = _records
        .where((r) => r.verifyMethod == AttendanceRecord.verifyFaceAndPin)
        .length;
    final pendingCount = _records.where((r) => r.isPendingSync).length;

    final filtered = _records.where((r) {
      switch (_selectedFilter) {
        case 'FACE':
          return r.verifyMethod == AttendanceRecord.verifyFaceId;
        case 'PIN':
          return r.verifyMethod == AttendanceRecord.verifyPin4Digits;
        case 'DUAL':
          return r.verifyMethod == AttendanceRecord.verifyFaceAndPin;
        case 'PENDING':
          return r.isPendingSync;
        default:
          return true;
      }
    }).toList();

    final timeFormat = DateFormat('HH:mm dd/MM/yyyy');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _statCard('Tổng lượt', '$total', Icons.fact_check, Colors.indigo),
            _statCard('Face AI', '$faceCount', Icons.face, Colors.green),
            _statCard('PIN dự phòng', '$pinCount', Icons.pin, Colors.orange),
            _statCard('Bảo mật kép', '$dualCount', Icons.security, Colors.purple),
            _statCard(
              'Chờ đồng bộ',
              '$pendingCount',
              Icons.cloud_off,
              pendingCount > 0 ? Colors.red : Colors.teal,
            ),
          ],
        ),
        if (pendingCount > 0) ...[
          const SizedBox(height: 12),
          Card(
            color: Colors.deepOrange.withValues(alpha: 0.1),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: const BorderSide(color: Colors.deepOrange),
            ),
            child: ListTile(
              leading: const Icon(Icons.sync_problem, color: Colors.deepOrange),
              title: Text(
                'Có $pendingCount bản ghi ngoại tuyến đang chờ đồng bộ',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              subtitle: const Text(
                'Nhấn Đồng bộ để đẩy hàng đợi pending lên server theo giờ gốc.',
              ),
              trailing: FilledButton(
                onPressed: () => _syncNow(forceOnline: true),
                child: const Text('Đồng bộ'),
              ),
            ),
          ),
        ],
        if (_anomalies.isNotEmpty) ...[
          const SizedBox(height: 14),
          Card(
            elevation: 0,
            color: Colors.red.withValues(alpha: 0.08),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Colors.red.shade300),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_rounded, color: Colors.red.shade700),
                      const SizedBox(width: 8),
                      Text(
                        'Cảnh báo dùng mã PIN bất thường',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Colors.red.shade800,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ..._anomalies.map(
                    (a) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• ${a.fullName} (${a.studentCode}): ${a.consecutivePinCount} lần PIN liên tiếp (Tổng ${a.totalPinCount}/${a.totalRecords} lượt).',
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 16),
        const Text(
          'Lọc dữ liệu điểm danh (Điểm nối 3)',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _filterChip('Tất cả ($total)', 'ALL'),
              const SizedBox(width: 8),
              _filterChip('Face AI ($faceCount)', 'FACE'),
              const SizedBox(width: 8),
              _filterChip('PIN 4 số ($pinCount)', 'PIN'),
              const SizedBox(width: 8),
              _filterChip('Bảo mật kép ($dualCount)', 'DUAL'),
              const SizedBox(width: 8),
              _filterChip('Chờ đồng bộ ($pendingCount)', 'PENDING'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'Không có bản ghi phù hợp bộ lọc.',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          )
        else
          ...filtered.map(
            (r) => Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: ListTile(
                onTap: () => _showContextJsonDialog(r),
                leading: CircleAvatar(
                  backgroundColor: r.usedPinFallback
                      ? Colors.orange.withValues(alpha: 0.15)
                      : (r.isDualFactor
                          ? Colors.purple.withValues(alpha: 0.15)
                          : Colors.green.withValues(alpha: 0.15)),
                  child: Icon(
                    r.usedPinFallback
                        ? Icons.pin
                        : (r.isDualFactor ? Icons.security : Icons.face),
                    color: r.usedPinFallback
                        ? Colors.orange
                        : (r.isDualFactor ? Colors.purple : Colors.green),
                  ),
                ),
                title: Text(
                  '${r.fullName} (${r.studentCode})',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${r.sessionTitle} • ${r.verifyMethodLabel}'),
                    Text(
                      '${timeFormat.format(r.timestamp)} • Tin cậy ${(r.confidenceScore * 100).toStringAsFixed(0)}%',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
                trailing: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: r.isPendingSync
                            ? Colors.orange.withValues(alpha: 0.18)
                            : Colors.green.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        r.isPendingSync ? 'Pending' : 'Synced',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: r.isPendingSync
                              ? Colors.deepOrange
                              : Colors.green.shade700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Xem JSON',
                      style: TextStyle(fontSize: 11, color: Colors.indigo),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _statCard(String label, String value, IconData icon, Color color) {
    return SizedBox(
      width: 155,
      child: Card(
        elevation: 0,
        color: color.withValues(alpha: 0.1),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: color.withValues(alpha: 0.3)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Icon(icon, color: color, size: 28),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                    ),
                    Text(
                      label,
                      style: const TextStyle(fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterChip(String label, String key) {
    return ChoiceChip(
      label: Text(label),
      selected: _selectedFilter == key,
      onSelected: (_) => setState(() => _selectedFilter = key),
    );
  }

  Widget _buildAccountsTab() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Danh sách nhân sự (${_accounts.length} tài khoản)',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
              FilledButton.icon(
                onPressed: _showCreateAccountDialog,
                icon: const Icon(Icons.person_add_alt_1),
                label: const Text('Thêm tài khoản'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: _accounts.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final acc = _accounts[index];
              final isBuiltIn = AuthStorageService.isBuiltInAccount(
                acc.username,
              );
              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: acc.isSuperManager
                                ? Colors.deepPurple
                                : (acc.isManager
                                    ? Colors.indigo
                                    : Colors.teal),
                            child: Icon(
                              acc.isManager
                                  ? Icons.admin_panel_settings
                                  : Icons.person,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  acc.fullName,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                  ),
                                ),
                                Text(
                                  '@${acc.username} • ${acc.studentCode} • ${acc.role}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Xem thẻ QR nhân viên',
                            icon: const Icon(Icons.qr_code_2),
                            onPressed: () => _showEmployeeCardQrDialog(acc),
                          ),
                          if (!isBuiltIn)
                            IconButton(
                              tooltip: 'Xóa tài khoản',
                              icon: const Icon(
                                Icons.delete_outline,
                                color: Colors.red,
                              ),
                              onPressed: () async {
                                await _storage.deleteCustomAccount(
                                  acc.username,
                                );
                                await _loadAll();
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Chip(
                            avatar: Icon(
                              acc.hasFaceEmbedding
                                  ? Icons.face
                                  : Icons.face_retouching_off,
                              size: 16,
                              color: acc.hasFaceEmbedding
                                  ? Colors.green
                                  : Colors.orange,
                            ),
                            label: Text(
                              acc.hasFaceEmbedding
                                  ? 'Face AI: Đã đăng ký'
                                  : 'Face AI: Chưa có',
                              style: const TextStyle(fontSize: 12),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          Chip(
                            avatar: const Icon(
                              Icons.lock_outline,
                              size: 16,
                              color: Colors.indigo,
                            ),
                            label: Text(
                              acc.hasPin ? 'PIN: SHA-256' : 'Chưa có PIN',
                              style: const TextStyle(fontSize: 12),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        ],
                      ),
                      const Divider(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                              title: const Text(
                                'Bảo mật kép (Face + PIN)',
                                style: TextStyle(fontSize: 13),
                              ),
                              value: acc.requireDualFactor,
                              onChanged: (val) async {
                                final updated = await _storage.setUserDualFactor(
                                  user: acc,
                                  requireDualFactor: val,
                                );
                                if (updated.username ==
                                    widget.currentUser.username) {
                                  widget.onCurrentUserUpdated?.call(updated);
                                }
                                await _loadAll();
                              },
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _showResetPinDialog(acc),
                            icon: const Icon(Icons.pin_outlined, size: 16),
                            label: const Text('Đổi PIN'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSettingsTab() {
    final pendingCount = _records.where((r) => r.isPendingSync).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.security_rounded),
                title: const Text('Chế độ Bảo mật kép toàn hệ thống'),
                subtitle: const Text(
                  'Yêu cầu vừa khớp Khuôn mặt AI vừa nhập đúng PIN 4 số cho mọi ca đặc biệt',
                ),
                value: _config.globalDualFactorEnabled,
                onChanged: (v) => _updateConfig(
                  _config.copyWith(globalDualFactorEnabled: v),
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.wifi_tethering),
                title: const Text('Kiểm tra bối cảnh GPS / Wi-Fi văn phòng'),
                subtitle: Text('Wi-Fi nội bộ: ${_config.officeWifiName}'),
                value: _config.requireOfficeContext,
                onChanged: (v) => _updateConfig(
                  _config.copyWith(requireOfficeContext: v),
                ),
              ),
              const Divider(height: 1),
              SwitchListTile(
                secondary: const Icon(Icons.location_on_outlined),
                title: const Text('Trạng thái GPS/Wi-Fi hợp lệ (Mô phỏng)'),
                subtitle: const Text(
                  'Tắt để test ghi nhận location_valid = false trong JSON ngữ cảnh',
                ),
                value: _config.simulateValidLocation,
                onChanged: (v) => _updateConfig(
                  _config.copyWith(simulateValidLocation: v),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Điểm nối 4: Cơ chế Offline-First',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                const SizedBox(height: 4),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.cloud_off_outlined),
                  title: const Text('Giả lập chế độ Mất mạng (Offline)'),
                  subtitle: const Text(
                    'Mọi lượt điểm danh sẽ được lưu cục bộ với trạng thái pending',
                  ),
                  value: _config.simulateOfflineMode,
                  onChanged: (v) => _updateConfig(
                    _config.copyWith(simulateOfflineMode: v),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () => _syncNow(forceOnline: true),
                    icon: const Icon(Icons.cloud_upload_outlined),
                    label: Text(
                      'Đồng bộ hàng đợi Offline ($pendingCount bản ghi chờ)',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Ngưỡng cảnh báo dùng mã PIN liên tục',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [2, 3, 5].map((n) {
                    return ChoiceChip(
                      label: Text('≥ $n lần liên tiếp'),
                      selected: _config.pinAnomalyThreshold == n,
                      onSelected: (_) => _updateConfig(
                        _config.copyWith(pinAnomalyThreshold: n),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
