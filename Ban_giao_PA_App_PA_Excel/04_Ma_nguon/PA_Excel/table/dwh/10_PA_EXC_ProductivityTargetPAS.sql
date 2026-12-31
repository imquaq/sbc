/* =====================================================================
   Target Productivity theo tháng của từng PAS
   Nguồn           : file Excel "01. MASTER DATA\Target FC - Productivity.xlsx", sheet "Target Productivity (PAS)", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS  ->  DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa TargetYear, TargetMonth, PASCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS;
GO
CREATE TABLE STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS
(
    TargetYear              NVARCHAR(100)   NULL,      -- [Năm]
    TargetMonth             NVARCHAR(100)   NULL,      -- [Tháng]
    TCCode                  NVARCHAR(50)    NULL,      -- [TC]
    PASCode                 NVARCHAR(50)    NULL,      -- [PAS Code] (có mã chữ, vd TN_PAS_VACANT)
    PASName                 NVARCHAR(200)   NULL,      -- [PAS]
    Target                  NVARCHAR(100)   NULL       -- [Target]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F;
GO
CREATE TABLE DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F
(
    TargetYear              INT             NOT NULL,  -- [Năm]
    TargetMonth             INT             NOT NULL,  -- [Tháng]
    TCCode                  NVARCHAR(50)    NULL,      -- [TC]
    PASCode                 NVARCHAR(50)    NOT NULL,  -- [PAS Code] (có mã chữ, vd TN_PAS_VACANT)
    PASName                 NVARCHAR(200)   NULL,      -- [PAS]
    Target                  DECIMAL(18, 4)  NULL,      -- [Target]
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (TargetYear, TargetMonth, PASCode) );
GO