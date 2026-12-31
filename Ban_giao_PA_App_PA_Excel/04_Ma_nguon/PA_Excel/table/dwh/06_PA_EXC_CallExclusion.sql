/* =====================================================================
   Giải trình loại trừ call
   Nguồn           : file Excel "01. MASTER DATA\Chỉ tiêu - Giải trình - Thêm giờ CICO.xlsx", sheet "Giải trình loại trừ call", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_CALL_EXCLUSION_FS  ->  DWH.PA_EXC_CALL_EXCLUSION_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo ngày, đồng bộ theo khóa EmployeeCode, ExplanationDate, ExclusionType; xóa mềm trong khoảng ngày có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_CALL_EXCLUSION_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_CALL_EXCLUSION_FS;
GO
CREATE TABLE STG.PA_EXC_CALL_EXCLUSION_FS
(
    EmployeeCode            NVARCHAR(50)    NULL,      -- [Mã Nhân Viên]
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên Nhân viên]
    Position                NVARCHAR(100)   NULL,      -- [Chức vụ]
    ExclusionType           NVARCHAR(200)   NULL,      -- [Loại giải trình]
    ExclusionReason         NVARCHAR(200)   NULL,      -- [Lý do giải trình]
    Note                    NVARCHAR(1000)  NULL,      -- [Ghi chú]
    ExplanationDate         NVARCHAR(100)   NULL,      -- [Ngày giải trình] (Excel lưu số ngày)
    AttachmentImage         NVARCHAR(4000)  NULL       -- [Hình ảnh đính kèm] (file mẫu chưa có dữ liệu)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_CALL_EXCLUSION_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_CALL_EXCLUSION_F;
GO
CREATE TABLE DWH.PA_EXC_CALL_EXCLUSION_F
(
    EmployeeCode            NVARCHAR(50)    NOT NULL,  -- [Mã Nhân Viên]
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên Nhân viên]
    Position                NVARCHAR(100)   NULL,      -- [Chức vụ]
    ExclusionType           NVARCHAR(200)   NOT NULL,  -- [Loại giải trình]
    ExclusionReason         NVARCHAR(200)   NULL,      -- [Lý do giải trình]
    Note                    NVARCHAR(1000)  NULL,      -- [Ghi chú]
    ExplanationDate         DATE            NOT NULL,  -- [Ngày giải trình] (Excel lưu số ngày)
    AttachmentImage         NVARCHAR(4000)  NULL,      -- [Hình ảnh đính kèm] (file mẫu chưa có dữ liệu)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (EmployeeCode, ExplanationDate, ExclusionType) );
GO