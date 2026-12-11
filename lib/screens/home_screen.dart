import 'package:material_ui/material_ui.dart';

import '../models/user_account.dart';
import 'attendance_history_screen.dart';
import 'checkin_tab.dart';
import 'manager_dashboard_screen.dart';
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
    final isManager = widget.user.isManager;

    final profileTabIndex = isManager ? 4 : 3;
    final qrTabIndex = 1;

    final pages = <Widget>[
      CheckinTab(
        user: widget.user,
        onGoToProfile: () => setState(() => _selectedIndex = profileTabIndex),
        onGoToQrGenerator: () => setState(() => _selectedIndex = qrTabIndex),
        onGoToManager: isManager
            ? () => setState(() => _selectedIndex = 2)
            : null,
      ),
      QrGeneratorScreen(currentUser: widget.user),
      if (isManager)
        ManagerDashboardScreen(
          currentUser: widget.user,
          onCurrentUserUpdated: widget.onUserUpdated,
        ),
      AttendanceHistoryScreen(currentUser: widget.user),
      ProfileScreen(
        user: widget.user,
        onUserUpdated: widget.onUserUpdated,
        onLogout: widget.onLogout,
      ),
    ];

    final safeIndex = _selectedIndex.clamp(0, pages.length - 1);

    final destinations = <NavigationDestination>[
      const NavigationDestination(
        icon: Icon(Icons.qr_code_scanner_outlined),
        selectedIcon: Icon(Icons.qr_code_scanner),
        label: 'Điểm danh',
      ),
      const NavigationDestination(
        icon: Icon(Icons.qr_code_2_outlined),
        selectedIcon: Icon(Icons.qr_code_2),
        label: 'Tạo QR',
      ),
      if (isManager)
        const NavigationDestination(
          icon: Icon(Icons.admin_panel_settings_outlined),
          selectedIcon: Icon(Icons.admin_panel_settings),
          label: 'Quản lý',
        ),
      const NavigationDestination(
        icon: Icon(Icons.history_outlined),
        selectedIcon: Icon(Icons.history),
        label: 'Lịch sử',
      ),
      const NavigationDestination(
        icon: Icon(Icons.person_outline),
        selectedIcon: Icon(Icons.person),
        label: 'Hồ sơ',
      ),
    ];

    return Scaffold(
      body: pages[safeIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: safeIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        destinations: destinations,
      ),
    );
  }
}
