/* =====================================================================
   Chỉ tiêu call / visit theo tháng của PAS, PAL
   Nguồn           : file Excel "01. MASTER DATA\Chỉ tiêu - Giải trình - Thêm giờ CICO.xlsx", sheet "Chi tiêu Call Visit", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_CALL_VISIT_TARGET_FS  ->  DWH.PA_EXC_CALL_VISIT_TARGET_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa MonthDate, EmployeeCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_CALL_VISIT_TARGET_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_CALL_VISIT_TARGET_FS;
GO
CREATE TABLE STG.PA_EXC_CALL_VISIT_TARGET_FS
(
    MonthDate               NVARCHAR(100)   NULL,      -- [Tháng-Năm] (ngày đầu tháng; Excel lưu số ngày (vd 46235 = 2026-08-01))
    EmployeeCode            NVARCHAR(50)    NULL,      -- [Mã Nhân Viên]
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên Nhân viên]
    Position                NVARCHAR(100)   NULL,      -- [Chức vụ] (PA Supervisor / PA Leader)
    TargetCallPerDay        NVARCHAR(100)   NULL,      -- [Chỉ tiêu số call trung bình/ngày]
    TargetCallDaysPerMonth  NVARCHAR(100)   NULL,      -- [Chi tiêu số ngày có call/ tháng]
    TargetHoursPerDay       NVARCHAR(100)   NULL,      -- [Chi tiêu số giờ trung bình/ngày]
    ExtraExcludedDays       NVARCHAR(100)   NULL,      -- [Loại trừ thêm ngày <4/5h cho PAL đi tuyến huyện (Số ngày)]
    ExcludedDaysUnderHours  NVARCHAR(100)   NULL,      -- [LOẠI TRỪ < 5h / 4h (Số ngày)]
    ExcludedWorkDays        NVARCHAR(500)   NULL       -- [Loại trừ ngày công (Ghi chú)] (loại trừ nguyên ngày công: PAL không CI/CO điểm bán nào)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_CALL_VISIT_TARGET_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_CALL_VISIT_TARGET_F;
GO
CREATE TABLE DWH.PA_EXC_CALL_VISIT_TARGET_F
(
    MonthDate               DATE            NOT NULL,  -- [Tháng-Năm] (ngày đầu tháng; Excel lưu số ngày (vd 46235 = 2026-08-01))
    EmployeeCode            NVARCHAR(50)    NOT NULL,  -- [Mã Nhân Viên]
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên Nhân viên]
    Position                NVARCHAR(100)   NULL,      -- [Chức vụ] (PA Supervisor / PA Leader)
    TargetCallPerDay        INT             NULL,      -- [Chỉ tiêu số call trung bình/ngày]
    TargetCallDaysPerMonth  INT             NULL,      -- [Chi tiêu số ngày có call/ tháng]
    TargetHoursPerDay       DECIMAL(9, 2)   NULL,      -- [Chi tiêu số giờ trung bình/ngày]
    ExtraExcludedDays       INT             NULL,      -- [Loại trừ thêm ngày <4/5h cho PAL đi tuyến huyện (Số ngày)]
    ExcludedDaysUnderHours  INT             NULL,      -- [LOẠI TRỪ < 5h / 4h (Số ngày)]
    ExcludedWorkDays        INT             NULL,      -- [Loại trừ ngày công (Ghi chú)] (loại trừ nguyên ngày công: PAL không CI/CO điểm bán nào)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (MonthDate, EmployeeCode) );
GO