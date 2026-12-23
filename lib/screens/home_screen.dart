import 'package:material_ui/material_ui.dart';

import '../models/user_account.dart';
import 'admin_accounts_screen.dart';
import 'attendance_history_screen.dart';
import 'checkin_tab.dart';
import 'manager_payroll_screen.dart';
import 'profile_screen.dart';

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
    final canManage = widget.user.isAdmin || widget.user.isManager;

    final List<Widget> pages;
    final List<NavigationDestination> destinations;

    if (canManage) {
      // ADMIN & QUẢN LÝ: Máy chấm công Kiosk, Nhân sự & Đăng ký mặt, Lịch sử, Lương/Excel, Hồ sơ
      pages = [
        CheckinTab(
          user: widget.user,
          onGoToAccounts: () => setState(() => _selectedIndex = 1),
          onGoToProfile: () => setState(() => _selectedIndex = 4),
        ),
        AdminAccountsScreen(currentAdmin: widget.user),
        AttendanceHistoryScreen(currentUser: widget.user),
        ManagerPayrollScreen(currentUser: widget.user),
        ProfileScreen(
          user: widget.user,
          onUserUpdated: widget.onUserUpdated,
          onLogout: widget.onLogout,
        ),
      ];
      destinations = const [
        NavigationDestination(
          icon: Icon(Icons.face_retouching_natural_outlined),
          selectedIcon: Icon(Icons.face_retouching_natural),
          label: 'Chấm công',
        ),
        NavigationDestination(
          icon: Icon(Icons.people_outline),
          selectedIcon: Icon(Icons.people),
          label: 'Nhân sự',
        ),
        NavigationDestination(
          icon: Icon(Icons.history_outlined),
          selectedIcon: Icon(Icons.history),
          label: 'Lịch sử',
        ),
        NavigationDestination(
          icon: Icon(Icons.payments_outlined),
          selectedIcon: Icon(Icons.payments),
          label: 'Lương/Excel',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          selectedIcon: Icon(Icons.person),
          label: 'Hồ sơ',
        ),
      ];
    } else {
      // NHÂN VIÊN / SINH VIÊN: Máy chấm công, Lịch sử cá nhân, Hồ sơ & đăng ký mặt
      pages = [
        CheckinTab(
          user: widget.user,
          onGoToProfile: () => setState(() => _selectedIndex = 2),
        ),
        AttendanceHistoryScreen(currentUser: widget.user),
        ProfileScreen(
          user: widget.user,
          onUserUpdated: widget.onUserUpdated,
          onLogout: widget.onLogout,
        ),
      ];
      destinations = const [
        NavigationDestination(
          icon: Icon(Icons.face_retouching_natural_outlined),
          selectedIcon: Icon(Icons.face_retouching_natural),
          label: 'Chấm công',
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

    final safeIndex = _selectedIndex >= pages.length ? 0 : _selectedIndex;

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
