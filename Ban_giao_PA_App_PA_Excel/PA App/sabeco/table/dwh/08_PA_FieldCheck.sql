/* =====================================================================
   Báo cáo Field Check
   Store gốc       : pr_OM_FieldCheckReport
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_FIELD_CHECK_FS  ->  DWH.PA_FIELD_CHECK_F
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp theo kỳ (STG chỉ chứa dữ liệu của lần chạy), đồng bộ sang DWH theo khóa FieldCheckID, CheckID, PACode, CustID, GeneralID, CriteriaID;
                     xóa mềm bằng IsDeleted/DeletedAt, giới hạn trong phạm vi Cycle có trong STG.
   Lưu ý           : Dạng dọc: mỗi dòng là 1 tiêu chí của 1 lượt field check.
   Kiểu chuỗi      : theo kiểu khai báo trong @Result của câu truy vấn nguồn để không lỗi cắt chuỗi khi copy;
                     cột khóa chuỗi giữ NVARCHAR(50) (khóa CLUSTERED INDEX tối đa 900 byte).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_FIELD_CHECK_FS') IS NOT NULL
    DROP TABLE STG.PA_FIELD_CHECK_FS;
GO
CREATE TABLE STG.PA_FIELD_CHECK_FS
(
    Cycle           CHAR(6)         NULL,      -- [Cycle] (yyyyMM, khóa nạp)
    CycleNbr        VARCHAR(20)     NULL,      -- [Cycle Nbr]
    RegionCode      NVARCHAR(100)   NULL,      -- [Mã Miền]
    RegionName      NVARCHAR(500)   NULL,      -- [Tên Miền]
    AreaCode        NVARCHAR(100)   NULL,      -- [Mã Vùng]
    AreaName        NVARCHAR(500)   NULL,      -- [Tên Vùng]
    ProvinceCode    NVARCHAR(MAX)   NULL,      -- [Mã Tỉnh]
    Province        NVARCHAR(MAX)   NULL,      -- [Tỉnh/TP]
    DistrictCode    NVARCHAR(MAX)   NULL,      -- [Mã Quận/Huyện]
    District        NVARCHAR(MAX)   NULL,      -- [Quận/Huyện]
    PACode          NVARCHAR(50)    NULL,      -- [Mã PA]
    PAName          NVARCHAR(500)   NULL,      -- [Tên PA]
    PAType          NVARCHAR(500)   NULL,      -- [Loại PA]
    PALCode         NVARCHAR(100)   NULL,      -- [Mã PAL]
    PALName         NVARCHAR(500)   NULL,      -- [Tên PAL]
    PASCode         NVARCHAR(100)   NULL,      -- [Mã PAS]
    PASName         NVARCHAR(500)   NULL,      -- [Tên PAS]
    VisitDate       DATE            NULL,      -- [Ngày Viếng Thăm]
    CheckinTime     TIME(0)         NULL,      -- [Check-in] (hiện luôn NULL)
    CheckoutTime    TIME(0)         NULL,      -- [Check-out] (hiện luôn NULL)
    CustID          NVARCHAR(50)    NULL,      -- [Mã Điểm Bán]
    CustName        NVARCHAR(500)   NULL,      -- [Tên Điểm Bán]
    Address         NVARCHAR(MAX)   NULL,      -- [Địa chỉ]
    ExecutorCode    NVARCHAR(100)   NULL,      -- [Mã Người Thực Hiện]
    Executor        NVARCHAR(500)   NULL,      -- [Người Thực Hiện]
    ScoringResults  NVARCHAR(500)   NULL,      -- [Kết Quả Chấm Điểm]
    ActAch1         NVARCHAR(100)   NULL,      -- [% Thực đạt]
    Status          NVARCHAR(50)    NULL,      -- [Trạng Thái] (Xác nhận / Chưa xác nhận / Từ chối)
    FieldCheckID    NVARCHAR(50)    NULL,      -- [Mã Phiếu Field Check]
    CheckID         INT             NULL,      -- [Mã Lượt Chấm]
    GeneralID       INT             NULL,      -- [Mã Nhóm Tiêu Chí]
    General         NVARCHAR(MAX)   NULL,      -- [Nhóm Tiêu Chí]
    CriteriaID      INT             NULL,      -- [Mã Tiêu Chí]
    Criteria        NVARCHAR(MAX)   NULL,      -- [Tiêu Chí]
    Response        NVARCHAR(MAX)   NULL       -- [Kết Quả Tiêu Chí]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_FIELD_CHECK_F') IS NOT NULL
    DROP TABLE DWH.PA_FIELD_CHECK_F;
GO
CREATE TABLE DWH.PA_FIELD_CHECK_F
(
    Cycle           CHAR(6)         NULL,      -- [Cycle] (yyyyMM, khóa nạp)
    CycleNbr        VARCHAR(20)     NULL,      -- [Cycle Nbr]
    RegionCode      NVARCHAR(100)   NULL,      -- [Mã Miền]
    RegionName      NVARCHAR(500)   NULL,      -- [Tên Miền]
    AreaCode        NVARCHAR(100)   NULL,      -- [Mã Vùng]
    AreaName        NVARCHAR(500)   NULL,      -- [Tên Vùng]
    ProvinceCode    NVARCHAR(MAX)   NULL,      -- [Mã Tỉnh]
    Province        NVARCHAR(MAX)   NULL,      -- [Tỉnh/TP]
    DistrictCode    NVARCHAR(MAX)   NULL,      -- [Mã Quận/Huyện]
    District        NVARCHAR(MAX)   NULL,      -- [Quận/Huyện]
    PACode          NVARCHAR(50)    NOT NULL,  -- [Mã PA]
    PAName          NVARCHAR(500)   NULL,      -- [Tên PA]
    PAType          NVARCHAR(500)   NULL,      -- [Loại PA]
    PALCode         NVARCHAR(100)   NULL,      -- [Mã PAL]
    PALName         NVARCHAR(500)   NULL,      -- [Tên PAL]
    PASCode         NVARCHAR(100)   NULL,      -- [Mã PAS]
    PASName         NVARCHAR(500)   NULL,      -- [Tên PAS]
    VisitDate       DATE            NULL,      -- [Ngày Viếng Thăm]
    CheckinTime     TIME(0)         NULL,      -- [Check-in] (hiện luôn NULL)
    CheckoutTime    TIME(0)         NULL,      -- [Check-out] (hiện luôn NULL)
    CustID          NVARCHAR(50)    NOT NULL,  -- [Mã Điểm Bán]
    CustName        NVARCHAR(500)   NULL,      -- [Tên Điểm Bán]
    Address         NVARCHAR(MAX)   NULL,      -- [Địa chỉ]
    ExecutorCode    NVARCHAR(100)   NULL,      -- [Mã Người Thực Hiện]
    Executor        NVARCHAR(500)   NULL,      -- [Người Thực Hiện]
    ScoringResults  NVARCHAR(500)   NULL,      -- [Kết Quả Chấm Điểm]
    ActAch1         NVARCHAR(100)   NULL,      -- [% Thực đạt]
    Status          NVARCHAR(50)    NULL,      -- [Trạng Thái] (Xác nhận / Chưa xác nhận / Từ chối)
    FieldCheckID    NVARCHAR(50)    NOT NULL,  -- [Mã Phiếu Field Check]
    CheckID         INT             NOT NULL,  -- [Mã Lượt Chấm]
    GeneralID       INT             NOT NULL,  -- [Mã Nhóm Tiêu Chí]
    General         NVARCHAR(MAX)   NULL,      -- [Nhóm Tiêu Chí]
    CriteriaID      INT             NOT NULL,  -- [Mã Tiêu Chí]
    Criteria        NVARCHAR(MAX)   NULL,      -- [Tiêu Chí]
    Response        NVARCHAR(MAX)   NULL,      -- [Kết Quả Tiêu Chí]
    IsDeleted       BIT             NOT NULL,
    CreatedAt       DATETIME2(0)    NOT NULL,
    UpdatedAt       DATETIME2(0)    NOT NULL,
    DeletedAt       DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (FieldCheckID, CheckID, PACode, CustID, GeneralID, CriteriaID) );
GO
