/* =====================================================================
   Cộng thêm giờ check-in / check-out (CICO)
   Nguồn           : file Excel "01. MASTER DATA\Chỉ tiêu - Giải trình - Thêm giờ CICO.xlsx", sheet "Cộng thêm giờ CICO", dòng tiêu đề A1 (tiêu đề có khoảng trắng đầu, cần trim khi map)
   Bảng            : STG.PA_EXC_CICO_EXTRA_HOUR_FS  ->  DWH.PA_EXC_CICO_EXTRA_HOUR_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo ngày, đồng bộ theo khóa PACode, OutletCode, WorkingDay, CheckinTime; xóa mềm trong khoảng ngày có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_CICO_EXTRA_HOUR_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_CICO_EXTRA_HOUR_FS;
GO
CREATE TABLE STG.PA_EXC_CICO_EXTRA_HOUR_FS
(
    BranchCode              NVARCHAR(50)    NULL,      -- [Branch Code]
    BranchName              NVARCHAR(500)   NULL,      -- [Branch Name]
    SalesRegion             NVARCHAR(50)    NULL,      -- [Sales Region]
    SalesArea               NVARCHAR(100)   NULL,      -- [Sales Area]
    ProvinceName            NVARCHAR(200)   NULL,      -- [Tỉnh/TP]
    WardName                NVARCHAR(200)   NULL,      -- [Phường/Xã]
    OutletCode              NVARCHAR(50)    NULL,      -- [Outlet]
    OutletName              NVARCHAR(500)   NULL,      -- [Outlet Name]
    PACode                  NVARCHAR(50)    NULL,      -- [PA Code]
    PAName                  NVARCHAR(200)   NULL,      -- [PA Name]
    PAType                  NVARCHAR(100)   NULL,      -- [PA Type]
    PALCode                 NVARCHAR(50)    NULL,      -- [PAL Code] (có giá trị "Vacancy")
    PALName                 NVARCHAR(200)   NULL,      -- [PAL Name]
    PASCode                 NVARCHAR(50)    NULL,      -- [PAS Code] (có giá trị "Vacancy")
    PASName                 NVARCHAR(200)   NULL,      -- [PAS Name]
    WorkingDay              NVARCHAR(100)   NULL,      -- [Working Day] (Excel lưu số ngày)
    WorkingShiftCode        NVARCHAR(50)    NULL,      -- [Working Shift Code]
    StartTime               NVARCHAR(100)   NULL,      -- [Start Time] (chuỗi hh:mm:ss)
    EndTime                 NVARCHAR(100)   NULL,      -- [End Time] (chuỗi hh:mm:ss)
    PAAbsent                NVARCHAR(100)   NULL,      -- [PA Absent]
    OutletOperation         NVARCHAR(50)    NULL,      -- [Outlet Operation]
    CheckinTime             NVARCHAR(100)   NULL,      -- [Checkin Time] (chuỗi hh:mm:ss)
    CheckoutTime            NVARCHAR(100)   NULL,      -- [Checkout Time] (chuỗi hh:mm:ss)
    TotalWorkingHour        NVARCHAR(100)   NULL,      -- [Total Woking Time(hour)]
    CheckinLatitude         NVARCHAR(100)   NULL,      -- [Checkin Latitude] (lưu dạng chữ)
    CheckinLongitude        NVARCHAR(100)   NULL,      -- [Checkin Longitude] (lưu dạng chữ)
    CheckoutLatitude        NVARCHAR(100)   NULL,      -- [Checkout Latitude] (lưu dạng chữ)
    CheckoutLongitude       NVARCHAR(100)   NULL,      -- [Checkout Longitude] (lưu dạng chữ)
    CheckinNote             NVARCHAR(1000)  NULL,      -- [Ghi Chú Checkin]
    CheckoutNote            NVARCHAR(1000)  NULL,      -- [Ghi Chú Checkout]
    IsEvent                 NVARCHAR(10)    NULL,      -- [isEvent] (Có / trống)
    EventCode               NVARCHAR(10)    NULL,      -- [EventCode] (G / M / E)
    EventType               NVARCHAR(100)   NULL,      -- [Loại KH]
    CombinedNote            NVARCHAR(2000)  NULL,      -- [COMBINE] (công thức gộp 2 cột ghi chú)
    ExtraHour               NVARCHAR(100)   NULL       -- [CỘNG THÊM] (số giờ cộng thêm)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_CICO_EXTRA_HOUR_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_CICO_EXTRA_HOUR_F;
GO
CREATE TABLE DWH.PA_EXC_CICO_EXTRA_HOUR_F
(
    BranchCode              NVARCHAR(50)    NULL,      -- [Branch Code]
    BranchName              NVARCHAR(500)   NULL,      -- [Branch Name]
    SalesRegion             NVARCHAR(50)    NULL,      -- [Sales Region]
    SalesArea               NVARCHAR(100)   NULL,      -- [Sales Area]
    ProvinceName            NVARCHAR(200)   NULL,      -- [Tỉnh/TP]
    WardName                NVARCHAR(200)   NULL,      -- [Phường/Xã]
    OutletCode              NVARCHAR(50)    NOT NULL,  -- [Outlet]
    OutletName              NVARCHAR(500)   NULL,      -- [Outlet Name]
    PACode                  NVARCHAR(50)    NOT NULL,  -- [PA Code]
    PAName                  NVARCHAR(200)   NULL,      -- [PA Name]
    PAType                  NVARCHAR(100)   NULL,      -- [PA Type]
    PALCode                 NVARCHAR(50)    NULL,      -- [PAL Code] (có giá trị "Vacancy")
    PALName                 NVARCHAR(200)   NULL,      -- [PAL Name]
    PASCode                 NVARCHAR(50)    NULL,      -- [PAS Code] (có giá trị "Vacancy")
    PASName                 NVARCHAR(200)   NULL,      -- [PAS Name]
    WorkingDay              DATE            NOT NULL,  -- [Working Day] (Excel lưu số ngày)
    WorkingShiftCode        NVARCHAR(50)    NULL,      -- [Working Shift Code]
    StartTime               TIME(0)         NULL,      -- [Start Time] (chuỗi hh:mm:ss)
    EndTime                 TIME(0)         NULL,      -- [End Time] (chuỗi hh:mm:ss)
    PAAbsent                NVARCHAR(100)   NULL,      -- [PA Absent]
    OutletOperation         NVARCHAR(50)    NULL,      -- [Outlet Operation]
    CheckinTime             TIME(0)         NOT NULL,  -- [Checkin Time] (chuỗi hh:mm:ss)
    CheckoutTime            TIME(0)         NULL,      -- [Checkout Time] (chuỗi hh:mm:ss)
    TotalWorkingHour        DECIMAL(18, 4)  NULL,      -- [Total Woking Time(hour)]
    CheckinLatitude         DECIMAL(11, 7)  NULL,      -- [Checkin Latitude] (lưu dạng chữ)
    CheckinLongitude        DECIMAL(11, 7)  NULL,      -- [Checkin Longitude] (lưu dạng chữ)
    CheckoutLatitude        DECIMAL(11, 7)  NULL,      -- [Checkout Latitude] (lưu dạng chữ)
    CheckoutLongitude       DECIMAL(11, 7)  NULL,      -- [Checkout Longitude] (lưu dạng chữ)
    CheckinNote             NVARCHAR(1000)  NULL,      -- [Ghi Chú Checkin]
    CheckoutNote            NVARCHAR(1000)  NULL,      -- [Ghi Chú Checkout]
    IsEvent                 NVARCHAR(10)    NULL,      -- [isEvent] (Có / trống)
    EventCode               NVARCHAR(10)    NULL,      -- [EventCode] (G / M / E)
    EventType               NVARCHAR(100)   NULL,      -- [Loại KH]
    CombinedNote            NVARCHAR(2000)  NULL,      -- [COMBINE] (công thức gộp 2 cột ghi chú)
    ExtraHour               DECIMAL(18, 4)  NULL,      -- [CỘNG THÊM] (số giờ cộng thêm)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (PACode, OutletCode, WorkingDay, CheckinTime) );
GO