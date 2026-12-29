/* =====================================================================
   Danh sách PA List (Hiện tại)
   Store gốc       : PR_PA_PAList
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_PA_LIST_CURRENT_DS  ->  DWH.PA_PA_LIST_CURRENT_D
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Phạm vi dữ liệu : store chạy với @IncludeInactive = 1 -> lấy tất cả PA có role mobile (b.IsMobile = 1),
                     kể cả đã nghỉ trước tháng hiện tại / chưa đến ngày vào làm (app chỉ hiện người còn làm trong tháng).
                     Phân biệt bằng Status (Đang hoạt động / Ngưng hoạt động) và EndWork.
   Cách nạp        : nạp toàn bộ mỗi lần chạy (TRUNCATE STG), đồng bộ sang DWH theo khóa UserName, xóa mềm bằng IsDeleted/DeletedAt.
   Kiểu chuỗi      : NVARCHAR(MAX) cho mọi cột chuỗi (tránh lỗi cắt chuỗi khi copy: Province/District... là chuỗi nối dài),
                     trừ UserName giữ NVARCHAR(50) vì là khóa CLUSTERED INDEX (cột MAX không làm khóa index được).
   Lưu ý           : Chỉ giữ bản mới nhất (khóa UserName). Nếu muốn giữ lịch sử từng ngày thì đổi khóa thành (SnapshotDate, UserName).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_PA_LIST_CURRENT_DS') IS NOT NULL
    DROP TABLE STG.PA_PA_LIST_CURRENT_DS;
GO
CREATE TABLE STG.PA_PA_LIST_CURRENT_DS
(
    SnapshotDate    DATE            NULL,      -- [Snapshot Date] (ngày chạy)
    SalesRegion     NVARCHAR(MAX)   NULL,      -- [Sales Region]
    SalesArea       NVARCHAR(MAX)   NULL,      -- [Sales Area]
    Province        NVARCHAR(MAX)   NULL,      -- [Province]
    District        NVARCHAR(MAX)   NULL,      -- [District]
    PASupCode       NVARCHAR(MAX)   NULL,      -- [PA Sup Code]
    PASupName       NVARCHAR(MAX)   NULL,      -- [PA Sup Name]
    PALeaderCode    NVARCHAR(MAX)   NULL,      -- [PA Leader Code]
    PALeaderName    NVARCHAR(MAX)   NULL,      -- [PA Leader Name]
    PAType          NVARCHAR(MAX)   NULL,      -- [PA Type]
    UserName        NVARCHAR(50)    NULL,      -- [PA Code]
    FirstName       NVARCHAR(MAX)   NULL,      -- [PA Name]
    Status          NVARCHAR(MAX)   NULL,      -- [Status]
    PAAddress       NVARCHAR(MAX)   NULL,      -- [PA Address]
    Tel             NVARCHAR(MAX)   NULL,      -- [Tel]
    Email           NVARCHAR(MAX)   NULL,      -- [Email]
    CpnyName        NVARCHAR(MAX)   NULL,      -- [TC/Branch Name]
    CpnyAddress     NVARCHAR(MAX)   NULL,      -- [TC/Branch Address]
    StartWork       DATE            NULL,      -- [Sign contract date]
    EndWork         DATE            NULL,      -- [End Date] (NULL khi chưa nghỉ)
    LastUpdate      DATETIME2(0)    NULL,      -- [Last Updated]
    Education       NVARCHAR(MAX)   NULL,      -- [Education Level]
    Gender          NVARCHAR(MAX)   NULL,      -- [Gender]
    WorkExperience  NVARCHAR(MAX)   NULL,      -- [Year Of Experience In SABECO]
    ContractType    NVARCHAR(MAX)   NULL,      -- [Contract Type]
    Grading         NVARCHAR(MAX)   NULL,      -- [Grading]
    JoinDate        DATE            NULL,      -- [Start Date]
    BirthDay        DATE            NULL,      -- [Birthday]
    Age             INT             NULL,      -- [Age]
    Image           NVARCHAR(MAX)   NULL,      -- [Image]
    NbrPAin         INT             NULL,      -- [IN]
    NbrPAout        INT             NULL,      -- [OUT]
    InactiveReason  NVARCHAR(MAX)   NULL,      -- [Inactive Reason]
    RegionCode      NVARCHAR(MAX)   NULL,      -- [Sales Region Code] (cột kỹ thuật ngoài spec)
    Territory       NVARCHAR(MAX)   NULL,      -- [Sales Area Code] (cột kỹ thuật ngoài spec)
    State           NVARCHAR(MAX)   NULL,      -- [Province Code] (cột kỹ thuật ngoài spec)
    DistrictCode    NVARCHAR(MAX)   NULL,      -- [District Code] (cột kỹ thuật ngoài spec)
    CpnyID          NVARCHAR(MAX)   NULL       -- [TC/Branch Code] (cột kỹ thuật ngoài spec)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_PA_LIST_CURRENT_D') IS NOT NULL
    DROP TABLE DWH.PA_PA_LIST_CURRENT_D;
GO
CREATE TABLE DWH.PA_PA_LIST_CURRENT_D
(
    SnapshotDate    DATE            NULL,      -- [Snapshot Date] (ngày chạy)
    SalesRegion     NVARCHAR(MAX)   NULL,      -- [Sales Region]
    SalesArea       NVARCHAR(MAX)   NULL,      -- [Sales Area]
    Province        NVARCHAR(MAX)   NULL,      -- [Province]
    District        NVARCHAR(MAX)   NULL,      -- [District]
    PASupCode       NVARCHAR(MAX)   NULL,      -- [PA Sup Code]
    PASupName       NVARCHAR(MAX)   NULL,      -- [PA Sup Name]
    PALeaderCode    NVARCHAR(MAX)   NULL,      -- [PA Leader Code]
    PALeaderName    NVARCHAR(MAX)   NULL,      -- [PA Leader Name]
    PAType          NVARCHAR(MAX)   NULL,      -- [PA Type]
    UserName        NVARCHAR(50)    NOT NULL,  -- [PA Code]
    FirstName       NVARCHAR(MAX)   NULL,      -- [PA Name]
    Status          NVARCHAR(MAX)   NULL,      -- [Status]
    PAAddress       NVARCHAR(MAX)   NULL,      -- [PA Address]
    Tel             NVARCHAR(MAX)   NULL,      -- [Tel]
    Email           NVARCHAR(MAX)   NULL,      -- [Email]
    CpnyName        NVARCHAR(MAX)   NULL,      -- [TC/Branch Name]
    CpnyAddress     NVARCHAR(MAX)   NULL,      -- [TC/Branch Address]
    StartWork       DATE            NULL,      -- [Sign contract date]
    EndWork         DATE            NULL,      -- [End Date] (NULL khi chưa nghỉ)
    LastUpdate      DATETIME2(0)    NULL,      -- [Last Updated]
    Education       NVARCHAR(MAX)   NULL,      -- [Education Level]
    Gender          NVARCHAR(MAX)   NULL,      -- [Gender]
    WorkExperience  NVARCHAR(MAX)   NULL,      -- [Year Of Experience In SABECO]
    ContractType    NVARCHAR(MAX)   NULL,      -- [Contract Type]
    Grading         NVARCHAR(MAX)   NULL,      -- [Grading]
    JoinDate        DATE            NULL,      -- [Start Date]
    BirthDay        DATE            NULL,      -- [Birthday]
    Age             INT             NULL,      -- [Age]
    Image           NVARCHAR(MAX)   NULL,      -- [Image]
    NbrPAin         INT             NULL,      -- [IN]
    NbrPAout        INT             NULL,      -- [OUT]
    InactiveReason  NVARCHAR(MAX)   NULL,      -- [Inactive Reason]
    RegionCode      NVARCHAR(MAX)   NULL,      -- [Sales Region Code] (cột kỹ thuật ngoài spec)
    Territory       NVARCHAR(MAX)   NULL,      -- [Sales Area Code] (cột kỹ thuật ngoài spec)
    State           NVARCHAR(MAX)   NULL,      -- [Province Code] (cột kỹ thuật ngoài spec)
    DistrictCode    NVARCHAR(MAX)   NULL,      -- [District Code] (cột kỹ thuật ngoài spec)
    CpnyID          NVARCHAR(MAX)   NULL,      -- [TC/Branch Code] (cột kỹ thuật ngoài spec)
    IsDeleted       BIT             NOT NULL,
    CreatedAt       DATETIME2(0)    NOT NULL,
    UpdatedAt       DATETIME2(0)    NOT NULL,
    DeletedAt       DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (UserName) );
GO
