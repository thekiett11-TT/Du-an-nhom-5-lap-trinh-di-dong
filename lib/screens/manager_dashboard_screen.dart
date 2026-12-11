import 'dart:convert';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/attendance_config.dart';
import '../models/attendance_record.dart';
import '../models/user_account.dart';
import '../services/auth_storage_service.dart';
import '../services/pin_auth_service.dart';
import '../services/sync_service.dart';
import '../services/timesheet_service.dart';

/// Bảng điều khiển Quản lý:
/// 1. Bảng công Ra/Vào theo Ngày / Tháng / Năm (khung đỏ + dấu chấm than vàng khi có vấn đề)
/// 2. Trung tâm Mã 4 số (tự động hiển thị mã 4 số của từng tài khoản để nhân sự đến lấy)
/// 3. Cấu hình hệ thống & đồng bộ Offline-First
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
  final _pinSearchCtrl = TextEditingController();

  bool _isLoading = true;
  List<AttendanceRecord> _records = [];
  List<UserAccount> _accounts = [];
  AttendanceConfig _config = const AttendanceConfig();

  TimesheetPeriod _period = TimesheetPeriod.month;
  DateTime _anchorDate = DateTime.now();
  bool _onlyIssues = false;

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _pinSearchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _isLoading = true);
    final results = await Future.wait([
      _storage.getAttendanceRecords(),
      _storage.getAllAccounts(),
      _storage.getConfig(),
    ]);
    if (!mounted) return;
    setState(() {
      _records = results[0] as List<AttendanceRecord>;
      _accounts = results[1] as List<UserAccount>;
      _config = results[2] as AttendanceConfig;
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

  void _shiftAnchor(int delta) {
    setState(() {
      switch (_period) {
        case TimesheetPeriod.day:
          _anchorDate = _anchorDate.add(Duration(days: delta));
          break;
        case TimesheetPeriod.month:
          _anchorDate = DateTime(
            _anchorDate.year,
            _anchorDate.month + delta,
            1,
          );
          break;
        case TimesheetPeriod.year:
          _anchorDate = DateTime(_anchorDate.year + delta, 1, 1);
          break;
      }
    });
  }

  Future<void> _pickAnchorDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _anchorDate,
      firstDate: DateTime(2023),
      lastDate: DateTime(2035),
    );
    if (picked != null && mounted) {
      setState(() => _anchorDate = picked);
    }
  }

  String _formatPeriodLabel() {
    switch (_period) {
      case TimesheetPeriod.day:
        return 'Ngày ${DateFormat('dd/MM/yyyy').format(_anchorDate)}';
      case TimesheetPeriod.month:
        return 'Tháng ${DateFormat('MM/yyyy').format(_anchorDate)}';
      case TimesheetPeriod.year:
        return 'Năm ${_anchorDate.year}';
    }
  }

  Future<void> _regeneratePinFor(UserAccount acc) async {
    final updated = await _storage.regenerateManagedPin(acc);
    if (updated.username == widget.currentUser.username) {
      widget.onCurrentUserUpdated?.call(updated);
    }
    await _loadAll();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Đã cấp mã 4 số mới cho ${acc.fullName}: ${updated.managedPinCode}',
        ),
        backgroundColor: Colors.green,
      ),
    );
  }

  Future<void> _showCustomPinDialog(UserAccount acc) async {
    final pinCtrl = TextEditingController(text: acc.managedPinCode ?? '');
    String? errorMsg;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Đặt mã 4 số — ${acc.fullName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pinCtrl,
                keyboardType: TextInputType.number,
                maxLength: 4,
                decoration: const InputDecoration(
                  labelText: 'Mã 4 số xác thực',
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
                    errorMsg = 'Mã xác thực phải gồm đúng 4 chữ số.';
                  });
                  return;
                }
                final updated = await _storage.updateUserPin(
                  user: acc,
                  newPin: pinCtrl.text,
                );
                if (updated.username == widget.currentUser.username) {
                  widget.onCurrentUserUpdated?.call(updated);
                }
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Lưu mã'),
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
            content: Text('Đã cập nhật mã 4 số cho ${acc.fullName}.'),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  void _showAccountTimesheetDetail(AccountTimesheetSummary summary) {
    final dayFmt = DateFormat('dd/MM/yyyy');
    final timeFmt = DateFormat('HH:mm:ss');

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        minChildSize: 0.45,
        maxChildSize: 0.95,
        builder: (ctx, scrollCtrl) => Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
              child: Row(
                children: [
                  if (summary.hasIssue)
                    Container(
                      margin: const EdgeInsets.only(right: 10),
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: Colors.amber,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.priority_high_rounded,
                        color: Colors.black,
                        size: 20,
                      ),
                    ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${summary.user.fullName} (${summary.user.studentCode})',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          '${_formatPeriodLabel()} • Tổng công: ${TimesheetService.formatDuration(summary.totalWorkedDuration)}',
                          style: const TextStyle(
                            fontSize: 13,
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(ctx),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView(
                controller: scrollCtrl,
                padding: const EdgeInsets.all(16),
                children: [
                  if (summary.hasIssue) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: Colors.red, width: 1.5),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                color: Colors.amber,
                                size: 22,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Cảnh báo vấn đề chấm công',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Colors.red,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ...summary.issues.map(
                            (issue) => Padding(
                              padding: const EdgeInsets.only(bottom: 3),
                              child: Text('• $issue'),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (summary.dailyLogs.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 36),
                      child: Center(
                        child: Text(
                          'Chưa có dữ liệu ra/vào trong khoảng thời gian đã chọn.',
                          style: TextStyle(color: Colors.grey),
                        ),
                      ),
                    )
                  else
                    ...summary.dailyLogs.map((dayLog) {
                      return Card(
                        elevation: 0,
                        margin: const EdgeInsets.only(bottom: 12),
                        color: dayLog.hasIssue
                            ? Colors.red.withValues(alpha: 0.05)
                            : null,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                          side: BorderSide(
                            color: dayLog.hasIssue
                                ? Colors.red
                                : Theme.of(ctx).colorScheme.outlineVariant,
                            width: dayLog.hasIssue ? 1.6 : 1,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    dayLog.hasIssue
                                        ? Icons.warning_amber_rounded
                                        : Icons.calendar_today,
                                    color: dayLog.hasIssue
                                        ? Colors.amber.shade700
                                        : Colors.indigo,
                                    size: 20,
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Ngày ${dayFmt.format(dayLog.date)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 15,
                                      ),
                                    ),
                                  ),
                                  Chip(
                                    label: Text(
                                      TimesheetService.formatDuration(
                                        dayLog.workedDuration,
                                      ),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 12,
                                      ),
                                    ),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Vào đầu tiên: ${dayLog.firstCheckIn != null ? timeFmt.format(dayLog.firstCheckIn!) : "Chưa có"}   •   '
                                'Ra sau cùng: ${dayLog.lastCheckOut != null ? timeFmt.format(dayLog.lastCheckOut!) : "Chưa có"}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.black87,
                                ),
                              ),
                              if (dayLog.hasIssue) ...[
                                const SizedBox(height: 6),
                                ...dayLog.issues.map(
                                  (i) => Text(
                                    '⚠ $i',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Colors.red.shade700,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                              const Divider(height: 16),
                              ...dayLog.records.map(
                                (r) => InkWell(
                                  onTap: () => _showContextJsonDialog(r),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 4,
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: r.isCheckIn
                                                ? Colors.green.withValues(
                                                    alpha: 0.15,
                                                  )
                                                : Colors.blue.withValues(
                                                    alpha: 0.15,
                                                  ),
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                          ),
                                          child: Text(
                                            r.checkTypeLabel,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: r.isCheckIn
                                                  ? Colors.green.shade800
                                                  : Colors.blue.shade800,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          timeFmt.format(r.timestamp),
                                          style: const TextStyle(
                                            fontFamily: 'monospace',
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            r.verifyMethodLabel,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: Colors.black54,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const Icon(
                                          Icons.data_object,
                                          size: 16,
                                          color: Colors.indigo,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
          ],
        ),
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
          title: const Text('Quản lý — Bảng công & Mã 4 số'),
          actions: [
            IconButton(
              tooltip: 'Làm mới dữ liệu',
              icon: const Icon(Icons.refresh),
              onPressed: _loadAll,
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.schedule_outlined), text: 'Bảng công'),
              Tab(icon: Icon(Icons.pin_outlined), text: 'Mã 4 số'),
              Tab(icon: Icon(Icons.tune_outlined), text: 'Cấu hình'),
            ],
          ),
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  _buildTimesheetTab(),
                  _buildPinHubTab(),
                  _buildSettingsTab(),
                ],
              ),
      ),
    );
  }

  Widget _buildTimesheetTab() {
    final report = TimesheetService.buildReport(
      accounts: _accounts,
      allRecords: _records,
      period: _period,
      anchorDate: _anchorDate,
      pinAnomalyThreshold: _config.pinAnomalyThreshold,
    );

    final displayed =
        _onlyIssues ? report.where((r) => r.hasIssue).toList() : report;

    final totalTeamMinutes = report.fold<int>(
      0,
      (sum, item) => sum + item.totalWorkedDuration.inMinutes,
    );
    final issueCount = report.where((r) => r.hasIssue).length;
    final pendingCount = _records.where((r) => r.isPendingSync).length;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<TimesheetPeriod>(
          segments: const [
            ButtonSegment(value: TimesheetPeriod.day, label: Text('Ngày')),
            ButtonSegment(value: TimesheetPeriod.month, label: Text('Tháng')),
            ButtonSegment(value: TimesheetPeriod.year, label: Text('Năm')),
          ],
          selected: {_period},
          onSelectionChanged: (sel) => setState(() => _period = sel.first),
        ),
        const SizedBox(height: 10),
        Card(
          elevation: 0,
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () => _shiftAnchor(-1),
                ),
                Expanded(
                  child: InkWell(
                    onTap: _pickAnchorDate,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.calendar_month, size: 18),
                          const SizedBox(width: 8),
                          Text(
                            _formatPeriodLabel(),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () => _shiftAnchor(1),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            _kpiTile(
              'Tổng giờ công',
              TimesheetService.formatDuration(
                Duration(minutes: totalTeamMinutes),
              ),
              Colors.indigo,
            ),
            const SizedBox(width: 8),
            _kpiTile(
              'Có vấn đề (!)',
              '$issueCount TK',
              issueCount > 0 ? Colors.red : Colors.green,
            ),
            const SizedBox(width: 8),
            _kpiTile(
              'Chờ đồng bộ',
              '$pendingCount',
              pendingCount > 0 ? Colors.orange : Colors.teal,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            FilterChip(
              avatar: Icon(
                Icons.warning_amber_rounded,
                size: 18,
                color: Colors.amber.shade800,
              ),
              label: Text('Chỉ hiện tài khoản có vấn đề ($issueCount)'),
              selected: _onlyIssues,
              onSelected: (v) => setState(() => _onlyIssues = v),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (displayed.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(
              child: Text(
                'Không có tài khoản nào trong mục này.',
                style: TextStyle(color: Colors.grey),
              ),
            ),
          )
        else
          ...displayed.map((summary) {
            final hasIssue = summary.hasIssue;
            return Card(
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              color: hasIssue
                  ? Colors.red.withValues(alpha: 0.06)
                  : Theme.of(context).colorScheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(
                  color: hasIssue
                      ? Colors.red
                      : Theme.of(context).colorScheme.outlineVariant,
                  width: hasIssue ? 2.2 : 1,
                ),
              ),
              child: InkWell(
                onTap: () => _showAccountTimesheetDetail(summary),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              CircleAvatar(
                                backgroundColor: hasIssue
                                    ? Colors.red.shade600
                                    : Colors.indigo,
                                child: Text(
                                  summary.user.fullName.isNotEmpty
                                      ? summary.user.fullName[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              if (hasIssue)
                                Positioned(
                                  right: -5,
                                  top: -5,
                                  child: Container(
                                    width: 22,
                                    height: 22,
                                    decoration: BoxDecoration(
                                      color: Colors.amber.shade500,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 1.5,
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.priority_high_rounded,
                                      size: 15,
                                      color: Colors.black,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  summary.user.fullName,
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: hasIssue
                                        ? Colors.red.shade900
                                        : null,
                                  ),
                                ),
                                Text(
                                  '${summary.user.studentCode} • ${summary.user.role} • ${summary.user.department}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                TimesheetService.formatDuration(
                                  summary.totalWorkedDuration,
                                ),
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: hasIssue
                                      ? Colors.red.shade700
                                      : Colors.indigo,
                                ),
                              ),
                              Text(
                                'Vào: ${summary.totalCheckIns} | Ra: ${summary.totalCheckOuts}',
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.black54,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      if (hasIssue) ...[
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.amber.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 18,
                                color: Colors.amber.shade900,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  summary.issues.isNotEmpty
                                      ? summary.issues.join(' • ')
                                      : 'Có ngày làm việc cần kiểm tra (nhấn để xem giờ Ra/Vào)',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.red.shade900,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }

  /// Tab 2: Trung tâm hiển thị Mã 4 số của tất cả tài khoản để Quản lý cấp cho nhân sự khi không quét được khuôn mặt.
  Widget _buildPinHubTab() {
    final query = _pinSearchCtrl.text.trim().toLowerCase();
    final filtered = _accounts.where((acc) {
      if (query.isEmpty) return true;
      return acc.fullName.toLowerCase().contains(query) ||
          acc.studentCode.toLowerCase().contains(query) ||
          acc.username.toLowerCase().contains(query) ||
          acc.role.toLowerCase().contains(query);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.indigo.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.indigo.withValues(alpha: 0.3)),
            ),
            child: const Row(
              children: [
                Icon(Icons.key_rounded, color: Colors.indigo),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Mã 4 số của từng tài khoản tự động hiển thị tại đây. Nhân viên / Công nhân / Học sinh không quét được khuôn mặt sẽ đến gặp Quản lý để lấy mã 4 số của riêng họ.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextField(
            controller: _pinSearchCtrl,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(
              hintText: 'Tìm nhanh theo tên hoặc mã thẻ NV/CN/HS...',
              prefixIcon: Icon(Icons.search),
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.all(16),
            itemCount: filtered.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final acc = filtered[index];
              final pin = acc.managedPinCode ?? '----';
              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(
                    color: acc.isLocked
                        ? Colors.red
                        : Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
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
                              '${acc.studentCode} • ${acc.role} (@${acc.username})',
                              style: const TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _regeneratePinFor(acc),
                                  icon: const Icon(
                                    Icons.autorenew_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Cấp mã mới'),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () => _showCustomPinDialog(acc),
                                  child: const Text('Đặt mã'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.indigo.shade50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: Colors.indigo.shade200,
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          children: [
                            const Text(
                              'MÃ 4 SỐ',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.indigo,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              pin,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 3,
                                color: Colors.indigo,
                              ),
                            ),
                          ],
                        ),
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
                  'Yêu cầu vừa khớp Khuôn mặt AI vừa nhập đúng Mã 4 số cho mọi ca đặc biệt',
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
                  'Tắt để test ghi nhận location_valid = false (báo vấn đề đỏ/vàng)',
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
                  'Cơ chế Offline-First',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.cloud_off_outlined),
                  title: const Text('Giả lập chế độ Mất mạng (Offline)'),
                  subtitle: const Text(
                    'Mọi lượt chấm công sẽ lưu tạm cục bộ với trạng thái pending',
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
                  'Ngưỡng cảnh báo dùng mã 4 số liên tục',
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

  Widget _kpiTile(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
