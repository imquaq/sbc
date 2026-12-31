/* =====================================================================
   Danh sách PA List (Chốt tháng)
   Store gốc       : PR_PA_PAList_ByBL
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_PA_LIST_MONTHLY_FS  ->  DWH.PA_PA_LIST_MONTHLY_F
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp theo kỳ (STG chỉ chứa dữ liệu của lần chạy), đồng bộ sang DWH theo khóa Cycle, UserName;
                     xóa mềm bằng IsDeleted/DeletedAt, giới hạn trong phạm vi Cycle có trong STG.
   Kiểu chuỗi      : theo kiểu khai báo trong @Result của câu truy vấn nguồn để không lỗi cắt chuỗi khi copy;
                     cột khóa chuỗi giữ NVARCHAR(50) (khóa CLUSTERED INDEX tối đa 900 byte).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_PA_LIST_MONTHLY_FS') IS NOT NULL
    DROP TABLE STG.PA_PA_LIST_MONTHLY_FS;
GO
CREATE TABLE STG.PA_PA_LIST_MONTHLY_FS
(
    Cycle           CHAR(6)         NULL,      -- [Cycle] (yyyyMM, khóa nạp)
    ReportYear      INT             NULL,      -- [Year]
    ReportMonth     INT             NULL,      -- [Month]
    SalesRegion     NVARCHAR(500)   NULL,      -- [Sales Region]
    SalesArea       NVARCHAR(500)   NULL,      -- [Sales Area]
    Province        NVARCHAR(MAX)   NULL,      -- [Province]
    District        NVARCHAR(MAX)   NULL,      -- [District]
    PASupCode       NVARCHAR(100)   NULL,      -- [PA Sup Code]
    PASupName       NVARCHAR(500)   NULL,      -- [PA Sup Name]
    PALeaderCode    NVARCHAR(100)   NULL,      -- [PA Leader Code]
    PALeaderName    NVARCHAR(500)   NULL,      -- [PA Leader Name]
    PAType          NVARCHAR(500)   NULL,      -- [PA Type]
    UserName        NVARCHAR(50)    NULL,      -- [PA Code]
    FirstName       NVARCHAR(500)   NULL,      -- [PA Name]
    Status          NVARCHAR(200)   NULL,      -- [Status]
    PAAddress       NVARCHAR(MAX)   NULL,      -- [PA Address]
    Tel             NVARCHAR(50)    NULL,      -- [Tel]
    Email           NVARCHAR(500)   NULL,      -- [Email]
    CpnyName        NVARCHAR(500)   NULL,      -- [TC/Branch Name]
    CpnyAddress     NVARCHAR(MAX)   NULL,      -- [TC/Branch Address]
    StartWork       DATE            NULL,      -- [Sign contract date]
    EndWork         DATE            NULL,      -- [End Date] (NULL khi chưa nghỉ)
    LastUpdate      DATETIME2(0)    NULL,      -- [Last Updated]
    Education       NVARCHAR(500)   NULL,      -- [Education Level]
    Gender          NVARCHAR(50)    NULL,      -- [Gender]
    WorkExperience  NVARCHAR(500)   NULL,      -- [Year Of Experience In SABECO]
    ContractType    NVARCHAR(200)   NULL,      -- [Contract Type]
    Grading         NVARCHAR(100)   NULL,      -- [Grading]
    JoinDate        DATE            NULL,      -- [Start Date]
    BirthDay        DATE            NULL,      -- [Birthday]
    Age             INT             NULL,      -- [Age]
    Image           NVARCHAR(MAX)   NULL,      -- [Image]
    NbrPAin         INT             NULL,      -- [IN]
    NbrPAout        INT             NULL,      -- [OUT]
    InactiveReason  NVARCHAR(200)   NULL,      -- [Inactive Reason]
    DataSource      VARCHAR(20)     NULL,      -- [Data Source] (BL_PAList / Users; cột kỹ thuật ngoài spec)
    RegionCode      NVARCHAR(100)   NULL,      -- [Sales Region Code] (cột kỹ thuật ngoài spec)
    Territory       NVARCHAR(100)   NULL,      -- [Sales Area Code] (cột kỹ thuật ngoài spec)
    State           NVARCHAR(MAX)   NULL,      -- [Province Code] (cột kỹ thuật ngoài spec)
    DistrictCode    NVARCHAR(MAX)   NULL,      -- [District Code] (cột kỹ thuật ngoài spec)
    CpnyID          NVARCHAR(MAX)   NULL       -- [TC/Branch Code] (cột kỹ thuật ngoài spec)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_PA_LIST_MONTHLY_F') IS NOT NULL
    DROP TABLE DWH.PA_PA_LIST_MONTHLY_F;
GO
CREATE TABLE DWH.PA_PA_LIST_MONTHLY_F
(
    Cycle           CHAR(6)         NOT NULL,  -- [Cycle] (yyyyMM, khóa nạp)
    ReportYear      INT             NULL,      -- [Year]
    ReportMonth     INT             NULL,      -- [Month]
    SalesRegion     NVARCHAR(500)   NULL,      -- [Sales Region]
    SalesArea       NVARCHAR(500)   NULL,      -- [Sales Area]
    Province        NVARCHAR(MAX)   NULL,      -- [Province]
    District        NVARCHAR(MAX)   NULL,      -- [District]
    PASupCode       NVARCHAR(100)   NULL,      -- [PA Sup Code]
    PASupName       NVARCHAR(500)   NULL,      -- [PA Sup Name]
    PALeaderCode    NVARCHAR(100)   NULL,      -- [PA Leader Code]
    PALeaderName    NVARCHAR(500)   NULL,      -- [PA Leader Name]
    PAType          NVARCHAR(500)   NULL,      -- [PA Type]
    UserName        NVARCHAR(50)    NOT NULL,  -- [PA Code]
    FirstName       NVARCHAR(500)   NULL,      -- [PA Name]
    Status          NVARCHAR(200)   NULL,      -- [Status]
    PAAddress       NVARCHAR(MAX)   NULL,      -- [PA Address]
    Tel             NVARCHAR(50)    NULL,      -- [Tel]
    Email           NVARCHAR(500)   NULL,      -- [Email]
    CpnyName        NVARCHAR(500)   NULL,      -- [TC/Branch Name]
    CpnyAddress     NVARCHAR(MAX)   NULL,      -- [TC/Branch Address]
    StartWork       DATE            NULL,      -- [Sign contract date]
    EndWork         DATE            NULL,      -- [End Date] (NULL khi chưa nghỉ)
    LastUpdate      DATETIME2(0)    NULL,      -- [Last Updated]
    Education       NVARCHAR(500)   NULL,      -- [Education Level]
    Gender          NVARCHAR(50)    NULL,      -- [Gender]
    WorkExperience  NVARCHAR(500)   NULL,      -- [Year Of Experience In SABECO]
    ContractType    NVARCHAR(200)   NULL,      -- [Contract Type]
    Grading         NVARCHAR(100)   NULL,      -- [Grading]
    JoinDate        DATE            NULL,      -- [Start Date]
    BirthDay        DATE            NULL,      -- [Birthday]
    Age             INT             NULL,      -- [Age]
    Image           NVARCHAR(MAX)   NULL,      -- [Image]
    NbrPAin         INT             NULL,      -- [IN]
    NbrPAout        INT             NULL,      -- [OUT]
    InactiveReason  NVARCHAR(200)   NULL,      -- [Inactive Reason]
    DataSource      VARCHAR(20)     NULL,      -- [Data Source] (BL_PAList / Users; cột kỹ thuật ngoài spec)
    RegionCode      NVARCHAR(100)   NULL,      -- [Sales Region Code] (cột kỹ thuật ngoài spec)
    Territory       NVARCHAR(100)   NULL,      -- [Sales Area Code] (cột kỹ thuật ngoài spec)
    State           NVARCHAR(MAX)   NULL,      -- [Province Code] (cột kỹ thuật ngoài spec)
    DistrictCode    NVARCHAR(MAX)   NULL,      -- [District Code] (cột kỹ thuật ngoài spec)
    CpnyID          NVARCHAR(MAX)   NULL,      -- [TC/Branch Code] (cột kỹ thuật ngoài spec)
    IsDeleted       BIT             NOT NULL,
    CreatedAt       DATETIME2(0)    NOT NULL,
    UpdatedAt       DATETIME2(0)    NOT NULL,
    DeletedAt       DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (Cycle, UserName) );
GO
