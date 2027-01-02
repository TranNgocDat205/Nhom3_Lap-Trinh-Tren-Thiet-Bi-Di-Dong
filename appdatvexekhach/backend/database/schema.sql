/* =====================================================================
   CSDL hệ thống đặt vé XE KHÁCH - SQL Server 2016 trở lên
   Chạy tự động bằng:  npm run db:init
   Hoặc mở bằng SSMS: tạo database XeKhachDB rồi chạy file này.
   Mọi thời gian lưu theo UTC (SYSUTCDATETIME), app tự đổi sang giờ Việt Nam.
   ===================================================================== */

/* -------- Người dùng + phân quyền -------- */
IF OBJECT_ID(N'dbo.Users', N'U') IS NULL
CREATE TABLE dbo.Users (
    Id            INT IDENTITY(1,1) CONSTRAINT PK_Users PRIMARY KEY,
    FullName      NVARCHAR(100) NOT NULL,
    Email         NVARCHAR(150) NOT NULL CONSTRAINT UQ_Users_Email UNIQUE,
    Phone         NVARCHAR(20)  NULL,
    PasswordHash  NVARCHAR(200) NOT NULL,
    Role          NVARCHAR(20)  NOT NULL CONSTRAINT DF_Users_Role DEFAULT N'CUSTOMER'
                  CONSTRAINT CK_Users_Role CHECK (Role IN (N'ADMIN', N'STAFF', N'CUSTOMER')),
    IsActive      BIT NOT NULL CONSTRAINT DF_Users_IsActive DEFAULT 1,
    CreatedAt     DATETIME2(0) NOT NULL CONSTRAINT DF_Users_CreatedAt DEFAULT SYSUTCDATETIME()
);
GO

/* -------- Tuyến xe khách (liên tỉnh) -------- */
IF OBJECT_ID(N'dbo.CoachRoutes', N'U') IS NULL
CREATE TABLE dbo.CoachRoutes (
    Id               INT IDENTITY(1,1) CONSTRAINT PK_CoachRoutes PRIMARY KEY,
    Origin           NVARCHAR(100) NOT NULL,      -- tỉnh/thành đi
    Destination      NVARCHAR(100) NOT NULL,      -- tỉnh/thành đến
    DistanceKm       INT NULL,
    DurationMinutes  INT NULL,
    IsActive         BIT NOT NULL CONSTRAINT DF_CoachRoutes_IsActive DEFAULT 1,
    CreatedAt        DATETIME2(0) NOT NULL CONSTRAINT DF_CoachRoutes_CreatedAt DEFAULT SYSUTCDATETIME(),
    CONSTRAINT CK_CoachRoutes_Diff CHECK (Origin <> Destination)
);
GO

/* -------- Điểm đón / điểm trả của tuyến --------
   MinutesFromDeparture: số phút tính từ giờ xe xuất bến, để báo giờ đón/trả dự kiến. */
IF OBJECT_ID(N'dbo.RouteStops', N'U') IS NULL
CREATE TABLE dbo.RouteStops (
    Id                    INT IDENTITY(1,1) CONSTRAINT PK_RouteStops PRIMARY KEY,
    RouteId               INT NOT NULL CONSTRAINT FK_RouteStops_Route REFERENCES dbo.CoachRoutes(Id),
    StopType              NVARCHAR(10) NOT NULL
                          CONSTRAINT CK_RouteStops_Type CHECK (StopType IN (N'PICKUP', N'DROPOFF')),
    Name                  NVARCHAR(150) NOT NULL,   -- ví dụ: Bến xe Mỹ Đình
    Address               NVARCHAR(255) NULL,
    MinutesFromDeparture  INT NOT NULL CONSTRAINT DF_RouteStops_Minutes DEFAULT 0,
    SortOrder             INT NOT NULL CONSTRAINT DF_RouteStops_Sort DEFAULT 0,
    IsActive              BIT NOT NULL CONSTRAINT DF_RouteStops_IsActive DEFAULT 1
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_RouteStops_Route')
CREATE INDEX IX_RouteStops_Route ON dbo.RouteStops (RouteId, StopType, SortOrder);
GO

/* -------- Xe khách --------
   SeatLayout quyết định sơ đồ chỗ:
     SLEEPER   : giường nằm 2 tầng, mỗi tầng 3 dãy (A = tầng dưới, B = tầng trên)
     LIMOUSINE : ghế ngả 1 tầng, mỗi hàng 2 ghế + lối đi + 1 ghế
     SEATER    : ghế ngồi 1 tầng, mỗi hàng 2 ghế + lối đi + 2 ghế */
IF OBJECT_ID(N'dbo.Coaches', N'U') IS NULL
CREATE TABLE dbo.Coaches (
    Id           INT IDENTITY(1,1) CONSTRAINT PK_Coaches PRIMARY KEY,
    PlateNumber  NVARCHAR(20) NOT NULL CONSTRAINT UQ_Coaches_Plate UNIQUE,
    CoachType    NVARCHAR(50) NOT NULL,             -- tên hiển thị: Giường nằm 34 chỗ...
    SeatLayout   NVARCHAR(20) NOT NULL CONSTRAINT DF_Coaches_Layout DEFAULT N'SLEEPER'
                 CONSTRAINT CK_Coaches_Layout CHECK (SeatLayout IN (N'SLEEPER', N'LIMOUSINE', N'SEATER')),
    TotalSeats   INT NOT NULL CONSTRAINT CK_Coaches_Seats CHECK (TotalSeats BETWEEN 1 AND 60),
    IsActive     BIT NOT NULL CONSTRAINT DF_Coaches_IsActive DEFAULT 1,
    CONSTRAINT CK_Coaches_SleeperEven CHECK (SeatLayout <> N'SLEEPER' OR TotalSeats % 2 = 0)
);
GO

/* -------- Chuyến xe -------- */
IF OBJECT_ID(N'dbo.Trips', N'U') IS NULL
CREATE TABLE dbo.Trips (
    Id             INT IDENTITY(1,1) CONSTRAINT PK_Trips PRIMARY KEY,
    RouteId        INT NOT NULL CONSTRAINT FK_Trips_Route REFERENCES dbo.CoachRoutes(Id),
    CoachId        INT NOT NULL CONSTRAINT FK_Trips_Coach REFERENCES dbo.Coaches(Id),
    DepartureTime  DATETIME2(0) NOT NULL,             -- UTC, giờ xe xuất bến
    Price          DECIMAL(12,0) NOT NULL CONSTRAINT CK_Trips_Price CHECK (Price > 0),
    Status         NVARCHAR(20) NOT NULL CONSTRAINT DF_Trips_Status DEFAULT N'SCHEDULED'
                   CONSTRAINT CK_Trips_Status CHECK (Status IN (N'SCHEDULED', N'CANCELLED', N'COMPLETED')),
    CreatedAt      DATETIME2(0) NOT NULL CONSTRAINT DF_Trips_CreatedAt DEFAULT SYSUTCDATETIME()
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Trips_Route_Departure')
CREATE INDEX IX_Trips_Route_Departure ON dbo.Trips (RouteId, DepartureTime);
GO

/* -------- Đơn đặt vé (vé) -------- */
IF OBJECT_ID(N'dbo.Bookings', N'U') IS NULL
CREATE TABLE dbo.Bookings (
    Id              INT IDENTITY(1,1) CONSTRAINT PK_Bookings PRIMARY KEY,
    Code            NVARCHAR(20)  NOT NULL CONSTRAINT UQ_Bookings_Code UNIQUE,   -- mã vé, ví dụ XK7K2QMA
    UserId          INT NOT NULL CONSTRAINT FK_Bookings_User REFERENCES dbo.Users(Id),
    TripId          INT NOT NULL CONSTRAINT FK_Bookings_Trip REFERENCES dbo.Trips(Id),
    PickupStopId    INT NOT NULL CONSTRAINT FK_Bookings_Pickup REFERENCES dbo.RouteStops(Id),
    DropoffStopId   INT NOT NULL CONSTRAINT FK_Bookings_Dropoff REFERENCES dbo.RouteStops(Id),
    PassengerName   NVARCHAR(100) NOT NULL,
    PassengerPhone  NVARCHAR(20)  NOT NULL,
    SeatCodes       NVARCHAR(200) NOT NULL,      -- "A3,B3" (lưu lại cả khi đơn hết hạn)
    SeatCount       INT NOT NULL,
    TotalAmount     DECIMAL(12,0) NOT NULL,
    Status          NVARCHAR(20) NOT NULL CONSTRAINT DF_Bookings_Status DEFAULT N'PENDING'
                    CONSTRAINT CK_Bookings_Status CHECK (Status IN (N'PENDING', N'PAID', N'CANCELLED', N'EXPIRED')),
    ExpiresAt       DATETIME2(0) NOT NULL,       -- hết hạn giữ chỗ nếu chưa thanh toán
    PaidAt          DATETIME2(0) NULL,
    CheckedInAt     DATETIME2(0) NULL,           -- nhân viên soát vé
    CheckedInBy     INT NULL CONSTRAINT FK_Bookings_CheckedInBy REFERENCES dbo.Users(Id),
    CreatedAt       DATETIME2(0) NOT NULL CONSTRAINT DF_Bookings_CreatedAt DEFAULT SYSUTCDATETIME()
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Bookings_User')
CREATE INDEX IX_Bookings_User ON dbo.Bookings (UserId, CreatedAt DESC);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name = N'IX_Bookings_Status_Expires')
CREATE INDEX IX_Bookings_Status_Expires ON dbo.Bookings (Status, ExpiresAt);
GO

/* -------- Migration tương thích các DB cũ chưa có cột soát vé -------- */
IF COL_LENGTH(N'dbo.Bookings', N'CheckedInAt') IS NULL
    ALTER TABLE dbo.Bookings ADD CheckedInAt DATETIME2(0) NULL;
GO
IF COL_LENGTH(N'dbo.Bookings', N'CheckedInBy') IS NULL
    ALTER TABLE dbo.Bookings ADD CheckedInBy INT NULL
        CONSTRAINT FK_Bookings_CheckedInBy REFERENCES dbo.Users(Id);
GO

/* -------- Chỗ đang được giữ / đã bán --------
   UNIQUE (TripId, SeatCode) chặn 2 người đặt trùng một giường/ghế, kể cả khi bấm cùng lúc. */
IF OBJECT_ID(N'dbo.BookingSeats', N'U') IS NULL
CREATE TABLE dbo.BookingSeats (
    Id          INT IDENTITY(1,1) CONSTRAINT PK_BookingSeats PRIMARY KEY,
    BookingId   INT NOT NULL CONSTRAINT FK_BookingSeats_Booking REFERENCES dbo.Bookings(Id) ON DELETE CASCADE,
    TripId      INT NOT NULL CONSTRAINT FK_BookingSeats_Trip REFERENCES dbo.Trips(Id),
    SeatCode    NVARCHAR(5) NOT NULL,              -- A1..A17 (tầng dưới), B1..B17 (tầng trên)
    CONSTRAINT UQ_BookingSeats_TripSeat UNIQUE (TripId, SeatCode)
);
GO

/* -------- Giao dịch thanh toán VNPAY -------- */
IF OBJECT_ID(N'dbo.Payments', N'U') IS NULL
CREATE TABLE dbo.Payments (
    Id                 INT IDENTITY(1,1) CONSTRAINT PK_Payments PRIMARY KEY,
    BookingId          INT NOT NULL CONSTRAINT FK_Payments_Booking REFERENCES dbo.Bookings(Id),
    TxnRef             NVARCHAR(50) NOT NULL CONSTRAINT UQ_Payments_TxnRef UNIQUE,  -- vnp_TxnRef
    Amount             DECIMAL(12,0) NOT NULL,
    Status             NVARCHAR(20) NOT NULL CONSTRAINT DF_Payments_Status DEFAULT N'PENDING'
                       CONSTRAINT CK_Payments_Status CHECK (Status IN (N'PENDING', N'SUCCESS', N'FAILED')),
    ResponseCode       NVARCHAR(10) NULL,   -- vnp_ResponseCode
    TransactionStatus  NVARCHAR(10) NULL,   -- vnp_TransactionStatus
    TransactionNo      NVARCHAR(50) NULL,   -- vnp_TransactionNo (mã GD tại VNPAY)
    BankCode           NVARCHAR(20) NULL,   -- vnp_BankCode
    PayDate            NVARCHAR(20) NULL,   -- vnp_PayDate (yyyyMMddHHmmss, giờ VN)
    Source             NVARCHAR(10) NULL,   -- RETURN | IPN: kết quả đến từ kênh nào trước
    CreatedAt          DATETIME2(0) NOT NULL CONSTRAINT DF_Payments_CreatedAt DEFAULT SYSUTCDATETIME(),
    UpdatedAt          DATETIME2(0) NOT NULL CONSTRAINT DF_Payments_UpdatedAt DEFAULT SYSUTCDATETIME()
);
GO

/* -------- Migration hợp nhất: đối soát giao dịch, FCM và OneSignal --------
   Có thể chạy lại trên database cũ; không DROP bảng, không xóa vé hoặc người dùng. */
IF COL_LENGTH(N'dbo.Payments', N'RefundReason') IS NULL
    ALTER TABLE dbo.Payments ADD RefundReason NVARCHAR(40) NULL;
GO
IF OBJECT_ID(N'dbo.DeviceTokens', N'U') IS NULL
CREATE TABLE dbo.DeviceTokens (
    Id INT IDENTITY(1,1) CONSTRAINT PK_DeviceTokens PRIMARY KEY,
    UserId INT NOT NULL CONSTRAINT FK_DeviceTokens_User REFERENCES dbo.Users(Id) ON DELETE CASCADE,
    Token NVARCHAR(300) COLLATE Latin1_General_100_BIN2 NOT NULL CONSTRAINT UQ_DeviceTokens_Token UNIQUE,
    Platform NVARCHAR(20) NOT NULL,
    UpdatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_DeviceTokens_UpdatedAt DEFAULT SYSUTCDATETIME()
);
GO
IF NOT EXISTS (SELECT 1 FROM sys.indexes WHERE name=N'IX_DeviceTokens_User' AND object_id=OBJECT_ID(N'dbo.DeviceTokens'))
    CREATE INDEX IX_DeviceTokens_User ON dbo.DeviceTokens(UserId);
GO
IF OBJECT_ID(N'dbo.NotificationLogs', N'U') IS NULL
CREATE TABLE dbo.NotificationLogs (
    Id INT IDENTITY(1,1) CONSTRAINT PK_NotificationLogs PRIMARY KEY,
    Channel NVARCHAR(20) NOT NULL,
    Audience NVARCHAR(100) NOT NULL,
    Title NVARCHAR(150) NOT NULL,
    Body NVARCHAR(1000) NOT NULL,
    Recipients INT NOT NULL,
    SentCount INT NOT NULL,
    FailedCount INT NOT NULL,
    ProviderId NVARCHAR(100) NULL,
    Error NVARCHAR(1000) NULL,
    CreatedBy INT NULL CONSTRAINT FK_NotificationLogs_User REFERENCES dbo.Users(Id),
    CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_NotificationLogs_CreatedAt DEFAULT SYSUTCDATETIME()
);
GO

/* -------- Hộp thông báo realtime dành riêng từng nhân viên --------
   Migration không xoá dữ liệu; lưu các vé thanh toán từ phiên bản này trở đi. */
IF OBJECT_ID(N'dbo.StaffBookingNotices', N'U') IS NULL
CREATE TABLE dbo.StaffBookingNotices (
    StaffUserId INT NOT NULL CONSTRAINT FK_StaffBookingNotices_User REFERENCES dbo.Users(Id),
    BookingId INT NOT NULL CONSTRAINT FK_StaffBookingNotices_Booking REFERENCES dbo.Bookings(Id),
    CreatedAt DATETIME2(0) NOT NULL CONSTRAINT DF_StaffBookingNotices_CreatedAt DEFAULT SYSUTCDATETIME(),
    ReadAt DATETIME2(0) NULL,
    CONSTRAINT PK_StaffBookingNotices PRIMARY KEY (StaffUserId, BookingId)
);
GO
