# Đặt vé xe khách liên tỉnh + Thanh toán VNPAY (Full stack)

> **Bản hợp nhất 4 thành viên:** xem [HUONG_DAN_CHAY.md](HUONG_DAN_CHAY.md) trước khi chạy; bản realtime bổ sung SSE và hộp thư nhân viên (mục 14). Tài liệu này giữ mô tả nghiệp vụ gốc.

| Phần | Công nghệ | Thư mục |
|---|---|---|
| App di động | Flutter (Android) | `app/` |
| API | Node.js 24.12+ · Express 5 | `backend/` |
| CSDL | SQL Server 2016+ (Express được) | `backend/database/schema.sql` |
| Thanh toán | VNPAY Sandbox 2.1.0 | `backend/src/utils/vnpay.js` |

## 1. Chức năng theo vai trò (phân quyền)

| Vai trò | Chức năng |
|---|---|
| **Khách hàng** (`CUSTOMER`) | Đăng ký, đăng nhập · tìm chuyến theo tỉnh đi/đến/ngày · **chọn giường trên sơ đồ xe giường nằm 2 tầng** (hoặc ghế limousine / ghế ngồi) · **chọn điểm đón, điểm trả** · nhập thông tin hành khách · **thanh toán VNPAY** · nhận thông báo thành công + **vé điện tử có mã QR, giờ và nơi đón** · xem "Vé của tôi" · huỷ đơn chưa thanh toán |
| **Nhân viên** (`STAFF`) | Tra cứu vé theo mã · **soát vé / xác nhận khách lên xe** · xem chuyến trong ngày, danh sách hành khách kèm điểm đón · nhận thông báo hệ thống khi khách thanh toán thành công |
| **Admin** (`ADMIN`) | Thống kê doanh thu · thêm/huỷ chuyến · quản lý tuyến, **điểm đón/trả của từng tuyến**, xe khách (giường nằm / limousine / ghế ngồi) · xem mọi đơn đặt vé · **tạo tài khoản nhân viên, đổi vai trò, khoá tài khoản** |

Phân quyền được kiểm tra ở **backend** (middleware `authorize(...)`), app chỉ ẩn/hiện màn hình theo vai trò.
Vai trò được đọc lại từ CSDL ở mỗi request, nên admin đổi quyền hoặc khoá tài khoản là có hiệu lực ngay.

## 2. Luồng thanh toán

```
[App] chọn giường + điểm đón/trả ──POST /api/bookings──► [Backend] tạo đơn PENDING, giữ chỗ 15 phút
[App] ──POST /api/payments/vnpay/create──► [Backend] tạo URL + ký HMAC-SHA512 (Hash Secret chỉ ở server)
[App] mở URL bằng Chrome ──► [VNPAY] khách nhập thẻ test + OTP
[VNPAY] chuyển trình duyệt về ──► GET /api/payments/vnpay/return
        [Backend] kiểm tra chữ ký + số tiền → đơn PAID → trang "Thanh toán thành công"
        trang tự mở lại app: xekhach://payment-result?bookingId=...
[App] gọi GET /api/bookings/:id (lấy trạng thái THẬT từ server) → thông báo + hiển thị vé
(VNPAY cũng gọi IPN GET /api/payments/vnpay/ipn nếu server có URL public)
```

Chống giả mạo: app **không** tin tham số trên deep link; kết quả luôn lấy từ CSDL, và CSDL chỉ
chuyển sang PAID khi chữ ký VNPAY hợp lệ và số tiền khớp. Hai người không thể đặt trùng một giường
nhờ ràng buộc `UNIQUE (TripId, SeatCode)` trong bảng `BookingSeats`.

### Sơ đồ chỗ của xe khách

| Kiểu xe (`SeatLayout`) | Sơ đồ | Mã chỗ |
|---|---|---|
| `SLEEPER` Giường nằm 2 tầng | mỗi tầng 3 dãy giường | tầng dưới `A1…A17`, tầng trên `B1…B17` (xe 34 giường) |
| `LIMOUSINE` | mỗi hàng 2 ghế + lối đi + 1 ghế | `A1…A9` |
| `SEATER` Ghế ngồi | mỗi hàng 2 ghế + lối đi + 2 ghế | `A1…A29` |

Backend (`src/utils/seatLayout.js`) và app (`lib/utils/seat_layout.dart`) dùng cùng quy tắc; backend từ chối mã chỗ không có trên xe.

### Điểm đón / điểm trả

Mỗi tuyến có nhiều điểm đón (ở tỉnh đi) và điểm trả (ở tỉnh đến), lưu trong bảng `RouteStops` kèm số phút
tính từ giờ xuất bến. Khi đặt vé khách chọn một điểm đón và một điểm trả; vé hiển thị giờ đón/trả dự kiến.
Backend kiểm tra điểm đã chọn thuộc đúng tuyến của chuyến.

## 3. Cài SQL Server (một lần)

1. Cài **SQL Server 2019/2022 Express** và **SSMS**.
2. Bật đăng nhập bằng mật khẩu: SSMS → chuột phải tên server → *Properties → Security* →
   chọn **SQL Server and Windows Authentication mode**. Sau đó *Security → Logins → sa* →
   đặt mật khẩu, tab *Status* chọn **Enabled**.
3. Bật TCP/IP: mở **SQL Server Configuration Manager** → *SQL Server Network Configuration →
   Protocols for SQLEXPRESS* → **TCP/IP = Enabled** → mở TCP/IP → tab *IP Addresses* → mục *IPAll*:
   xoá *TCP Dynamic Ports*, đặt **TCP Port = 1433**.
4. Khởi động lại dịch vụ **SQL Server (SQLEXPRESS)** (trong Configuration Manager → SQL Server Services).

## 4. Chạy backend

```powershell
cd backend
if (-not (Test-Path .env)) { Copy-Item .env.example .env } # giữ cấu hình đã có
npm ci
npm run db:init             # tạo database XeKhachDB, bảng, dữ liệu mẫu
npm start
```

Các dòng cần sửa trong `.env`:

| Biến | Giá trị |
|---|---|
| `DB_PASSWORD` | mật khẩu tài khoản `sa` |
| `VNPAY_TMN_CODE`, `VNPAY_HASH_SECRET` | lấy trong email đăng ký sandbox VNPAY |
| `PUBLIC_BASE_URL` | máy ảo: `http://10.0.2.2:3000` · điện thoại thật: `http://<IP-máy-tính>:3000` |
| `JWT_SECRET` | một chuỗi ngẫu nhiên dài |

Xem IP máy tính bằng `ipconfig` (dòng *IPv4 Address* của Wi-Fi). Lần đầu chạy, Windows hỏi
tường lửa cho Node.js: chọn **Allow** cho mạng *Private*.

Kiểm tra: mở `http://localhost:3000/api/health` trên trình duyệt máy tính.
Chạy test: `npm test` (gồm kiểm thử VNPAY, phân quyền, sơ đồ ghế và ghép thông báo).

`npm run db:init -- --trips` để thêm lịch chuyến 7 ngày tới (khi dữ liệu mẫu đã cũ).

## 5. Chạy app Flutter

```powershell
cd app
flutter pub get
flutter run
```

Bản hợp nhất đã bổ sung Gradle wrapper. Không chạy flutter create để tránh sửa cấu hình Android của Hiếu và push.

Nếu project nằm ở ổ D: mà gặp lỗi *"Could not close incremental caches"*, thêm dòng
`kotlin.incremental=false` vào cuối `app/android/gradle.properties`.

Địa chỉ backend: mặc định `http://10.0.2.2:3000` (máy ảo). Với điện thoại thật, ở màn hình đăng nhập
bấm **⚙ (góc phải)** → nhập `http://<IP-máy-tính>:3000`. Điện thoại và máy tính phải cùng mạng Wi-Fi.

## 6. Tài khoản demo

| Vai trò | Email | Mật khẩu |
|---|---|---|
| Admin | `admin@xekhach.vn` | `Admin@123` |
| Nhân viên | `staff@xekhach.vn` | `Staff@123` |
| Khách hàng | `khach@xekhach.vn` | `Khach@123` |

Màn hình đăng nhập có nút bấm nhanh để điền các tài khoản này.

## 7. Kịch bản demo

1. Đăng nhập **khách hàng** → Tìm chuyến *Hà Nội → Hải Phòng*, ngày mai → chọn chuyến xe giường nằm →
   chọn giường `A3` (tầng dưới) và `B3` (tầng trên) → chọn điểm đón *Bến xe Giáp Bát*, điểm trả *Bến xe Niệm Nghĩa* →
   nhập tên, SĐT → **Đặt vé & thanh toán VNPAY**.
2. Trang VNPAY mở ra → *Thẻ nội địa và tài khoản ngân hàng* → **NCB** →
   thẻ `9704198526191432198`, tên `NGUYEN VAN A`, ngày `07/15`, OTP `123456`.
3. Trang "Thanh toán thành công" của backend tự đưa về app → **hộp thoại "Đặt vé thành công!"** →
   vé điện tử có mã vé + QR, giường, giờ và nơi đón/trả, mã giao dịch VNPAY.
4. Đăng xuất → đăng nhập **nhân viên** → *Soát vé* → nhập mã vé → **Xác nhận khách lên xe**.
5. Đăng nhập **admin** → *Thống kê* thấy doanh thu tăng; *Tuyến & Xe* → bấm một tuyến để thêm điểm đón/trả;
   *Người dùng* đổi vai trò, khoá tài khoản.
6. Thử phân quyền: dùng token khách hàng gọi `GET /api/admin/stats` → **403**.

## 8. API chính

| Method | Đường dẫn | Quyền |
|---|---|---|
| POST | `/api/auth/register`, `/api/auth/login` | Công khai |
| GET | `/api/auth/me` | Đã đăng nhập |
| GET | `/api/trips/locations`, `/api/trips/search?from=&to=&date=`, `/api/trips/:id` | Công khai |
| POST | `/api/bookings` · GET `/api/bookings/my` · POST `/api/bookings/:id/cancel` | Khách hàng |
| GET | `/api/bookings/:id` | Chủ vé, nhân viên, admin |
| POST | `/api/payments/vnpay/create` | Khách hàng |
| GET | `/api/payments/vnpay/return`, `/api/payments/vnpay/ipn` | VNPAY gọi (kiểm tra chữ ký) |
| GET/POST | `/api/staff/tickets/:code`, `/api/staff/tickets/:code/check-in`, `/api/staff/trips`, `/api/staff/trips/:id/passengers` | Nhân viên, admin |
| GET/POST/PATCH | `/api/admin/stats`, `/routes`, `/routes/:id/stops`, `/stops/:id`, `/coaches`, `/trips`, `/trips/:id/cancel`, `/bookings`, `/users` | Admin |

## 9. Cơ sở dữ liệu

`Users` (vai trò) · `CoachRoutes` (tuyến liên tỉnh) · `RouteStops` (điểm đón/trả) · `Coaches` (xe khách + kiểu sơ đồ) ·
`Trips` (chuyến) · `Bookings` (đơn/vé, gồm điểm đón/trả) · `BookingSeats` (giường/ghế đang giữ hoặc đã bán) · `Payments` (giao dịch VNPAY: TxnRef, ResponseCode, TransactionNo...).
Chi tiết trong `backend/database/schema.sql`.

## 10. Ghi chú

- **IPN** chỉ hoạt động khi backend có URL public (ví dụ dùng ngrok). Khi demo ở máy cá nhân, kết quả được
  ghi nhận qua Return URL; cả hai đường dùng chung một hàm xử lý và không cập nhật trùng.
- Đơn chưa thanh toán tự hết hạn sau `BOOKING_HOLD_MINUTES` phút (mặc định 15) và trả ghế lại.
  Link VNPAY hết hạn cùng lúc.
- App dùng thư viện `vnpay_payment_flutter` để diễn giải mã kết quả (`VNPayResponseCode`) khi thanh toán
  thất bại. Việc ký và kiểm tra chữ ký đặt ở backend để Hash Secret không nằm trong file APK.
- Đổi `.env` thì phải khởi động lại backend.


## Thông báo đẩy (bản cập nhật Firebase chính / OneSignal dự phòng)

Firebase xử lý chính cho tất cả thông báo, bao gồm thanh toán thành công của khách, thông báo cho nhân viên, huỷ chuyến và Administrator gửi tin. OneSignal chỉ gửi dự phòng cho tài khoản không có token FCM hoặc tất cả lượt gửi FCM thất bại. Cả hai dùng cùng channel thông báo Android. Xem hướng dẫn thử dự phòng trong HUONG_DAN_CHAY.md mục 11.

### Soát vé đã sửa
Nhân viên tra mã trên vé điện tử, xác nhận khách lên xe và thấy kết quả ngay. Không ghi trùng khi bấm lại, không soát vé chưa thanh toán hoặc chuyến đã hủy. Hướng dẫn chi tiết ở mục 12 của HUONG_DAN_CHAY.md.
