# Cài đặt, chạy và kiểm thử XeKhach – bản hợp nhất

> **Bản cấu hình sẵn:** hai file JSON và backend/.env lấy từ ZIP gốc đã được đặt đúng vị trí. Không ghi đè .env bằng .env.example; nếu máy khác, chỉ chỉnh tham số DB/IP cần thiết. Chạy 0-kiem-tra-push.bat → 1-chay-backend.bat → 2-chay-app.bat. File 2-chay-app.bat tự lấy OneSignal App ID từ .env.

## 1. Cấu trúc

```text
XeKhach_Nhom3_HopNhat/
  README.md
  appdatvexekhach/
    app/          Flutter Android (mở đúng thư mục này trong IDE)
    backend/      Node.js + Express + SQL Server
    1-chay-backend.bat
    HUONG_DAN_CHAY.md
    README.md     Tài liệu chức năng nghiệp vụ gốc của nhóm
```

Mã từ bốn nhánh đã được kết hợp vào một cây thư mục. Không giải nén chồng lên thư mục đang sửa hoặc chạy `git push --force`.

## 2. Phiên bản nguồn

Repository: https://github.com/TranNgocDat205/Nhom3_Lap-Trinh-Tren-Thiet-Bi-Dong

| Thành viên | Nhánh | Commit dùng |
|---|---|---|
| Đạt | main | 17d7cd0ffc7f90604623c09345f6c63d63bb5b6f |
| Nguyên | feature/firebase-messaging | 3747096a530ed8b5bd8c41db89ef06b4d2740982 |
| Hiếu | thanh-hieu | e75b52b7fb8d615f972a17fed89854f9c8699e7a |
| Trang | feature/onesignal | 3998c815c3ecb21ee0f141c7bfce3961985c7963 |

Main được tải trực tiếp ngày 29/12, đúng commit trên. Ba ZIP nhánh còn lại lấy từ bản GitHub đã lưu ngày 28/12 lúc 16:31–16:32 GMT+7, sau các thời điểm cập nhật nhánh hiển thị ngày 29/12. Trang nhánh cập nhật 15:58 ngày 28/12, main 15:54 cùng ngày. Ngày 30/12 đã chạy git ls-remote --heads thành công và xác minh cả bốn SHA trên GitHub vẫn trùng bản sao lưu, không có commit mới. ZIP gốc của cả bốn nhánh đã được kèm trong gói FULL. Bản Trang giữ toàn bộ đường dẫn và phần FCM/Secure Storage của main; bản hợp nhất lấy phần này làm cơ sở và sửa lỗi tích hợp, không ghi đè cũ lên mới.

## 3. Phần đã hợp nhất

- Đạt: giao diện khách/nhân viên/admin, chuyến/tuyến/ghế/đặt vé/QR, VNPAY Sandbox, Return URL và IPN.
- Nguyên: FCM backend, đăng ký/đổi/gỡ token thiết bị và thông báo chính cho mọi nghiệp vụ.
- Hiếu: `TokenStorage` dùng Flutter Secure Storage; lưu/migrate/xóa JWT, min Android API 24, allowBackup=false. Không thay cách lưu token.
- Trang: OneSignal REST API, liên kết external ID với tài khoản hiện hành, kênh dự phòng tự động, lịch sử push.
- Bổ sung phần ghép còn thiếu: `push_service.dart`, dependency Flutter, quyền thông báo, API thiết bị, model refund, migration `DeviceTokens`, `NotificationLogs`, `Payments.RefundReason`.
- Hợp nhất luồng thanh toán: chỉ gửi thông báo sau khi transaction commit và vé chuyển PAID lần đầu; thanh toán trùng hoặc chuyến huỷ cần đối soát thủ công, không tự hoàn tiền. Cập nhật trạng thái cấp vé/soát vé khi chuyến huỷ. Không thay Hash Secret hoặc logic xác thực chữ ký.
- Giữ phần xử lý lỗi push độc lập: cấu hình push thiếu hoặc gửi lỗi không được làm hỏng đăng nhập/đặt vé/thanh toán. Phần gửi OneSignal dùng App ID trùng với backend; không đưa REST API Key vào APK.

## 4. Cài đặt môi trường

- Node.js 24.12 trở lên (đã dùng 24.24.0 để kiểm thử).
- Flutter stable 3.50.4 + Dart 3.14.4 hoặc bản tương thích với dependencies trong `app/pubspec.lock`.
- Android Studio + Android SDK, JDK theo AGP của Flutter hiện tại; Android API 24 trở lên. Dùng emulator có Google Play/Google APIs nếu test FCM.
- SQL Server + SSMS, bật TCP/IP và SQL Authentication; xem hướng dẫn SQL chi tiết trong README.md.

Mở PowerShell tại thư mục `appdatvexekhach`. Không chạy `flutter run` ở thư mục cha.

## 5. Backend

```powershell
cd backend
if (-not (Test-Path .env)) { Copy-Item .env.example .env }
notepad .env
```

Điền `DB_SERVER`, `DB_PORT` hoặc `DB_INSTANCE`, `DB_USER`, `DB_PASSWORD`, `JWT_SECRET`, thông tin VNPAY Sandbox và `PUBLIC_BASE_URL`. Tạo JWT secret riêng:

```powershell
node -e "console.log(require('crypto').randomBytes(32).toString('hex'))"
```

- Emulator: `PUBLIC_BASE_URL=http://10.0.2.2:3000`
- Điện thoại thật: `PUBLIC_BASE_URL=http://IP_MAY_TINH:3000`; điện thoại và máy tính cùng Wi-Fi, mở cổng 3000 trên mạng private.

Sau khi lưu .env:

```powershell
npm ci
npm test
npm run db:init
npm start
```

`db:init` chạy migration có điều kiện, không xóa dữ liệu hoặc bảng gốc. Sao lưu database đang có trước khi cập nhật. Kiểm tra `http://localhost:3000/api/health` trả `ok: true`.

Nếu không có VNPAY/FCM/OneSignal thật, nhập JWT và SQL Server trước để demo các chức năng còn lại. Không dùng chung file .env có khóa riêng.

## 6. Android

Từ thư mục `appdatvexekhach`, mở cửa sổ PowerShell khác:

```powershell
cd app
flutter doctor -v
flutter pub get
flutter analyze
flutter test
flutter devices
flutter run
```

Gradle wrapper được bổ sung từ Flutter SDK, nên **không cần** `flutter create .`. Không cần ghi đè AndroidManifest hoặc build.gradle của Hiếu.

### Cấu hình Firebase (Nguyên)

1. Trong Firebase Console chọn project của nhóm. Thêm app Android có package name **com.example.xekhach_app**.
2. Tải `google-services.json` vào `app/android/app/google-services.json`. Plugin Google Services chỉ áp dụng nếu file có mặt. Dùng cùng Firebase project khi cấu hình OneSignal Android.
3. Tạo service account dành cho backend; lưu vào `backend/firebase-service-account.json` và đặt `FIREBASE_SERVICE_ACCOUNT=./firebase-service-account.json` trong .env.
4. Khởi động lại backend, build/run lại app; đăng nhập, vào Tài khoản → Thông báo đẩy → Xin quyền thông báo. Bật thông báo Android nếu bị từ chối. FCM trên Android hiển thị thông báo hệ thống cả khi đang mở app (native NotificationManager) và chạy nền (FCM). Channel “Đặt vé và thanh toán” có mức ưu tiên cao; cần cấp quyền và bật thông báo nổi trong cài đặt Android.
5. API `POST /api/devices` tự liên kết FCM token với người đang đăng nhập. Token thay đổi sẽ đồng bộ; đăng xuất gỡ token và thu hồi token SDK theo khả năng kết nối mạng.

### Cấu hình OneSignal (Trang)

1. OneSignal dashboard: Android (FCM) dùng Firebase project vừa cấu hình, thiết lập Firebase credentials theo dashboard.
2. Lấy App ID và REST API Key của app. Đặt vào **backend/.env**:
   `ONESIGNAL_APP_ID=...` và `ONESIGNAL_REST_API_KEY=...`. Chỉ App ID là public; REST API Key không đưa vào Flutter.
3. Khởi động lại backend. Từ thư mục app chạy:

```powershell
flutter run --dart-define=ONESIGNAL_APP_ID=APP_ID_THAT_CUA_NHOM
```

4. Đăng nhập, xin quyền thông báo trong mục Tài khoản. OneSignal liên kết external ID bằng ID người dùng backend, chỉ khi App ID cấu hình trên app trùng App ID server. Đăng xuất sẽ opt-out/logout OneSignal. Cần mạng để đồng bộ việc thu hồi đăng ký.

Chưa bật cả hai kênh thật thì vẫn dùng app và API nghiệp vụ được. Không gửi khóa riêng, JWT, FCM token, service account cho người ngoài. Khi triển khai production cần HTTPS, OneSignal Identity Verification và chính sách đăng xuất/thu hồi thiết bị phía server; cấu hình này dùng cho demo nhóm.

## 7. Kịch bản demo theo thứ tự

1. Chạy API, app; đăng nhập các tài khoản mẫu như trong README.md.
2. Đạt: khách tìm chuyến ngày mai, chọn ghế và điểm đón/trả, đặt vé, trả qua VNPAY Sandbox. Kiểm tra vé PAID và QR.
3. Nguyên: dùng hai thiết bị, một khách và một nhân viên, bật thông báo và chờ FCM đăng ký trong Tài khoản. Thanh toán thành công từ máy khách: cả hai máy nhận thông báo trên thanh thông báo Android. Nhân viên nhận nội dung “Có khách đặt vé thành công”. Test thêm từ admin; Firebase được chọn tự động.
4. Hiếu: login → tắt app mở lại → vẫn còn phiên hợp lệ; logout → mở lại phải yêu cầu login; test token hết hạn/khóa tài khoản.
5. Trang: mở app khách ở máy A, login và opt-in; máy B login admin → biểu tượng thông báo → chọn khách chuyến hoặc mọi khách hàng (chỉ dùng tài khoản demo), nhập nội dung, gửi; kiểm tra dự phòng theo mục 11 nếu Firebase không cấu hình hoặc gửi lỗi.
6. Admin huỷ chuyến có khách PAID; khách nhận thông báo, màn hình admin ghi cần đối soát; vé chuyến bị huỷ không có QR lên xe, nhân viên không soát được. Không hoàn tiền tự động.
7. Test không trùng: chạy lại callback VNPAY cùng giao dịch; chỉ một lần chuyển PAID và gửi push. Đăng xuất tài khoản A, đăng nhập B trên cùng điện thoại; gửi thử tới A rồi B (cần internet ổn định), không nhận nhầm tài khoản cũ.

Firebase là kênh chính cho thanh toán, thông báo nhân viên, huỷ chuyến, gửi từ Admin. OneSignal chỉ chạy cho người nhận chưa có token Firebase hoặc tất cả token Firebase của họ không được chấp nhận, hoặc Firebase chưa cấu hình/gửi lỗi. Admin không chọn kênh thủ công. Lịch sử ghi riêng từng lượt thử, tính theo người nhận thay vì số thiết bị; đừng cộng các lượt thử để tính tổng người nhận. Số gửi được phản ánh API/provider chấp nhận, không khẳng định điện thoại thực sự hiển thị.

## 8. Lỗi thường gặp

| Triệu chứng | Cách xử lý |
|---|---|
| Không thấy pubspec hoặc package.json | Mở đúng thư mục app hoặc backend, không mở appdatvexekhach như project Flutter |
| npm báo thiếu biến JWT | Tạo JWT_SECRET riêng ít nhất 32 ký tự và khởi động lại |
| SQL báo Invalid column RefundReason / DeviceTokens | Chạy npm run db:init bằng config DB đúng; sao lưu trước |
| Không kết nối được server | Kiểm tra API health, IP LAN, firewall, cổng 3000 và SQL Server |
| Push không hiển thị | Kiểm tra App ID / JSON / key server, quyền thông báo, Google Play, cùng Firebase project, mở lại app |
| VNPAY trả về localhost | Set PUBLIC_BASE_URL theo emulator/điện thoại |
| Flutter SDK cũ | Dùng bản stable 3.50.4 tương thích lockfile, chạy flutter pub get |

Kết quả kiểm thử tự động: [KET_QUA_KIEM_THU.md](KET_QUA_KIEM_THU.md).


## 10. Demo thông báo hệ thống cho nhân viên (cập nhật 30/12/2026)

- Bản này không cần nhập lại OneSignal App ID, thêm JSON hay thay mật khẩu DB đang dùng; chạy từ thư mục bản mới, tránh chồng lên bản cũ. Nếu đã tự chỉnh kết nối DB, chuyển đúng cấu hình máy của bạn.
- Khởi động backend bằng 1-chay-backend.bat, chạy app bằng 2-chay-app.bat. Phải build lại Android (hot reload không cập nhật Kotlin/Manifest).
- Dùng hai máy ảo Android có Google Play/Google APIs (hoặc một máy ảo và một điện thoại thật), cùng kết nối backend. Trên máy A đăng nhập staff@xekhach.vn / Staff@123, máy B đăng nhập khach@xekhach.vn / Khach@123.
- Trên cả hai thiết bị: Tài khoản → Thông báo đẩy → Xin quyền thông báo; đợi Firebase hiện “Đã đăng ký token với máy chủ”. Nếu cần, mở Settings → Apps → Đặt vé xe khách → Notifications → Đặt vé và thanh toán, bật thông báo và Pop on screen (tên mục tùy phiên bản Android). Tắt Không làm phiền khi thử heads-up.
- Máy A giữ phiên nhân viên, có thể bấm Home để app chạy nền. Máy B đặt vé và thanh toán VNPay Sandbox thành công. Máy A phải xuất hiện thông báo hệ thống “Có khách đặt vé thành công”, có mã vé, tuyến, điểm đón và giờ/chỗ; vuốt thanh thông báo xuống để xem. Máy B nhận “Thanh toán thành công”; admin không nhận tự động. Test lại với app nhân viên đang mở.
- Do chưa có bảng phân công nhân viên theo chuyến, toàn bộ tài khoản STAFF đang hoạt động là người nhận; tài khoản bị khóa không nhận. Thông báo không ghi tên, SĐT hành khách.
- Mỗi thiết bị chỉ gắn với một tài khoản hiện hành; đừng đăng xuất nhân viên để chuyển qua khách trên cùng một máy khi test. Không Force stop app; cần mở lại nếu đã buộc dừng. Nếu mạng không truy cập được Firebase hoặc VNPay Sandbox, không gửi được tin thật.
- Android quyết định banner/âm thanh theo quyền, channel, chế độ Không làm phiền và trạng thái thiết bị. Có thể xem trong khay thông báo kể cả khi không bật banner trên màn hình.
- Trong admin, lịch sử sẽ có hai nhóm BOOKING:<mã vé> và STAFF_BOOKING:<mã vé> nếu đã có nhân viên hoạt động; mỗi nhóm có dòng Firebase và dòng OneSignal nếu cần dự phòng. Kết quả provider thành công không đồng nghĩa với điện thoại đã hiển thị.


## 11. Firebase chính, OneSignal dự phòng — bản cập nhật 30/12/2026

### Chính sách

1. Mọi thông báo nghiệp vụ (kể cả hủy chuyến và Admin gửi) vào cùng bộ định tuyến backend.
2. Firebase thử gửi trước theo từng token. Nếu ít nhất một thiết bị của người dùng được Firebase chấp nhận, không gửi OneSignal cho người đó. Nếu chưa có token, toàn bộ token lỗi, thiếu cấu hình hoặc Firebase trả lỗi, OneSignal gửi theo external ID của tài khoản đó.
3. Một người dùng có nhiều máy được đếm một lần. Nếu một máy nhận được FCM và một máy lỗi, không gửi thêm OneSignal cho cả tài khoản (tránh gửi trùng đến máy đã thành công). Token FCM hết hạn được gỡ khi có thể. Mỗi batch giữ kết quả trước đó dù batch sau lỗi.
4. Ghi log riêng FCM và ONESIGNAL, kể cả lỗi. Kết quả tổng hợp từ Admin trả sent, failed, recipients, fallbackUsed, attempts. FCM+ONESIGNAL nghĩa là cả hai kênh đã được dùng thành công cho các nhóm người nhận khác nhau.
5. Không gửi cả hai kênh nếu FCM thành công toàn bộ. Không thay đổi SQL schema, luồng thanh toán VNPay hoặc đăng nhập/Secure Storage. Không có yêu cầu chạy migration riêng. Sau khi callback VNPay commit, chỉ kích hoạt một lượt gửi cho mỗi nhóm khách/nhân viên; lỗi push không đảo ngược giao dịch.

### Test thực tế trên thiết bị

- Dùng app bản mới, đăng nhập khách và nhân viên trên hai thiết bị Android có Google Play, cấp quyền thông báo, đảm bảo Firebase (chính) đã đăng ký token và OneSignal (dự phòng) đã liên kết tài khoản.
- Chạy backend và app như hướng dẫn đầu file. Đăng nhập Admin trên thiết bị khác; gửi thử cho tài khoản demo. Nếu Firebase ổn, lịch sử chỉ ghi kênh FCM cho lượt gửi đó.
- **Mô phỏng Firebase backend không cấu hình** (chỉ làm trong môi trường demo, không sửa/xóa file khóa thật):
  1. Sao lưu backend/.env ở nơi riêng tư. Dừng backend bằng Ctrl+C; giữ các app đang đăng nhập và mạng hoạt động.
  2. Sửa tạm dòng FIREBASE_SERVICE_ACCOUNT= thành giá trị trống. Giữ nguyên ONESIGNAL_APP_ID, ONESIGNAL_REST_API_KEY, file google-services.json và file service account trên đĩa. Không gửi khóa lên chat.
  3. Chạy lại 1-chay-backend.bat. Backend báo FCM chính chưa cấu hình, OneSignal dự phòng đã cấu hình.
  4. Admin gửi một thông báo demo mới; xem lịch sử có dòng FCM chưa gửi được, sau đó dòng OneSignal và kiểm tra điện thoại nhận tin. Không chỉnh cấu hình để bỏ qua VNPay.
  5. Khôi phục chính xác dòng FIREBASE_SERVICE_ACCOUNT ban đầu từ bản sao lưu và khởi động lại backend. Lượt gửi mới phải quay về Firebase.
- Android phụ thuộc quyền thông báo, chế độ Không làm phiền, mạng và dịch vụ Google Play. OneSignal trên Android vẫn thường dùng hạ tầng FCM nên dự phòng không bảo đảm hoạt động nếu toàn bộ FCM/Google Play hoặc internet bị gián đoạn. Không gửi dự phòng chỉ vì điện thoại chưa hiện thông báo khi FCM đã xác nhận nhận yêu cầu; lỗi kết nối không rõ kết quả vẫn có khả năng tạo tin trùng hiếm gặp.
- Kiểm thử tự động không gọi Firebase, OneSignal hay VNPAY thật. Kiểm tra lịch sử trước khi gửi lại nếu hết thời gian đợi API.


## 12. Sửa lỗi nút Xác nhận khách lên xe (30/12/2026)

- Dùng cả app và backend của bản mới, tắt hai tiến trình cũ trước khi chạy. Chạy 1-chay-backend.bat để áp dụng migration nếu DB cũ thiếu CheckedInAt hoặc CheckedInBy (không xóa vé, dữ liệu hay tài khoản).
- Đăng nhập khách hàng, đặt vé và thanh toán VNPay Sandbox thành công. Vào Vé của tôi, mở vé, sao chép mã vé dạng XK7K2QMA. Không nhập mã giao dịch VNPay.
- Trên máy nhân viên đăng nhập staff@xekhach.vn / Staff@123. Vào Soát vé, nhập/dán mã, bấm Tra cứu. Vé đã thanh toán và chuyến không bị huỷ có nút Xác nhận khách lên xe ngay phía trên thẻ thông tin vé.
- Bấm Xác nhận khách lên xe. Khi máy chủ trả kết quả, màn hình hiện ô xanh “Đã lên xe” kèm giờ và nhân viên, nút xác nhận biến mất.
- Có thể vào Chuyến xe, chọn đúng ngày và chuyến, tải lại danh sách hành khách. Nút Soát tại từng hành khách cũng dùng cùng API. Sau khi soát, số vé đã lên xe tăng và giờ lên xe được cập nhật.
- Tra cứu lại mã đã xác nhận sẽ thấy thời gian cũ, không ghi nhận hai lần. Nếu yêu cầu bị mất phản hồi, app thử tra cứu lại. API gửi lại cùng một mã đã soát trả cùng thời gian/nhân viên cũ, không tạo thêm lần soát.
- Vé chưa thanh toán, hết hạn, đã hủy hoặc chuyến bị hủy vẫn không được xác nhận. Vé khác ngày vẫn có cảnh báo, không tự thay đổi chính sách soát vé bằng ngày.
- Luồng sửa lỗi không thêm trình quét camera hoặc thư viện mới; mã QR trên vé có nội dung chính là mã vé. Firebase chính, OneSignal dự phòng và VNPay giữ nguyên.
- Backend đã kiểm thử bằng DB giả lập; chưa chạy trên SQL Server/Android của nhóm. Nếu còn lỗi, ghi lại nội dung ô đỏ của màn hình và dòng [ERROR] trong cửa sổ backend, không gửi .env hoặc key.


## 13. Sửa lỗi setState() callback argument returned a Future

Ảnh lỗi ngày 30/12 cho thấy backend đã soát vé thành công (số vé đã lên xe là 3/5), nhưng Flutter hiển thị lỗi đỏ sau thao tác Soát trong danh sách hành khách. Nguyên nhân là callback dạng setState(() => _future = Future.value(...)) trả về Future. Flutter yêu cầu callback setState đồng bộ, không trả Future.

Đã sửa toàn bộ 16 vị trí kiểu này trong 10 màn hình nhân viên/khách/Admin. Chuẩn bị Future bên ngoài, rồi dùng setState(() { _future = future; });. Không thay đổi DB, API soát vé, VNPay, Firebase hoặc OneSignal so với bản FixSoatVe.

Nếu đang dùng bản FixSoatVe: dừng Flutter, có thể chép thư mục app/lib của bản mới vào đúng app/lib hiện tại (sao lưu trước nếu đã sửa code riêng), giữ nguyên backend đang chạy. Chạy lại 2-chay-app.bat hoặc flutter run với ONESIGNAL_APP_ID. Nếu chưa dùng bản FixSoatVe thì giải nén bản đầy đủ và chạy backend/init DB như đầu file.

Kiểm tra: đăng nhập nhân viên, vào Chuyến xe → chọn chuyến → Soát → Đồng ý. Số vé lên xe tăng, không còn thông báo đỏ setState. Bấm nút tải lại phía trên để kiểm tra. Các vé đã được soát trước khi xuất hiện lỗi vẫn giữ trạng thái cũ (không soát lại).


## 14. Realtime và hộp thư thông báo nhân viên (02/01/2027)

### 14.1. Nâng cấp bản đang chạy

- Dừng backend và Flutter cũ (Ctrl+C). Giải nén vào thư mục mới, không trộn file giữa các bản.
- Vào đúng `DuAn_HopNhat/appdatvexekhach`. Giữ SQL Server và cấu hình DB cũ.
- Chạy `1-chay-backend.bat` để tự chạy migration không phá dữ liệu và khởi động API.
  Nếu chạy bằng PowerShell trong thư mục backend: `npm.cmd ci`, `npm.cmd run db:init`, `npm.cmd start`.
- Đợi log `[REALTIME] SSE đã sẵn sàng tại /api/realtime/events`.
- Chạy `2-chay-app.bat` (app vẫn sử dụng Firebase và OneSignal App ID như trước).
- Không cần cài server Socket.IO hay thêm cổng mạng. SSE chạy qua cùng URL/port REST.
- Nếu cài APK: build lại trong app, truyền cùng OneSignal App ID của nhóm. Hai máy dùng cùng backend.
  Điện thoại thật phải dùng IP LAN của máy tính, không dùng 10.0.2.2.

### 14.2. Kiểm thử bằng một máy ảo

1. Đăng nhập khách hàng, đặt vé và thanh toán VNPay thành công thực sự (trạng thái PAID).
2. Đăng xuất rồi đăng nhập nhân viên. Trên đầu màn hình sẽ có số thông báo chưa đọc.
3. Chọn tab Thông báo, thấy mã vé, tuyến, số chỗ và giờ thông báo.
4. Bấm thông báo để xem vé và đánh dấu đã đọc; có thể đọc tất cả. Đăng xuất/đăng nhập lại để kiểm tra trạng thái đọc.
5. Vào Chuyến xe, chọn đúng ngày khởi hành và chuyến, xác nhận vé đã xuất hiện.

Thông báo được lưu cho từng nhân viên đang hoạt động tại thời điểm thanh toán.
Hộp thư tối đa hiển thị 100 mục (ưu tiên chưa đọc); tổng chưa đọc vẫn đếm đầy đủ.
Không hồi tố dữ liệu Vé PAID trước khi cài bản này. Không gửi Android push đến tài khoản đã đăng xuất.

### 14.3. Kiểm thử realtime trên hai thiết bị

1. Máy A đăng nhập nhân viên, cấp quyền thông báo và vào danh sách hành khách của chuyến.
2. Máy B đăng nhập khách, đặt vé cùng chuyến. Mở màn chọn chỗ của thiết bị khác nếu cần kiểm tra ghế thay đổi.
3. Thanh toán thành công: hộp thư/danh sách hành khách máy A cập nhật khỏi cần bấm tải lại.
   Firebase/OneSignal vẫn xử lý thông báo hệ thống như trước, cần provider và quyền thông báo hoạt động.
4. Nhân viên soát vé; giao diện danh sách và chi tiết vé trên các máy mở đúng vé tự tải lại.
5. Ngắt mạng rồi bật lại: realtime tự kết nối lại, gửi tín hiệu đồng bộ và app tải dữ liệu mới từ REST.

### 14.4. Kiến trúc

- GET /api/realtime/events: SSE, JWT trong Authorization header, server xác thực quyền mỗi lần nối.
  Kết nối được làm mới định kỳ (60 giây); heartbeat 15 giây, client tự reconnect với backoff khi mất mạng.
- Tín hiệu trip chỉ chứa ID chuyến; tín hiệu booking chỉ dành chủ đơn, nhân viên và admin, không gửi PII.
- GET /api/staff/inbox, POST /api/staff/inbox/:bookingId/read, POST /api/staff/inbox/read-all:
  lấy/đánh dấu thông báo theo ID người dùng đã xác thực, không lấy staffId do client cung cấp.
- Ghi thông báo trong cùng transaction cấp vé, khóa chính ngăn trùng. Phát SSE và gửi push sau commit.
- SSE dùng khi app mở. Firebase chính / OneSignal dự phòng để gửi thông báo trên thanh hệ thống.
  Khi app mất mạng/tắt hoặc đăng xuất, thông báo chưa đọc được tải lại vào tab Thông báo sau đăng nhập.
- Bản này chạy một tiến trình Node.js; nếu triển khai nhiều backend cần bus chia sẻ như Redis.
  SSE không thay thế Firebase/OneSignal và không cam kết độ trễ khi mạng không ổn định.
