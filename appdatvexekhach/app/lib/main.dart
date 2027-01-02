import 'package:material_ui/material_ui.dart';

import 'models/models.dart';
import 'screens/admin/admin_home.dart';
import 'screens/auth/login_screen.dart';
import 'screens/customer/customer_home.dart';
import 'screens/staff/staff_home.dart';
import 'services/payment_links.dart';
import 'services/session.dart';
import 'services/push_service.dart';
import 'services/realtime_service.dart';
import 'utils/theme.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  PushService.instance.start();
  RealtimeService.instance.start();
  Session.instance.load();
  // Đăng xuất (kể cả khi token hết hạn) thì đóng hết các màn hình đang mở
  Session.instance.addListener(() {
    if (Session.instance.ready && Session.instance.user == null) {
      navigatorKey.currentState?.popUntil((route) => route.isFirst);
    }
  });
  PaymentLinks.instance.start(navigatorKey);
  runApp(const XeKhachApp());
}

class XeKhachApp extends StatelessWidget {
  const XeKhachApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Đặt vé xe khách',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      theme: buildTheme(),
      home: const AuthGate(),
    );
  }
}

/// Điều hướng theo trạng thái đăng nhập và VAI TRÒ (phân quyền).
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Session.instance,
      builder: (context, _) {
        final session = Session.instance;
        if (!session.ready) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final user = session.user;
        if (user == null) return const LoginScreen();
        return switch (user.role) {
          Role.admin => const AdminHome(),
          Role.staff => const StaffHome(),
          _ => const CustomerHome(),
        };
      },
    );
  }
}
