/* =====================================================================
   Tồn kho SBC và đối thủ tại điểm bán PA App (Sales ghi nhận trên SFA)
   Nguồn           : file Excel "02. RAW DATA\Tồn kho PA App - SFA.xlsx", sheet "Tồn kho SFA-PA App", dòng tiêu đề A3 (dòng 2 là tiêu đề nhóm)
   Bảng            : STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS  ->  DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa ReportYear, ReportMonth, OutletCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS;
GO
CREATE TABLE STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS
(
    ReportYear              NVARCHAR(100)   NULL,      -- [Năm] (lưu dạng chữ)
    ReportMonth             NVARCHAR(100)   NULL,      -- [Tháng] (lưu dạng chữ, vd "09")
    SalesAreaName           NVARCHAR(100)   NULL,      -- [TC] (tên vùng, vd MIEN TRUNG)
    ProvinceName            NVARCHAR(200)   NULL,      -- [Tỉnh/TP] (tên tỉnh cũ)
    OutletCode              NVARCHAR(50)    NULL,      -- [Mã điểm bán PA App]
    RefOutletCode           NVARCHAR(50)    NULL,      -- [Mã điểm bán DMS/SFA]
    OutletName              NVARCHAR(500)   NULL,      -- [Tên điểm bán]
    PASCode                 NVARCHAR(50)    NULL,      -- [Mã PAS]
    PASName                 NVARCHAR(200)   NULL,      -- [Tên PAS]
    PALCode                 NVARCHAR(50)    NULL,      -- [Mã PAL]
    PALName                 NVARCHAR(200)   NULL,      -- [Tên PAL]
    SBCStock                NVARCHAR(100)   NULL,      -- [Tồn SBC]
    CompetitorStock         NVARCHAR(100)   NULL       -- [Tồn Đối thủ]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F;
GO
CREATE TABLE DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
(
    ReportYear              INT             NOT NULL,  -- [Năm] (lưu dạng chữ)
    ReportMonth             INT             NOT NULL,  -- [Tháng] (lưu dạng chữ, vd "09")
    SalesAreaName           NVARCHAR(100)   NULL,      -- [TC] (tên vùng, vd MIEN TRUNG)
    ProvinceName            NVARCHAR(200)   NULL,      -- [Tỉnh/TP] (tên tỉnh cũ)
    OutletCode              NVARCHAR(50)    NOT NULL,  -- [Mã điểm bán PA App]
    RefOutletCode           NVARCHAR(50)    NULL,      -- [Mã điểm bán DMS/SFA]
    OutletName              NVARCHAR(500)   NULL,      -- [Tên điểm bán]
    PASCode                 NVARCHAR(50)    NULL,      -- [Mã PAS]
    PASName                 NVARCHAR(200)   NULL,      -- [Tên PAS]
    PALCode                 NVARCHAR(50)    NULL,      -- [Mã PAL]
    PALName                 NVARCHAR(200)   NULL,      -- [Tên PAL]
    SBCStock                DECIMAL(18, 4)  NULL,      -- [Tồn SBC]
    CompetitorStock         DECIMAL(18, 4)  NULL,      -- [Tồn Đối thủ]
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (ReportYear, ReportMonth, OutletCode) );
GO