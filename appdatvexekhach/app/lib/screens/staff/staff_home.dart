import 'package:material_ui/material_ui.dart';

import '../../widgets/account_view.dart';
import 'check_in_screen.dart';
import 'staff_trips_screen.dart';

/// Trang chủ của NHÂN VIÊN: soát vé, chuyến trong ngày, tài khoản.
class StaffHome extends StatefulWidget {
  const StaffHome({super.key});

  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> {
  int _index = 0;

  @override
  Widget build(BuildContext context) {
    const titles = ['Soát vé', 'Chuyến xe', 'Tài khoản'];
    return Scaffold(
      appBar: AppBar(title: Text('Nhân viên · ${titles[_index]}')),
      body: IndexedStack(
        index: _index,
        children: const [CheckInScreen(), StaffTripsScreen(), AccountView()],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.qr_code_scanner), label: 'Soát vé'),
          NavigationDestination(icon: Icon(Icons.directions_bus_outlined), label: 'Chuyến xe'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Tài khoản'),
        ],
      ),
    );
  }
}
