/* =====================================================================
   Target Field Check / Coaching theo tháng của PAS và PAL
   Nguồn           : file Excel "01. MASTER DATA\Target FC - Productivity.xlsx", sheet "Target Field Check", dòng tiêu đề A1 (2 nhóm cột trùng tên Field Check / Coaching / Note: E-G của PAS, J-L của PAL)
   Bảng            : STG.PA_EXC_FIELD_CHECK_TARGET_FS  ->  DWH.PA_EXC_FIELD_CHECK_TARGET_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa MonthDate, PALCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_FIELD_CHECK_TARGET_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_FIELD_CHECK_TARGET_FS;
GO
CREATE TABLE STG.PA_EXC_FIELD_CHECK_TARGET_FS
(
    MonthDate               NVARCHAR(100)   NULL,      -- [Tháng] (ngày đầu tháng; Excel lưu số ngày)
    AreaName                NVARCHAR(100)   NULL,      -- [Area]
    PASCode                 NVARCHAR(50)    NULL,      -- [PA Sup Code] (có giá trị "#N/A" -> NULL)
    PASName                 NVARCHAR(200)   NULL,      -- [PA Sup Name] (có giá trị "#N/A" -> NULL)
    PASFieldCheckTarget     NVARCHAR(100)   NULL,      -- [Field Check] (cột E)
    PASCoachingTarget       NVARCHAR(100)   NULL,      -- [Coaching] (cột F)
    PASNote                 NVARCHAR(1000)  NULL,      -- [Note] (cột G)
    PALCode                 NVARCHAR(50)    NULL,      -- [PA Leader Code]
    PALName                 NVARCHAR(200)   NULL,      -- [PA Leader Name]
    PALFieldCheckTarget     NVARCHAR(100)   NULL,      -- [Field Check] (cột J)
    PALCoachingTarget       NVARCHAR(100)   NULL,      -- [Coaching] (cột K)
    PALNote                 NVARCHAR(1000)  NULL,      -- [Note] (cột L)
    PALStatus               NVARCHAR(100)   NULL,      -- [Check trạng thái PAL sheet Danh sách PA]
    PALProvince             NVARCHAR(500)   NULL       -- [Tỉnh PAL quản lý] (có thể nhiều tỉnh, cách nhau dấu phẩy)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_FIELD_CHECK_TARGET_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_FIELD_CHECK_TARGET_F;
GO
CREATE TABLE DWH.PA_EXC_FIELD_CHECK_TARGET_F
(
    MonthDate               DATE            NOT NULL,  -- [Tháng] (ngày đầu tháng; Excel lưu số ngày)
    AreaName                NVARCHAR(100)   NULL,      -- [Area]
    PASCode                 NVARCHAR(50)    NULL,      -- [PA Sup Code] (có giá trị "#N/A" -> NULL)
    PASName                 NVARCHAR(200)   NULL,      -- [PA Sup Name] (có giá trị "#N/A" -> NULL)
    PASFieldCheckTarget     DECIMAL(9, 4)   NULL,      -- [Field Check] (cột E)
    PASCoachingTarget       DECIMAL(9, 4)   NULL,      -- [Coaching] (cột F)
    PASNote                 NVARCHAR(1000)  NULL,      -- [Note] (cột G)
    PALCode                 NVARCHAR(50)    NOT NULL,  -- [PA Leader Code]
    PALName                 NVARCHAR(200)   NULL,      -- [PA Leader Name]
    PALFieldCheckTarget     DECIMAL(9, 4)   NULL,      -- [Field Check] (cột J)
    PALCoachingTarget       DECIMAL(9, 4)   NULL,      -- [Coaching] (cột K)
    PALNote                 NVARCHAR(1000)  NULL,      -- [Note] (cột L)
    PALStatus               NVARCHAR(100)   NULL,      -- [Check trạng thái PAL sheet Danh sách PA]
    PALProvince             NVARCHAR(500)   NULL,      -- [Tỉnh PAL quản lý] (có thể nhiều tỉnh, cách nhau dấu phẩy)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (MonthDate, PALCode) );
GO