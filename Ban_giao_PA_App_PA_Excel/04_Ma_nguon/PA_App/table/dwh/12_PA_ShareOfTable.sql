/* =====================================================================
   Raw Data Share of Table
   Store gốc       : PR_RawdataShareOfTable
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_SHARE_OF_TABLE_FS  ->  DWH.PA_SHARE_OF_TABLE_F
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp theo kỳ (STG chỉ chứa dữ liệu của lần chạy), đồng bộ sang DWH theo khóa CreateDate, PACode, OutletCode, WorkingShiftCode, BranchCode, CreateTime;
                     xóa mềm bằng IsDeleted/DeletedAt, giới hạn trong phạm vi CreateDate có trong STG.
   Kiểu chuỗi      : theo kiểu khai báo trong @Result của câu truy vấn nguồn để không lỗi cắt chuỗi khi copy;
                     cột khóa chuỗi giữ NVARCHAR(50) (khóa CLUSTERED INDEX tối đa 900 byte).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_SHARE_OF_TABLE_FS') IS NOT NULL
    DROP TABLE STG.PA_SHARE_OF_TABLE_FS;
GO
CREATE TABLE STG.PA_SHARE_OF_TABLE_FS
(
    SalesRegionCode         NVARCHAR(100)   NULL,      -- [Sales Region Code]
    SalesRegionName         NVARCHAR(500)   NULL,      -- [Sales Region Name]
    SalesAreaCode           NVARCHAR(100)   NULL,      -- [Sales Area Code]
    SalesAreaName           NVARCHAR(500)   NULL,      -- [Sales Area Name]
    BranchCode              NVARCHAR(50)    NULL,      -- [Branch Code]
    BranchName              NVARCHAR(500)   NULL,      -- [Branch Name]
    ProvinceCode            NVARCHAR(MAX)   NULL,      -- [Province Code]
    ProvinceName            NVARCHAR(MAX)   NULL,      -- [Province Name]
    DistrictCode            NVARCHAR(100)   NULL,      -- [District Code]
    DistrictName            NVARCHAR(500)   NULL,      -- [District Name]
    PASCode                 NVARCHAR(100)   NULL,      -- [PAS Code]
    PASName                 NVARCHAR(500)   NULL,      -- [PAS Name]
    PALCode                 NVARCHAR(100)   NULL,      -- [PAL Code]
    PALName                 NVARCHAR(500)   NULL,      -- [PAL Name]
    PACode                  NVARCHAR(50)    NULL,      -- [PA Code]
    PAName                  NVARCHAR(500)   NULL,      -- [PA Name]
    PAType                  NVARCHAR(500)   NULL,      -- [PA Type]
    OutletCode              NVARCHAR(50)    NULL,      -- [Outlet Code]
    OutletName              NVARCHAR(500)   NULL,      -- [Outlet Name]
    ChannelCode             NVARCHAR(100)   NULL,      -- [Channel Code]
    ChannelName             NVARCHAR(500)   NULL,      -- [Channel Name]
    SubSegmentCode          NVARCHAR(100)   NULL,      -- [SubSegment Code]
    SubSegmentName          NVARCHAR(500)   NULL,      -- [SubSegment Name]
    TableConvert            FLOAT           NULL,      -- [Table Convert]
    SaigonBeer              FLOAT           NULL,      -- [Saigon Beer]
    Competitors             FLOAT           NULL,      -- [Competitors]
    SoftDrink               FLOAT           NULL,      -- [Soft Drink]
    SharedTable             FLOAT           NULL,      -- [Shared Table]
    Others                  FLOAT           NULL,      -- [Others]
    TotalOfTable            FLOAT           NULL,      -- [Total of Table]
    ShareOfTable            DECIMAL(18, 2)  NULL,      -- [Share of Table] (đơn vị %, không có ký tự %)
    PctConversion           DECIMAL(18, 2)  NULL,      -- [% Convertion] (đơn vị %)
    TotalBeerTable          FLOAT           NULL,      -- [Total Beer Table]
    PctBSGShareOfBeerTable  DECIMAL(18, 2)  NULL,      -- [% BSG Share of Beer table] (đơn vị %)
    CreateDate              DATE            NULL,      -- [Create Date]
    WorkingShiftCode        NVARCHAR(50)    NULL,      -- [Working Shift Code]
    StartTime               TIME(0)         NULL,      -- [Start Time]
    EndTime                 TIME(0)         NULL,      -- [End Time]
    CreateTime              TIME(0)         NULL,      -- [Create Time]
    CheckinTime             TIME(0)         NULL,      -- [Check-in Time]
    CheckinNote             NVARCHAR(MAX)   NULL,      -- [Check-in Note]
    CheckoutTime            TIME(0)         NULL,      -- [Check-out Time]
    CheckoutNote            NVARCHAR(MAX)   NULL       -- [Check-out Note]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_SHARE_OF_TABLE_F') IS NOT NULL
    DROP TABLE DWH.PA_SHARE_OF_TABLE_F;
GO
CREATE TABLE DWH.PA_SHARE_OF_TABLE_F
(
    SalesRegionCode         NVARCHAR(100)   NULL,      -- [Sales Region Code]
    SalesRegionName         NVARCHAR(500)   NULL,      -- [Sales Region Name]
    SalesAreaCode           NVARCHAR(100)   NULL,      -- [Sales Area Code]
    SalesAreaName           NVARCHAR(500)   NULL,      -- [Sales Area Name]
    BranchCode              NVARCHAR(50)    NOT NULL,  -- [Branch Code]
    BranchName              NVARCHAR(500)   NULL,      -- [Branch Name]
    ProvinceCode            NVARCHAR(MAX)   NULL,      -- [Province Code]
    ProvinceName            NVARCHAR(MAX)   NULL,      -- [Province Name]
    DistrictCode            NVARCHAR(100)   NULL,      -- [District Code]
    DistrictName            NVARCHAR(500)   NULL,      -- [District Name]
    PASCode                 NVARCHAR(100)   NULL,      -- [PAS Code]
    PASName                 NVARCHAR(500)   NULL,      -- [PAS Name]
    PALCode                 NVARCHAR(100)   NULL,      -- [PAL Code]
    PALName                 NVARCHAR(500)   NULL,      -- [PAL Name]
    PACode                  NVARCHAR(50)    NOT NULL,  -- [PA Code]
    PAName                  NVARCHAR(500)   NULL,      -- [PA Name]
    PAType                  NVARCHAR(500)   NULL,      -- [PA Type]
    OutletCode              NVARCHAR(50)    NOT NULL,  -- [Outlet Code]
    OutletName              NVARCHAR(500)   NULL,      -- [Outlet Name]
    ChannelCode             NVARCHAR(100)   NULL,      -- [Channel Code]
    ChannelName             NVARCHAR(500)   NULL,      -- [Channel Name]
    SubSegmentCode          NVARCHAR(100)   NULL,      -- [SubSegment Code]
    SubSegmentName          NVARCHAR(500)   NULL,      -- [SubSegment Name]
    TableConvert            FLOAT           NULL,      -- [Table Convert]
    SaigonBeer              FLOAT           NULL,      -- [Saigon Beer]
    Competitors             FLOAT           NULL,      -- [Competitors]
    SoftDrink               FLOAT           NULL,      -- [Soft Drink]
    SharedTable             FLOAT           NULL,      -- [Shared Table]
    Others                  FLOAT           NULL,      -- [Others]
    TotalOfTable            FLOAT           NULL,      -- [Total of Table]
    ShareOfTable            DECIMAL(18, 2)  NULL,      -- [Share of Table] (đơn vị %, không có ký tự %)
    PctConversion           DECIMAL(18, 2)  NULL,      -- [% Convertion] (đơn vị %)
    TotalBeerTable          FLOAT           NULL,      -- [Total Beer Table]
    PctBSGShareOfBeerTable  DECIMAL(18, 2)  NULL,      -- [% BSG Share of Beer table] (đơn vị %)
    CreateDate              DATE            NOT NULL,  -- [Create Date]
    WorkingShiftCode        NVARCHAR(50)    NOT NULL,  -- [Working Shift Code]
    StartTime               TIME(0)         NULL,      -- [Start Time]
    EndTime                 TIME(0)         NULL,      -- [End Time]
    CreateTime              TIME(0)         NOT NULL,  -- [Create Time]
    CheckinTime             TIME(0)         NULL,      -- [Check-in Time]
    CheckinNote             NVARCHAR(MAX)   NULL,      -- [Check-in Note]
    CheckoutTime            TIME(0)         NULL,      -- [Check-out Time]
    CheckoutNote            NVARCHAR(MAX)   NULL,      -- [Check-out Note]
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (CreateDate, PACode, OutletCode, WorkingShiftCode, BranchCode, CreateTime) );
GO
