/* =====================================================================
   Raw data Check-in / Check-out PA
   Store gốc       : PR_RawdataPACheckinAndCheckout
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_CHECKIN_CHECKOUT_FS  ->  DWH.PA_CHECKIN_CHECKOUT_F
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp theo kỳ (STG chỉ chứa dữ liệu của lần chạy), đồng bộ sang DWH theo khóa WorkingDay, PACode, Outlet, WorkingShiftCode, BranchCode (BranchCode có thể NULL, so khớp bằng ISNULL);
                     xóa mềm bằng IsDeleted/DeletedAt, giới hạn trong phạm vi WorkingDay có trong STG.
   Kiểu chuỗi      : theo kiểu khai báo trong @Result của câu truy vấn nguồn để không lỗi cắt chuỗi khi copy;
                     cột khóa chuỗi giữ NVARCHAR(50) (khóa CLUSTERED INDEX tối đa 900 byte).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_CHECKIN_CHECKOUT_FS') IS NOT NULL
    DROP TABLE STG.PA_CHECKIN_CHECKOUT_FS;
GO
CREATE TABLE STG.PA_CHECKIN_CHECKOUT_FS
(
    BranchCode         NVARCHAR(50)    NULL,      -- [Branch Code]
    BranchName         NVARCHAR(500)   NULL,      -- [Branch Name]
    SalesRegion        NVARCHAR(500)   NULL,      -- [Sales Region]
    SalesArea          NVARCHAR(500)   NULL,      -- [Sales Area]
    Province           NVARCHAR(MAX)   NULL,      -- [Tỉnh/TP]
    Ward               NVARCHAR(MAX)   NULL,      -- [Phường/Xã]
    Outlet             NVARCHAR(50)    NULL,      -- [Outlet]
    OutletName         NVARCHAR(500)   NULL,      -- [Outlet Name]
    PACode             NVARCHAR(50)    NULL,      -- [PA Code]
    PAName             NVARCHAR(500)   NULL,      -- [PA Name]
    PAType             NVARCHAR(500)   NULL,      -- [PA Type]
    PALCode            NVARCHAR(100)   NULL,      -- [PAL Code]
    PALName            NVARCHAR(500)   NULL,      -- [PAL Name]
    PASCode            NVARCHAR(100)   NULL,      -- [PAS Code]
    PASName            NVARCHAR(500)   NULL,      -- [PAS Name]
    WorkingDay         DATE            NULL,      -- [Working Day]
    WorkingShiftCode   NVARCHAR(50)    NULL,      -- [Working Shift Code]
    StartTime          TIME(0)         NULL,      -- [Start Time]
    EndTime            TIME(0)         NULL,      -- [End Time]
    PAAbsent           NVARCHAR(500)   NULL,      -- [PA Absent]
    OutletOperation    VARCHAR(20)     NULL,      -- [Outlet Operation] (Open / Closed)
    CheckinTime        TIME(0)         NULL,      -- [Checkin Time]
    CheckoutTime       TIME(0)         NULL,      -- [Checkout Time]
    TotalWorkingHours  FLOAT           NULL,      -- [Total Woking Time(hour)]
    CheckinLatitude    DECIMAL(11, 7)  NULL,      -- [Checkin Latitude]
    CheckinLongitude   DECIMAL(11, 7)  NULL,      -- [Checkin Longitude]
    CheckoutLatitude   DECIMAL(11, 7)  NULL,      -- [Checkout Latitude]
    CheckoutLongitude  DECIMAL(11, 7)  NULL,      -- [Checkout Longitude]
    CheckinNote        NVARCHAR(MAX)   NULL,      -- [Ghi Chú Checkin]
    CheckoutNote       NVARCHAR(MAX)   NULL,      -- [Ghi Chú Checkout]
    IsEvent            NVARCHAR(10)    NULL,      -- [isEvent]
    EventCode          NVARCHAR(10)    NULL,      -- [EventCode]
    EventType          NVARCHAR(100)   NULL       -- [Loại KH]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_CHECKIN_CHECKOUT_F') IS NOT NULL
    DROP TABLE DWH.PA_CHECKIN_CHECKOUT_F;
GO
CREATE TABLE DWH.PA_CHECKIN_CHECKOUT_F
(
    BranchCode         NVARCHAR(50)    NULL,      -- [Branch Code]
    BranchName         NVARCHAR(500)   NULL,      -- [Branch Name]
    SalesRegion        NVARCHAR(500)   NULL,      -- [Sales Region]
    SalesArea          NVARCHAR(500)   NULL,      -- [Sales Area]
    Province           NVARCHAR(MAX)   NULL,      -- [Tỉnh/TP]
    Ward               NVARCHAR(MAX)   NULL,      -- [Phường/Xã]
    Outlet             NVARCHAR(50)    NOT NULL,  -- [Outlet]
    OutletName         NVARCHAR(500)   NULL,      -- [Outlet Name]
    PACode             NVARCHAR(50)    NOT NULL,  -- [PA Code]
    PAName             NVARCHAR(500)   NULL,      -- [PA Name]
    PAType             NVARCHAR(500)   NULL,      -- [PA Type]
    PALCode            NVARCHAR(100)   NULL,      -- [PAL Code]
    PALName            NVARCHAR(500)   NULL,      -- [PAL Name]
    PASCode            NVARCHAR(100)   NULL,      -- [PAS Code]
    PASName            NVARCHAR(500)   NULL,      -- [PAS Name]
    WorkingDay         DATE            NOT NULL,  -- [Working Day]
    WorkingShiftCode   NVARCHAR(50)    NOT NULL,  -- [Working Shift Code]
    StartTime          TIME(0)         NULL,      -- [Start Time]
    EndTime            TIME(0)         NULL,      -- [End Time]
    PAAbsent           NVARCHAR(500)   NULL,      -- [PA Absent]
    OutletOperation    VARCHAR(20)     NULL,      -- [Outlet Operation] (Open / Closed)
    CheckinTime        TIME(0)         NULL,      -- [Checkin Time]
    CheckoutTime       TIME(0)         NULL,      -- [Checkout Time]
    TotalWorkingHours  FLOAT           NULL,      -- [Total Woking Time(hour)]
    CheckinLatitude    DECIMAL(11, 7)  NULL,      -- [Checkin Latitude]
    CheckinLongitude   DECIMAL(11, 7)  NULL,      -- [Checkin Longitude]
    CheckoutLatitude   DECIMAL(11, 7)  NULL,      -- [Checkout Latitude]
    CheckoutLongitude  DECIMAL(11, 7)  NULL,      -- [Checkout Longitude]
    CheckinNote        NVARCHAR(MAX)   NULL,      -- [Ghi Chú Checkin]
    CheckoutNote       NVARCHAR(MAX)   NULL,      -- [Ghi Chú Checkout]
    IsEvent            NVARCHAR(10)    NULL,      -- [isEvent]
    EventCode          NVARCHAR(10)    NULL,      -- [EventCode]
    EventType          NVARCHAR(100)   NULL,      -- [Loại KH]
    IsDeleted          BIT             NOT NULL,
    CreatedAt          DATETIME2(0)    NOT NULL,
    UpdatedAt          DATETIME2(0)    NOT NULL,
    DeletedAt          DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (WorkingDay, PACode, Outlet, WorkingShiftCode, BranchCode) );
GO
