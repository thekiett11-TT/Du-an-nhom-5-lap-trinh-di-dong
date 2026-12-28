class UserAccount {
  final String username;
  final String password;
  final String fullName;
  final String studentCode;
  final String role;
  final double hourlyRate;
  final bool isLocked;
  final String? lockReason;
  final bool isDeleted;
  final String? faceImagePath;
  final List<List<double>> faceEmbeddings;

  const UserAccount({
    required this.username,
    required this.password,
    required this.fullName,
    required this.studentCode,
    required this.role,
    this.hourlyRate = 50000,
    this.isLocked = false,
    this.lockReason,
    this.isDeleted = false,
    this.faceImagePath,
    this.faceEmbeddings = const [],
  });

  static const List<String> availableRoles = [
    'Công nhân / Sinh viên',
    'Quản lý',
    'Admin',
  ];

  static double defaultHourlyRateForRole(String role) {
    if (role == 'Admin') return 100000;
    if (role == 'Quản lý' || role == 'Giảng viên') return 80000;
    return 50000;
  }

  bool get isAdmin => role == 'Admin' || username.toLowerCase() == 'admin';

  bool get isManager => role == 'Quản lý' || role == 'Giảng viên';

  bool get hasRegisteredFace => faceEmbeddings.isNotEmpty;

  int get registeredFaceCount => faceEmbeddings.length;

  UserAccount copyWith({
    String? password,
    String? fullName,
    String? studentCode,
    String? role,
    double? hourlyRate,
    bool? isLocked,
    String? lockReason,
    bool clearLockReason = false,
    bool? isDeleted,
    String? faceImagePath,
    List<List<double>>? faceEmbeddings,
    bool clearFaceData = false,
  }) {
    return UserAccount(
      username: username,
      password: password ?? this.password,
      fullName: fullName ?? this.fullName,
      studentCode: studentCode ?? this.studentCode,
      role: role ?? this.role,
      hourlyRate: hourlyRate ?? this.hourlyRate,
      isLocked: isLocked ?? this.isLocked,
      lockReason: clearLockReason ? null : (lockReason ?? this.lockReason),
      isDeleted: isDeleted ?? this.isDeleted,
      faceImagePath:
          clearFaceData ? null : (faceImagePath ?? this.faceImagePath),
      faceEmbeddings:
          clearFaceData ? const [] : (faceEmbeddings ?? this.faceEmbeddings),
    );
  }

  Map<String, dynamic> toJson() => {
        'username': username,
        'password': password,
        'fullName': fullName,
        'studentCode': studentCode,
        'role': role,
        'hourlyRate': hourlyRate,
        'isLocked': isLocked,
        'lockReason': lockReason,
        'isDeleted': isDeleted,
        'faceImagePath': faceImagePath,
        'faceEmbeddings': faceEmbeddings,
      };

  factory UserAccount.fromJson(Map<String, dynamic> json) {
    final role = json['role'] as String;
    final parsedEmbeddings = <List<double>>[];

    final rawList = json['faceEmbeddings'];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is List && item.isNotEmpty) {
          parsedEmbeddings.add(
            item.map((e) => (e as num).toDouble()).toList(growable: false),
          );
        }
      }
    } else if (json['faceSignature'] is List) {
      final legacy = (json['faceSignature'] as List)
          .map((e) => (e as num).toDouble())
          .toList(growable: false);
      if (legacy.length == 192) {
        parsedEmbeddings.add(legacy);
      }
    }

    return UserAccount(
      username: json['username'] as String,
      password: json['password'] as String,
      fullName: json['fullName'] as String,
      studentCode: json['studentCode'] as String,
      role: role,
      hourlyRate: (json['hourlyRate'] as num?)?.toDouble() ??
          defaultHourlyRateForRole(role),
      isLocked: json['isLocked'] as bool? ?? false,
      lockReason: json['lockReason'] as String?,
      isDeleted: json['isDeleted'] as bool? ?? false,
      faceImagePath: json['faceImagePath'] as String?,
      faceEmbeddings: parsedEmbeddings,
    );
  }
}
