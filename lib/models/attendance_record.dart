class AttendanceRecord {
  final String id;
  final String username;
  final String fullName;
  final String studentCode;
  final String sessionId;
  final String sessionTitle;
  final DateTime timestamp; // Thời gian vào ca (check-in)
  final DateTime? checkOutTime; // Thời gian ra ca (check-out)
  final String checkInPhotoPath;
  final String verificationMethod;
  final double? matchScore; // Độ tương đồng Face ID (0..1)
  final double? checkInLatitude;
  final double? checkInLongitude;
  final String? checkInAddress;
  final double? checkOutLatitude;
  final double? checkOutLongitude;
  final String? checkOutAddress;
  final double hourlyRate;
  final bool isManualEdited;
  final String? note;

  const AttendanceRecord({
    required this.id,
    required this.username,
    required this.fullName,
    required this.studentCode,
    required this.sessionId,
    required this.sessionTitle,
    required this.timestamp,
    this.checkOutTime,
    this.checkInPhotoPath = '',
    this.verificationMethod = 'FACE_ID_1N',
    this.matchScore,
    this.checkInLatitude,
    this.checkInLongitude,
    this.checkInAddress,
    this.checkOutLatitude,
    this.checkOutLongitude,
    this.checkOutAddress,
    this.hourlyRate = 50000,
    this.isManualEdited = false,
    this.note,
  });

  bool get hasValidCheckOut =>
      checkOutTime != null && checkOutTime!.isAfter(timestamp);

  double get workedHours {
    if (!hasValidCheckOut) return 0;
    final seconds = checkOutTime!.difference(timestamp).inSeconds;
    return seconds <= 0 ? 0 : seconds / 3600.0;
  }

  String get methodDisplayLabel {
    if (matchScore != null) {
      return 'Face ID (${(matchScore! * 100).toStringAsFixed(1)}%)';
    }
    return verificationMethod == 'FACE_ID_1N' ? 'Face ID 1:N' : verificationMethod;
  }

  String? get checkInLocationLabel =>
      _formatLocation(checkInLatitude, checkInLongitude, checkInAddress);

  String? get checkOutLocationLabel =>
      _formatLocation(checkOutLatitude, checkOutLongitude, checkOutAddress);

  static String? _formatLocation(double? lat, double? lng, String? address) {
    if (lat == null || lng == null) return null;
    final coords = '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}';
    final cleanAddr = address?.trim();
    if (cleanAddr != null && cleanAddr.isNotEmpty) {
      return '$cleanAddr ($coords)';
    }
    return coords;
  }

  AttendanceRecord copyWith({
    DateTime? timestamp,
    DateTime? checkOutTime,
    String? checkInPhotoPath,
    String? verificationMethod,
    double? matchScore,
    double? checkInLatitude,
    double? checkInLongitude,
    String? checkInAddress,
    double? checkOutLatitude,
    double? checkOutLongitude,
    String? checkOutAddress,
    double? hourlyRate,
    bool? isManualEdited,
    String? note,
  }) {
    return AttendanceRecord(
      id: id,
      username: username,
      fullName: fullName,
      studentCode: studentCode,
      sessionId: sessionId,
      sessionTitle: sessionTitle,
      timestamp: timestamp ?? this.timestamp,
      checkOutTime: checkOutTime ?? this.checkOutTime,
      checkInPhotoPath: checkInPhotoPath ?? this.checkInPhotoPath,
      verificationMethod: verificationMethod ?? this.verificationMethod,
      matchScore: matchScore ?? this.matchScore,
      checkInLatitude: checkInLatitude ?? this.checkInLatitude,
      checkInLongitude: checkInLongitude ?? this.checkInLongitude,
      checkInAddress: checkInAddress ?? this.checkInAddress,
      checkOutLatitude: checkOutLatitude ?? this.checkOutLatitude,
      checkOutLongitude: checkOutLongitude ?? this.checkOutLongitude,
      checkOutAddress: checkOutAddress ?? this.checkOutAddress,
      hourlyRate: hourlyRate ?? this.hourlyRate,
      isManualEdited: isManualEdited ?? this.isManualEdited,
      note: note ?? this.note,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'fullName': fullName,
        'studentCode': studentCode,
        'sessionId': sessionId,
        'sessionTitle': sessionTitle,
        'timestamp': timestamp.millisecondsSinceEpoch,
        'checkOutTime': checkOutTime?.millisecondsSinceEpoch,
        'checkInPhotoPath': checkInPhotoPath,
        'verificationMethod': verificationMethod,
        'matchScore': matchScore,
        'checkInLatitude': checkInLatitude,
        'checkInLongitude': checkInLongitude,
        'checkInAddress': checkInAddress,
        'checkOutLatitude': checkOutLatitude,
        'checkOutLongitude': checkOutLongitude,
        'checkOutAddress': checkOutAddress,
        'hourlyRate': hourlyRate,
        'isManualEdited': isManualEdited,
        'note': note,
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
      checkOutTime: json['checkOutTime'] != null
          ? DateTime.fromMillisecondsSinceEpoch(json['checkOutTime'] as int)
          : null,
      checkInPhotoPath: json['checkInPhotoPath'] as String? ?? '',
      verificationMethod:
          json['verificationMethod'] as String? ?? 'FACE_ID_1N',
      matchScore: (json['matchScore'] as num?)?.toDouble(),
      checkInLatitude: (json['checkInLatitude'] as num?)?.toDouble(),
      checkInLongitude: (json['checkInLongitude'] as num?)?.toDouble(),
      checkInAddress: json['checkInAddress'] as String?,
      checkOutLatitude: (json['checkOutLatitude'] as num?)?.toDouble(),
      checkOutLongitude: (json['checkOutLongitude'] as num?)?.toDouble(),
      checkOutAddress: json['checkOutAddress'] as String?,
      hourlyRate: (json['hourlyRate'] as num?)?.toDouble() ?? 50000,
      isManualEdited: json['isManualEdited'] as bool? ?? false,
      note: json['note'] as String?,
    );
  }
}
