import 'dart:convert';
import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/attendance_record.dart';
import '../models/user_account.dart';
import '../services/auth_storage_service.dart';
import '../services/sync_service.dart';

class AttendanceHistoryScreen extends StatefulWidget {
  final UserAccount currentUser;

  const AttendanceHistoryScreen({super.key, required this.currentUser});

  @override
  State<AttendanceHistoryScreen> createState() =>
      _AttendanceHistoryScreenState();
}

class _AttendanceHistoryScreenState extends State<AttendanceHistoryScreen> {
  final _storage = AuthStorageService();
  final _syncService = SyncService();
  late Future<List<AttendanceRecord>> _recordsFuture;
  String _filter = 'ALL';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    setState(() {
      _recordsFuture = _storage.getAttendanceRecords(
        username: widget.currentUser.canViewAllRecords
            ? null
            : widget.currentUser.username,
      );
    });
  }

  Future<void> _syncOfflineQueue() async {
    final res = await _syncService.syncPendingRecords();
    _reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.message),
        backgroundColor: res.isOnline ? Colors.green : Colors.orange,
      ),
    );
  }

  void _showJsonPreview(AttendanceRecord record) {
    final pretty = const JsonEncoder.withIndent('  ').convert(
      record.toApiJson(),
    );
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chi tiết bản ghi (Context Binding)'),
        content: SingleChildScrollView(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.grey.shade900,
              borderRadius: BorderRadius.circular(12),
            ),
            child: SelectableText(
              pretty,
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
    final timeFormat = DateFormat('HH:mm - dd/MM/yyyy');

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.currentUser.canViewAllRecords
              ? 'Lịch sử ra/vào (Toàn bộ)'
              : 'Lịch sử ra/vào của tôi',
        ),
        actions: [
          IconButton(
            tooltip: 'Đồng bộ hàng đợi Offline',
            icon: const Icon(Icons.cloud_sync_outlined),
            onPressed: _syncOfflineQueue,
          ),
          IconButton(
            tooltip: 'Làm mới',
            icon: const Icon(Icons.refresh),
            onPressed: _reload,
          ),
        ],
      ),
      body: FutureBuilder<List<AttendanceRecord>>(
        future: _recordsFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          final allRecords = snapshot.data ?? [];
          if (allRecords.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.history, size: 64, color: Colors.grey),
                    SizedBox(height: 12),
                    Text(
                      'Chưa có lượt chấm công nào.',
                      style: TextStyle(fontSize: 16, color: Colors.grey),
                    ),
                  ],
                ),
              ),
            );
          }

          final records = allRecords.where((r) {
            switch (_filter) {
              case 'IN':
                return r.isCheckIn;
              case 'OUT':
                return r.isCheckOut;
              case 'FACE':
                return r.verifyMethod == AttendanceRecord.verifyFaceId;
              case 'PIN':
                return r.verifyMethod == AttendanceRecord.verifyPin4Digits;
              case 'PENDING':
                return r.isPendingSync;
              default:
                return true;
            }
          }).toList();

          return Column(
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                child: Row(
                  children: [
                    _chip('Tất cả (${allRecords.length})', 'ALL'),
                    const SizedBox(width: 8),
                    _chip('Vào ca', 'IN'),
                    const SizedBox(width: 8),
                    _chip('Ra ca', 'OUT'),
                    const SizedBox(width: 8),
                    _chip('Face AI', 'FACE'),
                    const SizedBox(width: 8),
                    _chip('Mã 4 số', 'PIN'),
                    const SizedBox(width: 8),
                    _chip('Pending', 'PENDING'),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: records.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final r = records[index];
                    final hasPhoto = r.checkInPhotoPath.isNotEmpty &&
                        File(r.checkInPhotoPath).existsSync();

                    return Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      child: ListTile(
                        onTap: () => _showJsonPreview(r),
                        contentPadding: const EdgeInsets.all(12),
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: hasPhoto
                              ? Image.file(
                                  File(r.checkInPhotoPath),
                                  width: 54,
                                  height: 54,
                                  fit: BoxFit.cover,
                                )
                              : Container(
                                  width: 54,
                                  height: 54,
                                  color: r.isCheckIn
                                      ? Colors.green.withValues(alpha: 0.15)
                                      : Colors.blue.withValues(alpha: 0.15),
                                  child: Icon(
                                    r.isCheckIn
                                        ? Icons.login_rounded
                                        : Icons.logout_rounded,
                                    color: r.isCheckIn
                                        ? Colors.green
                                        : Colors.blue,
                                  ),
                                ),
                        ),
                        title: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              margin: const EdgeInsets.only(right: 6),
                              decoration: BoxDecoration(
                                color: r.isCheckIn
                                    ? Colors.green.withValues(alpha: 0.15)
                                    : Colors.blue.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(6),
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
                            Expanded(
                              child: Text(
                                r.sessionTitle,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const SizedBox(height: 3),
                            Text('${r.fullName} (${r.studentCode})'),
                            Text(
                              '${r.verifyMethodLabel} • ${timeFormat.format(r.timestamp)}',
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
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: r.isPendingSync
                                    ? const Color(0xFFFFF3E0)
                                    : const Color(0xFFE8F5E9),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                r.isPendingSync ? 'Chờ mạng' : 'Đã đồng bộ',
                                style: TextStyle(
                                  color: r.isPendingSync
                                      ? Colors.deepOrange
                                      : Colors.green.shade700,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${(r.confidenceScore * 100).toStringAsFixed(0)}%',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.black54,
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
        },
      ),
    );
  }

  Widget _chip(String label, String key) {
    return ChoiceChip(
      label: Text(label),
      selected: _filter == key,
      onSelected: (_) => setState(() => _filter = key),
    );
  }
}
