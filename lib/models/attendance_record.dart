class AttendanceRecord {
  static const String identifyQrCode = 'QR_CODE';
  static const String identifyBarcode = 'BARCODE';
  static const String identifyManual = 'MANUAL_ID';

  static const String verifyFaceId = 'FACE_ID';
  static const String verifyPin4Digits = 'PIN_4_DIGITS';
  static const String verifyFaceAndPin = 'FACE_AND_PIN';

  static const String syncStatusPending = 'pending';
  static const String syncStatusSynced = 'synced';

  static const String checkTypeIn = 'CHECK_IN';
  static const String checkTypeOut = 'CHECK_OUT';

  final String id;
  final String username;
  final String fullName;
  final String studentCode;
  final String sessionId;
  final String sessionTitle;
  final DateTime timestamp;
  final String checkInPhotoPath;
  final bool faceMatched;

  /// Phân loại lượt chấm công: Vào ca (`CHECK_IN`) hay Ra ca (`CHECK_OUT`).
  final String checkType;

  // Điểm nối 3: Gắn kết dữ liệu ngữ cảnh (Context Binding)
  final String identifyMethod;
  final String verifyMethod;
  final double confidenceScore;
  final bool locationValid;
  final String deviceId;
  final String syncStatus;
  final DateTime? syncedAt;
  final String? contextNote;

  const AttendanceRecord({
    required this.id,
    required this.username,
    required this.fullName,
    required this.studentCode,
    required this.sessionId,
    required this.sessionTitle,
    required this.timestamp,
    required this.checkInPhotoPath,
    required this.faceMatched,
    this.checkType = checkTypeIn,
    this.identifyMethod = identifyQrCode,
    this.verifyMethod = verifyFaceId,
    this.confidenceScore = 1.0,
    this.locationValid = true,
    this.deviceId = 'mobile_device_local',
    this.syncStatus = syncStatusSynced,
    this.syncedAt,
    this.contextNote,
  });

  bool get isPendingSync => syncStatus == syncStatusPending;

  bool get usedPinFallback => verifyMethod == verifyPin4Digits;

  bool get isDualFactor => verifyMethod == verifyFaceAndPin;

  bool get isCheckIn => checkType == checkTypeIn;

  bool get isCheckOut => checkType == checkTypeOut;

  String get checkTypeLabel => isCheckOut ? 'Ra ca' : 'Vào ca';

  String get verifyMethodLabel {
    switch (verifyMethod) {
      case verifyFaceId:
        return 'Khuôn mặt AI';
      case verifyPin4Digits:
        return 'Mã PIN 4 số';
      case verifyFaceAndPin:
        return 'Bảo mật kép (Face + PIN)';
      default:
        return verifyMethod;
    }
  }

  String get identifyMethodLabel {
    switch (identifyMethod) {
      case identifyQrCode:
        return 'Quét QR Code';
      case identifyBarcode:
        return 'Quét Barcode thẻ NV';
      case identifyManual:
        return 'Nhập mã định danh';
      default:
        return identifyMethod;
    }
  }

  AttendanceRecord copyWith({
    String? checkType,
    String? syncStatus,
    DateTime? syncedAt,
    String? contextNote,
  }) {
    return AttendanceRecord(
      id: id,
      username: username,
      fullName: fullName,
      studentCode: studentCode,
      sessionId: sessionId,
      sessionTitle: sessionTitle,
      timestamp: timestamp,
      checkInPhotoPath: checkInPhotoPath,
      faceMatched: faceMatched,
      checkType: checkType ?? this.checkType,
      identifyMethod: identifyMethod,
      verifyMethod: verifyMethod,
      confidenceScore: confidenceScore,
      locationValid: locationValid,
      deviceId: deviceId,
      syncStatus: syncStatus ?? this.syncStatus,
      syncedAt: syncedAt ?? this.syncedAt,
      contextNote: contextNote ?? this.contextNote,
    );
  }

  /// Gói JSON chuẩn gửi về server theo mô hình Unified Multi-Factor Attendance Pipeline.
  Map<String, dynamic> toApiJson() => {
        'employee_id': studentCode,
        'username': username,
        'full_name': fullName,
        'session_id': sessionId,
        'session_title': sessionTitle,
        'check_type': checkType,
        'identify_method': identifyMethod,
        'verify_method': verifyMethod,
        'confidence_score': double.parse(confidenceScore.toStringAsFixed(2)),
        'location_valid': locationValid,
        'timestamp': timestamp.toIso8601String(),
        'device_id': deviceId,
        'sync_status': syncStatus,
      };

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'fullName': fullName,
        'studentCode': studentCode,
        'sessionId': sessionId,
        'sessionTitle': sessionTitle,
        'timestamp': timestamp.millisecondsSinceEpoch,
        'checkInPhotoPath': checkInPhotoPath,
        'faceMatched': faceMatched,
        'checkType': checkType,
        'identifyMethod': identifyMethod,
        'verifyMethod': verifyMethod,
        'confidenceScore': confidenceScore,
        'locationValid': locationValid,
        'deviceId': deviceId,
        'syncStatus': syncStatus,
        'syncedAt': syncedAt?.millisecondsSinceEpoch,
        'contextNote': contextNote,
      };

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    return AttendanceRecord(
      id: json['id'] as String,
      username: json['username'] as String,
      fullName: json['fullName'] as String,
      studentCode: json['studentCode'] as String,
      sessionId: json['sessionId'] as String,
      sessionTitle: json['sessionTitle'] as String,
      timestamp: DateTime.fromMillisecondsSinceEpoch(json['timestamp'] as int),
      checkInPhotoPath: json['checkInPhotoPath'] as String? ?? '',
      faceMatched: json['faceMatched'] as bool? ?? true,
      checkType: json['checkType'] as String? ?? checkTypeIn,
      identifyMethod: json['identifyMethod'] as String? ?? identifyQrCode,
      verifyMethod: json['verifyMethod'] as String? ?? verifyFaceId,
      confidenceScore: (json['confidenceScore'] as num?)?.toDouble() ?? 1.0,
      locationValid: json['locationValid'] as bool? ?? true,
      deviceId: json['deviceId'] as String? ?? 'mobile_device_local',
      syncStatus: json['syncStatus'] as String? ?? syncStatusSynced,
      syncedAt: json['syncedAt'] != null
          ? DateTime.fromMillisecondsSinceEpoch(json['syncedAt'] as int)
          : null,
      contextNote: json['contextNote'] as String?,
    );
  }
}
