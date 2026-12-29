/* =====================================================================
   Danh sách user xem báo cáo PA Dashboard
   Nguồn           : file Excel "01. MASTER DATA\Danh sách User xem báo cáo PA Dashboard.xlsx", sheet "Sheet1", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_DASHBOARD_USER_DS  ->  DWH.PA_EXC_DASHBOARD_USER_D
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : danh mục, nạp toàn bộ mỗi lần, đồng bộ theo khóa EmployeeCode (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_DASHBOARD_USER_DS') IS NOT NULL
    DROP TABLE STG.PA_EXC_DASHBOARD_USER_DS;
GO
CREATE TABLE STG.PA_EXC_DASHBOARD_USER_DS
(
    EmployeeCode            NVARCHAR(50)    NULL,      -- [Mã nhân viên] (có mã số và mã chữ, vd PAL-Z120001172)
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên nhân viên]
    Email                   NVARCHAR(320)   NULL,      -- [Email]
    Role                    NVARCHAR(50)    NULL,      -- [Role] (PAS / PAL / PAM)
    Status                  NVARCHAR(50)    NULL       -- [TrangThai] (Active / Inactive)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_DASHBOARD_USER_D') IS NOT NULL
    DROP TABLE DWH.PA_EXC_DASHBOARD_USER_D;
GO
CREATE TABLE DWH.PA_EXC_DASHBOARD_USER_D
(
    EmployeeCode            NVARCHAR(50)    NOT NULL,  -- [Mã nhân viên] (có mã số và mã chữ, vd PAL-Z120001172)
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên nhân viên]
    Email                   NVARCHAR(320)   NULL,      -- [Email]
    Role                    NVARCHAR(50)    NULL,      -- [Role] (PAS / PAL / PAM)
    Status                  NVARCHAR(50)    NULL,      -- [TrangThai] (Active / Inactive)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (EmployeeCode) );
GO