/* =====================================================================
   Raw Data Chỉ tiêu của PA
   Store gốc       : PR_RawdataKPITarget
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_KPI_TARGET_FS  ->  DWH.PA_KPI_TARGET_F
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp theo kỳ (STG chỉ chứa dữ liệu của lần chạy), đồng bộ sang DWH theo khóa Cycle, PACode, PALCode, PASCode, TCCode, OutletCode, SKUCode, PAType
                     (PAType có thể NULL: cùng PA có thể có 2 dòng PAType NULL / có giá trị, mỗi dòng 1 phần chỉ tiêu);
                     xóa mềm bằng IsDeleted/DeletedAt, giới hạn trong phạm vi Cycle có trong STG.
   Kiểu chuỗi      : theo kiểu khai báo trong @Result của câu truy vấn nguồn để không lỗi cắt chuỗi khi copy;
                     cột khóa chuỗi NVARCHAR(100) như store; CLUSTERED INDEX chỉ gồm Cycle, PACode, OutletCode, SKUCode
                     để không vượt 900 byte (khóa merge vẫn đủ 8 cột, merge tự kiểm tra trùng).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_KPI_TARGET_FS') IS NOT NULL
    DROP TABLE STG.PA_KPI_TARGET_FS;
GO
CREATE TABLE STG.PA_KPI_TARGET_FS
(
    Cycle             CHAR(6)        NULL,      -- [Cycle] (yyyyMM, khóa nạp)
    CycleNbr          VARCHAR(50)    NULL,      -- [Cycle Nbr]
    ReportMonth       VARCHAR(100)   NULL,      -- [Tháng] (dạng MMM-yy)
    TCCode            NVARCHAR(100)  NULL,      -- [TC Code]
    TCName            NVARCHAR(500)  NULL,      -- [TC Name]
    SalesRegionCode   NVARCHAR(100)  NULL,      -- [Sales Region Code]
    SalesRegion       NVARCHAR(500)  NULL,      -- [Sales Region]
    SalesAreaCode     NVARCHAR(100)  NULL,      -- [Sales Area Code]
    SalesArea         NVARCHAR(500)  NULL,      -- [Sales Area]
    ProvinceCode      NVARCHAR(100)  NULL,      -- [Province Code]
    Province          NVARCHAR(500)  NULL,      -- [Tỉnh/TP]
    DistrictCode      NVARCHAR(100)  NULL,      -- [District Code]
    District          NVARCHAR(500)  NULL,      -- [Quận/Huyện]
    PACode            NVARCHAR(100)  NULL,      -- [PA Code]
    PAName            NVARCHAR(500)  NULL,      -- [PA Name]
    PAType            NVARCHAR(500)  NULL,      -- [PA Type]
    PALCode           NVARCHAR(100)  NULL,      -- [PAL Code]
    PALName           NVARCHAR(500)  NULL,      -- [PAL Name]
    PASCode           NVARCHAR(100)  NULL,      -- [PAS Code]
    PASName           NVARCHAR(500)  NULL,      -- [PAS Name]
    OutletCode        NVARCHAR(100)  NULL,      -- [Outlet Code]
    OutletName        NVARCHAR(500)  NULL,      -- [Outlet Name]
    DMSCode           NVARCHAR(100)  NULL,      -- [DMS Code]
    SubCatCode        NVARCHAR(100)  NULL,      -- [Sub Cat Code]
    SubCatName        NVARCHAR(500)  NULL,      -- [Sub Cat Name]
    BrandCode         NVARCHAR(100)  NULL,      -- [Brand Code]
    BrandName         NVARCHAR(500)  NULL,      -- [Brand Name]
    SKUCode           NVARCHAR(100)  NULL,      -- [SKU Code]
    SKUName           NVARCHAR(500)  NULL,      -- [SKU Name]
    Unit              NVARCHAR(100)  NULL,      -- [Đơn Vị]
    [Target]          FLOAT          NULL,      -- [Chỉ Tiêu]
    ConversionFactor  FLOAT          NULL,      -- [Hệ số quy đổi]
    ReportTarget      FLOAT          NULL       -- [Chỉ tiêu báo cáo]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_KPI_TARGET_F') IS NOT NULL
    DROP TABLE DWH.PA_KPI_TARGET_F;
GO
CREATE TABLE DWH.PA_KPI_TARGET_F
(
    Cycle             CHAR(6)        NOT NULL,  -- [Cycle] (yyyyMM, khóa nạp)
    CycleNbr          VARCHAR(50)    NULL,      -- [Cycle Nbr]
    ReportMonth       VARCHAR(100)   NULL,      -- [Tháng] (dạng MMM-yy)
    TCCode            NVARCHAR(100)  NOT NULL,  -- [TC Code]
    TCName            NVARCHAR(500)  NULL,      -- [TC Name]
    SalesRegionCode   NVARCHAR(100)  NULL,      -- [Sales Region Code]
    SalesRegion       NVARCHAR(500)  NULL,      -- [Sales Region]
    SalesAreaCode     NVARCHAR(100)  NULL,      -- [Sales Area Code]
    SalesArea         NVARCHAR(500)  NULL,      -- [Sales Area]
    ProvinceCode      NVARCHAR(100)  NULL,      -- [Province Code]
    Province          NVARCHAR(500)  NULL,      -- [Tỉnh/TP]
    DistrictCode      NVARCHAR(100)  NULL,      -- [District Code]
    District          NVARCHAR(500)  NULL,      -- [Quận/Huyện]
    PACode            NVARCHAR(100)  NOT NULL,  -- [PA Code]
    PAName            NVARCHAR(500)  NULL,      -- [PA Name]
    PAType            NVARCHAR(500)  NULL,      -- [PA Type]
    PALCode           NVARCHAR(100)  NOT NULL,  -- [PAL Code]
    PALName           NVARCHAR(500)  NULL,      -- [PAL Name]
    PASCode           NVARCHAR(100)  NOT NULL,  -- [PAS Code]
    PASName           NVARCHAR(500)  NULL,      -- [PAS Name]
    OutletCode        NVARCHAR(100)  NOT NULL,  -- [Outlet Code]
    OutletName        NVARCHAR(500)  NULL,      -- [Outlet Name]
    DMSCode           NVARCHAR(100)  NULL,      -- [DMS Code]
    SubCatCode        NVARCHAR(100)  NULL,      -- [Sub Cat Code]
    SubCatName        NVARCHAR(500)  NULL,      -- [Sub Cat Name]
    BrandCode         NVARCHAR(100)  NULL,      -- [Brand Code]
    BrandName         NVARCHAR(500)  NULL,      -- [Brand Name]
    SKUCode           NVARCHAR(100)  NOT NULL,  -- [SKU Code]
    SKUName           NVARCHAR(500)  NULL,      -- [SKU Name]
    Unit              NVARCHAR(100)  NULL,      -- [Đơn Vị]
    [Target]          FLOAT          NULL,      -- [Chỉ Tiêu]
    ConversionFactor  FLOAT          NULL,      -- [Hệ số quy đổi]
    ReportTarget      FLOAT          NULL,      -- [Chỉ tiêu báo cáo]
    IsDeleted         BIT            NOT NULL,
    CreatedAt         DATETIME2(0)   NOT NULL,
    UpdatedAt         DATETIME2(0)   NOT NULL,
    DeletedAt         DATETIME2(0)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (Cycle, PACode, OutletCode, SKUCode) );
GO
