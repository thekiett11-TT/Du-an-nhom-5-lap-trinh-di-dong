class AttendanceRecord {
  final String id;
  final String username;
  final String fullName;
  final String studentCode;
  final String sessionId;
  final String sessionTitle;
  final DateTime timestamp;
  final String checkInPhotoPath;
  final bool faceMatched;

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
  });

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
      checkInPhotoPath: json['checkInPhotoPath'] as String,
      faceMatched: json['faceMatched'] as bool? ?? true,
    );
  }
}
