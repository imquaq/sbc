/* =====================================================================
   Raw Data Sản lượng bán ra
   Store gốc       : PR_RawdataSalesVolumn
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_SALES_VOLUME_FS  ->  DWH.PA_SALES_VOLUME_F
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp theo kỳ (STG chỉ chứa dữ liệu của lần chạy), đồng bộ sang DWH theo khóa OrderNumber, TCCode, PACode, ProductCode, SOUnit, Price;
                     xóa mềm bằng IsDeleted/DeletedAt, giới hạn trong phạm vi OrderDate có trong STG.
   Kiểu chuỗi      : theo kiểu khai báo trong @Result của câu truy vấn nguồn để không lỗi cắt chuỗi khi copy;
                     cột khóa chuỗi giữ NVARCHAR(50) (khóa CLUSTERED INDEX tối đa 900 byte).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_SALES_VOLUME_FS') IS NOT NULL
    DROP TABLE STG.PA_SALES_VOLUME_FS;
GO
CREATE TABLE STG.PA_SALES_VOLUME_FS
(
    OrderDate        DATE            NULL,      -- [Ngày]
    OrderNumber      NVARCHAR(50)    NULL,      -- [Order Number]
    TCCode           NVARCHAR(50)    NULL,      -- [TC Code]
    TCName           NVARCHAR(500)   NULL,      -- [TC Name]
    SalesRegionCode  NVARCHAR(100)   NULL,      -- [Sales Region Code]
    SalesRegion      NVARCHAR(500)   NULL,      -- [Sales Region]
    SalesAreaCode    NVARCHAR(100)   NULL,      -- [Sales Area Code]
    SalesArea        NVARCHAR(500)   NULL,      -- [Sales Area]
    ProvinceCode     NVARCHAR(100)   NULL,      -- [Province Code]
    Province         NVARCHAR(500)   NULL,      -- [Tỉnh/TP]
    WardCode         NVARCHAR(100)   NULL,      -- [Ward Code]
    Ward             NVARCHAR(500)   NULL,      -- [Phường/Xã]
    PACode           NVARCHAR(50)    NULL,      -- [PA Code]
    PAName           NVARCHAR(500)   NULL,      -- [PA Name]
    PAType           NVARCHAR(500)   NULL,      -- [PA Type]
    PALCode          NVARCHAR(100)   NULL,      -- [PAL Code]
    PALName          NVARCHAR(500)   NULL,      -- [PAL Name]
    PASCode          NVARCHAR(100)   NULL,      -- [PAS Code]
    PASName          NVARCHAR(500)   NULL,      -- [PAS Name]
    DMSCode          NVARCHAR(100)   NULL,      -- [Mã DMS-SFA]
    OutletCode       NVARCHAR(100)   NULL,      -- [Outlet Code]
    OutletName       NVARCHAR(500)   NULL,      -- [Outlet Name]
    Address          NVARCHAR(MAX)   NULL,      -- [Địa chỉ]
    ChannelName      NVARCHAR(500)   NULL,      -- [Mã Kênh KH]
    Segment          NVARCHAR(500)   NULL,      -- [Segment]
    SubSegment       NVARCHAR(500)   NULL,      -- [Sub Segment]
    ShiftName        NVARCHAR(500)   NULL,      -- [Tên Ca Làm Việc]
    ProductCode      NVARCHAR(50)    NULL,      -- [Product Code]
    ProductName      NVARCHAR(500)   NULL,      -- [Product Name]
    SubCatCode       NVARCHAR(100)   NULL,      -- [Sub Cat Code]
    SubCatName       NVARCHAR(500)   NULL,      -- [Sub Cat Name]
    BrandCode        NVARCHAR(100)   NULL,      -- [Brand Code]
    BrandName        NVARCHAR(500)   NULL,      -- [Brand Name]
    SKUCode          NVARCHAR(100)   NULL,      -- [SKU Code]
    SKUName          NVARCHAR(500)   NULL,      -- [SKU Name]
    SalesVolume      FLOAT           NULL,      -- [Sản Lượng Bán]
    SOUnit           NVARCHAR(50)    NULL,      -- [Đơn Vị Bán]
    CoefficientCnv   FLOAT           NULL,      -- [Hệ Số Quy Đổi]
    ReportActual     FLOAT           NULL,      -- [Sản Lượng Báo Cáo]
    ReportUnit       NVARCHAR(100)   NULL,      -- [Đơn Vị Báo Cáo]
    Price            FLOAT           NULL,      -- [Giá]
    IsEvent          NVARCHAR(10)    NULL,      -- [IsEvent]
    EventType        NVARCHAR(100)   NULL,      -- [Loại KH]
    OrderRemark      NVARCHAR(MAX)   NULL       -- [Ghi Chú Đơn hàng]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_SALES_VOLUME_F') IS NOT NULL
    DROP TABLE DWH.PA_SALES_VOLUME_F;
GO
CREATE TABLE DWH.PA_SALES_VOLUME_F
(
    OrderDate        DATE            NULL,      -- [Ngày]
    OrderNumber      NVARCHAR(50)    NOT NULL,  -- [Order Number]
    TCCode           NVARCHAR(50)    NOT NULL,  -- [TC Code]
    TCName           NVARCHAR(500)   NULL,      -- [TC Name]
    SalesRegionCode  NVARCHAR(100)   NULL,      -- [Sales Region Code]
    SalesRegion      NVARCHAR(500)   NULL,      -- [Sales Region]
    SalesAreaCode    NVARCHAR(100)   NULL,      -- [Sales Area Code]
    SalesArea        NVARCHAR(500)   NULL,      -- [Sales Area]
    ProvinceCode     NVARCHAR(100)   NULL,      -- [Province Code]
    Province         NVARCHAR(500)   NULL,      -- [Tỉnh/TP]
    WardCode         NVARCHAR(100)   NULL,      -- [Ward Code]
    Ward             NVARCHAR(500)   NULL,      -- [Phường/Xã]
    PACode           NVARCHAR(50)    NOT NULL,  -- [PA Code]
    PAName           NVARCHAR(500)   NULL,      -- [PA Name]
    PAType           NVARCHAR(500)   NULL,      -- [PA Type]
    PALCode          NVARCHAR(100)   NULL,      -- [PAL Code]
    PALName          NVARCHAR(500)   NULL,      -- [PAL Name]
    PASCode          NVARCHAR(100)   NULL,      -- [PAS Code]
    PASName          NVARCHAR(500)   NULL,      -- [PAS Name]
    DMSCode          NVARCHAR(100)   NULL,      -- [Mã DMS-SFA]
    OutletCode       NVARCHAR(100)   NULL,      -- [Outlet Code]
    OutletName       NVARCHAR(500)   NULL,      -- [Outlet Name]
    Address          NVARCHAR(MAX)   NULL,      -- [Địa chỉ]
    ChannelName      NVARCHAR(500)   NULL,      -- [Mã Kênh KH]
    Segment          NVARCHAR(500)   NULL,      -- [Segment]
    SubSegment       NVARCHAR(500)   NULL,      -- [Sub Segment]
    ShiftName        NVARCHAR(500)   NULL,      -- [Tên Ca Làm Việc]
    ProductCode      NVARCHAR(50)    NOT NULL,  -- [Product Code]
    ProductName      NVARCHAR(500)   NULL,      -- [Product Name]
    SubCatCode       NVARCHAR(100)   NULL,      -- [Sub Cat Code]
    SubCatName       NVARCHAR(500)   NULL,      -- [Sub Cat Name]
    BrandCode        NVARCHAR(100)   NULL,      -- [Brand Code]
    BrandName        NVARCHAR(500)   NULL,      -- [Brand Name]
    SKUCode          NVARCHAR(100)   NULL,      -- [SKU Code]
    SKUName          NVARCHAR(500)   NULL,      -- [SKU Name]
    SalesVolume      FLOAT           NULL,      -- [Sản Lượng Bán]
    SOUnit           NVARCHAR(50)    NOT NULL,  -- [Đơn Vị Bán]
    CoefficientCnv   FLOAT           NULL,      -- [Hệ Số Quy Đổi]
    ReportActual     FLOAT           NULL,      -- [Sản Lượng Báo Cáo]
    ReportUnit       NVARCHAR(100)   NULL,      -- [Đơn Vị Báo Cáo]
    Price            FLOAT           NOT NULL,  -- [Giá]
    IsEvent          NVARCHAR(10)    NULL,      -- [IsEvent]
    EventType        NVARCHAR(100)   NULL,      -- [Loại KH]
    OrderRemark      NVARCHAR(MAX)   NULL,      -- [Ghi Chú Đơn hàng]
    IsDeleted        BIT             NOT NULL,
    CreatedAt        DATETIME2(0)    NOT NULL,
    UpdatedAt        DATETIME2(0)    NOT NULL,
    DeletedAt        DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (OrderNumber, TCCode, PACode, ProductCode, SOUnit, Price) );
GO
