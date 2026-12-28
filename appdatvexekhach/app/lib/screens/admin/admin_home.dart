import 'package:material_ui/material_ui.dart';

import '../../services/session.dart';
import '../../widgets/common.dart';
import 'bookings_tab.dart';
import 'catalog_tab.dart';
import 'notifications_screen.dart';
import 'stats_tab.dart';
import 'trips_tab.dart';
import 'users_tab.dart';

/// Trang chủ của ADMIN: thống kê, chuyến xe, tuyến & xe, đơn vé, người dùng.
class AdminHome extends StatefulWidget {
  const AdminHome({super.key});

  @override
  State<AdminHome> createState() => _AdminHomeState();
}

class _AdminHomeState extends State<AdminHome> {
  int _index = 0;

  static const _titles = ['Thống kê', 'Chuyến xe', 'Tuyến & Xe', 'Đơn đặt vé', 'Người dùng'];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Admin · ${_titles[_index]}'),
        actions: [
          IconButton(
            tooltip: 'Gửi thông báo đẩy',
            icon: const Icon(Icons.campaign_outlined),
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            ),
          ),
          IconButton(
            tooltip: 'Đăng xuất',
            icon: const Icon(Icons.logout),
            onPressed: () async {
              if (await confirmDialog(context, 'Đăng xuất', 'Bạn muốn đăng xuất?')) {
                await Session.instance.logout();
              }
            },
          ),
        ],
      ),
      // Mỗi tab tự tải dữ liệu khi được mở
      body: switch (_index) {
        0 => const StatsTab(),
        1 => const TripsTab(),
        2 => const CatalogTab(),
        3 => const BookingsTab(),
        _ => const UsersTab(),
      },
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.bar_chart), label: 'Thống kê'),
          NavigationDestination(icon: Icon(Icons.departure_board), label: 'Chuyến'),
          NavigationDestination(icon: Icon(Icons.alt_route), label: 'Tuyến & Xe'),
          NavigationDestination(icon: Icon(Icons.receipt_long), label: 'Đơn vé'),
          NavigationDestination(icon: Icon(Icons.group), label: 'Người dùng'),
        ],
      ),
    );
  }
}
