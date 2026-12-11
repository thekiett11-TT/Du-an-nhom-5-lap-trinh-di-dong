import '../models/attendance_record.dart';
import '../models/qr_session.dart';

/// Kết quả định danh ở Tầng 1 sau khi quét QR phiên điểm danh hoặc QR/Barcode thẻ nhân viên.
class ScanIdentifyResult {
  final QrSession session;
  final String identifyMethod;
  final String? scannedEmployeeCode;
  final String rawValue;

  const ScanIdentifyResult({
    required this.session,
    required this.identifyMethod,
    this.scannedEmployeeCode,
    required this.rawValue,
  });

  bool get isEmployeeCardScan =>
      scannedEmployeeCode != null && scannedEmployeeCode!.isNotEmpty;
}

/// Dịch vụ phân tích chuỗi QR / Barcode (Điểm nối 1: Định danh phiên & nhân viên).
class ScannerService {
  static const String employeeCardPrefix = 'EMP_CARD:';

  /// Tạo chuỗi QR định danh cho thẻ nhân viên/sinh viên.
  static String buildEmployeeCardPayload(String employeeCode) {
    return '$employeeCardPrefix${employeeCode.trim().toUpperCase()}';
  }

  /// Phân tích dữ liệu quét được từ camera (QR phiên điểm danh hoặc QR/Barcode thẻ NV).
  static ScanIdentifyResult? parseRawScan({
    required String rawValue,
    required bool isQrFormat,
  }) {
    final trimmed = rawValue.trim();
    if (trimmed.isEmpty) return null;

    // Trường hợp 1: Mã QR phiên điểm danh do Quản lý / Giảng viên tạo
    final session = QrSession.tryParse(trimmed);
    if (session != null) {
      return ScanIdentifyResult(
        session: session,
        identifyMethod: AttendanceRecord.identifyQrCode,
        rawValue: trimmed,
      );
    }

    // Trường hợp 2: QR thẻ nhân viên có tiền tố EMP_CARD:NV2026_05
    if (trimmed.toUpperCase().startsWith(employeeCardPrefix)) {
      final code = trimmed.substring(employeeCardPrefix.length).trim();
      if (code.isEmpty) return null;
      return _buildCardResult(
        code: code,
        rawValue: trimmed,
        identifyMethod: isQrFormat
            ? AttendanceRecord.identifyQrCode
            : AttendanceRecord.identifyBarcode,
      );
    }

    // Trường hợp 3: Mã thẻ nhân viên / sinh viên trực tiếp trên Barcode hoặc QR (vd: NV2026_05, SV2026001, QL001)
    if (RegExp(r'^[A-Za-z0-9_-]{3,24}$').hasMatch(trimmed)) {
      return _buildCardResult(
        code: trimmed,
        rawValue: trimmed,
        identifyMethod: isQrFormat
            ? AttendanceRecord.identifyQrCode
            : AttendanceRecord.identifyBarcode,
      );
    }

    return null;
  }

  static ScanIdentifyResult _buildCardResult({
    required String code,
    required String rawValue,
    required String identifyMethod,
  }) {
    final now = DateTime.now();
    final dayKey =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}';
    final shift = now.hour < 12 ? 'SANG' : (now.hour < 18 ? 'CHIEU' : 'TOI');
    final shiftLabel =
        now.hour < 12 ? 'Ca Sáng' : (now.hour < 18 ? 'Ca Chiều' : 'Ca Tối');

    final session = QrSession(
      sessionId: 'CARD-$dayKey-$shift',
      title: 'Chấm công $shiftLabel (Thẻ $code)',
      createdBy: 'system',
      createdAt: now,
      expiresAt: now.add(const Duration(hours: 8)),
    );

    return ScanIdentifyResult(
      session: session,
      identifyMethod: identifyMethod,
      scannedEmployeeCode: code,
      rawValue: rawValue,
    );
  }
}
