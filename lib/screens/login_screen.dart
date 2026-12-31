import 'package:material_ui/material_ui.dart';

import '../models/user_account.dart';
import '../services/auth_storage_service.dart';

class LoginScreen extends StatefulWidget {
  final ValueChanged<UserAccount> onLoginSuccess;

  const LoginScreen({super.key, required this.onLoginSuccess});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _storage = AuthStorageService();

  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;
  String _serverUrl = AuthStorageService.defaultBaseUrl;
  bool? _serverOnline;
  List<UserAccount> _quickAccounts = AuthStorageService.defaultSeedAccounts;

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  Future<void> _loadAccounts() async {
    final url = await _storage.getBaseUrl();
    final online = await _storage.checkServerConnection();
    final list = online ? await _storage.getAllAccounts() : <UserAccount>[];
    if (!mounted) return;
    setState(() {
      _serverUrl = url;
      _serverOnline = online;
      _quickAccounts = list.isNotEmpty
          ? list
          : AuthStorageService.defaultSeedAccounts;
    });
  }

  Future<void> _showServerConfigDialog() async {
    final saved = await showDialog<String>(
      context: context,
      builder: (_) => _ServerConfigDialog(initialUrl: _serverUrl),
    );
    if (saved == null) return;
    await _storage.setBaseUrl(saved);
    await _loadAccounts();
  }

  @override
  void dispose() {
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final result = await _storage.loginWithStatus(
      _usernameController.text,
      _passwordController.text,
    );

    if (!mounted) return;

    setState(() {
      _isLoading = false;
    });

    if (result.user == null) {
      setState(() {
        _errorMessage =
            result.errorMessage ?? 'Sai tên đăng nhập hoặc mật khẩu!';
      });
      return;
    }

    widget.onLoginSuccess(result.user!);
  }

  void _fillDemoAccount(UserAccount account) {
    setState(() {
      _usernameController.text = account.username;
      _passwordController.text = account.password;
      _errorMessage = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.face_retouching_natural_rounded,
                    size: 72,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Máy Chấm Công Face ID',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Chấm công nhận diện khuôn mặt 1:N, ghi nhận GPS & tính lương',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: ActionChip(
                      avatar: Icon(
                        _serverOnline == true
                            ? Icons.cloud_done_outlined
                            : (_serverOnline == false
                                ? Icons.cloud_off_outlined
                                : Icons.sync),
                        size: 18,
                        color: _serverOnline == true
                            ? Colors.green
                            : (_serverOnline == false
                                ? colorScheme.error
                                : colorScheme.primary),
                      ),
                      label: Text(
                        _serverOnline == true
                            ? 'Backend: $_serverUrl'
                            : (_serverOnline == false
                                ? 'Chưa nối Backend: $_serverUrl (chạm để đổi)'
                                : 'Đang kiểm tra Backend...'),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      onPressed: _showServerConfigDialog,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    elevation: 0,
                    color: colorScheme.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(color: colorScheme.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              controller: _usernameController,
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Tên đăng nhập',
                                hintText: 'Ví dụ: admin hoặc ql001',
                                prefixIcon: Icon(Icons.person_outline),
                                border: OutlineInputBorder(),
                              ),
                              validator: (val) =>
                                  (val == null || val.trim().isEmpty)
                                      ? 'Vui lòng nhập tên đăng nhập'
                                      : null,
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: _obscurePassword,
                              onFieldSubmitted: (_) => _handleLogin(),
                              decoration: InputDecoration(
                                labelText: 'Mật khẩu',
                                prefixIcon: const Icon(Icons.lock_outline),
                                border: const OutlineInputBorder(),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                  onPressed: () {
                                    setState(() {
                                      _obscurePassword = !_obscurePassword;
                                    });
                                  },
                                ),
                              ),
                              validator: (val) => (val == null || val.isEmpty)
                                  ? 'Vui lòng nhập mật khẩu'
                                  : null,
                            ),
                            if (_errorMessage != null) ...[
                              const SizedBox(height: 12),
                              Text(
                                _errorMessage!,
                                style: TextStyle(
                                  color: colorScheme.error,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                            const SizedBox(height: 20),
                            FilledButton.icon(
                              onPressed: _isLoading ? null : _handleLogin,
                              icon: _isLoading
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.login),
                              label: const Text('Đăng nhập'),
                              style: FilledButton.styleFrom(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 14),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color:
                          colorScheme.primaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: colorScheme.primary.withValues(alpha: 0.25),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              Icons.info_outline,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Tài khoản dùng thử (nhấn để điền nhanh):',
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  color: colorScheme.onSurface,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _quickAccounts.map((acc) {
                            return ActionChip(
                              avatar: Icon(
                                acc.isLocked
                                    ? Icons.lock
                                    : (acc.hasRegisteredFace
                                        ? Icons.face
                                        : Icons.account_circle),
                                size: 18,
                              ),
                              label: Text('${acc.username} / ${acc.password}'),
                              onPressed: () => _fillDemoAccount(acc),
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _quickAccounts
                              .map((acc) =>
                                  '• ${acc.username}: ${acc.fullName} (${acc.role})${acc.hasRegisteredFace ? " [Đã có Face ID]" : ""}')
                              .join('\n'),
                          style:
                              Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ServerConfigDialog extends StatefulWidget {
  final String initialUrl;

  const _ServerConfigDialog({required this.initialUrl});

  @override
  State<_ServerConfigDialog> createState() => _ServerConfigDialogState();
}

class _ServerConfigDialogState extends State<_ServerConfigDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialUrl);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cấu hình Backend API'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _controller,
            decoration: const InputDecoration(
              labelText: 'Base URL',
              hintText: 'http://10.0.2.2:5000',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ActionChip(
                label: const Text('Emulator (10.0.2.2)'),
                onPressed: () => _controller.text = 'http://10.0.2.2:5000',
              ),
              ActionChip(
                label: const Text('LAN (192.168.10.114)'),
                onPressed: () =>
                    _controller.text = 'http://192.168.10.114:5000',
              ),
              ActionChip(
                label: const Text('Windows (127.0.0.1)'),
                onPressed: () => _controller.text = 'http://127.0.0.1:5000',
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Hủy'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text),
          child: const Text('Lưu & kiểm tra'),
        ),
      ],
    );
  }
}
