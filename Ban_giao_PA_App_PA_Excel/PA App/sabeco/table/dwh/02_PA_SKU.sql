/* =====================================================================
   Danh sách SKU (SBC)
   Store gốc       : pr_IN_InventoryList
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_SKU_DS  ->  DWH.PA_SKU_D
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp toàn bộ mỗi lần chạy (TRUNCATE STG), đồng bộ sang DWH theo khóa InvtID, xóa mềm bằng IsDeleted/DeletedAt.
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_SKU_DS') IS NOT NULL
    DROP TABLE STG.PA_SKU_DS;
GO
CREATE TABLE STG.PA_SKU_DS
(
    ClassID       NVARCHAR(50)   NULL,      -- [Nhóm]
    InvtID        NVARCHAR(50)   NULL,      -- [Sản Phẩm]
    InvtName      NVARCHAR(500)  NULL,      -- [Tên Sản Phẩm]
    NameForSales  NVARCHAR(500)  NULL,      -- [Tên Dùng Bán Hàng]
    StockingUnit  NVARCHAR(50)   NULL,      -- [Đơn Vị Lưu Kho]
    SalesUnit     NVARCHAR(50)   NULL,      -- [Đơn Vị Bán]
    ReportUnit    NVARCHAR(50)   NULL,      -- [Đơn Vị Tính Báo Cáo]
    CompanyName   NVARCHAR(500)  NULL,      -- [Tên Công Ty]
    CategoryName  NVARCHAR(500)  NULL,      -- [Ngành Hàng]
    SubCatName    NVARCHAR(500)  NULL,      -- [Sub Cat]
    BrandName     NVARCHAR(500)  NULL,      -- [Nhãn Hàng]
    PackType      NVARCHAR(100)  NULL,      -- [Loại Gói]
    PackSize      NVARCHAR(100)  NULL,      -- [Kích Cỡ Gói]
    Capacity      NVARCHAR(100)  NULL,      -- [Sức Chứa]
    SKUCode       NVARCHAR(50)   NULL,      -- [SKU Code]
    SKUName       NVARCHAR(500)  NULL,      -- [SKU Name]
    Status        NVARCHAR(50)   NULL,      -- [Trạng Thái] (Đang Hoạt Động / Ngưng Hoạt Động)
    SubCatCode    NVARCHAR(50)   NULL,      -- [Sub Cat Code] (cột kỹ thuật ngoài spec)
    BrandCode     NVARCHAR(50)   NULL,      -- [Brand Code] (cột kỹ thuật ngoài spec)
    StatusCode    NVARCHAR(10)   NULL       -- [Mã Trạng Thái] (cột kỹ thuật ngoài spec)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_SKU_D') IS NOT NULL
    DROP TABLE DWH.PA_SKU_D;
GO
CREATE TABLE DWH.PA_SKU_D
(
    ClassID       NVARCHAR(50)   NULL,      -- [Nhóm]
    InvtID        NVARCHAR(50)   NOT NULL,  -- [Sản Phẩm]
    InvtName      NVARCHAR(500)  NULL,      -- [Tên Sản Phẩm]
    NameForSales  NVARCHAR(500)  NULL,      -- [Tên Dùng Bán Hàng]
    StockingUnit  NVARCHAR(50)   NULL,      -- [Đơn Vị Lưu Kho]
    SalesUnit     NVARCHAR(50)   NULL,      -- [Đơn Vị Bán]
    ReportUnit    NVARCHAR(50)   NULL,      -- [Đơn Vị Tính Báo Cáo]
    CompanyName   NVARCHAR(500)  NULL,      -- [Tên Công Ty]
    CategoryName  NVARCHAR(500)  NULL,      -- [Ngành Hàng]
    SubCatName    NVARCHAR(500)  NULL,      -- [Sub Cat]
    BrandName     NVARCHAR(500)  NULL,      -- [Nhãn Hàng]
    PackType      NVARCHAR(100)  NULL,      -- [Loại Gói]
    PackSize      NVARCHAR(100)  NULL,      -- [Kích Cỡ Gói]
    Capacity      NVARCHAR(100)  NULL,      -- [Sức Chứa]
    SKUCode       NVARCHAR(50)   NULL,      -- [SKU Code]
    SKUName       NVARCHAR(500)  NULL,      -- [SKU Name]
    Status        NVARCHAR(50)   NULL,      -- [Trạng Thái] (Đang Hoạt Động / Ngưng Hoạt Động)
    SubCatCode    NVARCHAR(50)   NULL,      -- [Sub Cat Code] (cột kỹ thuật ngoài spec)
    BrandCode     NVARCHAR(50)   NULL,      -- [Brand Code] (cột kỹ thuật ngoài spec)
    StatusCode    NVARCHAR(10)   NULL,      -- [Mã Trạng Thái] (cột kỹ thuật ngoài spec)
    IsDeleted     BIT            NOT NULL,
    CreatedAt     DATETIME2(0)   NOT NULL,
    UpdatedAt     DATETIME2(0)   NOT NULL,
    DeletedAt     DATETIME2(0)   NULL
)
WITH ( DISTRIBUTION = REPLICATE, CLUSTERED INDEX (InvtID) );
GO
