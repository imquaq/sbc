/* =====================================================================
   Báo cáo khảo sát PA
   Store gốc       : pr_ResultSurveyPG
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_SURVEY_FS  ->  DWH.PA_SURVEY_F
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp theo kỳ (STG chỉ chứa dữ liệu của lần chạy), đồng bộ sang DWH theo khóa SurveyDate, PACode, SurveyCode, CustId, SurveyTime, NoQuestions (CustId có thể NULL, so khớp bằng ISNULL);
                     xóa mềm bằng IsDeleted/DeletedAt, giới hạn trong phạm vi SurveyDate có trong STG.
   Lưu ý           : Dạng dọc: mỗi dòng là 1 câu trả lời. Có thông tin cá nhân người tiêu dùng (tên, điện thoại, email) - cần phân quyền.
   Kiểu chuỗi      : theo kiểu khai báo trong @Result của câu truy vấn nguồn để không lỗi cắt chuỗi khi copy;
                     cột khóa chuỗi giữ NVARCHAR(50) (khóa CLUSTERED INDEX tối đa 900 byte).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_SURVEY_FS') IS NOT NULL
    DROP TABLE STG.PA_SURVEY_FS;
GO
CREATE TABLE STG.PA_SURVEY_FS
(
    SalesAreaCode  NVARCHAR(100)   NULL,      -- [Sales Area Code]
    SalesAreaName  NVARCHAR(500)   NULL,      -- [Sales Area Name]
    BranchCode     NVARCHAR(100)   NULL,      -- [Branch Code]
    BranchName     NVARCHAR(500)   NULL,      -- [Branch Name]
    ProvinceCode   NVARCHAR(100)   NULL,      -- [Province Code]
    ProvinceName   NVARCHAR(500)   NULL,      -- [Province Name]
    DistrictCode   NVARCHAR(100)   NULL,      -- [District Code]
    DistrictName   NVARCHAR(500)   NULL,      -- [District Name]
    PACode         NVARCHAR(50)    NULL,      -- [PA Code]
    PAName         NVARCHAR(500)   NULL,      -- [PA Name]
    PAType         NVARCHAR(500)   NULL,      -- [PA Type]
    PALCode        NVARCHAR(100)   NULL,      -- [PAL Code]
    PALName        NVARCHAR(500)   NULL,      -- [PAL Name]
    PASCode        NVARCHAR(100)   NULL,      -- [PAS Code]
    PASName        NVARCHAR(500)   NULL,      -- [PA SName]
    CustId         NVARCHAR(50)    NULL,      -- [Mã Điểm Bán]
    CustName       NVARCHAR(500)   NULL,      -- [Tên Điểm Bán]
    ConsumerName   NVARCHAR(500)   NULL,      -- [Tên NTD]
    Phone          NVARCHAR(100)   NULL,      -- [Số Điện Thoại]
    ContactName    NVARCHAR(500)   NULL,      -- [Người Liên Hệ]
    Email          NVARCHAR(500)   NULL,      -- [Thư Điện Tử]
    Territory      NVARCHAR(500)   NULL,      -- [Vùng Bán Hàng]
    Addr           NVARCHAR(MAX)   NULL,      -- [Địa Chỉ]
    Note           NVARCHAR(MAX)   NULL,      -- [Ghi Chú]
    SurveyDate     DATE            NULL,      -- [Survey Date]
    SurveyTime     TIME(0)         NULL,      -- [SurveyTime]
    SurveyCode     NVARCHAR(50)    NULL,      -- [Survey Code]
    SurveyName     NVARCHAR(MAX)   NULL,      -- [Survey Name]
    NoQuestions    INT             NULL,      -- [Question No]
    Question       NVARCHAR(MAX)   NULL,      -- [Question]
    Answers        NVARCHAR(MAX)   NULL       -- [Answer]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_SURVEY_F') IS NOT NULL
    DROP TABLE DWH.PA_SURVEY_F;
GO
CREATE TABLE DWH.PA_SURVEY_F
(
    SalesAreaCode  NVARCHAR(100)   NULL,      -- [Sales Area Code]
    SalesAreaName  NVARCHAR(500)   NULL,      -- [Sales Area Name]
    BranchCode     NVARCHAR(100)   NULL,      -- [Branch Code]
    BranchName     NVARCHAR(500)   NULL,      -- [Branch Name]
    ProvinceCode   NVARCHAR(100)   NULL,      -- [Province Code]
    ProvinceName   NVARCHAR(500)   NULL,      -- [Province Name]
    DistrictCode   NVARCHAR(100)   NULL,      -- [District Code]
    DistrictName   NVARCHAR(500)   NULL,      -- [District Name]
    PACode         NVARCHAR(50)    NOT NULL,  -- [PA Code]
    PAName         NVARCHAR(500)   NULL,      -- [PA Name]
    PAType         NVARCHAR(500)   NULL,      -- [PA Type]
    PALCode        NVARCHAR(100)   NULL,      -- [PAL Code]
    PALName        NVARCHAR(500)   NULL,      -- [PAL Name]
    PASCode        NVARCHAR(100)   NULL,      -- [PAS Code]
    PASName        NVARCHAR(500)   NULL,      -- [PA SName]
    CustId         NVARCHAR(50)    NULL,      -- [Mã Điểm Bán]
    CustName       NVARCHAR(500)   NULL,      -- [Tên Điểm Bán]
    ConsumerName   NVARCHAR(500)   NULL,      -- [Tên NTD]
    Phone          NVARCHAR(100)   NULL,      -- [Số Điện Thoại]
    ContactName    NVARCHAR(500)   NULL,      -- [Người Liên Hệ]
    Email          NVARCHAR(500)   NULL,      -- [Thư Điện Tử]
    Territory      NVARCHAR(500)   NULL,      -- [Vùng Bán Hàng]
    Addr           NVARCHAR(MAX)   NULL,      -- [Địa Chỉ]
    Note           NVARCHAR(MAX)   NULL,      -- [Ghi Chú]
    SurveyDate     DATE            NOT NULL,  -- [Survey Date]
    SurveyTime     TIME(0)         NOT NULL,  -- [SurveyTime]
    SurveyCode     NVARCHAR(50)    NOT NULL,  -- [Survey Code]
    SurveyName     NVARCHAR(MAX)   NULL,      -- [Survey Name]
    NoQuestions    INT             NOT NULL,  -- [Question No]
    Question       NVARCHAR(MAX)   NULL,      -- [Question]
    Answers        NVARCHAR(MAX)   NULL,      -- [Answer]
    IsDeleted      BIT             NOT NULL,
    CreatedAt      DATETIME2(0)    NOT NULL,
    UpdatedAt      DATETIME2(0)    NOT NULL,
    DeletedAt      DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (SurveyDate, PACode, SurveyCode, CustId, SurveyTime, NoQuestions) );
GO
