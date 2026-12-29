/* =====================================================================
   Từ ngữ hiển thị trên PA Dashboard (tiếng Việt, tiếng Anh, bản ngắn)
   Nguồn           : file Excel "01. MASTER DATA\PA_Dashboard_Wording.xlsx", sheet "WORDING_PBI", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_DASHBOARD_WORDING_DS  ->  DWH.PA_EXC_DASHBOARD_WORDING_D
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel.
   Cách nạp        : danh mục, nạp toàn bộ mỗi lần, đồng bộ theo khóa WordingID (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_DASHBOARD_WORDING_DS') IS NOT NULL
    DROP TABLE STG.PA_EXC_DASHBOARD_WORDING_DS;
GO
CREATE TABLE STG.PA_EXC_DASHBOARD_WORDING_DS
(
    WordingID               NVARCHAR(100)   NULL,      -- [Wording_ID] (vd Mob_P1_001)
    Version                 NVARCHAR(100)   NULL,      -- [Version] (Mobile / Desktop)
    KPI                     NVARCHAR(200)   NULL,      -- [KPI] (vd PA PERFORMANCE)
    PageName                NVARCHAR(500)   NULL,      -- [Ten_Page] (tên trang báo cáo)
    ImageName               NVARCHAR(500)   NULL,      -- [Hinh_anh] (tên hình; phần lớn trống)
    CurrentText             NVARCHAR(4000)  NULL,      -- [Ten_hien_tai] (nội dung đang dùng)
    FinalVI                 NVARCHAR(4000)  NULL,      -- [Final_VI] (bản chốt tiếng Việt)
    FinalEN                 NVARCHAR(4000)  NULL,      -- [Final_EN] (bản chốt tiếng Anh)
    ShortVI                 NVARCHAR(4000)  NULL,      -- [Short_VI] (bản ngắn tiếng Việt)
    ShortEN                 NVARCHAR(4000)  NULL,      -- [Short_EN] (bản ngắn tiếng Anh)
    DraftNote               NVARCHAR(4000)  NULL       -- [Note_Filled_From_Draft] (ghi chú)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_DASHBOARD_WORDING_D') IS NOT NULL
    DROP TABLE DWH.PA_EXC_DASHBOARD_WORDING_D;
GO
CREATE TABLE DWH.PA_EXC_DASHBOARD_WORDING_D
(
    WordingID               NVARCHAR(50)    NOT NULL,  -- [Wording_ID] (vd Mob_P1_001)
    Version                 NVARCHAR(50)    NULL,      -- [Version] (Mobile / Desktop)
    KPI                     NVARCHAR(100)   NULL,      -- [KPI] (vd PA PERFORMANCE)
    PageName                NVARCHAR(200)   NULL,      -- [Ten_Page] (tên trang báo cáo)
    ImageName               NVARCHAR(200)   NULL,      -- [Hinh_anh] (tên hình; phần lớn trống)
    CurrentText             NVARCHAR(1000)  NULL,      -- [Ten_hien_tai] (nội dung đang dùng)
    FinalVI                 NVARCHAR(1000)  NULL,      -- [Final_VI] (bản chốt tiếng Việt)
    FinalEN                 NVARCHAR(1000)  NULL,      -- [Final_EN] (bản chốt tiếng Anh)
    ShortVI                 NVARCHAR(1000)  NULL,      -- [Short_VI] (bản ngắn tiếng Việt)
    ShortEN                 NVARCHAR(1000)  NULL,      -- [Short_EN] (bản ngắn tiếng Anh)
    DraftNote               NVARCHAR(1000)  NULL,      -- [Note_Filled_From_Draft] (ghi chú)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (WordingID) );
GO