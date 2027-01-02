# XeKhach Flutter Android

Ứng dụng chính của nhóm. Tài liệu chạy và cấu hình VNPAY, Firebase, OneSignal: [../HUONG_DAN_CHAY.md](../HUONG_DAN_CHAY.md).

```powershell
flutter pub get
flutter analyze
flutter test
flutter run
```

Để bật OneSignal: `flutter run --dart-define=ONESIGNAL_APP_ID=APP_ID_THAT`.
Không chạy `flutter create .`, không đưa REST API Key, JWT hoặc Firebase service account vào app.

Bản đã cấu hình sẵn: mở thư mục cha và chạy 2-chay-app.bat để tự lấy OneSignal App ID trong backend/.env. Không cần gõ App ID.
