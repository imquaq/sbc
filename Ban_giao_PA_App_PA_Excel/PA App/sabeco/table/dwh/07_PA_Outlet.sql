/* =====================================================================
   Danh sách Điểm bán
   Store gốc       : pr_OM_MasterCustList_Rawdata
   Spec            : PAAPP_Spec.xlsx
   Bảng            : STG.PA_OUTLET_DS  ->  DWH.PA_OUTLET_D
   Tên cột         : tiếng Anh PascalCase, trùng tên cột trả về của câu truy vấn nguồn (thư mục query);
                     comment cuối dòng là tên cột gốc (tiếng Việt) trong store cũ (dùng khi map ở ADF).
   Cách nạp        : nạp toàn bộ mỗi lần chạy (TRUNCATE STG), đồng bộ sang DWH theo khóa BranchID, CustID (BranchID có thể NULL), xóa mềm bằng IsDeleted/DeletedAt.
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy -> drop & tạo lại để cập nhật cấu trúc) ---------- */
IF OBJECT_ID(N'STG.PA_OUTLET_DS') IS NOT NULL
    DROP TABLE STG.PA_OUTLET_DS;
GO
CREATE TABLE STG.PA_OUTLET_DS
(
    SalesRegionCode       NVARCHAR(50)    NULL,      -- [Mã Miền Bán Hàng]
    SalesRegionName       NVARCHAR(500)   NULL,      -- [Tên Miền Bán Hàng]
    SalesAreaCode         NVARCHAR(50)    NULL,      -- [Mã Vùng Bán Hàng]
    SalesAreaName         NVARCHAR(500)   NULL,      -- [Tên Vùng Bán Hàng]
    ProvinceCode          NVARCHAR(500)   NULL,      -- [Mã Tỉnh]
    ProvinceName          NVARCHAR(4000)  NULL,      -- [Tên Tỉnh]
    WardCode              NVARCHAR(500)   NULL,      -- [Mã Phường Xã]
    WardName              NVARCHAR(4000)  NULL,      -- [Tên Phường Xã]
    BranchID              NVARCHAR(50)    NULL,      -- [Mã Chi Nhánh]
    BranchName            NVARCHAR(500)   NULL,      -- [Tên Chi Nhánh]
    CustID                NVARCHAR(50)    NULL,      -- [Mã Điểm Bán]
    CustName              NVARCHAR(500)   NULL,      -- [Tên Điểm Bán]
    ContactPerson         NVARCHAR(500)   NULL,      -- [Người liên lạc]
    MultiplePA            NVARCHAR(10)    NULL,      -- [Nhiều PA] (Yes / No)
    RefCustID             NVARCHAR(50)    NULL,      -- [Mã DMS-SFA]
    Address               NVARCHAR(4000)  NULL,      -- [Địa chỉ]
    Phone                 NVARCHAR(100)   NULL,      -- [Số Điện Thoại]
    Channel               NVARCHAR(500)   NULL,      -- [Mã Kênh KH]
    ShopType              NVARCHAR(500)   NULL,      -- [Occasion Group]
    Segment               NVARCHAR(500)   NULL,      -- [Segment]
    SubSegment            NVARCHAR(500)   NULL,      -- [Sub Segment]
    OutletClassification  NVARCHAR(500)   NULL,      -- [OutletClassification]
    OutletSegment         NVARCHAR(500)   NULL,      -- [Outlet Segment]
    TaxRegNbr             NVARCHAR(100)   NULL,      -- [Mã Số Thuế]
    CrtdUser              NVARCHAR(100)   NULL,      -- [Người Khởi tạo]
    CrtdDatetime          DATETIME2(0)    NULL,      -- [Ngày Tạo]
    LUpdUser              NVARCHAR(100)   NULL,      -- [Người Cập Nhật]
    LUpdDatetime          DATETIME2(0)    NULL,      -- [Ngày Hoàn Tất]
    Status                NVARCHAR(100)   NULL,      -- [Trạng Thái]
    Image                 NVARCHAR(4000)  NULL,      -- [Hình Ảnh] (có SAS token, làm mới mỗi lần nạp)
    Latitude              DECIMAL(11, 7)  NULL,      -- [Vĩ độ]
    Longitude             DECIMAL(11, 7)  NULL,      -- [Longtitude]
    IsEvent               NVARCHAR(10)    NULL,      -- [isEvent]
    EventCode             NVARCHAR(10)    NULL,      -- [EventCode]
    EventType             NVARCHAR(100)   NULL,      -- [Loại KH]
    StatusCode            NVARCHAR(10)    NULL       -- [Mã Trạng Thái] (cột kỹ thuật ngoài spec)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_OUTLET_D') IS NOT NULL
    DROP TABLE DWH.PA_OUTLET_D;
GO
CREATE TABLE DWH.PA_OUTLET_D
(
    SalesRegionCode       NVARCHAR(50)    NULL,      -- [Mã Miền Bán Hàng]
    SalesRegionName       NVARCHAR(500)   NULL,      -- [Tên Miền Bán Hàng]
    SalesAreaCode         NVARCHAR(50)    NULL,      -- [Mã Vùng Bán Hàng]
    SalesAreaName         NVARCHAR(500)   NULL,      -- [Tên Vùng Bán Hàng]
    ProvinceCode          NVARCHAR(500)   NULL,      -- [Mã Tỉnh]
    ProvinceName          NVARCHAR(4000)  NULL,      -- [Tên Tỉnh]
    WardCode              NVARCHAR(500)   NULL,      -- [Mã Phường Xã]
    WardName              NVARCHAR(4000)  NULL,      -- [Tên Phường Xã]
    BranchID              NVARCHAR(50)    NULL,      -- [Mã Chi Nhánh]
    BranchName            NVARCHAR(500)   NULL,      -- [Tên Chi Nhánh]
    CustID                NVARCHAR(50)    NOT NULL,  -- [Mã Điểm Bán]
    CustName              NVARCHAR(500)   NULL,      -- [Tên Điểm Bán]
    ContactPerson         NVARCHAR(500)   NULL,      -- [Người liên lạc]
    MultiplePA            NVARCHAR(10)    NULL,      -- [Nhiều PA] (Yes / No)
    RefCustID             NVARCHAR(50)    NULL,      -- [Mã DMS-SFA]
    Address               NVARCHAR(4000)  NULL,      -- [Địa chỉ]
    Phone                 NVARCHAR(100)   NULL,      -- [Số Điện Thoại]
    Channel               NVARCHAR(500)   NULL,      -- [Mã Kênh KH]
    ShopType              NVARCHAR(500)   NULL,      -- [Occasion Group]
    Segment               NVARCHAR(500)   NULL,      -- [Segment]
    SubSegment            NVARCHAR(500)   NULL,      -- [Sub Segment]
    OutletClassification  NVARCHAR(500)   NULL,      -- [OutletClassification]
    OutletSegment         NVARCHAR(500)   NULL,      -- [Outlet Segment]
    TaxRegNbr             NVARCHAR(100)   NULL,      -- [Mã Số Thuế]
    CrtdUser              NVARCHAR(100)   NULL,      -- [Người Khởi tạo]
    CrtdDatetime          DATETIME2(0)    NULL,      -- [Ngày Tạo]
    LUpdUser              NVARCHAR(100)   NULL,      -- [Người Cập Nhật]
    LUpdDatetime          DATETIME2(0)    NULL,      -- [Ngày Hoàn Tất]
    Status                NVARCHAR(100)   NULL,      -- [Trạng Thái]
    Image                 NVARCHAR(4000)  NULL,      -- [Hình Ảnh] (có SAS token, làm mới mỗi lần nạp)
    Latitude              DECIMAL(11, 7)  NULL,      -- [Vĩ độ]
    Longitude             DECIMAL(11, 7)  NULL,      -- [Longtitude]
    IsEvent               NVARCHAR(10)    NULL,      -- [isEvent]
    EventCode             NVARCHAR(10)    NULL,      -- [EventCode]
    EventType             NVARCHAR(100)   NULL,      -- [Loại KH]
    StatusCode            NVARCHAR(10)    NULL,      -- [Mã Trạng Thái] (cột kỹ thuật ngoài spec)
    IsDeleted             BIT             NOT NULL,
    CreatedAt             DATETIME2(0)    NOT NULL,
    UpdatedAt             DATETIME2(0)    NOT NULL,
    DeletedAt             DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (BranchID, CustID) );
GO