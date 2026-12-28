import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/attendance_record.dart';
import '../models/user_account.dart';
import '../services/auth_storage_service.dart';
import '../services/device_context_service.dart';
import 'attendance_success_screen.dart';
import 'face_kiosk_screen.dart';

class CheckinTab extends StatefulWidget {
  final UserAccount user;
  final VoidCallback? onGoToAccounts;
  final VoidCallback? onGoToProfile;

  const CheckinTab({
    super.key,
    required this.user,
    this.onGoToAccounts,
    this.onGoToProfile,
  });

  @override
  State<CheckinTab> createState() => _CheckinTabState();
}

class _CheckinTabState extends State<CheckinTab> {
  static const int _minScanCooldownSeconds = 15;

  final _storage = AuthStorageService();
  final _deviceService = DeviceContextService.instance;

  bool _isBusy = false;
  bool _isLoadingLocation = false;
  DeviceLocationInfo? _currentLocation;
  String? _locationError;
  List<UserAccount> _allAccounts = [];
  List<AttendanceRecord> _todayRecords = [];

  @override
  void initState() {
    super.initState();
    _loadDashboard();
    _refreshLocation();
  }

  Future<void> _loadDashboard() async {
    final accounts = await _storage.getAllAccounts();
    final allRecords = await _storage.getAttendanceRecords();
    final now = DateTime.now();
    final today = allRecords
        .where(
          (r) =>
              r.timestamp.year == now.year &&
              r.timestamp.month == now.month &&
              r.timestamp.day == now.day,
        )
        .toList();
    if (!mounted) return;
    setState(() {
      _allAccounts = accounts.where((a) => !a.isLocked).toList();
      _todayRecords = today;
    });
  }

  Future<void> _refreshLocation() async {
    if (_isLoadingLocation) return;
    setState(() {
      _isLoadingLocation = true;
      _locationError = null;
    });
    try {
      final loc = await _deviceService.getCurrentLocation();
      if (!mounted) return;
      setState(() => _currentLocation = loc);
    } catch (e) {
      if (!mounted) return;
      setState(() => _locationError = e.toString());
    } finally {
      if (mounted) setState(() => _isLoadingLocation = false);
    }
  }

  Future<void> _startKioskScan() async {
    if (_isBusy) return;
    setState(() => _isBusy = true);

    try {
      final enrolled = await _storage.getEnrolledFaceAccounts();
      if (!mounted) return;

      if (enrolled.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text(
              'Chưa có nhân viên nào đăng ký khuôn mặt trong CSDL! Hãy đăng ký mặt trước.',
            ),
            action: widget.onGoToAccounts != null
                ? SnackBarAction(
                    label: 'Đăng ký ngay',
                    onPressed: widget.onGoToAccounts!,
                  )
                : (widget.onGoToProfile != null
                    ? SnackBarAction(
                        label: 'Hồ sơ',
                        onPressed: widget.onGoToProfile!,
                      )
                    : null),
          ),
        );
        return;
      }

      final scanResult = await Navigator.of(context).push<FaceKioskResult>(
        MaterialPageRoute(
          builder: (_) => FaceKioskScreen.identify(enrolledAccounts: enrolled),
        ),
      );

      if (scanResult == null || !mounted) return;

      final matchedUser = scanResult.matchedUser;
      final now = DateTime.now();

      // Kiểm tra chống quét đúp quá nhanh (15 giây)
      final latestToday =
          await _storage.findLatestRecordToday(matchedUser.username, now);
      if (latestToday != null) {
        final lastTime = latestToday.checkOutTime ?? latestToday.timestamp;
        final diffSec = now.difference(lastTime).inSeconds;
        if (diffSec >= 0 && diffSec < _minScanCooldownSeconds) {
          final remain = _minScanCooldownSeconds - diffSec;
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              backgroundColor: Colors.orange.shade800,
              content: Text(
                '${matchedUser.fullName} (${matchedUser.studentCode}) vừa chấm công cách đây ${diffSec}s. '
                'Vui lòng đợi thêm ${remain}s để tránh quét đúp.',
              ),
            ),
          );
          return;
        }
      }

      // Lấy GPS thực tế tại thời điểm chấm công (hiển thị vị trí, chưa giới hạn bán kính)
      final location =
          await _deviceService.tryGetCurrentLocation() ?? _currentLocation;
      if (location != null && mounted) {
        setState(() => _currentLocation = location);
      }

      final persistedPhoto = await _storage.saveFacePhoto(
        'checkin_${matchedUser.username}',
        scanResult.capturedPhotoPath,
      );

      final openShift =
          await _storage.findOpenShiftToday(matchedUser.username, now);
      late final AttendanceRecord savedRecord;

      if (openShift != null) {
        // Đã Check-in trong ngày -> ghi nhận Check-out (Ra ca)
        savedRecord = openShift.copyWith(
          checkOutTime: now,
          checkOutLatitude: location?.latitude,
          checkOutLongitude: location?.longitude,
          checkOutAddress: location?.address,
          matchScore: scanResult.similarity,
          hourlyRate: matchedUser.hourlyRate,
        );
        await _storage.updateAttendanceRecord(savedRecord);
      } else {
        // Chưa vào ca -> ghi nhận Check-in (Vào ca)
        final dateKey = DateFormat('yyyy-MM-dd').format(now);
        final dateDisplay = DateFormat('dd/MM/yyyy').format(now);
        savedRecord = AttendanceRecord(
          id: 'ATT-${now.millisecondsSinceEpoch}',
          username: matchedUser.username,
          fullName: matchedUser.fullName,
          studentCode: matchedUser.studentCode,
          sessionId: 'CA-$dateKey',
          sessionTitle: 'Ca làm việc $dateDisplay',
          timestamp: now,
          checkInPhotoPath: persistedPhoto,
          verificationMethod: 'FACE_ID_1N',
          matchScore: scanResult.similarity,
          checkInLatitude: location?.latitude,
          checkInLongitude: location?.longitude,
          checkInAddress: location?.address,
          hourlyRate: matchedUser.hourlyRate,
        );
        await _storage.addAttendanceRecord(savedRecord);
      }

      await _loadDashboard();
      if (!mounted) return;

      final scanNext = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => AttendanceSuccessScreen(
            user: matchedUser,
            record: savedRecord,
          ),
        ),
      );

      if (scanNext == true && mounted) {
        setState(() => _isBusy = false);
        await _startKioskScan();
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final enrolledCount =
        _allAccounts.where((a) => a.hasRegisteredFace).length;
    final timeFmt = DateFormat('HH:mm:ss');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Máy Chấm Công Face ID'),
        actions: [
          IconButton(
            tooltip: 'Tải lại dữ liệu',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              _loadDashboard();
              _refreshLocation();
            },
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await _loadDashboard();
          await _refreshLocation();
        },
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            // Banner tổng quan máy chấm công Kiosk
            Card(
              elevation: 0,
              color: colorScheme.primaryContainer.withValues(alpha: 0.55),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: colorScheme.primary,
                          child: const Icon(
                            Icons.face_retouching_natural_rounded,
                            color: Colors.white,
                            size: 28,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Chấm công nhận diện khuôn mặt 1:N',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                'CSDL máy: $enrolledCount / ${_allAccounts.length} nhân sự đã đăng ký Face ID',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: enrolledCount > 0
                                      ? Colors.teal.shade800
                                      : Colors.orange.shade900,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: _isBusy ? null : _startKioskScan,
                      icon: _isBusy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.camera_front_rounded),
                      label: const Text('Quét khuôn mặt Vào / Ra ca'),
                      style: FilledButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        textStyle: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (enrolledCount == 0 && widget.onGoToAccounts != null) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: widget.onGoToAccounts,
                        icon: const Icon(Icons.person_add_alt_1_outlined),
                        label: const Text('Đi tới Nhân sự để đăng ký khuôn mặt'),
                      ),
                    ],
                  ],
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Vị trí GPS hiện tại của máy chấm công
            Card(
              elevation: 0,
              color: colorScheme.surfaceContainerLow,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: colorScheme.outlineVariant),
              ),
              child: ListTile(
                leading: Icon(
                  Icons.location_on_outlined,
                  color: _currentLocation != null
                      ? Colors.green.shade700
                      : Colors.orange.shade700,
                ),
                title: const Text(
                  'Vị trí GPS điểm danh hiện tại',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                ),
                subtitle: Text(
                  _isLoadingLocation
                      ? 'Đang lấy tọa độ GPS...'
                      : (_currentLocation?.displayLabel ??
                          _locationError ??
                          'Chưa lấy được vị trí GPS (nhấn làm mới)'),
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: IconButton(
                  tooltip: 'Làm mới GPS',
                  icon: _isLoadingLocation
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.my_location),
                  onPressed: _isLoadingLocation ? null : _refreshLocation,
                ),
              ),
            ),

            const SizedBox(height: 18),

            // Quy trình ngắn gọn
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Đã điểm danh hôm nay (${_todayRecords.length})',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                Text(
                  DateFormat('dd/MM/yyyy').format(DateTime.now()),
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            if (_todayRecords.isEmpty)
              Card(
                elevation: 0,
                color: colorScheme.surfaceContainerLow,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: colorScheme.outlineVariant),
                ),
                child: const Padding(
                  padding: EdgeInsets.all(22),
                  child: Column(
                    children: [
                      Icon(Icons.how_to_reg_outlined,
                          size: 40, color: Colors.grey),
                      SizedBox(height: 8),
                      Text(
                        'Chưa có lượt chấm công nào hôm nay.\nĐưa khuôn mặt vào máy: lần 1 Vào ca, lần 2 Ra ca.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.grey, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              )
            else
              ..._todayRecords.map((r) {
                final done = r.hasValidCheckOut;
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                    side: BorderSide(color: colorScheme.outlineVariant),
                  ),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: done
                          ? Colors.green.withValues(alpha: 0.15)
                          : Colors.indigo.withValues(alpha: 0.15),
                      child: Icon(
                        done ? Icons.verified_rounded : Icons.login_rounded,
                        color: done ? Colors.green : Colors.indigo,
                      ),
                    ),
                    title: Text(
                      '${r.fullName} (${r.studentCode})',
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                      ),
                    ),
                    subtitle: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          done
                              ? 'Vào ${timeFmt.format(r.timestamp)} → Ra ${timeFmt.format(r.checkOutTime!)} (${r.workedHours.toStringAsFixed(2)}h)'
                              : 'Vào ca: ${timeFmt.format(r.timestamp)} • Đang trong ca',
                          style: const TextStyle(fontSize: 12),
                        ),
                        if (r.checkInLocationLabel != null)
                          Text(
                            'GPS: ${r.checkInLocationLabel}',
                            style: const TextStyle(fontSize: 11),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                      ],
                    ),
                    trailing: Chip(
                      label: Text(done ? 'Đã ra ca' : 'Đã vào ca'),
                      labelStyle: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: done ? Colors.green.shade800 : Colors.indigo,
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}
