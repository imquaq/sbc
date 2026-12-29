/* Danh sách SKU (SBC) - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.pr_IN_InventoryList).
   Token: không có.
   Tham số để trống thì dùng giá trị mặc định. */
SET NOCOUNT ON;

-- (không có tham số)

SELECT
    ClassID      = ISNULL(i.ClassID, ''),      -- [Nhóm]
    InvtID       = ISNULL(i.InvtID, ''),       -- [Sản Phẩm]
    InvtName     = ISNULL(i.Descr, ''),        -- [Tên Sản Phẩm]
    NameForSales = ISNULL(i.Descr1, ''),       -- [Tên Dùng Bán Hàng]
    StockingUnit = ISNULL(i.StkUnit, ''),      -- [Đơn Vị Lưu Kho]
    SalesUnit    = ISNULL(i.DfltSOUnit, ''),   -- [Đơn Vị Bán]
    ReportUnit   = ISNULL(i.ReportUnit, ''),   -- [Đơn Vị Tính Báo Cáo]
    CompanyName  = ISNULL(hi.CompanyName, ''), -- [Tên Công Ty]
    CategoryName = ISNULL(hi.CateName, ''),    -- [Ngành Hàng]
    SubCatName   = ISNULL(hi.SubCatName, ''),  -- [Sub Cat]
    BrandName    = ISNULL(hi.BrandName, ''),   -- [Nhãn Hàng]
    PackType     = ISNULL(i.PackType, ''),     -- [Loại Gói]
    PackSize     = ISNULL(i.Size, ''),         -- [Kích Cỡ Gói]
    Capacity     = ISNULL(i.Capacity, ''),     -- [Sức Chứa]
    SKUCode      = ISNULL(i.SKU, ''),          -- [SKU Code]
    SKUName      = ISNULL(k.Descr, ''),        -- [SKU Name]
    Status       = CASE WHEN i.Status = 'AC' THEN N'Đang Hoạt Động'
                        WHEN i.Status = 'IN' THEN N'Ngưng Hoạt Động'
                        ELSE i.Status END,     -- [Trạng Thái]
    -- Cột kỹ thuật (ngoài spec)
    SubCatCode   = hi.SubCatCode,              -- [Sub Cat Code]
    BrandCode    = hi.BrandCode,               -- [Brand Code]
    StatusCode   = i.Status                    -- [Mã Trạng Thái]
FROM dbo.IN_Inventory i WITH (NOLOCK)
INNER JOIN dbo.IN_ProductClass pc WITH (NOLOCK) ON pc.ClassID = i.ClassID
LEFT JOIN dbo.vs_ProductHierarchy hi WITH (NOLOCK) ON hi.BrandCode = i.NodeID
LEFT JOIN dbo.IN_SKU k WITH (NOLOCK) ON k.Code = i.SKU;
