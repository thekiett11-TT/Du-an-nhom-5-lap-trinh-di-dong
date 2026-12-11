import 'package:material_ui/material_ui.dart';

import '../models/user_account.dart';
import 'admin_accounts_screen.dart';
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
    final user = widget.user;

    late final List<Widget> pages;
    late final List<NavigationDestination> destinations;

    if (user.isAdmin) {
      pages = [
        AdminAccountsScreen(
          currentUser: user,
          onCurrentUserUpdated: widget.onUserUpdated,
        ),
        CheckinTab(
          user: user,
          onGoToProfile: () => setState(() => _selectedIndex = 4),
          onGoToQrGenerator: () => setState(() => _selectedIndex = 2),
        ),
        QrGeneratorScreen(currentUser: user),
        AttendanceHistoryScreen(currentUser: user),
        ProfileScreen(
          user: user,
          onUserUpdated: widget.onUserUpdated,
          onLogout: widget.onLogout,
        ),
      ];
      destinations = const [
        NavigationDestination(
          icon: Icon(Icons.admin_panel_settings_outlined),
          selectedIcon: Icon(Icons.admin_panel_settings),
          label: 'Quản trị TK',
        ),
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
      ];
    } else if (user.isManager) {
      pages = [
        ManagerDashboardScreen(
          currentUser: user,
          onCurrentUserUpdated: widget.onUserUpdated,
        ),
        CheckinTab(
          user: user,
          onGoToProfile: () => setState(() => _selectedIndex = 4),
          onGoToQrGenerator: () => setState(() => _selectedIndex = 2),
          onGoToManager: () => setState(() => _selectedIndex = 0),
        ),
        QrGeneratorScreen(currentUser: user),
        AttendanceHistoryScreen(currentUser: user),
        ProfileScreen(
          user: user,
          onUserUpdated: widget.onUserUpdated,
          onLogout: widget.onLogout,
        ),
      ];
      destinations = const [
        NavigationDestination(
          icon: Icon(Icons.analytics_outlined),
          selectedIcon: Icon(Icons.analytics),
          label: 'Quản lý',
        ),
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
      ];
    } else {
      // Nhân viên / Công nhân / Học sinh / Sinh viên
      pages = [
        CheckinTab(
          user: user,
          onGoToProfile: () => setState(() => _selectedIndex = 2),
          onGoToQrGenerator: () => setState(() => _selectedIndex = 2),
        ),
        AttendanceHistoryScreen(currentUser: user),
        ProfileScreen(
          user: user,
          onUserUpdated: widget.onUserUpdated,
          onLogout: widget.onLogout,
        ),
      ];
      destinations = const [
        NavigationDestination(
          icon: Icon(Icons.qr_code_scanner_outlined),
          selectedIcon: Icon(Icons.qr_code_scanner),
          label: 'Điểm danh',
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
      ];
    }

    final safeIndex = _selectedIndex.clamp(0, pages.length - 1);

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
