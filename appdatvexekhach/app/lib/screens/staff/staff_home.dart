import 'package:material_ui/material_ui.dart';

import '../../services/realtime_service.dart';
import '../../services/staff_inbox.dart';
import '../../widgets/account_view.dart';
import 'check_in_screen.dart';
import 'staff_inbox_screen.dart';
import 'staff_trips_screen.dart';

/// Trang chủ nhân viên: soát vé, chuyến xe, thông báo và tài khoản.
class StaffHome extends StatefulWidget {
  const StaffHome({super.key});

  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> {
  int _index = 0;
  late final StaffInbox _inbox;

  @override
  void initState() {
    super.initState();
    _inbox = StaffInbox();
    _inbox.refresh();
  }

  @override
  void dispose() {
    _inbox.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const titles = ['Soát vé', 'Chuyến xe', 'Thông báo', 'Tài khoản'];
    return ListenableBuilder(
      listenable: _inbox,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: Text('Nhân viên · ${titles[_index]}')),
        body: Column(
          children: [
            ListenableBuilder(
              listenable: RealtimeService.instance,
              builder: (context, _) {
                final connected = RealtimeService.instance.connected;
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.circle, size: 9, color: connected ? Colors.green : Colors.orange),
                    const SizedBox(width: 6),
                    Text(connected ? 'Realtime đã kết nối' : 'Realtime đang kết nối lại',
                        style: Theme.of(context).textTheme.bodySmall),
                  ]),
                );
              },
            ),
            if (_inbox.unread > 0 && _index != 2)
              Material(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: ListTile(
                  dense: true,
                  leading: const Icon(Icons.notifications_active),
                  title: Text('Có ${_inbox.unread} thông báo đặt vé chưa đọc'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => setState(() => _index = 2),
                ),
              ),
            Expanded(
              child: IndexedStack(
                index: _index,
                children: [
                  const CheckInScreen(),
                  StaffTripsScreen(active: _index == 1),
                  StaffInboxScreen(inbox: _inbox),
                  const AccountView(),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: (i) => setState(() => _index = i),
          destinations: [
            const NavigationDestination(icon: Icon(Icons.qr_code_scanner), label: 'Soát vé'),
            const NavigationDestination(icon: Icon(Icons.directions_bus_outlined), label: 'Chuyến xe'),
            NavigationDestination(
              icon: Badge(
                isLabelVisible: _inbox.unread > 0,
                label: Text(_inbox.unread > 99 ? '99+' : '${_inbox.unread}'),
                child: const Icon(Icons.notifications_outlined),
              ),
              label: 'Thông báo',
            ),
            const NavigationDestination(icon: Icon(Icons.person_outline), label: 'Tài khoản'),
          ],
        ),
      ),
    );
  }
}
