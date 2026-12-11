import 'dart:io';

import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../models/user_account.dart';
import '../services/auth_storage_service.dart';
import '../services/face_recognition_service.dart';
import '../widgets/employee_id_card_widget.dart';
import 'face_verify_screen.dart';

class ProfileScreen extends StatefulWidget {
  final UserAccount user;
  final ValueChanged<UserAccount> onUserUpdated;
  final VoidCallback onLogout;

  const ProfileScreen({
    super.key,
    required this.user,
    required this.onUserUpdated,
    required this.onLogout,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _storage = AuthStorageService();
  final _picker = ImagePicker();
  bool _isProcessing = false;

  Future<void> _captureFaceWithCamera() async {
    final result = await Navigator.of(context).push<FaceVerifyResult>(
      MaterialPageRoute(
        builder: (_) => const FaceVerifyScreen(
          isRegistration: true,
          title: 'Đăng ký ảnh khuôn mặt',
        ),
      ),
    );

    if (result == null || !mounted) return;

    setState(() => _isProcessing = true);
    try {
      final updated = await _storage.saveUserFacePhoto(
        user: widget.user,
        sourceFile: File(result.photoPath),
        faceSignature: result.faceSignature,
      );
      if (!mounted) return;
      widget.onUserUpdated(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã lưu vector khuôn mặt MobileFaceNet thành công!'),
          backgroundColor: Colors.green,
        ),
      );
    } finally {
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  Future<void> _pickFaceFromGallery() async {
    final picked = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
    );
    if (picked == null || !mounted) return;

    setState(() => _isProcessing = true);
    final detector = FaceDetector(
      options: FaceDetectorOptions(
        enableLandmarks: true,
        enableClassification: true,
        performanceMode: FaceDetectorMode.accurate,
      ),
    );

    try {
      final inputImage = InputImage.fromFilePath(picked.path);
      final faces = await detector.processImage(inputImage);

      if (!mounted) return;

      if (faces.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không phát hiện khuôn mặt trong ảnh đã chọn!'),
            backgroundColor: Colors.red,
          ),
        );
        return;
      }

      if (faces.length > 1) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Ảnh có nhiều hơn 1 khuôn mặt, vui lòng chọn ảnh chân dung 1 người.',
            ),
            backgroundColor: Colors.orange,
          ),
        );
        return;
      }

      final sig = await FaceRecognitionService.instance.extractEmbedding(
        File(picked.path),
        faces.first,
      );
      final updated = await _storage.saveUserFacePhoto(
        user: widget.user,
        sourceFile: File(picked.path),
        faceSignature: sig,
      );

      if (!mounted) return;
      widget.onUserUpdated(updated);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã lưu ảnh khuôn mặt từ thư viện!'),
          backgroundColor: Colors.green,
        ),
      );
    } finally {
      await detector.close();
      if (mounted) setState(() => _isProcessing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasFace = widget.user.faceImagePath != null &&
        File(widget.user.faceImagePath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hồ sơ & Thẻ định danh'),
        actions: [
          IconButton(
            tooltip: 'Đăng xuất',
            icon: const Icon(Icons.logout),
            onPressed: widget.onLogout,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 56,
                  backgroundColor: colorScheme.primaryContainer,
                  backgroundImage: hasFace
                      ? FileImage(File(widget.user.faceImagePath!))
                      : null,
                  child: hasFace
                      ? null
                      : Icon(
                          widget.user.isAdmin
                              ? Icons.shield
                              : (widget.user.isManager
                                  ? Icons.manage_accounts
                                  : Icons.person),
                          size: 56,
                          color: colorScheme.onPrimaryContainer,
                        ),
                ),
                CircleAvatar(
                  radius: 18,
                  backgroundColor: hasFace ? Colors.green : Colors.orange,
                  child: Icon(
                    hasFace ? Icons.verified : Icons.camera_alt,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            widget.user.fullName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            '${widget.user.role} • ${widget.user.studentCode} • ${widget.user.department}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 16),
          EmployeeIdCardWidget(
            user: widget.user,
            initiallyShowBarcode: true,
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: _isProcessing ? null : _captureFaceWithCamera,
            icon: _isProcessing
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.face_retouching_natural),
            label: Text(
              hasFace
                  ? 'Chụp lại ảnh khuôn mặt (MobileFaceNet)'
                  : 'Đăng ký ảnh khuôn mặt (MobileFaceNet)',
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _isProcessing ? null : _pickFaceFromGallery,
            icon: const Icon(Icons.photo_library_outlined),
            label: const Text('Chọn ảnh khuôn mặt từ thư viện'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 13),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            elevation: 0,
            color: colorScheme.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: colorScheme.outlineVariant),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.badge_outlined),
                  title: const Text('Tài khoản'),
                  subtitle: Text(widget.user.username),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.numbers),
                  title: const Text('Mã thẻ QR / Barcode'),
                  subtitle: Text(widget.user.studentCode),
                ),
                const Divider(height: 1),
                const ListTile(
                  leading: Icon(Icons.key_outlined),
                  title: Text('Mã 4 số xác thực dự phòng'),
                  subtitle: Text(
                    'Mã 4 số được tự động đồng bộ về tài khoản Quản lý. Khi không thể quét khuôn mặt, vui lòng liên hệ Quản lý để lấy mã.',
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.security_outlined),
                  title: const Text('Bảo mật kép (Face + Mã 4 số)'),
                  subtitle: Text(
                    widget.user.requireDualFactor
                        ? 'Đang BẬT (yêu cầu cả 2 bước)'
                        : 'Tiêu chuẩn (Face AI ưu tiên, mã 4 số dự phòng)',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextButton.icon(
            onPressed: widget.onLogout,
            icon: Icon(Icons.logout, color: colorScheme.error),
            label: Text(
              'Đăng xuất tài khoản',
              style: TextStyle(color: colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }
}
