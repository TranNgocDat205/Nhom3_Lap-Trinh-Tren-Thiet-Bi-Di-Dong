import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:xekhach_app/main.dart';

void main() {
  testWidgets('Ứng dụng hợp nhất khởi tạo AuthGate, không cần cấu hình push', (
    tester,
  ) async {
    await tester.pumpWidget(const XeKhachApp());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
