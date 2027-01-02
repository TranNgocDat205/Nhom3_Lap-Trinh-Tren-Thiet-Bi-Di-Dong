# Kết quả kiểm thử bản hợp nhất – 29/12/2026 (GMT+7)

| Kiểm tra | Môi trường | Kết quả |
|---|---|---|
| npm ci --ignore-scripts --no-audit --no-fund | Node.js 24.24.0 / npm 11.21.3, lockfile nguyên bản | Cài 276 package |
| node --check cho các file JS trong src, scripts và test | Node.js 24.24.0 | Không có lỗi cú pháp |
| npm test | Node.js 24.24.0 | 30/30 pass |
| dart pub get --offline | Flutter 3.50.4, Dart 3.14.4; package chính thức pub.dev, SHA-256 xác minh từ lockfile/metadata | Thành công; tạo lockfile mới với 8 dependencies Firebase/OneSignal |
| flutter analyze --no-pub | Flutter 3.50.4 | No issues found! |
| flutter test --no-pub | Flutter 3.50.4 | 19/19 pass |
| So sánh mã nguồn | Bản Trang và bản hợp nhất | Không thiếu file trong app/lib, app/android, app/test, backend/src, backend/database, backend/test, backend/scripts |
| Secure Storage | File token_storage.dart và test gốc của Hiếu | Giữ nguyên byte; 11/11 test của Hiếu pass |
| Đối chiếu main | ZIP tải mới 29/12 với ZIP lưu 28/12 | Cùng SHA-256 724ed7e34a23e82acf39701815f69287b28a82be7f8cf7893486a53c99e98265 |

Tổng **49/49 bài kiểm thử tự động đạt**. Bao gồm xác thực chữ ký và số tiền VNPAY, bảo mật phiên, định dạng dữ liệu vé, sơ đồ ghế, endpoint push cần đăng nhập, payload FCM/OneSignal giả lập, thanh toán lặp không gửi push trùng, luồng đối soát, kiểm thử khởi tạo AuthGate.

## Giới hạn

- Chưa kết nối SQL Server thật: migration SQL được kiểm tra về cấu trúc và đối chiếu truy vấn, chưa thực thi trên DB.
- Không có Android SDK/emulator/thiết bị ở môi trường kiểm tra, chưa build APK và chưa kiểm thử quyền Android/Gradle thực tế.
- Không có khoá VNPAY Sandbox, Firebase hoặc OneSignal của nhóm: chưa chứng minh giao dịch thực, thông báo thật hoặc thu hồi subscription thật.
- FCM vẫn dùng API registration-token tương thích backend của Nguyên, dù SDK mới đánh dấu deprecated để khuyến nghị FID. Không bật chế độ FID vì cần thay giao thức gửi backend; đã ghi chú rõ trong mã.
- Không thay đổi lịch sử Git/GitHub. Bản này độc lập; nếu muốn merge lên main thì cần tạo nhánh riêng, review và chạy demo trên thiết bị thực tế.

## Bản cấu hình sẵn ngày 30/12

- Hai file JSON được sao chép từ xekhach.zip của người dùng; kiểm tra đúng package Android, đúng Firebase project, private key có định dạng hợp lệ.
- backend/.env giữ cấu hình đã có của người dùng, chuẩn hóa đường dẫn service account.
- Firebase Admin SDK khởi tạo được bằng service account trong backend; OneSignal báo đã có cấu hình.
- Công cụ chay_flutter.js kiểm tra cấu hình thành công. Kiểm thử launcher giả lập xác nhận truyền đúng OneSignal App ID vào flutter run, không nhập tay.
- npm ci cài dependency; npm test 30/30 đạt với .env có sẵn. Không thay đổi mã Flutter, các kết quả phân tích và 19 bài test ngày 29/12 vẫn tương ứng.
- Chưa gửi thông báo thật, chưa xác nhận key trên dịch vụ còn hiệu lực và chưa chạy trên Android/SQL Server thật.


## Bản thông báo nhân viên 30/12/2026

- Chạy lại npm ci và npm test: 36/36 đạt, gồm 6 test mới về người nhận nhân viên, vé không hợp lệ, lỗi provider/truy vấn độc lập, không có nhân viên và fallback OneSignal. Test Return/IPN lặp vẫn đạt.
- Payload FCM đã kiểm tra channel, icon và visibility. Đồng nhất ID của native Android NotificationChannel, Manifest và backend FCM; kiểm tra XML hợp lệ, cú pháp JS và cấu hình Firebase/OneSignal sẵn có.
- Môi trường lần này không có Flutter SDK hoặc Android SDK/emulator. Các kết quả Flutter 19/19 và analyze bên trên chỉ là của bản trước khi sửa Dart/Kotlin/Manifest. Chưa build hoặc chạy APK của bản mới, chưa giao dịch VNPay hay gửi push thật. Cần test hai thiết bị theo HUONG_DAN_CHAY.md.
- Không chỉnh SQL schema, API đăng nhập, logic thanh toán hay các file config riêng của nhóm. Giữ 4 ZIP gốc byte-for-byte.


## Bản Firebase chính / OneSignal dự phòng 30/12/2026

- npm ci theo lockfile, npm test **46/46 đạt**. Test mới gồm giữ chính xác kết quả token qua nhiều batch, FCM thành công toàn bộ/1 phần/lỗi/thiếu token, người dùng nhiều thiết bị, dọn token lỗi, dự phòng OneSignal lỗi hoặc chưa cấu hình, huỷ chuyến dùng FCM trước và API Admin không bỏ qua FCM (kể cả client cũ gửi channel=ONESIGNAL).
- Backend đếm theo tài khoản (không đếm theo token), lưu kết quả mỗi lần thử. Không chỉnh cấu trúc SQL, mã VNPay, phiên Secure Storage hoặc khóa cấu hình. Kiểm tra cú pháp JS, cấu hình push và nguyên vẹn tất cả ZIP gốc.
- Lần này không có Flutter/Android SDK, chưa chạy flutter analyze/test lại sau thay đổi giao diện Admin và API client; chưa build APK hoặc gửi push/giao dịch thật. 46 test chỉ là backend (mock dịch vụ và các kiểm tra API nội bộ). Nhà cung cấp chấp nhận gửi không chứng minh thiết bị đã nhận; dự phòng không thay thế được hạ tầng FCM nếu sự cố Android/Google toàn hệ thống.


## Bản sửa soát vé 30/12/2026

- npm test 54/54 đạt; 8 test mới đi qua API thực với DB/transaction giả lập: mã chuẩn hóa, cập nhật đúng nhân viên, bấm trùng song song, vé không hợp lệ, chuyến hủy, mã không tồn tại, quyền và rollback khi không đọc được kết quả.
- Thêm migration có điều kiện cho cột CheckedInAt, CheckedInBy. Câu lệnh update dùng OUTPUT INTO biến bảng rồi lấy kết quả, giữ thứ tự khóa chuyến → vé; trạng thái và thông tin người soát đọc trong cùng transaction.
- Thêm 5 bài test Flutter cho nút xác nhận, khôi phục trạng thái khi timeout, xóa kết quả khi đổi mã, chuẩn hóa mã và vé chưa thanh toán. Do môi trường không có Flutter/Android SDK, **chưa chạy các test Flutter mới, chưa build APK**. SQL Server thực và VNPay/FCM/OneSignal thật chưa được kiểm chứng; kết quả backend chỉ là kiểm thử tự động.


## Bản sửa setState 30/12/2026

- Xác định đúng nguyên nhân theo ảnh lỗi của người dùng: hồi đáp API thành công nhưng callback setState dạng arrow trả Future, Flutter debug assertion.
- Sửa 16 callback Future tại 10 màn hình, gồm hành khách, chuyến nhân viên, Admin và lịch sử vé khách. Backend nghiệp vụ nguyên vẹn.
- Bộ npm test đạt 55/55, gồm 54 test backend trước đó và 1 kiểm tra mã Dart không còn mẫu setState trả Future. Thêm 2 widget test mô phỏng bấm Soát / Đồng ý và nút tải lại đúng màn TripPassengersScreen. Đây là test Flutter mới, chưa chạy nếu Flutter SDK không có trong môi trường. Không xác nhận đã build/chạy Android hay thử giao dịch thật.


## Bản realtime 02/01/2027

- npm ci theo lockfile đã cài thành công; npm test **59/59 đạt** (gồm kiểm thử cũ, HTTP SSE qua Express thật với DB mock và kiểm tra mã Dart tĩnh).
- 4 bài kiểm thử mới kiểm tra JWT/khóa tài khoản, phạm vi phát SSE, kết nối lại, hộp thư đánh dấu đọc riêng từng nhân viên. Test thanh toán cũ mở rộng xác minh lưu hộp thư trong transaction, sự kiện realtime chỉ phát sau commit và không phát trùng Return/IPN; giao dịch lỗi không ghi thông báo.
- Giữ nguyên các file cấu hình riêng của nhóm và 4 ZIP nhánh gốc.
- Kiểm thử Dart parser/hộp thư đã bổ sung trong app/test/realtime_parser_test.dart nhưng **chưa chạy** do môi trường hiện không có Flutter SDK. Không tuyên bố đã build APK, thực thi migration trên SQL Server thật, gửi push hay thực hiện giao dịch VNPay thật. Cần xác minh trên máy nhóm theo mục 14.
