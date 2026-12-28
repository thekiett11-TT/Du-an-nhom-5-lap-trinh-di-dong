import 'dart:io';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/user_account.dart';
import '../services/auth_storage_service.dart';
import '../services/device_context_service.dart';
import 'face_kiosk_screen.dart';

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
  final _deviceService = DeviceContextService.instance;
  final _currencyFmt = NumberFormat('#,###', 'vi_VN');

  DeviceLocationInfo? _currentLocation;
  bool _isLoadingLocation = false;
  String? _locationError;

  @override
  void initState() {
    super.initState();
    _refreshLocation();
  }

  Future<void> _refreshLocation() async {
    if (_isLoadingLocation) return;
    setState(() {
      _isLoadingLocation = true;
      _locationError = null;
    });
    try {
      final loc = await _deviceService.getCurrentLocation();
      if (!mounted) return;
      setState(() => _currentLocation = loc);
    } catch (e) {
      if (!mounted) return;
      setState(() => _locationError = e.toString());
    } finally {
      if (mounted) setState(() => _isLoadingLocation = false);
    }
  }

  Future<void> _registerOwnFace() async {
    final res = await Navigator.of(context).push<FaceEnrollResult>(
      MaterialPageRoute(
        builder: (_) => FaceKioskScreen.enroll(targetUser: widget.user),
      ),
    );
    if (res == null || !mounted) return;

    final updated = await _storage.updateUserFaceTemplates(
      username: widget.user.username,
      embeddings: res.embeddings,
      faceImagePath: res.primaryPhotoPath,
    );
    if (updated == null || !mounted) return;
    widget.onUserUpdated(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.green.shade700,
        content: Text(
          'Đã lưu ${res.embeddings.length} góc khuôn mặt cho ${updated.fullName}!',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final hasPhoto = widget.user.faceImagePath != null &&
        widget.user.faceImagePath!.isNotEmpty &&
        File(widget.user.faceImagePath!).existsSync();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Hồ sơ & Khuôn mặt'),
        actions: [
          IconButton(
            tooltip: 'Đăng xuất',
            icon: const Icon(Icons.logout),
            onPressed: widget.onLogout,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Center(
            child: CircleAvatar(
              radius: 56,
              backgroundColor: colorScheme.primaryContainer,
              backgroundImage:
                  hasPhoto ? FileImage(File(widget.user.faceImagePath!)) : null,
              child: !hasPhoto
                  ? Icon(
                      widget.user.isAdmin
                          ? Icons.admin_panel_settings
                          : (widget.user.isManager
                              ? Icons.supervisor_account
                              : Icons.person),
                      size: 52,
                      color: colorScheme.onPrimaryContainer,
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            widget.user.fullName,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 4),
          Text(
            '${widget.user.role} • Mã: ${widget.user.studentCode}',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _registerOwnFace,
            icon: const Icon(Icons.face_retouching_natural_rounded),
            label: Text(
              widget.user.hasRegisteredFace
                  ? 'Cập nhật lại khuôn mặt (${widget.user.registeredFaceCount} góc)'
                  : 'Đăng ký khuôn mặt (3 góc)',
            ),
            style: FilledButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 20),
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
                  title: const Text('MSNV / MSSV'),
                  subtitle: Text(widget.user.studentCode),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.payments_outlined),
                  title: const Text('Cấp bậc & Đơn giá lương'),
                  subtitle: Text(
                    '${widget.user.role} • ${_currencyFmt.format(widget.user.hourlyRate.round())} đ/giờ',
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    Icons.face_outlined,
                    color: widget.user.hasRegisteredFace
                        ? Colors.green.shade700
                        : Colors.orange.shade700,
                  ),
                  title: const Text('Dữ liệu khuôn mặt (MobileFaceNet)'),
                  subtitle: Text(
                    widget.user.hasRegisteredFace
                        ? 'Đã đăng ký ${widget.user.registeredFaceCount} mẫu khuôn mặt'
                        : 'Chưa đăng ký khuôn mặt',
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.location_on_outlined),
                  title: const Text('Vị trí GPS hiện tại'),
                  subtitle: Text(
                    _isLoadingLocation
                        ? 'Đang lấy vị trí GPS...'
                        : (_currentLocation?.displayLabel ??
                            _locationError ??
                            'Chưa lấy được vị trí GPS'),
                  ),
                  trailing: IconButton(
                    tooltip: 'Làm mới GPS',
                    icon: const Icon(Icons.refresh),
                    onPressed: _isLoadingLocation ? null : _refreshLocation,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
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
