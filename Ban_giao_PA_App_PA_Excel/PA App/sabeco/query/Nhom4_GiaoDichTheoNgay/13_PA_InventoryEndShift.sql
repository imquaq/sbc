/* Raw Data Tồn kho cuối ca - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.PR_RawdataInventoryReport).
   Token: {FromDate}, {ToDate} (yyyy-MM-dd), ADF.PA_GET_RUN_JOBS thay bằng FROM_DATE, TO_DATE của yêu cầu.
   Để trống thì: ToDate = hôm nay, FromDate = ToDate - 6 ngày (7 ngày gần nhất). @ScopeUser cố định 'admin'. */
SET NOCOUNT ON;

DECLARE @FromDate DATE = CAST(NULLIF('{FromDate}', '') AS DATE);
DECLARE @ToDate DATE = CAST(NULLIF('{ToDate}', '') AS DATE);
DECLARE @ScopeUser VARCHAR(50) = 'admin';

IF @ToDate IS NULL SET @ToDate = CAST(GETDATE() AS DATE);
IF @FromDate IS NULL SET @FromDate = DATEADD(DAY, -6, @ToDate);
IF @FromDate > @ToDate
BEGIN
    RAISERROR(N'@FromDate phải nhỏ hơn hoặc bằng @ToDate.', 16, 1);
    RETURN;
END

/* Kết quả trả về ADF. Độ dài cột để rộng để không lỗi cắt chuỗi khi dữ liệu nguồn dài */
DECLARE @Result TABLE (
    AreaCode NVARCHAR(100), AreaName NVARCHAR(500), BranchID NVARCHAR(50), CpnyName NVARCHAR(500),
    PASCode NVARCHAR(100), PASName NVARCHAR(500), PALCode NVARCHAR(100), PALName NVARCHAR(500),
    ProvinceName NVARCHAR(500), DistrictName NVARCHAR(500), PATypeName NVARCHAR(500),
    PACode NVARCHAR(50), PAName NVARCHAR(500), VisitDate DATE,
    CustID NVARCHAR(50), CustName NVARCHAR(500), SKU NVARCHAR(100), InvtID NVARCHAR(50), Descr NVARCHAR(500),
    ReportUnit NVARCHAR(100), OpenStock FLOAT, AddStock FLOAT, SellStock FLOAT, CloseStock FLOAT,
    ExpDate DATE, SalesAdd VARCHAR(10), EditSalesVolume VARCHAR(10)
);

CREATE TABLE #PA (userid VARCHAR(100), patype VARCHAR(MAX));
INSERT INTO #PA (userid, patype)
EXEC dbo.PR_PAmanage @Username = @ScopeUser;

/* ---------- 1. Sản lượng bán trong ca (đơn hàng) ---------- */
SELECT *
INTO #OrdHdr
FROM (
    SELECT b.BranchID, b.OrderNbr, b.SlsPerID, b.CustID, b.OrderDate, b.SalesID
    FROM dbo.OM_PDASalesOrdPG b WITH (NOLOCK)
    INNER JOIN #PA z ON z.userid = b.SlsPerID
    WHERE b.OrderDate BETWEEN @FromDate AND @ToDate
    UNION
    SELECT b.BranchID, b.OrderNbr, b.SlsPerID, b.CustID, b.OrderDate, b.SalesID
    FROM dbo.OM_PDASalesOrdPG_Old b WITH (NOLOCK)
    INNER JOIN #PA z ON z.userid = b.SlsPerID
    WHERE b.OrderDate BETWEEN @FromDate AND @ToDate
) t;
CREATE INDEX ix_OrdHdr ON #OrdHdr (BranchID, OrderNbr, SlsPerID);

SELECT *
INTO #OrdDet
FROM (
    SELECT a.BranchID, a.OrderNbr, a.SlsPerID, a.LineRef, a.InvtID, a.SlsUnit, a.LineQty, a.LUpd_User
    FROM dbo.OM_PDASalesOrdDetPG a WITH (NOLOCK)
    INNER JOIN #OrdHdr h ON h.BranchID = a.BranchID AND h.OrderNbr = a.OrderNbr AND h.SlsPerID = a.SlsPerID
    UNION
    SELECT a.BranchID, a.OrderNbr, a.SlsPerID, a.LineRef, a.InvtID, a.SlsUnit, a.LineQty, a.LUpd_User
    FROM dbo.OM_PDASalesOrdDetPG_Old a WITH (NOLOCK)
    INNER JOIN #OrdHdr h ON h.BranchID = a.BranchID AND h.OrderNbr = a.OrderNbr AND h.SlsPerID = a.SlsPerID
) t;
CREATE INDEX ix_OrdDet ON #OrdDet (SlsPerID, OrderNbr);

/* Đơn hàng thuộc PA trong phạm vi (store gốc: #PAControl) */
SELECT DISTINCT OrderNumber = b.OrderNbr, z.userid
INTO #PAControl
FROM #PA z
INNER JOIN #OrdHdr b ON z.userid = b.SlsPerID;

SELECT
    b.SalesID,
    BranchID    = a.BranchID,
    OutletCode  = b.CustID,
    ProductCode = a.InvtID,
    Volume      = ROUND(CASE WHEN k.ReportUnit = a.SlsUnit THEN a.LineQty
                             ELSE a.LineQty * dbo.fr_OM_GetCnvFactFromUnit(a.InvtID, a.SlsUnit) / ISNULL(ic.CnvfactReportUnit, 1) END, 2),
    HaveEdit    = CASE WHEN ISNULL(xx.RoleLevel, '') <> 'A' THEN 'Yes' ELSE 'No' END
INTO #temptable2
FROM #PAControl z
INNER JOIN #OrdDet a ON z.userid = a.SlsPerID AND z.OrderNumber = a.OrderNbr
INNER JOIN #OrdHdr b ON a.BranchID = b.BranchID AND a.OrderNbr = b.OrderNbr AND a.SlsPerID = b.SlsPerID
INNER JOIN dbo.AR_Customer e WITH (NOLOCK) ON e.CustId = b.CustID AND e.BranchID = b.BranchID
LEFT JOIN dbo.Users x WITH (NOLOCK) ON x.UserName = a.LUpd_User
LEFT JOIN dbo.SYS_Role xx WITH (NOLOCK) ON xx.RoleID = x.UserTypes
LEFT JOIN dbo.IN_Inventory k WITH (NOLOCK) ON a.InvtID = k.InvtID
LEFT JOIN dbo.BL_Inventory_Cnvfact ic WITH (NOLOCK) ON a.InvtID = ic.InvtID;

SELECT SalesID, BranchID, OutletCode, ProductCode,
       Volume = SUM(Volume), HaveEdit = MAX(HaveEdit)
INTO #temptable3
FROM #temptable2
GROUP BY SalesID, BranchID, OutletCode, ProductCode;
CREATE INDEX ix_temptable3 ON #temptable3 (SalesID, BranchID, OutletCode, ProductCode);

/* ---------- 2. Lượt viếng thăm và cấp quản lý ---------- */
SELECT *
INTO #Visits
FROM (
    SELECT v.ID, v.BranchID, v.SlsPerID, v.CustID, v.VisitDate
    FROM dbo.PPC_PGVisit v WITH (NOLOCK)
    INNER JOIN #PA z ON z.userid = v.SlsPerID
    WHERE v.VisitDate BETWEEN @FromDate AND @ToDate
    UNION
    SELECT v.ID, v.BranchID, v.SlsPerID, v.CustID, v.VisitDate
    FROM dbo.PPC_PGVisit_Old v WITH (NOLOCK)
    INNER JOIN #PA z ON z.userid = v.SlsPerID
    WHERE v.VisitDate BETWEEN @FromDate AND @ToDate
) t;
CREATE INDEX ix_Visits ON #Visits (ID);

SELECT DISTINCT
    b.ID,
    PACode  = b.SlsPerID,
    PAName  = pau.FirstName,
    PAType  = rpa.[Desc],
    PALCode = CASE WHEN b.VisitDate <= palu.EndWork OR palu.EndWork = '1900-01-01'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.UserTypes = 'PAS' THEN 'Vacancy' ELSE palu.UserName END)
                   ELSE 'Vacancy' END,
    PALName = CASE WHEN b.VisitDate <= palu.EndWork OR palu.EndWork = '1900-01-01'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.UserTypes = 'PAS' THEN 'Vacancy' ELSE palu.FirstName END)
                   ELSE 'Vacancy' END,
    PASCode = CASE WHEN b.VisitDate <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pal.UserTypes = 'PAS'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.UserName WHEN pal.UserTypes = 'PAS' THEN palu.UserName ELSE pasu.UserName END)
                   ELSE 'Vacancy' END,
    PASName = CASE WHEN b.VisitDate <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pal.UserTypes = 'PAS'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.FirstName WHEN pal.UserTypes = 'PAS' THEN palu.FirstName ELSE pasu.FirstName END)
                   ELSE 'Vacancy' END,
    z.userid,
    b.VisitDate
INTO #PAVisit
FROM #PA z
INNER JOIN #Visits b ON z.userid = b.SlsPerID
LEFT JOIN dbo.vs_Users_His_ByTime pa WITH (NOLOCK) ON pa.UserName = b.SlsPerID AND b.VisitDate BETWEEN pa.fromtime AND pa.totime
LEFT JOIN dbo.Users pau WITH (NOLOCK) ON pau.UserName = pa.UserName
LEFT JOIN dbo.SYS_Role rpa WITH (NOLOCK) ON rpa.RoleID = pau.UserTypes
LEFT JOIN dbo.vs_Users_His_ByTime pal WITH (NOLOCK) ON pa.Manager = pal.UserName AND b.VisitDate BETWEEN pal.fromtime AND pal.totime
LEFT JOIN dbo.Users palu WITH (NOLOCK) ON palu.UserName = pal.UserName
LEFT JOIN dbo.vs_Users_His_ByTime pas WITH (NOLOCK) ON pal.Manager = pas.UserName
LEFT JOIN dbo.Users pasu WITH (NOLOCK) ON pasu.UserName = pas.UserName;

SELECT
    SalesID       = a.ID,
    VisitDate     = CAST(a.VisitDate AS DATE),
    SalesAreaCode = h.Territory,
    SalesAreaName = h.Descr,
    BranchID      = a.BranchID,
    ProvinceName  = f.Name,
    DistrictName  = wd.Name,
    PACode        = a.SlsPerID,
    PAName        = z.PAName,
    PAType        = z.PAType,
    PALCode       = z.PALCode,
    PALName       = z.PALName,
    PASCode       = z.PASCode,
    PASName       = z.PASName,
    OutletCode    = a.CustID,
    OutletName    = e.CustName
INTO #PAVisitDetail
FROM #PAVisit z
INNER JOIN #Visits a ON z.userid = a.SlsPerID AND z.ID = a.ID
LEFT JOIN dbo.SYS_SubCompany c WITH (NOLOCK) ON c.SubCpnyID = a.BranchID
LEFT JOIN dbo.SYS_Company d WITH (NOLOCK) ON d.CpnyID = c.CpnyID AND d.CpnyType = 'NPP'
INNER JOIN dbo.AR_Customer e WITH (NOLOCK) ON e.CustId = a.CustID AND e.BranchID = a.BranchID
LEFT JOIN dbo.SI_Ward wd WITH (NOLOCK) ON wd.State = e.State AND wd.District = e.District AND wd.Ward = e.Ward
LEFT JOIN dbo.SI_District f WITH (NOLOCK) ON e.District = f.District
LEFT JOIN dbo.SI_Territory h WITH (NOLOCK) ON h.Territory = d.Territory;
CREATE INDEX ix_PAVisitDetail ON #PAVisitDetail (SalesID);

/* ---------- 3. Tồn đầu ca theo lô hạn sử dụng ---------- */
SELECT a.VisitID, a.InvtID, a.ExpDate, openStock = SUM(a.openStock)
INTO #temptable4
FROM dbo.PPC_ShopProductExpiry a WITH (NOLOCK)
WHERE CAST(a.Crtd_DateTime AS DATE) BETWEEN DATEADD(DAY, -3, @FromDate) AND DATEADD(DAY, 3, @ToDate)
GROUP BY a.VisitID, a.InvtID, a.ExpDate;

INSERT INTO #temptable4 (VisitID, InvtID, ExpDate, openStock)
SELECT a.VisitID, a.InvtID, a.ExpDate, SUM(a.openStock)
FROM dbo.PPC_ShopProductExpiry_Old a WITH (NOLOCK)
WHERE CAST(a.Crtd_DateTime AS DATE) BETWEEN DATEADD(DAY, -3, @FromDate) AND DATEADD(DAY, 3, @ToDate)
  AND NOT EXISTS (SELECT 1 FROM #temptable4 t WHERE t.VisitID = a.VisitID)
GROUP BY a.VisitID, a.InvtID, a.ExpDate;

/* ---------- 4. Kết quả ---------- */
INSERT INTO @Result
SELECT
    AreaCode        = i.SalesAreaCode,     -- [Mã Vùng]
    AreaName        = i.SalesAreaName,     -- [Tên Vùng]
    BranchID        = i.BranchID,          -- [Mã Chi Nhánh]
    CpnyName        = c.CpnyName,          -- [Tên Công Ty]
    PASCode         = i.PASCode,           -- [Mã PAS]
    PASName         = i.PASName,           -- [Tên PAS]
    PALCode         = i.PALCode,           -- [Mã PAL]
    PALName         = i.PALName,           -- [Tên PAL]
    ProvinceName    = i.ProvinceName,      -- [Tên tỉnh]
    DistrictName    = i.DistrictName,      -- [Tên Quận/Huyện]
    PATypeName      = i.PAType,            -- [PATypeName]
    PACode          = i.PACode,            -- [Mã PA]
    PAName          = i.PAName,            -- [Tên PA]
    VisitDate       = i.VisitDate,         -- [Ngày Viếng Thăm]
    CustID          = i.OutletCode,        -- [Mã Điểm Bán]
    CustName        = i.OutletName,        -- [Tên Điểm Bán]
    SKU             = m.Code,              -- [SKU]
    InvtID          = d.InvtID,            -- [Mã Sản Phẩm]
    Descr           = t.Descr,             -- [Diễn Giải]
    ReportUnit      = t.ReportUnit,        -- [Đơn Vị Tính Báo Cáo]
    OpenStock       = ISNULL(d.openStock, 0),  -- [openStock]
    AddStock        = ISNULL(e.addStock, 0),   -- [addStock]
    SellStock       = ISNULL(a.Volume, 0),     -- [sellStock]
    CloseStock      = ISNULL(d.openStock, 0) + ISNULL(e.addStock, 0) - ISNULL(a.Volume, 0),  -- [closeStock]
    ExpDate         = CAST(d.ExpDate AS DATE),  -- [Ngày Hết Hạn]
    SalesAdd        = CASE WHEN a.SalesID = 0 THEN 'Yes' ELSE 'No' END,  -- [Sales Add]
    EditSalesVolume = a.HaveEdit           -- [Edit Sales Volumn]
FROM #temptable4 d
INNER JOIN #PAVisitDetail i ON d.VisitID = i.SalesID
LEFT JOIN dbo.PPC_ShopStockLot e WITH (NOLOCK) ON e.VisitID = d.VisitID AND d.InvtID = e.InvtID AND i.OutletCode = e.CustID
LEFT JOIN #temptable3 a ON i.SalesID = a.SalesID AND i.BranchID = a.BranchID AND i.OutletCode = a.OutletCode AND d.InvtID = a.ProductCode
LEFT JOIN dbo.SYS_Company c WITH (NOLOCK) ON c.CpnyID = i.BranchID
LEFT JOIN dbo.IN_Inventory t WITH (NOLOCK) ON d.InvtID = t.InvtID
LEFT JOIN dbo.IN_SKU m WITH (NOLOCK) ON m.Code = t.SKU
WHERE i.VisitDate BETWEEN @FromDate AND @ToDate;

DROP TABLE #PA;
DROP TABLE #OrdHdr;
DROP TABLE #OrdDet;
DROP TABLE #PAControl;
DROP TABLE #temptable2;
DROP TABLE #temptable3;
DROP TABLE #Visits;
DROP TABLE #PAVisit;
DROP TABLE #PAVisitDetail;
DROP TABLE #temptable4;

SELECT * FROM @Result;
