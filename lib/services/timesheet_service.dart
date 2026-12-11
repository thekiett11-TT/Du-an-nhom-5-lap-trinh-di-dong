import '../models/attendance_record.dart';
import '../models/user_account.dart';

enum TimesheetPeriod { day, month, year }

class DailyWorkLog {
  final DateTime date;
  final List<AttendanceRecord> records;
  final DateTime? firstCheckIn;
  final DateTime? lastCheckOut;
  final Duration workedDuration;
  final List<String> issues;

  const DailyWorkLog({
    required this.date,
    required this.records,
    required this.firstCheckIn,
    required this.lastCheckOut,
    required this.workedDuration,
    required this.issues,
  });

  bool get hasIssue => issues.isNotEmpty;
}

class AccountTimesheetSummary {
  final UserAccount user;
  final Duration totalWorkedDuration;
  final int daysWithActivity;
  final int totalCheckIns;
  final int totalCheckOuts;
  final int pinUsageCount;
  final List<DailyWorkLog> dailyLogs;
  final List<String> issues;

  const AccountTimesheetSummary({
    required this.user,
    required this.totalWorkedDuration,
    required this.daysWithActivity,
    required this.totalCheckIns,
    required this.totalCheckOuts,
    required this.pinUsageCount,
    required this.dailyLogs,
    required this.issues,
  });

  bool get hasIssue => issues.isNotEmpty || dailyLogs.any((d) => d.hasIssue);
}

/// Dịch vụ tổng hợp bảng biểu thời gian làm việc Ra / Vào theo Ngày, Tháng, Năm
/// và phát hiện các vấn đề chấm công cho tài khoản Quản lý.
class TimesheetService {
  static String formatDuration(Duration duration) {
    final totalMinutes = duration.inMinutes;
    if (totalMinutes <= 0) return '0g 00p';
    final hours = totalMinutes ~/ 60;
    final minutes = totalMinutes % 60;
    return '${hours}g ${minutes.toString().padLeft(2, '0')}p';
  }

  static bool matchesPeriod(
    DateTime timestamp,
    TimesheetPeriod period,
    DateTime anchor,
  ) {
    switch (period) {
      case TimesheetPeriod.day:
        return timestamp.year == anchor.year &&
            timestamp.month == anchor.month &&
            timestamp.day == anchor.day;
      case TimesheetPeriod.month:
        return timestamp.year == anchor.year && timestamp.month == anchor.month;
      case TimesheetPeriod.year:
        return timestamp.year == anchor.year;
    }
  }

  static List<AccountTimesheetSummary> buildReport({
    required List<UserAccount> accounts,
    required List<AttendanceRecord> allRecords,
    required TimesheetPeriod period,
    required DateTime anchorDate,
    int pinAnomalyThreshold = 2,
  }) {
    final filteredRecords = allRecords
        .where((r) => matchesPeriod(r.timestamp, period, anchorDate))
        .toList();

    final recordsByUser = <String, List<AttendanceRecord>>{};
    for (final r in filteredRecords) {
      recordsByUser.putIfAbsent(r.username.toLowerCase(), () => []).add(r);
    }

    final summaries = <AccountTimesheetSummary>[];

    for (final account in accounts) {
      final userRecords =
          List<AttendanceRecord>.from(
              recordsByUser[account.username.toLowerCase()] ?? const [],
            )
            ..sort((a, b) => a.timestamp.compareTo(b.timestamp));

      final byDay = <String, List<AttendanceRecord>>{};
      for (final r in userRecords) {
        final key =
            '${r.timestamp.year}-${r.timestamp.month.toString().padLeft(2, '0')}-${r.timestamp.day.toString().padLeft(2, '0')}';
        byDay.putIfAbsent(key, () => []).add(r);
      }

      final dailyLogs = <DailyWorkLog>[];
      var totalDuration = Duration.zero;
      int totalCheckIns = 0;
      int totalCheckOuts = 0;
      int pinCount = 0;
      int consecutivePin = 0;
      int maxConsecutivePin = 0;

      for (final r in userRecords) {
        if (r.isCheckIn) totalCheckIns++;
        if (r.isCheckOut) totalCheckOuts++;
        if (r.usedPinFallback) {
          pinCount++;
          consecutivePin++;
          if (consecutivePin > maxConsecutivePin) {
            maxConsecutivePin = consecutivePin;
          }
        } else {
          consecutivePin = 0;
        }
      }

      for (final entry in byDay.entries) {
        final dayRecords = entry.value
          ..sort((a, b) => a.timestamp.compareTo(b.timestamp));
        final first = dayRecords.first.timestamp;
        final dayDate = DateTime(first.year, first.month, first.day);

        DateTime? firstIn;
        DateTime? lastOut;
        DateTime? openIn;
        var dayWorked = Duration.zero;
        final dayIssues = <String>[];

        for (final r in dayRecords) {
          if (!r.locationValid) {
            if (!dayIssues.contains('Chấm công ngoài vị trí văn phòng')) {
              dayIssues.add('Chấm công ngoài vị trí văn phòng');
            }
          }
          if (r.isCheckIn) {
            firstIn ??= r.timestamp;
            openIn = r.timestamp;
          } else {
            lastOut = r.timestamp;
            if (openIn != null && r.timestamp.isAfter(openIn)) {
              dayWorked += r.timestamp.difference(openIn);
              openIn = null;
            } else if (openIn == null) {
              dayIssues.add('Có lượt Ra ca nhưng thiếu lượt Vào ca trước đó');
            }
          }
        }

        if (openIn != null) {
          dayIssues.add('Thiếu chấm công Ra ca (chưa hoàn tất ngày công)');
        }

        if (dayWorked > Duration.zero && dayWorked.inMinutes < 240) {
          dayIssues.add(
            'Tổng thời gian làm việc ít hơn 4 giờ (${formatDuration(dayWorked)})',
          );
        }

        totalDuration += dayWorked;
        dailyLogs.add(
          DailyWorkLog(
            date: dayDate,
            records: dayRecords,
            firstCheckIn: firstIn,
            lastCheckOut: lastOut,
            workedDuration: dayWorked,
            issues: dayIssues,
          ),
        );
      }

      dailyLogs.sort((a, b) => b.date.compareTo(a.date));

      final accountIssues = <String>[];
      if (account.isLocked) {
        accountIssues.add('Tài khoản đang bị Admin khóa');
      }
      final missingOutDays = dailyLogs
          .where((d) => d.issues.any((i) => i.contains('Thiếu chấm công Ra ca')))
          .length;
      if (missingOutDays > 0) {
        accountIssues.add('Thiếu chấm công Ra ca ($missingOutDays ngày)');
      }
      if (maxConsecutivePin >= pinAnomalyThreshold) {
        accountIssues.add(
          'Dùng mã 4 số liên tiếp $maxConsecutivePin lần (cần kiểm tra)',
        );
      }
      if (userRecords.any((r) => !r.locationValid)) {
        accountIssues.add('Có lượt chấm công ngoài khu vực văn phòng');
      }

      summaries.add(
        AccountTimesheetSummary(
          user: account,
          totalWorkedDuration: totalDuration,
          daysWithActivity: dailyLogs.length,
          totalCheckIns: totalCheckIns,
          totalCheckOuts: totalCheckOuts,
          pinUsageCount: pinCount,
          dailyLogs: dailyLogs,
          issues: accountIssues,
        ),
      );
    }

    // Ưu tiên đưa tài khoản có vấn đề (khung đỏ + dấu chấm than vàng) lên đầu bảng
    summaries.sort((a, b) {
      if (a.hasIssue != b.hasIssue) return a.hasIssue ? -1 : 1;
      return b.totalWorkedDuration.compareTo(a.totalWorkedDuration);
    });

    return summaries;
  }
}
