import 'package:material_ui/material_ui.dart';

import '../models/user_account.dart';
import 'attendance_history_screen.dart';
import 'checkin_tab.dart';
import 'profile_screen.dart';
import 'qr_generator_screen.dart';

class HomeScreen extends StatefulWidget {
  final UserAccount user;
  final ValueChanged<UserAccount> onUserUpdated;
  final VoidCallback onLogout;

  const HomeScreen({
    super.key,
    required this.user,
    required this.onUserUpdated,
    required this.onLogout,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [
      CheckinTab(
        user: widget.user,
        onGoToProfile: () => setState(() => _selectedIndex = 3),
        onGoToQrGenerator: () => setState(() => _selectedIndex = 1),
      ),
      QrGeneratorScreen(currentUser: widget.user),
      AttendanceHistoryScreen(currentUser: widget.user),
      ProfileScreen(
        user: widget.user,
        onUserUpdated: widget.onUserUpdated,
        onLogout: widget.onLogout,
      ),
    ];

    return Scaffold(
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.qr_code_scanner_outlined),
            selectedIcon: Icon(Icons.qr_code_scanner),
            label: 'Điểm danh',
          ),
          NavigationDestination(
            icon: Icon(Icons.qr_code_2_outlined),
            selectedIcon: Icon(Icons.qr_code_2),
            label: 'Tạo QR',
          ),
          NavigationDestination(
            icon: Icon(Icons.history_outlined),
            selectedIcon: Icon(Icons.history),
            label: 'Lịch sử',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person),
            label: 'Hồ sơ',
          ),
        ],
      ),
    );
  }
}
