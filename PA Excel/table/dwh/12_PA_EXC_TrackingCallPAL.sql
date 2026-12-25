/* =====================================================================
   Tracking Call theo tháng của PAL: chỉ số call, giờ và 6 tiêu chí đánh giá
   Nguồn           : file Excel "02. RAW DATA\Tracking Call (T1-T10-2026).xlsx", sheet "Tracking Call PAL", dòng tiêu đề A2 (dòng 1 trống)
   Bảng            : STG.PA_EXC_TRACKING_CALL_PAL_FS  ->  DWH.PA_EXC_TRACKING_CALL_PAL_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa ReportYear, ReportMonth, PALCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_TRACKING_CALL_PAL_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_TRACKING_CALL_PAL_FS;
GO
CREATE TABLE STG.PA_EXC_TRACKING_CALL_PAL_FS
(
    ReportYear                NVARCHAR(4000)  NULL,      -- [Năm]
    ReportMonth               NVARCHAR(4000)  NULL,      -- [Tháng] (lưu dạng chữ, vd "01")
    SalesAreaName             NVARCHAR(4000)  NULL,      -- [Sales Area]
    PASCode                   NVARCHAR(4000)  NULL,      -- [PAS Code]
    PASName                   NVARCHAR(4000)  NULL,      -- [PAS Name]
    PALCode                   NVARCHAR(4000)  NULL,      -- [PAL Code]
    PALName                   NVARCHAR(4000)  NULL,      -- [PAL Name]
    Status                    NVARCHAR(4000)  NULL,      -- [Trạng thái hoạt động]
    RequiredVisitRate         NVARCHAR(4000)  NULL,      -- [% PA phải được viếng thăm bởi PAL] (tỷ lệ 0-1)
    TargetCall                NVARCHAR(4000)  NULL,      -- [Chỉ tiêu số Call/tháng]
    ActualCall                NVARCHAR(4000)  NULL,      -- [Thực tế số Call/tháng]
    CallAchievementRate       NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 4: % Thực đạt] (tỷ lệ, 1 = 100%)
    AvgCallPerDay             NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 2: Trung bình số Call/ngày]
    LowCallDays               NVARCHAR(4000)  NULL,      -- [Số ngày có <= 5 call/ngày KHÔNG tính thứ Hai]
    LowCallDaysRate           NVARCHAR(4000)  NULL,      -- [% Số ngày có <=5 call/ngày KHÔNG tính thứ Hai]
    TotalMarketHours          NVARCHAR(4000)  NULL,      -- [Tổng giờ đi thị trường /tháng KHÔNG tính thứ Hai]
    CallDays                  NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 5: Số ngày có call trong tháng (KHÔNG tính thứ Hai T8)]
    AvgHoursPerDay            NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 1: Trung bình số giờ/ngày]
    LowHourDays               NVARCHAR(4000)  NULL,      -- [Số ngày có trung bình giờ/ngày <5h/ngày KHÔNG tính thứ Hai]
    LowHourDaysRate           NVARCHAR(4000)  NULL,      -- [% Số ngày có trung bình giờ/ngày <5h/ngày KHÔNG tính thứ Hai]
    TotalInstoreHours         NVARCHAR(4000)  NULL,      -- [Tổng giờ tại quán trong tháng Time INSTORE]
    ShortCallCount            NVARCHAR(4000)  NULL,      -- [Số call có thời gian tại quán < 20 phút KHÔNG tính thứ Hai]
    ShortCallRate             NVARCHAR(4000)  NULL,      -- [% Số call có tgian tại quán < 20 phút KHÔNG tính thứ Hai]
    AvgInstoreMinutesPerCall  NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 3: Trung bình phút/call tại quán (Tổng giờ tại quán/Tổng call)]
    TravelHours               NVARCHAR(4000)  NULL,      -- [Thời gian di chuyển Time TRAVEL]
    AvgMinutesPerCall         NVARCHAR(4000)  NULL,      -- [Trung bình số phút/call Average # minute/call]
    VisitedRate               NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 6: % PA được viếng thăm bởi PAL] (tỷ lệ 0-1)
    ManagedCount              NVARCHAR(4000)  NULL,      -- [PA do PAL quản lý]
    VisitedCount              NVARCHAR(4000)  NULL,      -- [PA được viếng thăm]
    Criteria1Passed           NVARCHAR(4000)  NULL,      -- [Tiêu chí 1] (1: Đạt, 0: Không đạt)
    Criteria2Passed           NVARCHAR(4000)  NULL,      -- [Tiêu chí 2]
    Criteria3Passed           NVARCHAR(4000)  NULL,      -- [Tiêu chí 3]
    Criteria4Passed           NVARCHAR(4000)  NULL,      -- [Tiêu chí 4]
    Criteria5Passed           NVARCHAR(4000)  NULL,      -- [Tiêu chí 5]
    Criteria6Passed           NVARCHAR(4000)  NULL,      -- [Tiêu chí 6]
    MonthlyResultRate         NVARCHAR(4000)  NULL,      -- [KẾT QUẢ ĐÁNH GIÁ THÁNG (%) tiêu chí đạt /6 tiêu chí] (tỷ lệ 0-1)
    TotalCriteria             NVARCHAR(4000)  NULL       -- [Tổng số tiêu chí] (5 hoặc 6)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_TRACKING_CALL_PAL_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_TRACKING_CALL_PAL_F;
GO
CREATE TABLE DWH.PA_EXC_TRACKING_CALL_PAL_F
(
    ReportYear                INT             NOT NULL,  -- [Năm]
    ReportMonth               INT             NOT NULL,  -- [Tháng] (lưu dạng chữ, vd "01")
    SalesAreaName             NVARCHAR(100)   NULL,      -- [Sales Area]
    PASCode                   NVARCHAR(50)    NULL,      -- [PAS Code]
    PASName                   NVARCHAR(200)   NULL,      -- [PAS Name]
    PALCode                   NVARCHAR(50)    NOT NULL,  -- [PAL Code]
    PALName                   NVARCHAR(200)   NULL,      -- [PAL Name]
    Status                    NVARCHAR(100)   NULL,      -- [Trạng thái hoạt động]
    RequiredVisitRate         DECIMAL(18, 6)  NULL,      -- [% PA phải được viếng thăm bởi PAL] (tỷ lệ 0-1)
    TargetCall                INT             NULL,      -- [Chỉ tiêu số Call/tháng]
    ActualCall                INT             NULL,      -- [Thực tế số Call/tháng]
    CallAchievementRate       DECIMAL(18, 6)  NULL,      -- [TIÊU CHÍ 4: % Thực đạt] (tỷ lệ, 1 = 100%)
    AvgCallPerDay             DECIMAL(18, 6)  NULL,      -- [TIÊU CHÍ 2: Trung bình số Call/ngày]
    LowCallDays               INT             NULL,      -- [Số ngày có <= 5 call/ngày KHÔNG tính thứ Hai]
    LowCallDaysRate           DECIMAL(18, 6)  NULL,      -- [% Số ngày có <=5 call/ngày KHÔNG tính thứ Hai]
    TotalMarketHours          DECIMAL(18, 6)  NULL,      -- [Tổng giờ đi thị trường /tháng KHÔNG tính thứ Hai]
    CallDays                  INT             NULL,      -- [TIÊU CHÍ 5: Số ngày có call trong tháng (KHÔNG tính thứ Hai T8)]
    AvgHoursPerDay            DECIMAL(18, 6)  NULL,      -- [TIÊU CHÍ 1: Trung bình số giờ/ngày]
    LowHourDays               INT             NULL,      -- [Số ngày có trung bình giờ/ngày <5h/ngày KHÔNG tính thứ Hai]
    LowHourDaysRate           DECIMAL(18, 6)  NULL,      -- [% Số ngày có trung bình giờ/ngày <5h/ngày KHÔNG tính thứ Hai]
    TotalInstoreHours         DECIMAL(18, 6)  NULL,      -- [Tổng giờ tại quán trong tháng Time INSTORE]
    ShortCallCount            INT             NULL,      -- [Số call có thời gian tại quán < 20 phút KHÔNG tính thứ Hai]
    ShortCallRate             DECIMAL(18, 6)  NULL,      -- [% Số call có tgian tại quán < 20 phút KHÔNG tính thứ Hai]
    AvgInstoreMinutesPerCall  DECIMAL(18, 6)  NULL,      -- [TIÊU CHÍ 3: Trung bình phút/call tại quán (Tổng giờ tại quán/Tổng call)]
    TravelHours               DECIMAL(18, 6)  NULL,      -- [Thời gian di chuyển Time TRAVEL]
    AvgMinutesPerCall         DECIMAL(18, 6)  NULL,      -- [Trung bình số phút/call Average # minute/call]
    VisitedRate               DECIMAL(18, 6)  NULL,      -- [TIÊU CHÍ 6: % PA được viếng thăm bởi PAL] (tỷ lệ 0-1)
    ManagedCount              INT             NULL,      -- [PA do PAL quản lý]
    VisitedCount              INT             NULL,      -- [PA được viếng thăm]
    Criteria1Passed           INT             NULL,      -- [Tiêu chí 1] (1: Đạt, 0: Không đạt)
    Criteria2Passed           INT             NULL,      -- [Tiêu chí 2]
    Criteria3Passed           INT             NULL,      -- [Tiêu chí 3]
    Criteria4Passed           INT             NULL,      -- [Tiêu chí 4]
    Criteria5Passed           INT             NULL,      -- [Tiêu chí 5]
    Criteria6Passed           INT             NULL,      -- [Tiêu chí 6]
    MonthlyResultRate         DECIMAL(18, 6)  NULL,      -- [KẾT QUẢ ĐÁNH GIÁ THÁNG (%) tiêu chí đạt /6 tiêu chí] (tỷ lệ 0-1)
    TotalCriteria             INT             NULL,      -- [Tổng số tiêu chí] (5 hoặc 6)
    IsDeleted                 BIT             NOT NULL,
    CreatedAt                 DATETIME2(0)    NOT NULL,
    UpdatedAt                 DATETIME2(0)    NOT NULL,
    DeletedAt                 DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (ReportYear, ReportMonth, PALCode) );
GO