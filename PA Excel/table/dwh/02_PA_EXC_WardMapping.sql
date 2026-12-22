/* =====================================================================
   Quy đổi phường/xã (đơn vị hành chính 2 cấp) về tỉnh cũ (3 cấp)
   Nguồn           : file Excel "01. MASTER DATA\Mapping 2 cấp - QUẬN HUYỆN.xlsx", sheet "2 Cap > 3 Cap", dòng tiêu đề A5 (dòng 1-4 là ghi chú, nhóm cột)
   Bảng            : STG.PA_EXC_WARD_MAPPING_DS  ->  DWH.PA_EXC_WARD_MAPPING_D
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : danh mục, nạp toàn bộ mỗi lần, đồng bộ theo khóa WardCode (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_WARD_MAPPING_DS') IS NOT NULL
    DROP TABLE STG.PA_EXC_WARD_MAPPING_DS;
GO
CREATE TABLE STG.PA_EXC_WARD_MAPPING_DS
(
    MappingKey              NVARCHAR(500)   NULL,      -- [Mapping] (công thức = Tỉnh/Thành phố & Phường/Xã)
    SalesAreaName           NVARCHAR(100)   NULL,      -- [Tên Vùng Bán Hàng]
    ProvinceCode            NVARCHAR(50)    NULL,      -- [Mã tỉnh] (địa chỉ mới)
    ProvinceName            NVARCHAR(200)   NULL,      -- [Tỉnh/Thành phố] (địa chỉ mới)
    WardCode                NVARCHAR(50)    NULL,      -- [Mã Phường] (địa chỉ mới)
    WardName                NVARCHAR(200)   NULL,      -- [Phường/Xã] (địa chỉ mới)
    OldProvinceCode         NVARCHAR(50)    NULL,      -- [Mã tỉnh] (địa chỉ cũ (cột G))
    OldProvinceName         NVARCHAR(200)   NULL       -- [Tên Tỉnh] (địa chỉ cũ)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_WARD_MAPPING_D') IS NOT NULL
    DROP TABLE DWH.PA_EXC_WARD_MAPPING_D;
GO
CREATE TABLE DWH.PA_EXC_WARD_MAPPING_D
(
    MappingKey              NVARCHAR(500)   NULL,      -- [Mapping] (công thức = Tỉnh/Thành phố & Phường/Xã)
    SalesAreaName           NVARCHAR(100)   NULL,      -- [Tên Vùng Bán Hàng]
    ProvinceCode            NVARCHAR(50)    NULL,      -- [Mã tỉnh] (địa chỉ mới)
    ProvinceName            NVARCHAR(200)   NULL,      -- [Tỉnh/Thành phố] (địa chỉ mới)
    WardCode                NVARCHAR(50)    NOT NULL,  -- [Mã Phường] (địa chỉ mới)
    WardName                NVARCHAR(200)   NULL,      -- [Phường/Xã] (địa chỉ mới)
    OldProvinceCode         NVARCHAR(50)    NULL,      -- [Mã tỉnh] (địa chỉ cũ (cột G))
    OldProvinceName         NVARCHAR(200)   NULL,      -- [Tên Tỉnh] (địa chỉ cũ)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (WardCode) );
GO