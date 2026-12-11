import 'package:material_ui/material_ui.dart';

import '../models/user_account.dart';
import '../services/auth_storage_service.dart';
import '../widgets/employee_id_card_widget.dart';

/// Màn hình Quản trị Tài khoản dành riêng cho Admin:
/// Thêm, sửa thông tin, xóa và khóa / mở khóa tất cả các tài khoản.
class AdminAccountsScreen extends StatefulWidget {
  final UserAccount currentUser;
  final ValueChanged<UserAccount>? onCurrentUserUpdated;

  const AdminAccountsScreen({
    super.key,
    required this.currentUser,
    this.onCurrentUserUpdated,
  });

  @override
  State<AdminAccountsScreen> createState() => _AdminAccountsScreenState();
}

class _AdminAccountsScreenState extends State<AdminAccountsScreen> {
  final _storage = AuthStorageService();
  final _searchCtrl = TextEditingController();

  List<UserAccount> _accounts = [];
  bool _isLoading = true;
  String _roleFilter = 'ALL';

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAccounts() async {
    setState(() => _isLoading = true);
    final list = await _storage.getAllAccounts();
    if (!mounted) return;
    setState(() {
      _accounts = list;
      _isLoading = false;
    });
  }

  Future<void> _showCreateOrEditDialog({UserAccount? existing}) async {
    final isEdit = existing != null;
    final usernameCtrl = TextEditingController(text: existing?.username ?? '');
    final passwordCtrl = TextEditingController(
      text: isEdit ? '' : '123456',
    );
    final fullNameCtrl = TextEditingController(text: existing?.fullName ?? '');
    final codeCtrl = TextEditingController(text: existing?.studentCode ?? '');
    final deptCtrl = TextEditingController(
      text: existing?.department ?? 'Phòng Kỹ thuật',
    );
    String selectedRole = existing?.role ?? UserAccount.roleEmployee;
    if (!UserAccount.allRoles.contains(selectedRole)) {
      selectedRole = UserAccount.roleEmployee;
    }
    bool requireDual = existing?.requireDualFactor ?? false;
    bool isLocked = existing?.isLocked ?? false;
    final isRootAdmin =
        isEdit && AuthStorageService.isProtectedRootAdmin(existing.username);
    String? errorMsg;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            isEdit
                ? 'Sửa thông tin — @${existing.username}'
                : 'Thêm tài khoản mới',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: fullNameCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Họ và tên *',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                if (!isEdit) ...[
                  TextField(
                    controller: usernameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Tên đăng nhập *',
                      hintText: 'vd: nv006, cn002, hs002, ql002',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(
                    labelText: 'Mã thẻ (QR / Barcode) *',
                    hintText: 'vd: NV2026_06, CN2026_02, HS2026_02',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: selectedRole,
                  decoration: const InputDecoration(
                    labelText: 'Vai trò',
                    border: OutlineInputBorder(),
                  ),
                  items: UserAccount.allRoles
                      .map(
                        (r) => DropdownMenuItem(value: r, child: Text(r)),
                      )
                      .toList(),
                  onChanged: isRootAdmin
                      ? null
                      : (val) {
                          if (val != null) {
                            setDialogState(() => selectedRole = val);
                          }
                        },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: deptCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Phòng ban / Xưởng / Lớp',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: passwordCtrl,
                  decoration: InputDecoration(
                    labelText: isEdit
                        ? 'Mật khẩu mới (để trống nếu giữ nguyên)'
                        : 'Mật khẩu *',
                    border: const OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Bật Bảo mật kép (Face + Mã 4 số)'),
                  value: requireDual,
                  onChanged: (v) => setDialogState(() => requireDual = v),
                ),
                if (isEdit && !isRootAdmin)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Khóa tài khoản này'),
                    value: isLocked,
                    onChanged: (v) => setDialogState(() => isLocked = v),
                  ),
                if (!isEdit)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'Lưu ý: Mã xác thực 4 số sẽ được tự động sinh và gửi về tài khoản Quản lý.',
                      style: TextStyle(fontSize: 12, color: Colors.black54),
                    ),
                  ),
                if (errorMsg != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      errorMsg!,
                      style: TextStyle(
                        color: Theme.of(ctx).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () async {
                if (fullNameCtrl.text.trim().isEmpty ||
                    codeCtrl.text.trim().isEmpty ||
                    (!isEdit &&
                        (usernameCtrl.text.trim().isEmpty ||
                            passwordCtrl.text.trim().isEmpty))) {
                  setDialogState(() {
                    errorMsg = 'Vui lòng nhập đầy đủ các trường bắt buộc (*).';
                  });
                  return;
                }
                try {
                  if (isEdit) {
                    final updated = await _storage.updateAccountInfo(
                      target: existing,
                      fullName: fullNameCtrl.text,
                      studentCode: codeCtrl.text,
                      role: selectedRole,
                      department: deptCtrl.text,
                      newPassword: passwordCtrl.text,
                      requireDualFactor: requireDual,
                      isLocked: isLocked,
                    );
                    if (updated.username == widget.currentUser.username) {
                      widget.onCurrentUserUpdated?.call(updated);
                    }
                  } else {
                    await _storage.createAccount(
                      username: usernameCtrl.text,
                      password: passwordCtrl.text,
                      fullName: fullNameCtrl.text,
                      studentCode: codeCtrl.text,
                      role: selectedRole,
                      department: deptCtrl.text,
                      requireDualFactor: requireDual,
                    );
                  }
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  setDialogState(() {
                    errorMsg = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              },
              child: Text(isEdit ? 'Lưu thay đổi' : 'Tạo tài khoản'),
            ),
          ],
        ),
      ),
    );

    usernameCtrl.dispose();
    passwordCtrl.dispose();
    fullNameCtrl.dispose();
    codeCtrl.dispose();
    deptCtrl.dispose();

    if (saved == true) {
      await _loadAccounts();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isEdit
                  ? 'Đã cập nhật thông tin tài khoản thành công!'
                  : 'Đã tạo tài khoản mới (mã 4 số đã đồng bộ sang Quản lý)!',
            ),
            backgroundColor: Colors.green,
          ),
        );
      }
    }
  }

  Future<void> _toggleLockAccount(UserAccount acc) async {
    if (AuthStorageService.isProtectedRootAdmin(acc.username)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể khóa tài khoản Admin gốc!'),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    final nextLocked = !acc.isLocked;
    await _storage.setAccountLocked(user: acc, isLocked: nextLocked);
    await _loadAccounts();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          nextLocked
              ? 'Đã KHÓA tài khoản ${acc.fullName} (@${acc.username}).'
              : 'Đã MỞ KHÓA tài khoản ${acc.fullName} (@${acc.username}).',
        ),
        backgroundColor: nextLocked ? Colors.red.shade700 : Colors.green,
      ),
    );
  }

  Future<void> _confirmDeleteAccount(UserAccount acc) async {
    if (AuthStorageService.isProtectedRootAdmin(acc.username)) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa tài khoản'),
        content: Text(
          'Bạn có chắc muốn xóa tài khoản "${acc.fullName}" (@${acc.username} - ${acc.studentCode}) không?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Xóa tài khoản'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await _storage.deleteAccount(acc.username);
    await _loadAccounts();
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã xóa tài khoản @${acc.username}.'),
          backgroundColor: Colors.red.shade700,
        ),
      );
    }
  }

  void _showIdCardDialog(UserAccount acc) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        contentPadding: const EdgeInsets.all(12),
        content: SizedBox(
          width: 340,
          child: EmployeeIdCardWidget(user: acc),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Đóng'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final query = _searchCtrl.text.trim().toLowerCase();
    final total = _accounts.length;
    final lockedCount = _accounts.where((a) => a.isLocked).length;
    final activeCount = total - lockedCount;

    final filtered = _accounts.where((acc) {
      final matchesQuery = query.isEmpty ||
          acc.fullName.toLowerCase().contains(query) ||
          acc.username.toLowerCase().contains(query) ||
          acc.studentCode.toLowerCase().contains(query) ||
          acc.department.toLowerCase().contains(query);
      if (!matchesQuery) return false;

      if (_roleFilter == 'ALL') return true;
      if (_roleFilter == 'LOCKED') return acc.isLocked;
      return acc.role == _roleFilter;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin — Quản lý Tài khoản'),
        actions: [
          IconButton(
            tooltip: 'Làm mới',
            icon: const Icon(Icons.refresh),
            onPressed: _loadAccounts,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateOrEditDialog(),
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Thêm tài khoản'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Row(
                    children: [
                      _miniStat('Tổng TK', '$total', Colors.indigo),
                      const SizedBox(width: 8),
                      _miniStat('Hoạt động', '$activeCount', Colors.green),
                      const SizedBox(width: 8),
                      _miniStat('Đã khóa', '$lockedCount', Colors.red),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Tìm theo tên, tài khoản, mã thẻ...',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                            )
                          : null,
                      border: const OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      _filterChip('Tất cả', 'ALL'),
                      const SizedBox(width: 6),
                      _filterChip('Đã khóa ($lockedCount)', 'LOCKED'),
                      const SizedBox(width: 6),
                      ...UserAccount.allRoles.map(
                        (r) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _filterChip(r, r),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Expanded(
                  child: filtered.isEmpty
                      ? const Center(
                          child: Text(
                            'Không tìm thấy tài khoản phù hợp.',
                            style: TextStyle(color: Colors.grey),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final acc = filtered[index];
                            final isRoot =
                                AuthStorageService.isProtectedRootAdmin(
                                  acc.username,
                                );

                            return Card(
                              elevation: 0,
                              color: acc.isLocked
                                  ? Colors.red.withValues(alpha: 0.06)
                                  : null,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(
                                  color: acc.isLocked
                                      ? Colors.red
                                      : Theme.of(context)
                                          .colorScheme
                                          .outlineVariant,
                                  width: acc.isLocked ? 1.8 : 1,
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          backgroundColor: acc.isLocked
                                              ? Colors.red
                                              : (acc.isAdmin
                                                  ? Colors.deepPurple
                                                  : (acc.isManager
                                                      ? Colors.indigo
                                                      : Colors.teal)),
                                          child: Icon(
                                            acc.isLocked
                                                ? Icons.lock
                                                : (acc.isAdmin
                                                    ? Icons.shield
                                                    : (acc.isManager
                                                        ? Icons.manage_accounts
                                                        : Icons.person)),
                                            color: Colors.white,
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      acc.fullName,
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 15,
                                                      ),
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  if (acc.isLocked) ...[
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 7,
                                                            vertical: 2,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        color: Colors.red,
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              8,
                                                            ),
                                                      ),
                                                      child: const Text(
                                                        'ĐÃ KHÓA',
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 10,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              Text(
                                                '@${acc.username} • ${acc.studentCode} • ${acc.role}',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black54,
                                                ),
                                              ),
                                              Text(
                                                acc.department,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: Colors.black45,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        IconButton(
                                          tooltip: 'Xem thẻ QR/Barcode',
                                          icon: const Icon(Icons.qr_code_2),
                                          onPressed: () => _showIdCardDialog(acc),
                                        ),
                                      ],
                                    ),
                                    const Divider(height: 18),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 6,
                                      children: [
                                        OutlinedButton.icon(
                                          onPressed: () =>
                                              _showCreateOrEditDialog(
                                                existing: acc,
                                              ),
                                          icon: const Icon(
                                            Icons.edit_outlined,
                                            size: 16,
                                          ),
                                          label: const Text('Sửa thông tin'),
                                        ),
                                        if (!isRoot)
                                          FilledButton.tonalIcon(
                                            onPressed: () =>
                                                _toggleLockAccount(acc),
                                            style: FilledButton.styleFrom(
                                              backgroundColor: acc.isLocked
                                                  ? Colors.green.withValues(
                                                      alpha: 0.16,
                                                    )
                                                  : Colors.orange.withValues(
                                                      alpha: 0.16,
                                                    ),
                                              foregroundColor: acc.isLocked
                                                  ? Colors.green.shade800
                                                  : Colors.orange.shade900,
                                            ),
                                            icon: Icon(
                                              acc.isLocked
                                                  ? Icons.lock_open_rounded
                                                  : Icons.lock_outline_rounded,
                                              size: 16,
                                            ),
                                            label: Text(
                                              acc.isLocked
                                                  ? 'Mở khóa'
                                                  : 'Khóa TK',
                                            ),
                                          ),
                                        if (!isRoot)
                                          TextButton.icon(
                                            onPressed: () =>
                                                _confirmDeleteAccount(acc),
                                            style: TextButton.styleFrom(
                                              foregroundColor: Colors.red,
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline,
                                              size: 16,
                                            ),
                                            label: const Text('Xóa'),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }

  Widget _miniStat(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.3)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            Text(label, style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }

  Widget _filterChip(String label, String value) {
    return ChoiceChip(
      label: Text(label),
      selected: _roleFilter == value,
      onSelected: (_) => setState(() => _roleFilter = value),
    );
  }
}
