class UserAccount {
  final String username;
  final String password;
  final String fullName;
  final String studentCode;
  final String role;
  final String? faceImagePath;
  final List<double>? faceSignature;

  const UserAccount({
    required this.username,
    required this.password,
    required this.fullName,
    required this.studentCode,
    required this.role,
    this.faceImagePath,
    this.faceSignature,
  });

  UserAccount copyWith({
    String? faceImagePath,
    List<double>? faceSignature,
  }) {
    return UserAccount(
      username: username,
      password: password,
      fullName: fullName,
      studentCode: studentCode,
      role: role,
      faceImagePath: faceImagePath ?? this.faceImagePath,
      faceSignature: faceSignature ?? this.faceSignature,
    );
  }

  Map<String, dynamic> toJson() => {
        'username': username,
        'password': password,
        'fullName': fullName,
        'studentCode': studentCode,
        'role': role,
        'faceImagePath': faceImagePath,
        'faceSignature': faceSignature,
      };

  factory UserAccount.fromJson(Map<String, dynamic> json) {
    return UserAccount(
      username: json['username'] as String,
      password: json['password'] as String,
      fullName: json['fullName'] as String,
      studentCode: json['studentCode'] as String,
      role: json['role'] as String,
      faceImagePath: json['faceImagePath'] as String?,
      faceSignature: (json['faceSignature'] as List<dynamic>?)
          ?.map((e) => (e as num).toDouble())
          .toList(),
    );
  }
}
