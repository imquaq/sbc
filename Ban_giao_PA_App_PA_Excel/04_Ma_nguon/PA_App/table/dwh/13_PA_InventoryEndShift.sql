/* =====================================================================
   Raw Data Tồn kho cuối ca
   Store gốc       : PR_RawdataInventoryReport
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_INVENTORY_END_SHIFT_FS  ->  DWH.PA_INVENTORY_END_SHIFT_F
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp theo kỳ (STG chỉ chứa dữ liệu của lần chạy), đồng bộ sang DWH theo khóa VisitDate, BranchID, PACode, CustID, InvtID, ExpDate;
                     xóa mềm bằng IsDeleted/DeletedAt, giới hạn trong phạm vi VisitDate có trong STG.
   Kiểu chuỗi      : theo kiểu khai báo trong @Result của câu truy vấn nguồn để không lỗi cắt chuỗi khi copy;
                     cột khóa chuỗi giữ NVARCHAR(50) (khóa CLUSTERED INDEX tối đa 900 byte).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_INVENTORY_END_SHIFT_FS') IS NOT NULL
    DROP TABLE STG.PA_INVENTORY_END_SHIFT_FS;
GO
CREATE TABLE STG.PA_INVENTORY_END_SHIFT_FS
(
    AreaCode         NVARCHAR(100)  NULL,      -- [Mã Vùng]
    AreaName         NVARCHAR(500)  NULL,      -- [Tên Vùng]
    BranchID         NVARCHAR(50)   NULL,      -- [Mã Chi Nhánh]
    CpnyName         NVARCHAR(500)  NULL,      -- [Tên Công Ty]
    PASCode          NVARCHAR(100)  NULL,      -- [Mã PAS]
    PASName          NVARCHAR(500)  NULL,      -- [Tên PAS]
    PALCode          NVARCHAR(100)  NULL,      -- [Mã PAL]
    PALName          NVARCHAR(500)  NULL,      -- [Tên PAL]
    ProvinceName     NVARCHAR(500)  NULL,      -- [Tên tỉnh]
    DistrictName     NVARCHAR(500)  NULL,      -- [Tên Quận/Huyện]
    PATypeName       NVARCHAR(500)  NULL,      -- [PATypeName]
    PACode           NVARCHAR(50)   NULL,      -- [Mã PA]
    PAName           NVARCHAR(500)  NULL,      -- [Tên PA]
    VisitDate        DATE           NULL,      -- [Ngày Viếng Thăm]
    CustID           NVARCHAR(50)   NULL,      -- [Mã Điểm Bán]
    CustName         NVARCHAR(500)  NULL,      -- [Tên Điểm Bán]
    SKU              NVARCHAR(100)  NULL,      -- [SKU]
    InvtID           NVARCHAR(50)   NULL,      -- [Mã Sản Phẩm]
    Descr            NVARCHAR(500)  NULL,      -- [Diễn Giải]
    ReportUnit       NVARCHAR(100)  NULL,      -- [Đơn Vị Tính Báo Cáo]
    OpenStock        FLOAT          NULL,      -- [openStock]
    AddStock         FLOAT          NULL,      -- [addStock]
    SellStock        FLOAT          NULL,      -- [sellStock]
    CloseStock       FLOAT          NULL,      -- [closeStock]
    ExpDate          DATE           NULL,      -- [Ngày Hết Hạn]
    SalesAdd         VARCHAR(10)    NULL,      -- [Sales Add] (Yes / No)
    EditSalesVolume  VARCHAR(10)    NULL       -- [Edit Sales Volumn] (Yes / No)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_INVENTORY_END_SHIFT_F') IS NOT NULL
    DROP TABLE DWH.PA_INVENTORY_END_SHIFT_F;
GO
CREATE TABLE DWH.PA_INVENTORY_END_SHIFT_F
(
    AreaCode         NVARCHAR(100)  NULL,      -- [Mã Vùng]
    AreaName         NVARCHAR(500)  NULL,      -- [Tên Vùng]
    BranchID         NVARCHAR(50)   NOT NULL,  -- [Mã Chi Nhánh]
    CpnyName         NVARCHAR(500)  NULL,      -- [Tên Công Ty]
    PASCode          NVARCHAR(100)  NULL,      -- [Mã PAS]
    PASName          NVARCHAR(500)  NULL,      -- [Tên PAS]
    PALCode          NVARCHAR(100)  NULL,      -- [Mã PAL]
    PALName          NVARCHAR(500)  NULL,      -- [Tên PAL]
    ProvinceName     NVARCHAR(500)  NULL,      -- [Tên tỉnh]
    DistrictName     NVARCHAR(500)  NULL,      -- [Tên Quận/Huyện]
    PATypeName       NVARCHAR(500)  NULL,      -- [PATypeName]
    PACode           NVARCHAR(50)   NOT NULL,  -- [Mã PA]
    PAName           NVARCHAR(500)  NULL,      -- [Tên PA]
    VisitDate        DATE           NOT NULL,  -- [Ngày Viếng Thăm]
    CustID           NVARCHAR(50)   NOT NULL,  -- [Mã Điểm Bán]
    CustName         NVARCHAR(500)  NULL,      -- [Tên Điểm Bán]
    SKU              NVARCHAR(100)  NULL,      -- [SKU]
    InvtID           NVARCHAR(50)   NOT NULL,  -- [Mã Sản Phẩm]
    Descr            NVARCHAR(500)  NULL,      -- [Diễn Giải]
    ReportUnit       NVARCHAR(100)  NULL,      -- [Đơn Vị Tính Báo Cáo]
    OpenStock        FLOAT          NULL,      -- [openStock]
    AddStock         FLOAT          NULL,      -- [addStock]
    SellStock        FLOAT          NULL,      -- [sellStock]
    CloseStock       FLOAT          NULL,      -- [closeStock]
    ExpDate          DATE           NOT NULL,  -- [Ngày Hết Hạn]
    SalesAdd         VARCHAR(10)    NULL,      -- [Sales Add] (Yes / No)
    EditSalesVolume  VARCHAR(10)    NULL,      -- [Edit Sales Volumn] (Yes / No)
    IsDeleted        BIT            NOT NULL,
    CreatedAt        DATETIME2(0)   NOT NULL,
    UpdatedAt        DATETIME2(0)   NOT NULL,
    DeletedAt        DATETIME2(0)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (VisitDate, BranchID, PACode, CustID, InvtID, ExpDate) );
GO
