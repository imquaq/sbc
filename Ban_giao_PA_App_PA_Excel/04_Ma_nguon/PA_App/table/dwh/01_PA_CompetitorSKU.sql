/* =====================================================================
   Danh sách SKU (Đối thủ)
   Store gốc       : pr_OM_CompetitorInvt
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_COMPETITOR_SKU_DS  ->  DWH.PA_COMPETITOR_SKU_D
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp toàn bộ mỗi lần chạy (TRUNCATE STG), đồng bộ sang DWH theo khóa CompInvtID, xóa mềm bằng IsDeleted/DeletedAt.
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại toàn bộ mỗi lần -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_COMPETITOR_SKU_DS') IS NOT NULL
    DROP TABLE STG.PA_COMPETITOR_SKU_DS;
GO
CREATE TABLE STG.PA_COMPETITOR_SKU_DS
(
    CompInvtID    NVARCHAR(50)    NULL,  -- [Mã Sản Phẩm Đối Thủ] (oti.CompInvtID)
    CompInvtName  NVARCHAR(255)   NULL,  -- [Tên Sản Phẩm Đối Thủ]
    CompID        NVARCHAR(50)    NULL,  -- [Mã Đối Thủ]
    CompName      NVARCHAR(255)   NULL,  -- [Tên Đối Thủ]
    Unit          NVARCHAR(50)    NULL,  -- [Đơn Vị]
    Status        NVARCHAR(50)    NULL,  -- [Trạng Thái] (Đang Hoạt Động / rỗng)
    StatusCode    NVARCHAR(10)    NULL   -- [Mã Trạng Thái] (oti.Status; cột kỹ thuật ngoài spec)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_COMPETITOR_SKU_D') IS NOT NULL
    DROP TABLE DWH.PA_COMPETITOR_SKU_D;
GO
CREATE TABLE DWH.PA_COMPETITOR_SKU_D
(
    CompInvtID    NVARCHAR(50)    NOT NULL,  -- [Mã Sản Phẩm Đối Thủ] (oti.CompInvtID)
    CompInvtName  NVARCHAR(255)   NULL,  -- [Tên Sản Phẩm Đối Thủ]
    CompID        NVARCHAR(50)    NULL,  -- [Mã Đối Thủ]
    CompName      NVARCHAR(255)   NULL,  -- [Tên Đối Thủ]
    Unit          NVARCHAR(50)    NULL,  -- [Đơn Vị]
    Status        NVARCHAR(50)    NULL,  -- [Trạng Thái] (Đang Hoạt Động / rỗng)
    StatusCode    NVARCHAR(10)    NULL,  -- [Mã Trạng Thái] (oti.Status; cột kỹ thuật ngoài spec)
    IsDeleted     BIT             NOT NULL,
    CreatedAt     DATETIME2(0)    NOT NULL,
    UpdatedAt     DATETIME2(0)    NOT NULL,
    DeletedAt     DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = REPLICATE, CLUSTERED INDEX (CompInvtID) );
GO
