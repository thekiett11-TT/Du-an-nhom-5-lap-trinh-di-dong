class UserAccount {
  static const String roleAdmin = 'Admin';
  static const String roleManager = 'Quản lý';
  static const String roleEmployee = 'Nhân viên';
  static const String roleWorker = 'Công nhân';
  static const String roleStudent = 'Học sinh';
  static const String roleUniversityStudent = 'Sinh viên';

  static const List<String> allRoles = [
    roleAdmin,
    roleManager,
    roleEmployee,
    roleWorker,
    roleStudent,
    roleUniversityStudent,
  ];

  final String username;
  final String password;
  final String fullName;
  final String studentCode;
  final String role;
  final String department;
  final String? faceImagePath;
  final List<double>? faceSignature;
  final String? pinHash;

  /// Mã xác thực 4 số của riêng tài khoản — tự động hiển thị trên tài khoản Quản lý
  /// để nhân viên / công nhân / học sinh đến lấy khi không thể quét khuôn mặt.
  final String? managedPinCode;

  final bool requireDualFactor;

  /// Trạng thái khóa tài khoản (chỉ Admin có quyền khóa / mở khóa).
  final bool isLocked;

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
    this.managedPinCode,
    this.requireDualFactor = false,
    this.isLocked = false,
  });

  /// Quyền Admin: quản lý toàn bộ tài khoản (thêm, sửa, xóa, khóa/mở khóa).
  bool get isAdmin =>
      role == roleAdmin || username.toLowerCase() == 'admin';

  /// Quyền Quản lý: quản lý bảng biểu thời gian làm việc ra/vào & cấp mã 4 số.
  bool get isManager =>
      role == roleManager || username.toLowerCase() == 'quanly';

  /// Quyền truy cập dữ liệu chấm công toàn bộ.
  bool get canViewAllRecords => isAdmin || isManager;

  /// Nhóm nhân viên / công nhân / học sinh / sinh viên.
  bool get isMember => !isAdmin && !isManager;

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
    String? managedPinCode,
    bool? requireDualFactor,
    bool? isLocked,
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
      managedPinCode: managedPinCode ?? this.managedPinCode,
      requireDualFactor: requireDualFactor ?? this.requireDualFactor,
      isLocked: isLocked ?? this.isLocked,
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
        'managedPinCode': managedPinCode,
        'requireDualFactor': requireDualFactor,
        'isLocked': isLocked,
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
      managedPinCode: json['managedPinCode'] as String?,
      requireDualFactor: json['requireDualFactor'] as bool? ?? false,
      isLocked: json['isLocked'] as bool? ?? false,
    );
  }
}
