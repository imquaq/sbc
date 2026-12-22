SET NOCOUNT ON;
SELECT
    ClassID      = ISNULL(i.ClassID, ''),
    InvtID       = ISNULL(i.InvtID, ''),
    InvtName     = ISNULL(i.Descr, ''),
    NameForSales = ISNULL(i.Descr1, ''),
    StockingUnit = ISNULL(i.StkUnit, ''),
    SalesUnit    = ISNULL(i.DfltSOUnit, ''),
    ReportUnit   = ISNULL(i.ReportUnit, ''),
    CompanyName  = ISNULL(hi.CompanyName, ''),
    CategoryName = ISNULL(hi.CateName, ''),
    SubCatName   = ISNULL(hi.SubCatName, ''),
    BrandName    = ISNULL(hi.BrandName, ''),
    PackType     = ISNULL(i.PackType, ''),
    PackSize     = ISNULL(i.Size, ''),
    Capacity     = ISNULL(i.Capacity, ''),
    SKUCode      = ISNULL(i.SKU, ''),
    SKUName      = ISNULL(k.Descr, ''),
    Status       = CASE WHEN i.Status = 'AC' THEN N'Đang Hoạt Động'
                        WHEN i.Status = 'IN' THEN N'Ngưng Hoạt Động'
                        ELSE i.Status END,
    SubCatCode   = hi.SubCatCode,
    BrandCode    = hi.BrandCode,
    StatusCode   = i.Status
FROM dbo.IN_Inventory i WITH (NOLOCK)
INNER JOIN dbo.IN_ProductClass pc WITH (NOLOCK) ON pc.ClassID = i.ClassID
LEFT JOIN dbo.vs_ProductHierarchy hi WITH (NOLOCK) ON hi.BrandCode = i.NodeID
LEFT JOIN dbo.IN_SKU k WITH (NOLOCK) ON k.Code = i.SKU;
