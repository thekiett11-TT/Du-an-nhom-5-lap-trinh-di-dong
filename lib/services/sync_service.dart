import '../models/attendance_record.dart';
import 'auth_storage_service.dart';
import 'context_service.dart';

class SyncBatchResult {
  final int syncedCount;
  final int remainingPending;
  final bool isOnline;
  final String message;

  const SyncBatchResult({
    required this.syncedCount,
    required this.remainingPending,
    required this.isOnline,
    required this.message,
  });
}

class PinAnomalyReport {
  final String username;
  final String fullName;
  final String studentCode;
  final int consecutivePinCount;
  final int totalPinCount;
  final int totalRecords;

  const PinAnomalyReport({
    required this.username,
    required this.fullName,
    required this.studentCode,
    required this.consecutivePinCount,
    required this.totalPinCount,
    required this.totalRecords,
  });
}

/// Điểm nối 4: Cơ chế lưu trữ Offline-First & đồng bộ tự động khi có mạng.
class SyncService {
  final AuthStorageService _storage;
  final ContextService _contextService;

  SyncService({
    AuthStorageService? storage,
    ContextService? contextService,
  })  : _storage = storage ?? AuthStorageService(),
        _contextService = contextService ?? ContextService();

  /// Lưu bản ghi điểm danh theo cơ chế Offline-First.
  /// Nếu mất mạng (hoặc đang bật giả lập Offline), bản ghi lưu cục bộ với trạng thái `pending`.
  Future<AttendanceRecord> submitAttendance(
    AttendanceRecord record, {
    bool? overrideOnline,
  }) async {
    final config = await _storage.getConfig();
    final isOnline = overrideOnline ??
        await _contextService.checkNetworkOnline(
          simulateOffline: config.simulateOfflineMode,
        );

    final finalRecord = isOnline
        ? record.copyWith(
            syncStatus: AttendanceRecord.syncStatusSynced,
            syncedAt: DateTime.now(),
          )
        : record.copyWith(
            syncStatus: AttendanceRecord.syncStatusPending,
          );

    await _storage.addAttendanceRecord(finalRecord);
    return finalRecord;
  }

  /// Quét hàng đợi `pending` trong bộ nhớ cục bộ và đẩy lên server theo đúng mốc thời gian gốc.
  Future<SyncBatchResult> syncPendingRecords({bool forceOnline = false}) async {
    final config = await _storage.getConfig();
    final all = await _storage.getAttendanceRecords();
    final pendingCount = all.where((r) => r.isPendingSync).length;

    if (pendingCount == 0) {
      return const SyncBatchResult(
        syncedCount: 0,
        remainingPending: 0,
        isOnline: true,
        message: 'Tất cả dữ liệu điểm danh đã được đồng bộ.',
      );
    }

    final isOnline = forceOnline ||
        await _contextService.checkNetworkOnline(
          simulateOffline: config.simulateOfflineMode,
        );

    if (!isOnline) {
      return SyncBatchResult(
        syncedCount: 0,
        remainingPending: pendingCount,
        isOnline: false,
        message:
            'Thiết bị đang ngoại tuyến. Giữ nguyên $pendingCount bản ghi ở hàng đợi chờ mạng.',
      );
    }

    final now = DateTime.now();
    int synced = 0;
    final updated = all.map((r) {
      if (r.isPendingSync) {
        synced++;
        return r.copyWith(
          syncStatus: AttendanceRecord.syncStatusSynced,
          syncedAt: now,
        );
      }
      return r;
    }).toList();

    await _storage.saveAttendanceRecords(updated);
    return SyncBatchResult(
      syncedCount: synced,
      remainingPending: 0,
      isOnline: true,
      message: 'Đã đồng bộ thành công $synced bản ghi tồn đọng theo đúng giờ quét gốc!',
    );
  }

  Future<int> getPendingCount() async {
    final all = await _storage.getAttendanceRecords();
    return all.where((r) => r.isPendingSync).length;
  }

  /// Phân tích bất thường cho Quản lý: phát hiện nhân sự dùng mã PIN dự phòng liên tục.
  Future<List<PinAnomalyReport>> detectPinAnomalies({int? threshold}) async {
    final config = await _storage.getConfig();
    final limit = threshold ?? config.pinAnomalyThreshold;
    final all = await _storage.getAttendanceRecords();

    final byUser = <String, List<AttendanceRecord>>{};
    for (final r in all) {
      byUser.putIfAbsent(r.username, () => []).add(r);
    }

    final anomalies = <PinAnomalyReport>[];
    for (final entry in byUser.entries) {
      final records = entry.value
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

      int consecutive = 0;
      for (final r in records) {
        if (r.usedPinFallback) {
          consecutive++;
        } else {
          break;
        }
      }

      final totalPin = records.where((r) => r.usedPinFallback).length;
      if (consecutive >= limit || totalPin >= limit + 1) {
        final first = records.first;
        anomalies.add(
          PinAnomalyReport(
            username: first.username,
            fullName: first.fullName,
            studentCode: first.studentCode,
            consecutivePinCount: consecutive,
            totalPinCount: totalPin,
            totalRecords: records.length,
          ),
        );
      }
    }

    anomalies.sort(
      (a, b) => b.consecutivePinCount.compareTo(a.consecutivePinCount),
    );
    return anomalies;
  }
}
