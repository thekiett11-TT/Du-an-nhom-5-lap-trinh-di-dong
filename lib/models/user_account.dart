class UserAccount {
  final String username;
  final String password;
  final String fullName;
  final String studentCode;
  final String role;
  final String department;
  final String? faceImagePath;
  final List<double>? faceSignature;
  final String? pinHash;
  final bool requireDualFactor;

  const UserAccount({
    required this.username,
    required this.password,
    required this.fullName,
    required this.studentCode,
    required this.role,
    this.department = 'Phòng Nhân sự',
    this.faceImagePath,
    this.faceSignature,
    this.pinHash,
    this.requireDualFactor = false,
  });

  /// Nhân sự có quyền quản trị (Quản lý hoặc Giảng viên).
  bool get isManager =>
      role == 'Quản lý' ||
      role == 'Giảng viên' ||
      username.toLowerCase() == 'quanly' ||
      username.toLowerCase() == 'admin';

  /// Quyền quản lý cao nhất (Quản lý hệ thống).
  bool get isSuperManager =>
      role == 'Quản lý' || username.toLowerCase() == 'quanly';

  /// Kiểm tra tài khoản đã có vector khuôn mặt MobileFaceNet (192 chiều) hay chưa.
  bool get hasFaceEmbedding =>
      faceSignature != null && faceSignature!.length == 192;

  /// Kiểm tra tài khoản đã cấu hình mã PIN 4 số hay chưa.
  bool get hasPin => pinHash != null && pinHash!.isNotEmpty;

  UserAccount copyWith({
    String? password,
    String? fullName,
    String? studentCode,
    String? role,
    String? department,
    String? faceImagePath,
    bool clearFaceImage = false,
    List<double>? faceSignature,
    bool clearFaceSignature = false,
    String? pinHash,
    bool? requireDualFactor,
  }) {
    return UserAccount(
      username: username,
      password: password ?? this.password,
      fullName: fullName ?? this.fullName,
      studentCode: studentCode ?? this.studentCode,
      role: role ?? this.role,
      department: department ?? this.department,
      faceImagePath:
          clearFaceImage ? null : (faceImagePath ?? this.faceImagePath),
      faceSignature:
          clearFaceSignature ? null : (faceSignature ?? this.faceSignature),
      pinHash: pinHash ?? this.pinHash,
      requireDualFactor: requireDualFactor ?? this.requireDualFactor,
    );
  }

  Map<String, dynamic> toJson() => {
        'username': username,
        'password': password,
        'fullName': fullName,
        'studentCode': studentCode,
        'role': role,
        'department': department,
        'faceImagePath': faceImagePath,
        'faceSignature': faceSignature,
        'pinHash': pinHash,
        'requireDualFactor': requireDualFactor,
      };

  factory UserAccount.fromJson(Map<String, dynamic> json) {
    return UserAccount(
      username: json['username'] as String,
      password: json['password'] as String,
      fullName: json['fullName'] as String,
      studentCode: json['studentCode'] as String,
      role: json['role'] as String,
      department: json['department'] as String? ?? 'Phòng Nhân sự',
      faceImagePath: json['faceImagePath'] as String?,
      faceSignature: (json['faceSignature'] as List<dynamic>?)
          ?.map((e) => (e as num).toDouble())
          .toList(),
      pinHash: json['pinHash'] as String?,
      requireDualFactor: json['requireDualFactor'] as bool? ?? false,
    );
  }
}
