import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../models/attendance_config.dart';
import '../models/attendance_record.dart';
import '../models/user_account.dart';
import '../services/auth_storage_service.dart';
import '../services/context_service.dart';
import '../services/pin_auth_service.dart';
import '../services/scanner_service.dart';
import '../services/sync_service.dart';
import 'attendance_failed_screen.dart';
import 'attendance_success_screen.dart';
import 'face_verify_screen.dart';
import 'qr_scanner_screen.dart';

enum _PipelineStage {
  tier1Identify,
  tier2Face,
  tier2Pin,
  tier3Syncing,
}

/// Màn hình chính điều phối mô hình Xác thực Đa lớp Liên kết (Unified Multi-Factor Attendance Pipeline):
/// - Tầng 1: Kiểm tra bối cảnh ngầm (GPS/Wi-Fi + Device ID) + Quét QR/Barcode
/// - Tầng 2: Điều phối động giữa Khuôn mặt AI (Nhánh 1) và Mã PIN 4 số (Nhánh 2 / Dự phòng / Bảo mật kép)
/// - Tầng 3: Gắn kết dữ liệu ngữ cảnh (Context Binding) & Đồng bộ Offline-First (pending -> synced)
class UnifiedAttendanceScreen extends StatefulWidget {
  final UserAccount currentUser;
  final VoidCallback? onGoToProfile;

  const UnifiedAttendanceScreen({
    super.key,
    required this.currentUser,
    this.onGoToProfile,
  });

  @override
  State<UnifiedAttendanceScreen> createState() =>
      _UnifiedAttendanceScreenState();
}

class _UnifiedAttendanceScreenState extends State<UnifiedAttendanceScreen> {
  final _storage = AuthStorageService();
  final _contextService = ContextService();
  final _syncService = SyncService();

  AttendanceConfig _config = const AttendanceConfig();
  AttendanceContextStatus? _contextStatus;
  bool _loadingContext = true;

  _PipelineStage _stage = _PipelineStage.tier1Identify;

  // Dữ liệu sau Điểm nối 1 (Quét QR/Barcode -> Tra cứu Local Cache)
  ScanIdentifyResult? _scanResult;
  UserAccount? _identifiedUser;

  // Dữ liệu sau Điểm nối 2 (Face AI / PIN Fallback / Bảo mật kép)
  FaceVerifyResult? _verifiedFaceResult;
  String? _routingNotice;
  String _pinInput = '';
  String? _pinError;
  int _pinWrongCount = 0;
  bool _isSubmitting = false;

  bool get _isDualFactorRequired {
    final user = _identifiedUser ?? widget.currentUser;
    return _config.globalDualFactorEnabled || user.requireDualFactor;
  }

  @override
  void initState() {
    super.initState();
    _loadContextAndConfig();
  }

  Future<void> _loadContextAndConfig() async {
    setState(() => _loadingContext = true);
    final config = await _storage.getConfig();
    final ctxStatus = await _contextService.evaluateContext(config);
    if (!mounted) return;
    setState(() {
      _config = config;
      _contextStatus = ctxStatus;
      _loadingContext = false;
    });
  }

  /// Tầng 1 -> Điểm nối 1: Mở camera quét QR phiên hoặc QR/Barcode thẻ nhân viên.
  Future<void> _startQrOrBarcodeScan() async {
    final result = await Navigator.of(context).push<ScanIdentifyResult>(
      MaterialPageRoute(builder: (_) => const QrScannerScreen()),
    );
    if (result == null || !mounted) return;
    await _resolveIdentifiedUserAndRoute(result);
  }

  /// Tiện ích test nhanh trên 1 máy: định danh trực tiếp bằng thẻ của tài khoản đang đăng nhập.
  Future<void> _quickIdentifyCurrentUser() async {
    final raw = ScannerService.buildEmployeeCardPayload(
      widget.currentUser.studentCode,
    );
    final parsed = ScannerService.parseRawScan(
      rawValue: raw,
      isQrFormat: true,
    );
    if (parsed == null) return;
    await _resolveIdentifiedUserAndRoute(parsed);
  }

  /// Điểm nối 1: Từ chuỗi QR/Barcode -> truy vấn Local Cache -> tự động điều phối Tầng 2.
  Future<void> _resolveIdentifiedUserAndRoute(
    ScanIdentifyResult scanResult,
  ) async {
    UserAccount? targetUser;
    if (scanResult.isEmployeeCardScan) {
      targetUser = await _storage.findUserByCodeOrUsername(
        scanResult.scannedEmployeeCode!,
      );
      if (!mounted) return;
      if (targetUser == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Không tìm thấy nhân sự mang mã "${scanResult.scannedEmployeeCode}" trong bộ nhớ cục bộ!',
            ),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }
    } else {
      targetUser = await _storage.getUserProfile(widget.currentUser.username) ??
          widget.currentUser;
    }

    if (!mounted) return;

    // Kiểm tra chống điểm danh trùng trong cùng 1 phiên QR
    final alreadyCheckedIn = await _storage.hasCheckedInSession(
      targetUser.username,
      scanResult.session.sessionId,
    );
    if (!mounted) return;
    if (alreadyCheckedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${targetUser.fullName} (${targetUser.studentCode}) đã điểm danh phiên "${scanResult.session.title}" trước đó rồi!',
          ),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final hasValidFace = targetUser.hasFaceEmbedding &&
        targetUser.faceImagePath != null &&
        File(targetUser.faceImagePath!).existsSync();

    setState(() {
      _scanResult = scanResult;
      _identifiedUser = targetUser;
      _verifiedFaceResult = null;
      _pinInput = '';
      _pinError = null;
      _pinWrongCount = 0;

      if (hasValidFace) {
        _stage = _PipelineStage.tier2Face;
        _routingNotice = _isDualFactorRequired
            ? 'Bảo mật kép đang BẬT: Cần xác thực Khuôn mặt AI trước, sau đó nhập mã PIN 4 số.'
            : 'Đã tìm thấy vector khuôn mặt trong Local Cache -> Ưu tiên Nhánh 1 (Khuôn mặt AI).';
      } else {
        _stage = _PipelineStage.tier2Pin;
        _routingNotice =
            'Nhân sự chưa đăng ký khuôn mặt -> Tự động điều phối sang Nhánh 2 (Mã PIN 4 số).';
      }
    });

    // Tự động mở camera trước ngay khi định danh xong và có dữ liệu khuôn mặt
    if (hasValidFace) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      if (mounted && _stage == _PipelineStage.tier2Face) {
        await _runFaceVerification();
      }
    }
  }

  /// Tầng 2 - Nhánh 1: Xác thực khuôn mặt AI có hỗ trợ Fallback sang PIN sau 5 giây hoặc 3 lần lỗi.
  Future<void> _runFaceVerification() async {
    final user = _identifiedUser;
    final scan = _scanResult;
    if (user == null || scan == null) return;

    final faceResult = await Navigator.of(context).push<FaceVerifyResult>(
      MaterialPageRoute(
        builder: (_) => FaceVerifyScreen(
          isRegistration: false,
          title: 'Tầng 2: Xác thực Khuôn mặt AI',
          expectedSignature: user.faceSignature,
          allowPinFallback: true,
          maxRetriesBeforePin: _config.maxFaceRetriesBeforePin,
          fallbackTimeoutSeconds: _config.faceFallbackTimeoutSeconds,
        ),
      ),
    );

    if (faceResult == null || !mounted) return;

    // Điểm nối 2: Người dùng chọn chuyển sang PIN dự phòng (hoặc sau 3 lần lỗi / 5s timeout)
    if (faceResult.fallbackToPinRequested) {
      setState(() {
        _stage = _PipelineStage.tier2Pin;
        _pinInput = '';
        _pinError = null;
        _routingNotice =
            'Đã kích hoạt cơ chế Fallback: Chuyển từ Khuôn mặt AI sang Nhánh 2 (Mã PIN 4 số).';
      });
      return;
    }

    if (!faceResult.matched) {
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => AttendanceFailedScreen(
            user: user,
            session: scan.session,
            reason: faceResult.failureReason ??
                'Khuôn mặt không khớp với hồ sơ đã đăng ký.',
            capturedPhotoPath:
                faceResult.photoPath.isEmpty ? null : faceResult.photoPath,
            onSwitchToPin: () {
              Navigator.of(context).pop();
              if (!mounted) return;
              setState(() {
                _stage = _PipelineStage.tier2Pin;
                _routingNotice =
                    'Chuyển sang xác thực dự phòng bằng mã PIN 4 số.';
              });
            },
          ),
        ),
      );
      return;
    }

    // Khuôn mặt khớp thành công!
    setState(() {
      _verifiedFaceResult = faceResult;
    });

    // Kiểm tra chế độ Bảo mật kép (vừa Face AI vừa PIN 4 số)
    if (_isDualFactorRequired) {
      setState(() {
        _stage = _PipelineStage.tier2Pin;
        _pinInput = '';
        _pinError = null;
        _routingNotice =
            'Bước 1/2 (Khuôn mặt AI) đạt ${(faceResult.confidenceScore * 100).toStringAsFixed(1)}%. Vui lòng nhập thêm mã PIN 4 số để hoàn tất Bảo mật kép!';
      });
      return;
    }

    // Hoàn tất Tầng 3 với phương thức FACE_ID
    await _finalizeTier3Attendance(
      verifyMethod: AttendanceRecord.verifyFaceId,
      confidenceScore: faceResult.confidenceScore,
      rawPhotoPath: faceResult.photoPath,
      faceMatched: true,
    );
  }

  void _onPinDigitTap(String digit) {
    if (_isSubmitting || _pinInput.length >= 4) return;
    setState(() {
      _pinInput += digit;
      _pinError = null;
    });
    if (_pinInput.length == 4) {
      _verifyPinInput();
    }
  }

  void _onPinBackspace() {
    if (_isSubmitting || _pinInput.isEmpty) return;
    setState(() {
      _pinInput = _pinInput.substring(0, _pinInput.length - 1);
      _pinError = null;
    });
  }

  Future<void> _verifyPinInput() async {
    final user = _identifiedUser;
    if (user == null) return;

    final isValid = PinAuthService.verifyPin(
      user: user,
      inputPin: _pinInput,
    );

    if (!isValid) {
      setState(() {
        _pinWrongCount++;
        _pinInput = '';
        _pinError =
            'Mã PIN không chính xác (sai $_pinWrongCount lần). Vui lòng thử lại!';
      });
      return;
    }

    // Nếu trước đó đã khớp Face AI -> Bảo mật kép (FACE_AND_PIN)
    final isDual = _verifiedFaceResult != null && _verifiedFaceResult!.matched;
    await _finalizeTier3Attendance(
      verifyMethod: isDual
          ? AttendanceRecord.verifyFaceAndPin
          : AttendanceRecord.verifyPin4Digits,
      confidenceScore: isDual ? _verifiedFaceResult!.confidenceScore : 1.0,
      rawPhotoPath: isDual ? _verifiedFaceResult!.photoPath : '',
      faceMatched: isDual,
    );
  }

  /// Tầng 3: Đóng gói Context Binding (Điểm nối 3) & lưu Offline-First (Điểm nối 4).
  Future<void> _finalizeTier3Attendance({
    required String verifyMethod,
    required double confidenceScore,
    required String rawPhotoPath,
    required bool faceMatched,
  }) async {
    final user = _identifiedUser;
    final scan = _scanResult;
    if (user == null || scan == null || _isSubmitting) return;

    setState(() {
      _isSubmitting = true;
      _stage = _PipelineStage.tier3Syncing;
    });

    try {
      String savedPhotoPath = '';
      if (rawPhotoPath.isNotEmpty && File(rawPhotoPath).existsSync()) {
        savedPhotoPath = await _storage.saveCheckInPhoto(
          user.username,
          File(rawPhotoPath),
        );
      }

      final ctx = await _contextService.evaluateContext(_config);
      final record = AttendanceRecord(
        id: 'ATT-${DateTime.now().millisecondsSinceEpoch}',
        username: user.username,
        fullName: user.fullName,
        studentCode: user.studentCode,
        sessionId: scan.session.sessionId,
        sessionTitle: scan.session.title,
        timestamp: DateTime.now(),
        checkInPhotoPath: savedPhotoPath,
        faceMatched: faceMatched,
        identifyMethod: scan.identifyMethod,
        verifyMethod: verifyMethod,
        confidenceScore: confidenceScore,
        locationValid: ctx.locationValid,
        deviceId: ctx.deviceId,
        contextNote: '${ctx.wifiStatusLabel} | ${ctx.gpsStatusLabel}',
      );

      final savedRecord = await _syncService.submitAttendance(record);
      if (!mounted) return;

      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => AttendanceSuccessScreen(
            user: user,
            record: savedRecord,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isSubmitting = false);
      }
    }
  }

  void _resetPipeline() {
    setState(() {
      _stage = _PipelineStage.tier1Identify;
      _scanResult = null;
      _identifiedUser = null;
      _verifiedFaceResult = null;
      _routingNotice = null;
      _pinInput = '';
      _pinError = null;
      _pinWrongCount = 0;
    });
    _loadContextAndConfig();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Điểm danh Đa lớp (3 Tầng)'),
        actions: [
          if (_stage != _PipelineStage.tier1Identify)
            IconButton(
              tooltip: 'Làm lại từ Tầng 1',
              icon: const Icon(Icons.restart_alt),
              onPressed: _resetPipeline,
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildPipelineStepper(colorScheme),
          const SizedBox(height: 14),
          _buildContextBanner(colorScheme),
          const SizedBox(height: 16),
          if (_stage == _PipelineStage.tier1Identify)
            _buildTier1Section(colorScheme),
          if (_stage == _PipelineStage.tier2Face)
            _buildTier2FaceSection(colorScheme),
          if (_stage == _PipelineStage.tier2Pin)
            _buildTier2PinSection(colorScheme),
          if (_stage == _PipelineStage.tier3Syncing)
            _buildTier3SyncingSection(),
        ],
      ),
    );
  }

  Widget _buildPipelineStepper(ColorScheme colorScheme) {
    final activeStep = switch (_stage) {
      _PipelineStage.tier1Identify => 1,
      _PipelineStage.tier2Face || _PipelineStage.tier2Pin => 2,
      _PipelineStage.tier3Syncing => 3,
    };

    Widget item(int num, String label) {
      final done = activeStep > num;
      final active = activeStep == num;
      final bg = done
          ? Colors.green
          : (active ? colorScheme.primary : colorScheme.surfaceContainerHighest);
      final fg = done || active ? Colors.white : colorScheme.onSurfaceVariant;

      return Expanded(
        child: Column(
          children: [
            CircleAvatar(
              radius: 15,
              backgroundColor: bg,
              child: done
                  ? const Icon(Icons.check, size: 16, color: Colors.white)
                  : Text(
                      '$num',
                      style: TextStyle(
                        color: fg,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                    ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: active ? FontWeight.bold : FontWeight.normal,
                color: active ? colorScheme.primary : colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      );
    }

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        child: Row(
          children: [
            item(1, 'Tầng 1\nĐịnh danh'),
            const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
            item(2, 'Tầng 2\nXác thực'),
            const Icon(Icons.chevron_right, size: 18, color: Colors.grey),
            item(3, 'Tầng 3\nĐồng bộ'),
          ],
        ),
      ),
    );
  }

  Widget _buildContextBanner(ColorScheme colorScheme) {
    if (_loadingContext || _contextStatus == null) {
      return const LinearProgressIndicator();
    }
    final ctx = _contextStatus!;
    return Card(
      elevation: 0,
      color: ctx.locationValid
          ? Colors.green.withValues(alpha: 0.08)
          : Colors.orange.withValues(alpha: 0.12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: ctx.locationValid
              ? Colors.green.withValues(alpha: 0.4)
              : Colors.orange,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  ctx.locationValid
                      ? Icons.verified_user_outlined
                      : Icons.location_off_outlined,
                  size: 18,
                  color: ctx.locationValid ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Kiểm tra bối cảnh ngầm (Tầng 1)',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: ctx.isOnline ? Colors.green : Colors.deepOrange,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    ctx.isOnline ? 'Online' : 'Offline-First',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '• ${ctx.wifiStatusLabel}\n• ${ctx.gpsStatusLabel}\n• Thiết bị: ${ctx.deviceId}',
              style: TextStyle(
                fontSize: 12,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTier1Section(ColorScheme colorScheme) {
    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(
              Icons.qr_code_scanner_rounded,
              size: 64,
              color: colorScheme.primary,
            ),
            const SizedBox(height: 12),
            const Text(
              'Tầng 1: Quét QR phiên hoặc Barcode thẻ NV',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Hệ thống sẽ tự động truy vấn Local Cache sau khi quét:\n'
              '• Có dữ liệu khuôn mặt → mở Camera AI (tự chuyển PIN nếu lỗi 3 lần / quá 5s)\n'
              '• Chưa có khuôn mặt → chuyển thẳng sang nhập Mã PIN 4 số',
              style: TextStyle(
                fontSize: 13,
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: _startQrOrBarcodeScan,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Quét QR / Barcode ngay'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 15),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _quickIdentifyCurrentUser,
              icon: const Icon(Icons.badge_outlined),
              label: Text(
                'Định danh nhanh bằng thẻ (${widget.currentUser.studentCode})',
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildIdentifiedUserCard(ColorScheme colorScheme) {
    final user = _identifiedUser!;
    final scan = _scanResult!;
    return Card(
      elevation: 0,
      color: colorScheme.primaryContainer.withValues(alpha: 0.4),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: colorScheme.primary,
                  child: const Icon(Icons.person, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.fullName,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        '${user.studentCode} • ${user.role} (${user.department})',
                        style: TextStyle(
                          fontSize: 12,
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (_isDualFactorRequired)
                  const Chip(
                    label: Text(
                      'Bảo mật kép',
                      style: TextStyle(fontSize: 11, color: Colors.white),
                    ),
                    backgroundColor: Colors.deepPurple,
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
            const Divider(height: 18),
            Text(
              'Phiên: ${scan.session.title} (${scan.identifyMethod})',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
            if (_routingNotice != null) ...[
              const SizedBox(height: 6),
              Text(
                _routingNotice!,
                style: TextStyle(
                  fontSize: 12,
                  color: colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildTier2FaceSection(ColorScheme colorScheme) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildIdentifiedUserCard(colorScheme),
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          color: colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Icon(
                  Icons.face_retouching_natural,
                  size: 64,
                  color: colorScheme.primary,
                ),
                const SizedBox(height: 12),
                const Text(
                  'Tầng 2 — Nhánh 1: Xác thực Khuôn mặt AI',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'So khớp bằng MobileFaceNet AI. Nếu thất bại ${_config.maxFaceRetriesBeforePin} lần hoặc quá ${_config.faceFallbackTimeoutSeconds} giây, nút mã PIN 4 số sẽ tự động nổi bật để dự phòng.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _runFaceVerification,
                  icon: const Icon(Icons.camera_front),
                  label: const Text('Mở Camera Xác thực Khuôn mặt'),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                  ),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: () {
                    setState(() {
                      _stage = _PipelineStage.tier2Pin;
                      _routingNotice =
                          'Chuyển thủ công sang Nhánh 2 (Mã PIN 4 số dự phòng).';
                    });
                  },
                  icon: const Icon(Icons.dialpad_rounded),
                  label: const Text('Chuyển sang Mã PIN 4 số (Dự phòng)'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTier2PinSection(ColorScheme colorScheme) {
    final isSecondStepDual =
        _verifiedFaceResult != null && _verifiedFaceResult!.matched;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildIdentifiedUserCard(colorScheme),
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          color: colorScheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Icon(
                  isSecondStepDual ? Icons.security_rounded : Icons.pin_rounded,
                  size: 46,
                  color: isSecondStepDual
                      ? Colors.deepPurple
                      : colorScheme.primary,
                ),
                const SizedBox(height: 8),
                Text(
                  isSecondStepDual
                      ? 'Bảo mật kép (Bước 2/2): Nhập PIN 4 số'
                      : 'Tầng 2 — Nhánh 2: Xác thực Mã PIN 4 số',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Mã PIN được đối chiếu an toàn bằng hàm băm SHA-256',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(4, (index) {
                    final filled = index < _pinInput.length;
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: filled
                            ? colorScheme.primary
                            : Colors.transparent,
                        border: Border.all(
                          color: _pinError != null
                              ? colorScheme.error
                              : colorScheme.primary,
                          width: 2,
                        ),
                      ),
                    );
                  }),
                ),
                if (_pinError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _pinError!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: colorScheme.error,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                _buildNumericKeypad(colorScheme),
                if (!isSecondStepDual &&
                    (_identifiedUser?.hasFaceEmbedding ?? false)) ...[
                  const SizedBox(height: 12),
                  TextButton.icon(
                    onPressed: () {
                      setState(() => _stage = _PipelineStage.tier2Face);
                      _runFaceVerification();
                    },
                    icon: const Icon(Icons.face_retouching_natural),
                    label: const Text('Thử lại bằng Khuôn mặt AI'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildNumericKeypad(ColorScheme colorScheme) {
    Widget keyButton(String label, {VoidCallback? onTap, IconData? icon}) {
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: SizedBox(
            height: 56,
            child: FilledButton.tonal(
              onPressed: onTap,
              style: FilledButton.styleFrom(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: icon != null
                  ? Icon(icon)
                  : Text(
                      label,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        Row(
          children: [
            keyButton('1', onTap: () => _onPinDigitTap('1')),
            keyButton('2', onTap: () => _onPinDigitTap('2')),
            keyButton('3', onTap: () => _onPinDigitTap('3')),
          ],
        ),
        Row(
          children: [
            keyButton('4', onTap: () => _onPinDigitTap('4')),
            keyButton('5', onTap: () => _onPinDigitTap('5')),
            keyButton('6', onTap: () => _onPinDigitTap('6')),
          ],
        ),
        Row(
          children: [
            keyButton('7', onTap: () => _onPinDigitTap('7')),
            keyButton('8', onTap: () => _onPinDigitTap('8')),
            keyButton('9', onTap: () => _onPinDigitTap('9')),
          ],
        ),
        Row(
          children: [
            keyButton(
              '',
              icon: Icons.clear_all,
              onTap: () => setState(() {
                _pinInput = '';
                _pinError = null;
              }),
            ),
            keyButton('0', onTap: () => _onPinDigitTap('0')),
            keyButton(
              '',
              icon: Icons.backspace_outlined,
              onTap: _onPinBackspace,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTier3SyncingSection() {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: Column(
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text(
              'Tầng 3: Đang đóng gói Context Binding & đồng bộ dữ liệu...',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}
