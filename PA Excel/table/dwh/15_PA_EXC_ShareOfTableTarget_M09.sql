/* =====================================================================
   Chỉ tiêu % Share of Table (SOT) tháng 9 của từng outlet
   Nguồn           : file Excel "02. RAW DATA\Chỉ tiêu SOT Tháng 9.xlsx", sheet "Chỉ tiêu SOT", dòng tiêu đề A3
   Bảng            : STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS  ->  DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Kỳ              : chỉ có tháng 9, file không có cột năm, tháng nên bảng cũng không có. Tiêu đề cột H phải đúng "CHỈ TIÊU THÁNG 9":
                     đưa nhầm file tháng khác thì job báo lệch tiêu đề, không nạp.
   Đơn vị          : Target là tỷ lệ 0 - 1; ShareOfTable của DWH.PA_SHARE_OF_TABLE_F là số % (0 - 100): so sánh thì nhân Target với 100.
   Cách nạp        : nạp nguyên file, đồng bộ theo khóa OutletCode; xóa mềm dòng không còn trong file (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS;
GO
CREATE TABLE STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS
(
    SalesArea               NVARCHAR(100)   NULL,      -- [Sales Area]
    PASCode                 NVARCHAR(50)    NULL,      -- [PAS Code]
    PASName                 NVARCHAR(200)   NULL,      -- [PAS Name]
    PALCode                 NVARCHAR(50)    NULL,      -- [PAL Code] (có mã chữ, vd TN_PAL_LAMDONG)
    PALName                 NVARCHAR(200)   NULL,      -- [PAL Name]
    OutletCode              NVARCHAR(50)    NULL,      -- [Outlet Code] (khóa)
    OutletName              NVARCHAR(500)   NULL,      -- [Outlet Name]
    Target                  NVARCHAR(100)   NULL       -- [CHỈ TIÊU THÁNG 9] (tỷ lệ 0 - 1, vd 0.77456 = 77,456%)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F;
GO
CREATE TABLE DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
(
    SalesArea               NVARCHAR(100)   NULL,      -- [Sales Area]
    PASCode                 NVARCHAR(50)    NULL,      -- [PAS Code]
    PASName                 NVARCHAR(200)   NULL,      -- [PAS Name]
    PALCode                 NVARCHAR(50)    NULL,      -- [PAL Code] (có mã chữ, vd TN_PAL_LAMDONG)
    PALName                 NVARCHAR(200)   NULL,      -- [PAL Name]
    OutletCode              NVARCHAR(50)    NOT NULL,  -- [Outlet Code] (khóa)
    OutletName              NVARCHAR(500)   NULL,      -- [Outlet Name]
    Target                  DECIMAL(18, 6)  NULL,      -- [CHỈ TIÊU THÁNG 9] (tỷ lệ 0 - 1, vd 0.77456 = 77,456%)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (OutletCode) );
GO