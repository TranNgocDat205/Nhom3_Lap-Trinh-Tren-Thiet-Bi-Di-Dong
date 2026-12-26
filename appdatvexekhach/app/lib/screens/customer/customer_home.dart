import 'package:material_ui/material_ui.dart';

import '../../widgets/account_view.dart';
import 'my_tickets_screen.dart';
import 'search_screen.dart';

/// Trang chủ của KHÁCH HÀNG: tìm chuyến, vé của tôi, tài khoản.
class CustomerHome extends StatefulWidget {
  const CustomerHome({super.key});

  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> {
  int _index = 0;
  // Đổi key để tab "Vé của tôi" tải lại mỗi lần được chọn
  int _ticketsVersion = 0;

  @override
  Widget build(BuildContext context) {
    final titles = ['Tìm chuyến xe', 'Vé của tôi', 'Tài khoản'];
    return Scaffold(
      appBar: AppBar(title: Text(titles[_index])),
      body: IndexedStack(
        index: _index,
        children: [
          const SearchScreen(),
          MyTicketsScreen(key: ValueKey(_ticketsVersion)),
          const AccountView(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() {
          if (i == 1) _ticketsVersion++;
          _index = i;
        }),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.search), label: 'Tìm chuyến'),
          NavigationDestination(icon: Icon(Icons.confirmation_number_outlined), label: 'Vé của tôi'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Tài khoản'),
        ],
      ),
    );
  }
}
