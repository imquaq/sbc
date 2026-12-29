/* =====================================================================
   Danh mục sản phẩm, SKU, brand, hệ số quy đổi
   Nguồn           : file Excel "01. MASTER DATA\Product Mapping.xlsx", sheet "Product", dòng tiêu đề A2 (dòng 1 trống)
   Bảng            : STG.PA_EXC_PRODUCT_MAPPING_DS  ->  DWH.PA_EXC_PRODUCT_MAPPING_D
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : danh mục, nạp toàn bộ mỗi lần, đồng bộ theo khóa ProductCode (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_PRODUCT_MAPPING_DS') IS NOT NULL
    DROP TABLE STG.PA_EXC_PRODUCT_MAPPING_DS;
GO
CREATE TABLE STG.PA_EXC_PRODUCT_MAPPING_DS
(
    ProductGroup            NVARCHAR(50)    NULL,      -- [Nhóm]
    ProductCode             NVARCHAR(50)    NULL,      -- [Sản Phẩm] (vd P00001)
    ProductName             NVARCHAR(200)   NULL,      -- [Tên Sản Phẩm]
    SalesName               NVARCHAR(200)   NULL,      -- [Tên Dùng Bán Hàng]
    StockUnit               NVARCHAR(50)    NULL,      -- [Đơn Vị Lưu Kho]
    SalesUnit               NVARCHAR(50)    NULL,      -- [Đơn Vị Bán]
    ReportUnit              NVARCHAR(50)    NULL,      -- [Đơn Vị Tính Báo Cáo]
    Status                  NVARCHAR(100)   NULL,      -- [Trạng Thái]
    SKUCode                 NVARCHAR(50)    NULL,      -- [SKU Code]
    SKUName                 NVARCHAR(200)   NULL,      -- [SKU Name]
    BrandCode               NVARCHAR(50)    NULL,      -- [Brand Code]
    BrandName               NVARCHAR(100)   NULL,      -- [Brand Name]
    SKUShortName            NVARCHAR(100)   NULL,      -- [SKUs_Short Name]
    SKUGroup                NVARCHAR(100)   NULL,      -- [SKU Group]
    SubBrand                NVARCHAR(100)   NULL,      -- [Sub_Brand]
    SalesFactor             NVARCHAR(100)   NULL,      -- [Hệ số bán]
    VolumePerSalesUnit      NVARCHAR(100)   NULL,      -- [Thể tích trên Đơn vị Bán] (ml)
    ReportFactor            NVARCHAR(100)   NULL,      -- [Hệ số báo cáo] (một số ô lưu dạng chữ, vd "0.5")
    LiterFactor             NVARCHAR(100)   NULL       -- [Hệ số Lít]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_PRODUCT_MAPPING_D') IS NOT NULL
    DROP TABLE DWH.PA_EXC_PRODUCT_MAPPING_D;
GO
CREATE TABLE DWH.PA_EXC_PRODUCT_MAPPING_D
(
    ProductGroup            NVARCHAR(50)    NULL,      -- [Nhóm]
    ProductCode             NVARCHAR(50)    NOT NULL,  -- [Sản Phẩm] (vd P00001)
    ProductName             NVARCHAR(200)   NULL,      -- [Tên Sản Phẩm]
    SalesName               NVARCHAR(200)   NULL,      -- [Tên Dùng Bán Hàng]
    StockUnit               NVARCHAR(50)    NULL,      -- [Đơn Vị Lưu Kho]
    SalesUnit               NVARCHAR(50)    NULL,      -- [Đơn Vị Bán]
    ReportUnit              NVARCHAR(50)    NULL,      -- [Đơn Vị Tính Báo Cáo]
    Status                  NVARCHAR(100)   NULL,      -- [Trạng Thái]
    SKUCode                 NVARCHAR(50)    NULL,      -- [SKU Code]
    SKUName                 NVARCHAR(200)   NULL,      -- [SKU Name]
    BrandCode               NVARCHAR(50)    NULL,      -- [Brand Code]
    BrandName               NVARCHAR(100)   NULL,      -- [Brand Name]
    SKUShortName            NVARCHAR(100)   NULL,      -- [SKUs_Short Name]
    SKUGroup                NVARCHAR(100)   NULL,      -- [SKU Group]
    SubBrand                NVARCHAR(100)   NULL,      -- [Sub_Brand]
    SalesFactor             DECIMAL(18, 4)  NULL,      -- [Hệ số bán]
    VolumePerSalesUnit      DECIMAL(18, 4)  NULL,      -- [Thể tích trên Đơn vị Bán] (ml)
    ReportFactor            DECIMAL(18, 4)  NULL,      -- [Hệ số báo cáo] (một số ô lưu dạng chữ, vd "0.5")
    LiterFactor             DECIMAL(18, 4)  NULL,      -- [Hệ số Lít]
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (ProductCode) );
GO