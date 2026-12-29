/* =====================================================================
   Danh sách user xem báo cáo PA Dashboard
   Nguồn           : file Excel "01. MASTER DATA\Danh sách User xem báo cáo PA Dashboard.xlsx", sheet "Sheet1", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_DASHBOARD_USER_DS  ->  DWH.PA_EXC_DASHBOARD_USER_D
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : danh mục, nạp toàn bộ mỗi lần, đồng bộ theo khóa EmployeeCode (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_DASHBOARD_USER_DS') IS NOT NULL
    DROP TABLE STG.PA_EXC_DASHBOARD_USER_DS;
GO
CREATE TABLE STG.PA_EXC_DASHBOARD_USER_DS
(
    EmployeeCode            NVARCHAR(50)    NULL,      -- [Mã nhân viên] (có mã số và mã chữ, vd PAL-Z120001172)
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên nhân viên]
    Email                   NVARCHAR(320)   NULL,      -- [Email]
    Role                    NVARCHAR(50)    NULL,      -- [Role] (PAS / PAL / PAM)
    Status                  NVARCHAR(50)    NULL       -- [TrangThai] (Active / Inactive)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_DASHBOARD_USER_D') IS NOT NULL
    DROP TABLE DWH.PA_EXC_DASHBOARD_USER_D;
GO
CREATE TABLE DWH.PA_EXC_DASHBOARD_USER_D
(
    EmployeeCode            NVARCHAR(50)    NOT NULL,  -- [Mã nhân viên] (có mã số và mã chữ, vd PAL-Z120001172)
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên nhân viên]
    Email                   NVARCHAR(320)   NULL,      -- [Email]
    Role                    NVARCHAR(50)    NULL,      -- [Role] (PAS / PAL / PAM)
    Status                  NVARCHAR(50)    NULL,      -- [TrangThai] (Active / Inactive)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (EmployeeCode) );
GO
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
/* =====================================================================
   Mã ngân sách chi phí PA / PAL
   Nguồn           : file Excel "01. MASTER DATA\Mapping chi phí.xlsx", sheet "Budget Code", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_BRAVO_BUDGET_CODE_DS  ->  DWH.PA_EXC_BRAVO_BUDGET_CODE_D
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : danh mục, nạp toàn bộ mỗi lần, đồng bộ theo khóa BudgetCode (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_BRAVO_BUDGET_CODE_DS') IS NOT NULL
    DROP TABLE STG.PA_EXC_BRAVO_BUDGET_CODE_DS;
GO
CREATE TABLE STG.PA_EXC_BRAVO_BUDGET_CODE_DS
(
    BudgetCode              NVARCHAR(50)    NULL,      -- [Mã]
    BudgetName              NVARCHAR(500)   NULL,      -- [Tên]
    CostCode                NVARCHAR(50)    NULL,      -- [CODE] (vd A1.1)
    StaffType               NVARCHAR(50)    NULL,      -- [TYPE] (PA / PAL)
    CostGroup               NVARCHAR(200)   NULL       -- [NHÓM CHI PHÍ]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_BRAVO_BUDGET_CODE_D') IS NOT NULL
    DROP TABLE DWH.PA_EXC_BRAVO_BUDGET_CODE_D;
GO
CREATE TABLE DWH.PA_EXC_BRAVO_BUDGET_CODE_D
(
    BudgetCode              NVARCHAR(50)    NOT NULL,  -- [Mã]
    BudgetName              NVARCHAR(500)   NULL,      -- [Tên]
    CostCode                NVARCHAR(50)    NULL,      -- [CODE] (vd A1.1)
    StaffType               NVARCHAR(50)    NULL,      -- [TYPE] (PA / PAL)
    CostGroup               NVARCHAR(200)   NULL,      -- [NHÓM CHI PHÍ]
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (BudgetCode) );
GO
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
/* =====================================================================
   Chỉ tiêu call / visit theo tháng của PAS, PAL
   Nguồn           : file Excel "01. MASTER DATA\Chỉ tiêu - Giải trình - Thêm giờ CICO.xlsx", sheet "Chi tiêu Call Visit", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_CALL_VISIT_TARGET_FS  ->  DWH.PA_EXC_CALL_VISIT_TARGET_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa MonthDate, EmployeeCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_CALL_VISIT_TARGET_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_CALL_VISIT_TARGET_FS;
GO
CREATE TABLE STG.PA_EXC_CALL_VISIT_TARGET_FS
(
    MonthDate               NVARCHAR(100)   NULL,      -- [Tháng-Năm] (ngày đầu tháng; Excel lưu số ngày (vd 46235 = 2026-08-01))
    EmployeeCode            NVARCHAR(50)    NULL,      -- [Mã Nhân Viên]
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên Nhân viên]
    Position                NVARCHAR(100)   NULL,      -- [Chức vụ] (PA Supervisor / PA Leader)
    TargetCallPerDay        NVARCHAR(100)   NULL,      -- [Chỉ tiêu số call trung bình/ngày]
    TargetCallDaysPerMonth  NVARCHAR(100)   NULL,      -- [Chi tiêu số ngày có call/ tháng]
    TargetHoursPerDay       NVARCHAR(100)   NULL,      -- [Chi tiêu số giờ trung bình/ngày]
    ExtraExcludedDays       NVARCHAR(100)   NULL,      -- [Loại trừ thêm ngày <4/5h cho PAL đi tuyến huyện (Số ngày)]
    ExcludedDaysUnderHours  NVARCHAR(100)   NULL,      -- [LOẠI TRỪ < 5h / 4h (Số ngày)]
    ExcludedWorkDays        NVARCHAR(500)   NULL       -- [Loại trừ ngày công (Ghi chú)] (loại trừ nguyên ngày công: PAL không CI/CO điểm bán nào)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_CALL_VISIT_TARGET_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_CALL_VISIT_TARGET_F;
GO
CREATE TABLE DWH.PA_EXC_CALL_VISIT_TARGET_F
(
    MonthDate               DATE            NOT NULL,  -- [Tháng-Năm] (ngày đầu tháng; Excel lưu số ngày (vd 46235 = 2026-08-01))
    EmployeeCode            NVARCHAR(50)    NOT NULL,  -- [Mã Nhân Viên]
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên Nhân viên]
    Position                NVARCHAR(100)   NULL,      -- [Chức vụ] (PA Supervisor / PA Leader)
    TargetCallPerDay        INT             NULL,      -- [Chỉ tiêu số call trung bình/ngày]
    TargetCallDaysPerMonth  INT             NULL,      -- [Chi tiêu số ngày có call/ tháng]
    TargetHoursPerDay       DECIMAL(9, 2)   NULL,      -- [Chi tiêu số giờ trung bình/ngày]
    ExtraExcludedDays       INT             NULL,      -- [Loại trừ thêm ngày <4/5h cho PAL đi tuyến huyện (Số ngày)]
    ExcludedDaysUnderHours  INT             NULL,      -- [LOẠI TRỪ < 5h / 4h (Số ngày)]
    ExcludedWorkDays        INT             NULL,      -- [Loại trừ ngày công (Ghi chú)] (loại trừ nguyên ngày công: PAL không CI/CO điểm bán nào)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (MonthDate, EmployeeCode) );
GO
/* =====================================================================
   Giải trình loại trừ call
   Nguồn           : file Excel "01. MASTER DATA\Chỉ tiêu - Giải trình - Thêm giờ CICO.xlsx", sheet "Giải trình loại trừ call", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_CALL_EXCLUSION_FS  ->  DWH.PA_EXC_CALL_EXCLUSION_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo ngày, đồng bộ theo khóa EmployeeCode, ExplanationDate, ExclusionType; xóa mềm trong khoảng ngày có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_CALL_EXCLUSION_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_CALL_EXCLUSION_FS;
GO
CREATE TABLE STG.PA_EXC_CALL_EXCLUSION_FS
(
    EmployeeCode            NVARCHAR(50)    NULL,      -- [Mã Nhân Viên]
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên Nhân viên]
    Position                NVARCHAR(100)   NULL,      -- [Chức vụ]
    ExclusionType           NVARCHAR(200)   NULL,      -- [Loại giải trình]
    ExclusionReason         NVARCHAR(200)   NULL,      -- [Lý do giải trình]
    Note                    NVARCHAR(1000)  NULL,      -- [Ghi chú]
    ExplanationDate         NVARCHAR(100)   NULL,      -- [Ngày giải trình] (Excel lưu số ngày)
    AttachmentImage         NVARCHAR(4000)  NULL       -- [Hình ảnh đính kèm] (file mẫu chưa có dữ liệu)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_CALL_EXCLUSION_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_CALL_EXCLUSION_F;
GO
CREATE TABLE DWH.PA_EXC_CALL_EXCLUSION_F
(
    EmployeeCode            NVARCHAR(50)    NOT NULL,  -- [Mã Nhân Viên]
    EmployeeName            NVARCHAR(200)   NULL,      -- [Tên Nhân viên]
    Position                NVARCHAR(100)   NULL,      -- [Chức vụ]
    ExclusionType           NVARCHAR(200)   NOT NULL,  -- [Loại giải trình]
    ExclusionReason         NVARCHAR(200)   NULL,      -- [Lý do giải trình]
    Note                    NVARCHAR(1000)  NULL,      -- [Ghi chú]
    ExplanationDate         DATE            NOT NULL,  -- [Ngày giải trình] (Excel lưu số ngày)
    AttachmentImage         NVARCHAR(4000)  NULL,      -- [Hình ảnh đính kèm] (file mẫu chưa có dữ liệu)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (EmployeeCode, ExplanationDate, ExclusionType) );
GO
/* =====================================================================
   Cộng thêm giờ check-in / check-out (CICO)
   Nguồn           : file Excel "01. MASTER DATA\Chỉ tiêu - Giải trình - Thêm giờ CICO.xlsx", sheet "Cộng thêm giờ CICO", dòng tiêu đề A1 (tiêu đề có khoảng trắng đầu, cần trim khi map)
   Bảng            : STG.PA_EXC_CICO_EXTRA_HOUR_FS  ->  DWH.PA_EXC_CICO_EXTRA_HOUR_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo ngày, đồng bộ theo khóa PACode, OutletCode, WorkingDay, CheckinTime; xóa mềm trong khoảng ngày có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_CICO_EXTRA_HOUR_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_CICO_EXTRA_HOUR_FS;
GO
CREATE TABLE STG.PA_EXC_CICO_EXTRA_HOUR_FS
(
    BranchCode              NVARCHAR(50)    NULL,      -- [Branch Code]
    BranchName              NVARCHAR(500)   NULL,      -- [Branch Name]
    SalesRegion             NVARCHAR(50)    NULL,      -- [Sales Region]
    SalesArea               NVARCHAR(100)   NULL,      -- [Sales Area]
    ProvinceName            NVARCHAR(200)   NULL,      -- [Tỉnh/TP]
    WardName                NVARCHAR(200)   NULL,      -- [Phường/Xã]
    OutletCode              NVARCHAR(50)    NULL,      -- [Outlet]
    OutletName              NVARCHAR(500)   NULL,      -- [Outlet Name]
    PACode                  NVARCHAR(50)    NULL,      -- [PA Code]
    PAName                  NVARCHAR(200)   NULL,      -- [PA Name]
    PAType                  NVARCHAR(100)   NULL,      -- [PA Type]
    PALCode                 NVARCHAR(50)    NULL,      -- [PAL Code] (có giá trị "Vacancy")
    PALName                 NVARCHAR(200)   NULL,      -- [PAL Name]
    PASCode                 NVARCHAR(50)    NULL,      -- [PAS Code] (có giá trị "Vacancy")
    PASName                 NVARCHAR(200)   NULL,      -- [PAS Name]
    WorkingDay              NVARCHAR(100)   NULL,      -- [Working Day] (Excel lưu số ngày)
    WorkingShiftCode        NVARCHAR(50)    NULL,      -- [Working Shift Code]
    StartTime               NVARCHAR(100)   NULL,      -- [Start Time] (chuỗi hh:mm:ss)
    EndTime                 NVARCHAR(100)   NULL,      -- [End Time] (chuỗi hh:mm:ss)
    PAAbsent                NVARCHAR(100)   NULL,      -- [PA Absent]
    OutletOperation         NVARCHAR(50)    NULL,      -- [Outlet Operation]
    CheckinTime             NVARCHAR(100)   NULL,      -- [Checkin Time] (chuỗi hh:mm:ss)
    CheckoutTime            NVARCHAR(100)   NULL,      -- [Checkout Time] (chuỗi hh:mm:ss)
    TotalWorkingHour        NVARCHAR(100)   NULL,      -- [Total Woking Time(hour)]
    CheckinLatitude         NVARCHAR(100)   NULL,      -- [Checkin Latitude] (lưu dạng chữ)
    CheckinLongitude        NVARCHAR(100)   NULL,      -- [Checkin Longitude] (lưu dạng chữ)
    CheckoutLatitude        NVARCHAR(100)   NULL,      -- [Checkout Latitude] (lưu dạng chữ)
    CheckoutLongitude       NVARCHAR(100)   NULL,      -- [Checkout Longitude] (lưu dạng chữ)
    CheckinNote             NVARCHAR(1000)  NULL,      -- [Ghi Chú Checkin]
    CheckoutNote            NVARCHAR(1000)  NULL,      -- [Ghi Chú Checkout]
    IsEvent                 NVARCHAR(10)    NULL,      -- [isEvent] (Có / trống)
    EventCode               NVARCHAR(10)    NULL,      -- [EventCode] (G / M / E)
    EventType               NVARCHAR(100)   NULL,      -- [Loại KH]
    CombinedNote            NVARCHAR(2000)  NULL,      -- [COMBINE] (công thức gộp 2 cột ghi chú)
    ExtraHour               NVARCHAR(100)   NULL       -- [CỘNG THÊM] (số giờ cộng thêm)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_CICO_EXTRA_HOUR_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_CICO_EXTRA_HOUR_F;
GO
CREATE TABLE DWH.PA_EXC_CICO_EXTRA_HOUR_F
(
    BranchCode              NVARCHAR(50)    NULL,      -- [Branch Code]
    BranchName              NVARCHAR(500)   NULL,      -- [Branch Name]
    SalesRegion             NVARCHAR(50)    NULL,      -- [Sales Region]
    SalesArea               NVARCHAR(100)   NULL,      -- [Sales Area]
    ProvinceName            NVARCHAR(200)   NULL,      -- [Tỉnh/TP]
    WardName                NVARCHAR(200)   NULL,      -- [Phường/Xã]
    OutletCode              NVARCHAR(50)    NOT NULL,  -- [Outlet]
    OutletName              NVARCHAR(500)   NULL,      -- [Outlet Name]
    PACode                  NVARCHAR(50)    NOT NULL,  -- [PA Code]
    PAName                  NVARCHAR(200)   NULL,      -- [PA Name]
    PAType                  NVARCHAR(100)   NULL,      -- [PA Type]
    PALCode                 NVARCHAR(50)    NULL,      -- [PAL Code] (có giá trị "Vacancy")
    PALName                 NVARCHAR(200)   NULL,      -- [PAL Name]
    PASCode                 NVARCHAR(50)    NULL,      -- [PAS Code] (có giá trị "Vacancy")
    PASName                 NVARCHAR(200)   NULL,      -- [PAS Name]
    WorkingDay              DATE            NOT NULL,  -- [Working Day] (Excel lưu số ngày)
    WorkingShiftCode        NVARCHAR(50)    NULL,      -- [Working Shift Code]
    StartTime               TIME(0)         NULL,      -- [Start Time] (chuỗi hh:mm:ss)
    EndTime                 TIME(0)         NULL,      -- [End Time] (chuỗi hh:mm:ss)
    PAAbsent                NVARCHAR(100)   NULL,      -- [PA Absent]
    OutletOperation         NVARCHAR(50)    NULL,      -- [Outlet Operation]
    CheckinTime             TIME(0)         NOT NULL,  -- [Checkin Time] (chuỗi hh:mm:ss)
    CheckoutTime            TIME(0)         NULL,      -- [Checkout Time] (chuỗi hh:mm:ss)
    TotalWorkingHour        DECIMAL(18, 4)  NULL,      -- [Total Woking Time(hour)]
    CheckinLatitude         DECIMAL(11, 7)  NULL,      -- [Checkin Latitude] (lưu dạng chữ)
    CheckinLongitude        DECIMAL(11, 7)  NULL,      -- [Checkin Longitude] (lưu dạng chữ)
    CheckoutLatitude        DECIMAL(11, 7)  NULL,      -- [Checkout Latitude] (lưu dạng chữ)
    CheckoutLongitude       DECIMAL(11, 7)  NULL,      -- [Checkout Longitude] (lưu dạng chữ)
    CheckinNote             NVARCHAR(1000)  NULL,      -- [Ghi Chú Checkin]
    CheckoutNote            NVARCHAR(1000)  NULL,      -- [Ghi Chú Checkout]
    IsEvent                 NVARCHAR(10)    NULL,      -- [isEvent] (Có / trống)
    EventCode               NVARCHAR(10)    NULL,      -- [EventCode] (G / M / E)
    EventType               NVARCHAR(100)   NULL,      -- [Loại KH]
    CombinedNote            NVARCHAR(2000)  NULL,      -- [COMBINE] (công thức gộp 2 cột ghi chú)
    ExtraHour               DECIMAL(18, 4)  NULL,      -- [CỘNG THÊM] (số giờ cộng thêm)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (PACode, OutletCode, WorkingDay, CheckinTime) );
GO
/* =====================================================================
   Target Field Check / Coaching theo tháng của PAS và PAL
   Nguồn           : file Excel "01. MASTER DATA\Target FC - Productivity.xlsx", sheet "Target Field Check", dòng tiêu đề A1 (2 nhóm cột trùng tên Field Check / Coaching / Note: E-G của PAS, J-L của PAL)
   Bảng            : STG.PA_EXC_FIELD_CHECK_TARGET_FS  ->  DWH.PA_EXC_FIELD_CHECK_TARGET_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa MonthDate, PALCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_FIELD_CHECK_TARGET_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_FIELD_CHECK_TARGET_FS;
GO
CREATE TABLE STG.PA_EXC_FIELD_CHECK_TARGET_FS
(
    MonthDate               NVARCHAR(100)   NULL,      -- [Tháng] (ngày đầu tháng; Excel lưu số ngày)
    AreaName                NVARCHAR(100)   NULL,      -- [Area]
    PASCode                 NVARCHAR(50)    NULL,      -- [PA Sup Code] (có giá trị "#N/A" -> NULL)
    PASName                 NVARCHAR(200)   NULL,      -- [PA Sup Name] (có giá trị "#N/A" -> NULL)
    PASFieldCheckTarget     NVARCHAR(100)   NULL,      -- [Field Check] (cột E)
    PASCoachingTarget       NVARCHAR(100)   NULL,      -- [Coaching] (cột F)
    PASNote                 NVARCHAR(1000)  NULL,      -- [Note] (cột G)
    PALCode                 NVARCHAR(50)    NULL,      -- [PA Leader Code]
    PALName                 NVARCHAR(200)   NULL,      -- [PA Leader Name]
    PALFieldCheckTarget     NVARCHAR(100)   NULL,      -- [Field Check] (cột J)
    PALCoachingTarget       NVARCHAR(100)   NULL,      -- [Coaching] (cột K)
    PALNote                 NVARCHAR(1000)  NULL,      -- [Note] (cột L)
    PALStatus               NVARCHAR(100)   NULL,      -- [Check trạng thái PAL sheet Danh sách PA]
    PALProvince             NVARCHAR(500)   NULL       -- [Tỉnh PAL quản lý] (có thể nhiều tỉnh, cách nhau dấu phẩy)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_FIELD_CHECK_TARGET_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_FIELD_CHECK_TARGET_F;
GO
CREATE TABLE DWH.PA_EXC_FIELD_CHECK_TARGET_F
(
    MonthDate               DATE            NOT NULL,  -- [Tháng] (ngày đầu tháng; Excel lưu số ngày)
    AreaName                NVARCHAR(100)   NULL,      -- [Area]
    PASCode                 NVARCHAR(50)    NULL,      -- [PA Sup Code] (có giá trị "#N/A" -> NULL)
    PASName                 NVARCHAR(200)   NULL,      -- [PA Sup Name] (có giá trị "#N/A" -> NULL)
    PASFieldCheckTarget     DECIMAL(9, 4)   NULL,      -- [Field Check] (cột E)
    PASCoachingTarget       DECIMAL(9, 4)   NULL,      -- [Coaching] (cột F)
    PASNote                 NVARCHAR(1000)  NULL,      -- [Note] (cột G)
    PALCode                 NVARCHAR(50)    NOT NULL,  -- [PA Leader Code]
    PALName                 NVARCHAR(200)   NULL,      -- [PA Leader Name]
    PALFieldCheckTarget     DECIMAL(9, 4)   NULL,      -- [Field Check] (cột J)
    PALCoachingTarget       DECIMAL(9, 4)   NULL,      -- [Coaching] (cột K)
    PALNote                 NVARCHAR(1000)  NULL,      -- [Note] (cột L)
    PALStatus               NVARCHAR(100)   NULL,      -- [Check trạng thái PAL sheet Danh sách PA]
    PALProvince             NVARCHAR(500)   NULL,      -- [Tỉnh PAL quản lý] (có thể nhiều tỉnh, cách nhau dấu phẩy)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (MonthDate, PALCode) );
GO
/* =====================================================================
   Target Productivity theo tháng của từng TC
   Nguồn           : file Excel "01. MASTER DATA\Target FC - Productivity.xlsx", sheet "Target Productivity (TC)", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_PRODUCTIVITY_TARGET_TC_FS  ->  DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa TargetYear, TargetMonth, TCCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_PRODUCTIVITY_TARGET_TC_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_PRODUCTIVITY_TARGET_TC_FS;
GO
CREATE TABLE STG.PA_EXC_PRODUCTIVITY_TARGET_TC_FS
(
    TargetYear              NVARCHAR(100)   NULL,      -- [Năm]
    TargetMonth             NVARCHAR(100)   NULL,      -- [Tháng]
    TCCode                  NVARCHAR(50)    NULL,      -- [TC] (vd BTB, DB, MB)
    Target                  NVARCHAR(100)   NULL       -- [Target]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F;
GO
CREATE TABLE DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F
(
    TargetYear              INT             NOT NULL,  -- [Năm]
    TargetMonth             INT             NOT NULL,  -- [Tháng]
    TCCode                  NVARCHAR(50)    NOT NULL,  -- [TC] (vd BTB, DB, MB)
    Target                  DECIMAL(18, 4)  NULL,      -- [Target]
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (TargetYear, TargetMonth, TCCode) );
GO
/* =====================================================================
   Target Productivity theo tháng của từng PAS
   Nguồn           : file Excel "01. MASTER DATA\Target FC - Productivity.xlsx", sheet "Target Productivity (PAS)", dòng tiêu đề A1
   Bảng            : STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS  ->  DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa TargetYear, TargetMonth, PASCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS;
GO
CREATE TABLE STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS
(
    TargetYear              NVARCHAR(100)   NULL,      -- [Năm]
    TargetMonth             NVARCHAR(100)   NULL,      -- [Tháng]
    TCCode                  NVARCHAR(50)    NULL,      -- [TC]
    PASCode                 NVARCHAR(50)    NULL,      -- [PAS Code] (có mã chữ, vd TN_PAS_VACANT)
    PASName                 NVARCHAR(200)   NULL,      -- [PAS]
    Target                  NVARCHAR(100)   NULL       -- [Target]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F;
GO
CREATE TABLE DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F
(
    TargetYear              INT             NOT NULL,  -- [Năm]
    TargetMonth             INT             NOT NULL,  -- [Tháng]
    TCCode                  NVARCHAR(50)    NULL,      -- [TC]
    PASCode                 NVARCHAR(50)    NOT NULL,  -- [PAS Code] (có mã chữ, vd TN_PAS_VACANT)
    PASName                 NVARCHAR(200)   NULL,      -- [PAS]
    Target                  DECIMAL(18, 4)  NULL,      -- [Target]
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (TargetYear, TargetMonth, PASCode) );
GO
/* =====================================================================
   Tồn kho SBC và đối thủ tại điểm bán PA App (Sales ghi nhận trên SFA)
   Nguồn           : file Excel "02. RAW DATA\Tồn kho PA App - SFA.xlsx", sheet "Tồn kho SFA-PA App", dòng tiêu đề A3 (dòng 2 là tiêu đề nhóm)
   Bảng            : STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS  ->  DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa ReportYear, ReportMonth, OutletCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS;
GO
CREATE TABLE STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS
(
    ReportYear              NVARCHAR(100)   NULL,      -- [Năm] (lưu dạng chữ)
    ReportMonth             NVARCHAR(100)   NULL,      -- [Tháng] (lưu dạng chữ, vd "09")
    SalesAreaName           NVARCHAR(100)   NULL,      -- [TC] (tên vùng, vd MIEN TRUNG)
    ProvinceName            NVARCHAR(200)   NULL,      -- [Tỉnh/TP] (tên tỉnh cũ)
    OutletCode              NVARCHAR(50)    NULL,      -- [Mã điểm bán PA App]
    RefOutletCode           NVARCHAR(50)    NULL,      -- [Mã điểm bán DMS/SFA]
    OutletName              NVARCHAR(500)   NULL,      -- [Tên điểm bán]
    PASCode                 NVARCHAR(50)    NULL,      -- [Mã PAS]
    PASName                 NVARCHAR(200)   NULL,      -- [Tên PAS]
    PALCode                 NVARCHAR(50)    NULL,      -- [Mã PAL]
    PALName                 NVARCHAR(200)   NULL,      -- [Tên PAL]
    SBCStock                NVARCHAR(100)   NULL,      -- [Tồn SBC]
    CompetitorStock         NVARCHAR(100)   NULL       -- [Tồn Đối thủ]
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F;
GO
CREATE TABLE DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
(
    ReportYear              INT             NOT NULL,  -- [Năm] (lưu dạng chữ)
    ReportMonth             INT             NOT NULL,  -- [Tháng] (lưu dạng chữ, vd "09")
    SalesAreaName           NVARCHAR(100)   NULL,      -- [TC] (tên vùng, vd MIEN TRUNG)
    ProvinceName            NVARCHAR(200)   NULL,      -- [Tỉnh/TP] (tên tỉnh cũ)
    OutletCode              NVARCHAR(50)    NOT NULL,  -- [Mã điểm bán PA App]
    RefOutletCode           NVARCHAR(50)    NULL,      -- [Mã điểm bán DMS/SFA]
    OutletName              NVARCHAR(500)   NULL,      -- [Tên điểm bán]
    PASCode                 NVARCHAR(50)    NULL,      -- [Mã PAS]
    PASName                 NVARCHAR(200)   NULL,      -- [Tên PAS]
    PALCode                 NVARCHAR(50)    NULL,      -- [Mã PAL]
    PALName                 NVARCHAR(200)   NULL,      -- [Tên PAL]
    SBCStock                DECIMAL(18, 4)  NULL,      -- [Tồn SBC]
    CompetitorStock         DECIMAL(18, 4)  NULL,      -- [Tồn Đối thủ]
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (ReportYear, ReportMonth, OutletCode) );
GO
/* =====================================================================
   Tracking Call theo tháng của PAL: chỉ số call, giờ và 6 tiêu chí đánh giá
   Nguồn           : file Excel "02. RAW DATA\Tracking Call.xlsx", sheet "Tracking Call PAL", dòng tiêu đề A2 (dòng 1 trống)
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
/* =====================================================================
   Tracking Call theo tháng của PAS: chỉ số call, giờ và 6 tiêu chí đánh giá
   Nguồn           : file Excel "02. RAW DATA\Tracking Call.xlsx", sheet "Tracking Call PAS", dòng tiêu đề A2 (dòng 1 trống; bỏ cột F, G vì lặp lại PAS Code, PAS Name ở cột D, E)
   Bảng            : STG.PA_EXC_TRACKING_CALL_PAS_FS  ->  DWH.PA_EXC_TRACKING_CALL_PAS_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST, đổi số ngày Excel sang DATE,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Cách nạp        : theo tháng, đồng bộ theo khóa ReportYear, ReportMonth, PASCode; xóa mềm trong các tháng có trong STG (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_TRACKING_CALL_PAS_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_TRACKING_CALL_PAS_FS;
GO
CREATE TABLE STG.PA_EXC_TRACKING_CALL_PAS_FS
(
    ReportYear                NVARCHAR(4000)  NULL,      -- [Năm]
    ReportMonth               NVARCHAR(4000)  NULL,      -- [Tháng] (lưu dạng chữ, vd "01")
    SalesAreaName             NVARCHAR(4000)  NULL,      -- [Sales Area]
    PASCode                   NVARCHAR(4000)  NULL,      -- [PAS Code] (cột D)
    PASName                   NVARCHAR(4000)  NULL,      -- [PAS Name] (cột E)
    Status                    NVARCHAR(4000)  NULL,      -- [Trạng thái hoạt động]
    RequiredVisitRate         NVARCHAR(4000)  NULL,      -- [% PAL phải được viếng thăm] (tỷ lệ 0-1)
    TargetCall                NVARCHAR(4000)  NULL,      -- [Chỉ tiêu số Call/tháng Target #Call/month]
    ActualCall                NVARCHAR(4000)  NULL,      -- [Thực tế số Call/tháng Actual # Call/month]
    CallAchievementRate       NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 4: % Thực đạt % Achieve] (tỷ lệ, 1 = 100%)
    AvgCallPerDay             NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 2: Trung bình số Call/ngày]
    LowCallDays               NVARCHAR(4000)  NULL,      -- [Số ngày có <= 4 call/ngày KHÔNG tính thứ Hai]
    LowCallDaysRate           NVARCHAR(4000)  NULL,      -- [% Số ngày có <=4 call/ngày KHÔNG tính thứ Hai]
    TotalMarketHours          NVARCHAR(4000)  NULL,      -- [Tổng giờ đi thị trường /tháng KHÔNG tính thứ Hai]
    CallDays                  NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 5: Số ngày có call trong tháng KHÔNG tính thứ Hai]
    AvgHoursPerDay            NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 1: Trung bình số giờ/ngày]
    LowHourDays               NVARCHAR(4000)  NULL,      -- [Số ngày có trung bình giờ/ngày <4h/ngày KHÔNG tính thứ Hai]
    LowHourDaysRate           NVARCHAR(4000)  NULL,      -- [% Số ngày có trung bình giờ/ngày <4h/ngày KHÔNG tính thứ Hai]
    TotalInstoreHours         NVARCHAR(4000)  NULL,      -- [Tổng giờ tại quán trong tháng Time INSTORE]
    AvgInstoreMinutesPerCall  NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 3: Trung bình phút/call tại quán (Tổng giờ tại quán/Tổng call)]
    ShortCallCount            NVARCHAR(4000)  NULL,      -- [Số call có thời gian tại quán < 20 phút KHÔNG tính thứ Hai]
    ShortCallRate             NVARCHAR(4000)  NULL,      -- [% Số call có tgian tại quán < 20 phút KHÔNG tính thứ Hai]
    TravelHours               NVARCHAR(4000)  NULL,      -- [Thời gian di chuyển Time TRAVEL]
    AvgMinutesPerCall         NVARCHAR(4000)  NULL,      -- [Trung bình số phút/call Average # minute/call]
    VisitedRate               NVARCHAR(4000)  NULL,      -- [TIÊU CHÍ 6: % PAL được viếng thăm bởi PAL] (tỷ lệ 0-1)
    ManagedCount              NVARCHAR(4000)  NULL,      -- [PAL do PAS quản lý]
    VisitedCount              NVARCHAR(4000)  NULL,      -- [PAL được viếng thăm]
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
IF OBJECT_ID(N'DWH.PA_EXC_TRACKING_CALL_PAS_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_TRACKING_CALL_PAS_F;
GO
CREATE TABLE DWH.PA_EXC_TRACKING_CALL_PAS_F
(
    ReportYear                INT             NOT NULL,  -- [Năm]
    ReportMonth               INT             NOT NULL,  -- [Tháng] (lưu dạng chữ, vd "01")
    SalesAreaName             NVARCHAR(100)   NULL,      -- [Sales Area]
    PASCode                   NVARCHAR(50)    NOT NULL,  -- [PAS Code] (cột D)
    PASName                   NVARCHAR(200)   NULL,      -- [PAS Name] (cột E)
    Status                    NVARCHAR(100)   NULL,      -- [Trạng thái hoạt động]
    RequiredVisitRate         DECIMAL(18, 6)  NULL,      -- [% PAL phải được viếng thăm] (tỷ lệ 0-1)
    TargetCall                INT             NULL,      -- [Chỉ tiêu số Call/tháng Target #Call/month]
    ActualCall                INT             NULL,      -- [Thực tế số Call/tháng Actual # Call/month]
    CallAchievementRate       DECIMAL(18, 6)  NULL,      -- [TIÊU CHÍ 4: % Thực đạt % Achieve] (tỷ lệ, 1 = 100%)
    AvgCallPerDay             DECIMAL(18, 6)  NULL,      -- [TIÊU CHÍ 2: Trung bình số Call/ngày]
    LowCallDays               INT             NULL,      -- [Số ngày có <= 4 call/ngày KHÔNG tính thứ Hai]
    LowCallDaysRate           DECIMAL(18, 6)  NULL,      -- [% Số ngày có <=4 call/ngày KHÔNG tính thứ Hai]
    TotalMarketHours          DECIMAL(18, 6)  NULL,      -- [Tổng giờ đi thị trường /tháng KHÔNG tính thứ Hai]
    CallDays                  INT             NULL,      -- [TIÊU CHÍ 5: Số ngày có call trong tháng KHÔNG tính thứ Hai]
    AvgHoursPerDay            DECIMAL(18, 6)  NULL,      -- [TIÊU CHÍ 1: Trung bình số giờ/ngày]
    LowHourDays               INT             NULL,      -- [Số ngày có trung bình giờ/ngày <4h/ngày KHÔNG tính thứ Hai]
    LowHourDaysRate           DECIMAL(18, 6)  NULL,      -- [% Số ngày có trung bình giờ/ngày <4h/ngày KHÔNG tính thứ Hai]
    TotalInstoreHours         DECIMAL(18, 6)  NULL,      -- [Tổng giờ tại quán trong tháng Time INSTORE]
    AvgInstoreMinutesPerCall  DECIMAL(18, 6)  NULL,      -- [TIÊU CHÍ 3: Trung bình phút/call tại quán (Tổng giờ tại quán/Tổng call)]
    ShortCallCount            INT             NULL,      -- [Số call có thời gian tại quán < 20 phút KHÔNG tính thứ Hai]
    ShortCallRate             DECIMAL(18, 6)  NULL,      -- [% Số call có tgian tại quán < 20 phút KHÔNG tính thứ Hai]
    TravelHours               DECIMAL(18, 6)  NULL,      -- [Thời gian di chuyển Time TRAVEL]
    AvgMinutesPerCall         DECIMAL(18, 6)  NULL,      -- [Trung bình số phút/call Average # minute/call]
    VisitedRate               DECIMAL(18, 6)  NULL,      -- [TIÊU CHÍ 6: % PAL được viếng thăm bởi PAL] (tỷ lệ 0-1)
    ManagedCount              INT             NULL,      -- [PAL do PAS quản lý]
    VisitedCount              INT             NULL,      -- [PAL được viếng thăm]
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
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (ReportYear, ReportMonth, PASCode) );
GO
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
/* =====================================================================
   Chỉ tiêu % Share of Table (SOT) tháng 9 của từng outlet
   Nguồn           : file Excel "02. RAW DATA\Chỉ tiêu SOT Tháng 9.xlsx", sheet "Chỉ tiêu SOT", dòng tiêu đề A3
   Bảng            : STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS  ->  DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
   Tên cột         : tiếng Anh PascalCase; comment cuối dòng là tiêu đề cột trong Excel (dùng khi map ở ADF).
   STG             : mọi cột NVARCHAR, nhận nguyên giá trị đọc từ Excel; ép kiểu (TRY_CAST,
                     "#N/A" / chuỗi rỗng -> NULL) làm ở bước merge STG -> DWH.
   Kỳ              : chỉ có tháng 9, file không có cột năm, tháng nên bảng cũng không có. Tiêu đề cột H phải đúng "CHỈ TIÊU THÁNG 9":
                     đưa nhầm file tháng khác thì job báo lệch tiêu đề, không nạp.
   Đơn vị          : Target là tỷ lệ 0 - 1; ShareOfTable của DWH.PA_SHARE_OF_TABLE_F là số % (0 - 100): so sánh thì nhân Target với 100.
   Cách nạp        : nạp nguyên file, đồng bộ theo khóa OutletCode; xóa mềm dòng không còn trong file (IsDeleted / DeletedAt).
   Chạy trong database dedicated SQL pool (Azure Synapse); CHỈ CHẠY 1 LẦN khi cài mới: chạy lại sẽ xóa bảng STG, DWH và mất toàn bộ dữ liệu DWH.
   ===================================================================== */

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Bảng staging (nạp lại mỗi lần chạy, TRUNCATE trước khi copy) ---------- */
IF OBJECT_ID(N'STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS;
GO
CREATE TABLE STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS
(
    SalesArea               NVARCHAR(100)   NULL,      -- [Sales Area]
    PASCode                 NVARCHAR(50)    NULL,      -- [PAS Code]
    PASName                 NVARCHAR(200)   NULL,      -- [PAS Name]
    PALCode                 NVARCHAR(50)    NULL,      -- [PAL Code] (có mã chữ, vd TN_PAL_LAMDONG)
    PALName                 NVARCHAR(200)   NULL,      -- [PAL Name]
    OutletCode              NVARCHAR(50)    NULL,      -- [Outlet Code] (khóa)
    OutletName              NVARCHAR(500)   NULL,      -- [Outlet Name]
    Target                  NVARCHAR(100)   NULL       -- [CHỈ TIÊU THÁNG 9] (tỷ lệ 0 - 1, vd 0.77456 = 77,456%)
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

/* ---------- Bảng đích (có rồi thì xóa và tạo lại -> mất dữ liệu) ---------- */
IF OBJECT_ID(N'DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F;
GO
CREATE TABLE DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
(
    SalesArea               NVARCHAR(100)   NULL,      -- [Sales Area]
    PASCode                 NVARCHAR(50)    NULL,      -- [PAS Code]
    PASName                 NVARCHAR(200)   NULL,      -- [PAS Name]
    PALCode                 NVARCHAR(50)    NULL,      -- [PAL Code] (có mã chữ, vd TN_PAL_LAMDONG)
    PALName                 NVARCHAR(200)   NULL,      -- [PAL Name]
    OutletCode              NVARCHAR(50)    NOT NULL,  -- [Outlet Code] (khóa)
    OutletName              NVARCHAR(500)   NULL,      -- [Outlet Name]
    Target                  DECIMAL(18, 6)  NULL,      -- [CHỈ TIÊU THÁNG 9] (tỷ lệ 0 - 1, vd 0.77456 = 77,456%)
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (OutletCode) );
GO