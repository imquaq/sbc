/* Raw Data Sản lượng bán ra - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.PR_RawdataSalesVolumn).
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
    OrderDate DATE, OrderNumber NVARCHAR(50), TCCode NVARCHAR(50), TCName NVARCHAR(500),
    SalesRegionCode NVARCHAR(100), SalesRegion NVARCHAR(500), SalesAreaCode NVARCHAR(100), SalesArea NVARCHAR(500),
    ProvinceCode NVARCHAR(100), Province NVARCHAR(500), WardCode NVARCHAR(100), Ward NVARCHAR(500),
    PACode NVARCHAR(50), PAName NVARCHAR(500), PAType NVARCHAR(500),
    PALCode NVARCHAR(100), PALName NVARCHAR(500), PASCode NVARCHAR(100), PASName NVARCHAR(500),
    DMSCode NVARCHAR(100), OutletCode NVARCHAR(100), OutletName NVARCHAR(500), Address NVARCHAR(MAX),
    ChannelName NVARCHAR(500), Segment NVARCHAR(500), SubSegment NVARCHAR(500), ShiftName NVARCHAR(500),
    ProductCode NVARCHAR(50), ProductName NVARCHAR(500),
    SubCatCode NVARCHAR(100), SubCatName NVARCHAR(500), BrandCode NVARCHAR(100), BrandName NVARCHAR(500),
    SKUCode NVARCHAR(100), SKUName NVARCHAR(500),
    SalesVolume FLOAT, SOUnit NVARCHAR(50), CoefficientCnv FLOAT, ReportActual FLOAT, ReportUnit NVARCHAR(100),
    Price FLOAT, IsEvent NVARCHAR(10), EventType NVARCHAR(100), OrderRemark NVARCHAR(MAX)
);

CREATE TABLE #PABase (userid VARCHAR(100), patype VARCHAR(1000));
INSERT INTO #PABase (userid, patype)
EXEC dbo.PR_PAmanage @Username = @ScopeUser;

CREATE TABLE #PA (userid VARCHAR(100), patype VARCHAR(1000), Manager VARCHAR(30), Fromtime DATE, Totime DATE);

CREATE TABLE #PAControl (
    BranchID    VARCHAR(30),
    OrderNumber VARCHAR(30),
    PACode      VARCHAR(30),
    PAName      NVARCHAR(255),
    PAType      NVARCHAR(255),
    PALCode     VARCHAR(30),
    PALName     NVARCHAR(255),
    PASCode     VARCHAR(30),
    PASName     NVARCHAR(255)
);

/* Đơn hàng (bảng hiện tại + bảng _Old) */
SELECT DISTINCT *
INTO #Tmp_PDASalesOrdPG
FROM (
    SELECT d.BranchID, d.SlsPerID, d.CustID, d.OrderNbr, d.OrderDate, d.ShiftID, d.Remark
    FROM dbo.OM_PDASalesOrdPG d WITH (NOLOCK)
    INNER JOIN #PABase xx ON xx.userid = d.SlsPerID
    WHERE d.OrderDate BETWEEN @FromDate AND @ToDate
    UNION
    SELECT d.BranchID, d.SlsPerID, d.CustID, d.OrderNbr, d.OrderDate, d.ShiftID, d.Remark
    FROM dbo.OM_PDASalesOrdPG_Old d WITH (NOLOCK)
    INNER JOIN #PABase xx ON xx.userid = d.SlsPerID
    WHERE d.OrderDate BETWEEN @FromDate AND @ToDate
) tmp;
CREATE INDEX ix_Tmp_PDASalesOrdPG ON #Tmp_PDASalesOrdPG (BranchID, CustID, SlsPerID, OrderDate, OrderNbr);

SELECT *
INTO #Tmp_PDASalesOrdDetPG
FROM (
    SELECT a.BranchID, a.SlsPerID, a.OrderNbr, a.InvtID, a.SlsUnit, a.LineQty, a.SlsPrice, a.LineRef, a.CnvFact
    FROM dbo.OM_PDASalesOrdDetPG a WITH (NOLOCK)
    INNER JOIN #Tmp_PDASalesOrdPG d ON a.OrderNbr = d.OrderNbr AND a.BranchID = d.BranchID AND a.SlsPerID = d.SlsPerID
    UNION
    SELECT a.BranchID, a.SlsPerID, a.OrderNbr, a.InvtID, a.SlsUnit, a.LineQty, a.SlsPrice, a.LineRef, a.CnvFact
    FROM dbo.OM_PDASalesOrdDetPG_Old a WITH (NOLOCK)
    INNER JOIN #Tmp_PDASalesOrdPG d ON a.OrderNbr = d.OrderNbr AND a.BranchID = d.BranchID AND a.SlsPerID = d.SlsPerID
) tmp;
CREATE INDEX ix_Tmp_PDASalesOrdDetPG ON #Tmp_PDASalesOrdDetPG (BranchID, SlsPerID, OrderNbr);

/* Hệ số quy đổi có hiệu lực trong khoảng ngày */
SELECT T.*
INTO #tblCnvfact
FROM (
    SELECT a.InvtID, CnvfactDfltSOUnit = dbo.fr_OM_GetCnvFactFromUnit(b.InvtID, b.ReportUnit), a.CnvfactReportUnit,
           a.Unit, a.SalesCoefficient, a.FromDate, ToDate = CAST(GETDATE() AS DATE)
    FROM dbo.BL_Inventory_Cnvfact a WITH (NOLOCK)
    INNER JOIN dbo.IN_Inventory b WITH (NOLOCK) ON a.InvtID = b.InvtID
    WHERE (@FromDate BETWEEN a.FromDate AND CAST(GETDATE() AS DATE)) OR (@ToDate BETWEEN a.FromDate AND CAST(GETDATE() AS DATE))
       OR (a.FromDate BETWEEN @FromDate AND @ToDate)
    UNION ALL
    SELECT a.InvtID, CnvfactDfltSOUnit = dbo.fr_OM_GetCnvFactFromUnit(b.InvtID, b.ReportUnit), a.CnvfactReportUnit,
           a.Unit, a.SalesCoefficient, a.FromDate, a.ToDate
    FROM dbo.BL_Inventory_Cnvfact_History a WITH (NOLOCK)
    INNER JOIN dbo.IN_Inventory b WITH (NOLOCK) ON a.InvtID = b.InvtID
    WHERE (@FromDate BETWEEN a.FromDate AND a.ToDate) OR (@ToDate BETWEEN a.FromDate AND a.ToDate)
       OR (a.FromDate BETWEEN @FromDate AND @ToDate)
) AS T
GROUP BY T.InvtID, T.CnvfactDfltSOUnit, T.CnvfactReportUnit, T.Unit, T.SalesCoefficient, T.FromDate, T.ToDate;

/* Cấp quản lý PA -> PAL -> PAS: xử lý từng tháng */
DECLARE @MonthStart DATE = DATEFROMPARTS(YEAR(@FromDate), MONTH(@FromDate), 1);
DECLARE @F DATE, @T DATE;

WHILE @MonthStart <= @ToDate
BEGIN
    SET @F = CASE WHEN @MonthStart > @FromDate THEN @MonthStart ELSE @FromDate END;
    SET @T = CASE WHEN EOMONTH(@MonthStart) < @ToDate THEN EOMONTH(@MonthStart) ELSE @ToDate END;

    IF @F < '20230801'
    BEGIN
        INSERT INTO #PAControl
        SELECT DISTINCT
            b.BranchID,
            OrderNumber = a.OrderNbr,
            PACode  = a.SlsPerID,
            PAName  = pau.FirstName,
            PAType  = CONVERT(NVARCHAR(255), rpa.[Desc]),
            PALCode = CASE WHEN b.OrderDate <= palu.EndWork OR palu.EndWork = '1900-01-01' OR pau.StatusApprove IN ('H', 'W')
                           THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.UserTypes = 'PAS' THEN 'Vacancy' ELSE palu.UserName END)
                           ELSE 'Vacancy' END,
            PALName = CASE WHEN b.OrderDate <= palu.EndWork OR palu.EndWork = '1900-01-01' OR pau.StatusApprove IN ('H', 'W')
                           THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.UserTypes = 'PAS' THEN 'Vacancy' ELSE palu.FirstName END)
                           ELSE 'Vacancy' END,
            PASCode = CASE WHEN b.OrderDate <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pasu.StatusApprove IN ('H', 'W') OR pal.UserTypes = 'PAS'
                           THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.UserName WHEN pal.UserTypes = 'PAS' THEN palu.UserName ELSE pasu.UserName END)
                           ELSE 'Vacancy' END,
            PASName = CASE WHEN b.OrderDate <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pasu.StatusApprove IN ('H', 'W') OR pal.UserTypes = 'PAS'
                           THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.FirstName WHEN pal.UserTypes = 'PAS' THEN palu.FirstName ELSE pasu.FirstName END)
                           ELSE 'Vacancy' END
        FROM #PABase z
        INNER JOIN #Tmp_PDASalesOrdDetPG a ON z.userid = a.SlsPerID
        INNER JOIN #Tmp_PDASalesOrdPG b ON a.BranchID = b.BranchID AND a.OrderNbr = b.OrderNbr AND a.SlsPerID = b.SlsPerID
        LEFT JOIN dbo.vs_Users_His_ByTime pa WITH (NOLOCK) ON pa.UserName = a.SlsPerID AND b.OrderDate BETWEEN pa.fromtime AND pa.totime
        LEFT JOIN dbo.Users pau WITH (NOLOCK) ON pau.UserName = pa.UserName
        LEFT JOIN dbo.SYS_Role rpa WITH (NOLOCK) ON rpa.RoleID = pau.UserTypes
        LEFT JOIN dbo.vs_Users_His_ByTime pal WITH (NOLOCK) ON pa.Manager = pal.UserName AND b.OrderDate BETWEEN pal.fromtime AND pal.totime
        LEFT JOIN dbo.Users palu WITH (NOLOCK) ON palu.UserName = pal.UserName
        LEFT JOIN dbo.vs_Users_His_ByTime pas WITH (NOLOCK) ON pal.Manager = pas.UserName
        LEFT JOIN dbo.Users pasu WITH (NOLOCK) ON pasu.UserName = pas.UserName
        WHERE b.OrderDate BETWEEN @F AND @T;
    END
    ELSE
    BEGIN
        TRUNCATE TABLE #PA;
        INSERT INTO #PA (userid, patype) SELECT userid, patype FROM #PABase;

        IF FORMAT(@F, 'yyyyMM') = FORMAT(GETDATE(), 'yyyyMM')
        BEGIN
            UPDATE o SET o.Manager = u.Manager, o.Fromtime = DATEADD(MONTH, DATEDIFF(MONTH, 0, GETDATE()), 0),
                         o.Totime = EOMONTH(GETDATE()), o.patype = u.UserTypes
            FROM #PA o
            INNER JOIN dbo.Users u WITH (NOLOCK) ON o.userid = u.UserName;
        END
        ELSE
        BEGIN
            UPDATE o SET o.Manager = u.Manager, o.Fromtime = @F, o.Totime = @T, o.patype = u.UserTypes
            FROM #PA o
            INNER JOIN dbo.UserManageByCycle u WITH (NOLOCK) ON o.userid = u.UserName
            WHERE FORMAT(@F, 'yyyyMM') = u.Cycle;
        END

        INSERT INTO #PAControl
        SELECT DISTINCT
            b.BranchID,
            OrderNumber = a.OrderNbr,
            PACode  = a.SlsPerID,
            PAName  = pau.FirstName,
            PAType  = rpa.[Desc],
            PALCode = CASE WHEN b.OrderDate <= palu.EndWork OR palu.EndWork = '1900-01-01' OR pau.StatusApprove IN ('H', 'W')
                           THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.patype = 'PAS' THEN 'Vacancy' ELSE palu.UserName END)
                           ELSE 'Vacancy' END,
            PALName = CASE WHEN b.OrderDate <= palu.EndWork OR palu.EndWork = '1900-01-01' OR pau.StatusApprove IN ('H', 'W')
                           THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.patype = 'PAS' THEN 'Vacancy' ELSE palu.FirstName END)
                           ELSE 'Vacancy' END,
            PASCode = CASE WHEN b.OrderDate <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pasu.StatusApprove IN ('H', 'W') OR pal.patype = 'PAS'
                           THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.UserName WHEN pal.patype = 'PAS' THEN palu.UserName ELSE pasu.UserName END)
                           ELSE 'Vacancy' END,
            PASName = CASE WHEN b.OrderDate <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pasu.StatusApprove IN ('H', 'W') OR pal.patype = 'PAS'
                           THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.FirstName WHEN pal.patype = 'PAS' THEN palu.FirstName ELSE pasu.FirstName END)
                           ELSE 'Vacancy' END
        FROM #Tmp_PDASalesOrdPG b
        INNER JOIN #Tmp_PDASalesOrdDetPG a ON a.BranchID = b.BranchID AND a.OrderNbr = b.OrderNbr AND a.SlsPerID = b.SlsPerID
        INNER JOIN #PA z ON z.userid = b.SlsPerID AND b.OrderDate BETWEEN z.Fromtime AND z.Totime
        LEFT JOIN dbo.Users pau WITH (NOLOCK) ON pau.UserName = z.userid
        LEFT JOIN dbo.SYS_Role rpa WITH (NOLOCK) ON rpa.RoleID = z.patype
        LEFT JOIN #PA pal ON z.Manager = pal.userid AND b.OrderDate BETWEEN pal.Fromtime AND pal.Totime
        LEFT JOIN dbo.Users palu WITH (NOLOCK) ON palu.UserName = pal.userid
        LEFT JOIN #PA pas ON pal.Manager = pas.userid AND b.OrderDate BETWEEN pas.Fromtime AND pas.Totime
        LEFT JOIN dbo.Users pasu WITH (NOLOCK) ON pasu.UserName = pas.userid
        WHERE b.OrderDate BETWEEN @F AND @T;
    END

    SET @MonthStart = DATEADD(MONTH, 1, @MonthStart);
END

/* Kết quả: cộng các dòng cùng sản phẩm trong 1 đơn */
INSERT INTO @Result
SELECT
    OrderDate, OrderNumber, TCCode, TCName, SalesRegionCode, SalesRegion, SalesAreaCode, SalesArea,
    ProvinceCode, Province, WardCode, Ward,
    PACode, PAName, PAType, PALCode, PALName, PASCode, PASName,
    DMSCode, OutletCode, OutletName, Address, ChannelName, Segment, SubSegment, ShiftName,
    ProductCode, ProductName, SubCatCode, SubCatName, BrandCode, BrandName, SKUCode, SKUName,
    SalesVolume    = SUM(x.Volume),        -- [Sản Lượng Bán]
    SOUnit         = x.Unit,               -- [Đơn Vị Bán]
    CoefficientCnv = x.CoefficientCnv,     -- [Hệ Số Quy Đổi]
    ReportActual   = SUM(x.ReportActual),  -- [Sản Lượng Báo Cáo]
    ReportUnit     = x.ReportUnit,         -- [Đơn Vị Báo Cáo]
    Price, IsEvent, EventType, OrderRemark
FROM (
    SELECT DISTINCT
        OrderDate       = CAST(b.OrderDate AS DATE),  -- [Ngày]
        OrderNumber     = a.OrderNbr,        -- [Order Number]
        TCCode          = c.CpnyID,          -- [TC Code]
        TCName          = d.CpnyName,        -- [TC Name]
        SalesRegionCode = h.Zone,            -- [Sales Region Code]
        SalesRegion     = i.Descr,           -- [Sales Region]
        SalesAreaCode   = h.Territory,       -- [Sales Area Code]
        SalesArea       = h.Descr,           -- [Sales Area]
        ProvinceCode    = f.District,        -- [Province Code]
        Province        = f.Name,            -- [Tỉnh/TP]
        WardCode        = w.Ward,            -- [Ward Code]
        Ward            = w.Name,            -- [Phường/Xã]
        PACode          = a.SlsPerID,        -- [PA Code]
        PAName          = z.PAName,          -- [PA Name]
        PAType          = z.PAType,          -- [PA Type]
        PALCode         = z.PALCode,         -- [PAL Code]
        PALName         = z.PALName,         -- [PAL Name]
        PASCode         = z.PASCode,         -- [PAS Code]
        PASName         = z.PASName,         -- [PAS Name]
        DMSCode         = e.RefCustID,       -- [Mã DMS-SFA]
        OutletCode      = b.CustID,          -- [Outlet Code]
        OutletName      = e.CustName,        -- [Outlet Name]
        Address         = IIF(e.Addr1 = 'NULL', '', e.Addr1) + ', ' + IIF(e.Addr2 = 'NULL', '', e.Addr2),  -- [Địa chỉ]
        ChannelName     = ch.Descr,          -- [Mã Kênh KH]
        Segment         = se.Descr,          -- [Segment]
        SubSegment      = sm.Descr,          -- [Sub Segment]
        ShiftName       = s.ShiftName,       -- [Tên Ca Làm Việc]
        ProductCode     = a.InvtID,          -- [Product Code]
        ProductName     = k.Descr,           -- [Product Name]
        SubCatCode      = l.SubCatCode,      -- [Sub Cat Code]
        SubCatName      = l.SubCatName,      -- [Sub Cat Name]
        BrandCode       = l.BrandCode,       -- [Brand Code]
        BrandName       = l.BrandName,       -- [Brand Name]
        SKUCode         = k.SKU,             -- [SKU Code]
        SKUName         = m.Descr,           -- [SKU Name]
        a.LineRef,
        Unit            = k.ReportUnit,
        CoefficientCnv  = ISNULL(IIF(n.CnvfactReportUnit <> 0, n.CnvfactDfltSOUnit / n.CnvfactReportUnit, 1) * n.SalesCoefficient, 1),
        Volume          = IIF(a.CnvFact = 0, 0,
                              IIF(a.SlsUnit <> k.ReportUnit,
                                  ROUND(a.LineQty * a.CnvFact / dbo.fr_OM_GetCnvFactFromUnit(a.InvtID, k.ReportUnit), 4),
                                  a.LineQty)),
        ReportActual    = ROUND(a.LineQty * a.CnvFact / ISNULL(n.CnvfactReportUnit, dbo.fr_OM_GetCnvFactFromUnit(a.InvtID, a.SlsUnit)), 4)
                          * ISNULL(n.SalesCoefficient, 1),
        ReportUnit      = ISNULL(n.Unit, k.ReportUnit),
        Price           = IIF(a.CnvFact = 0, 0, IIF(a.SlsUnit <> k.ReportUnit, ROUND(ISNULL(a.SlsPrice, 0) / a.CnvFact, 2), ISNULL(a.SlsPrice, 0))),  -- [Giá]
        IsEvent         = CASE WHEN e.isEvent = '1' THEN N'Có' ELSE N'' END,  -- [IsEvent]
        EventType       = CASE WHEN e.EventType = 'G' THEN N'Điểm bán GT'
                               WHEN e.EventType = 'M' THEN N'Hội Họp'
                               WHEN e.EventType = 'E' THEN N'Sự kiện'
                               ELSE N'' END,  -- [Loại KH]
        OrderRemark     = b.Remark           -- [Ghi Chú Đơn hàng]
    FROM #PAControl z
    INNER JOIN #Tmp_PDASalesOrdDetPG a ON z.PACode = a.SlsPerID AND z.OrderNumber = a.OrderNbr AND z.BranchID = a.BranchID
    INNER JOIN #Tmp_PDASalesOrdPG b ON a.BranchID = b.BranchID AND a.OrderNbr = b.OrderNbr AND a.SlsPerID = b.SlsPerID
    LEFT JOIN dbo.SYS_SubCompany c WITH (NOLOCK) ON c.SubCpnyID = a.BranchID
    LEFT JOIN dbo.SYS_Company d WITH (NOLOCK) ON d.CpnyID = c.CpnyID AND d.CpnyType = 'NPP'
    INNER JOIN dbo.AR_Customer e WITH (NOLOCK) ON e.CustId = b.CustID
    LEFT JOIN dbo.AR_Channel ch WITH (NOLOCK) ON ch.Code = e.Channel
    LEFT JOIN dbo.SI_Segment se WITH (NOLOCK) ON se.Code = e.Segment
    LEFT JOIN dbo.SI_SubSegment sm WITH (NOLOCK) ON sm.Code = e.SubSegment
    INNER JOIN dbo.Users u WITH (NOLOCK) ON u.UserName = a.SlsPerID
    LEFT JOIN dbo.AR_ShiftPG s WITH (NOLOCK) ON b.ShiftID = s.ShiftID
    LEFT JOIN dbo.SI_District f WITH (NOLOCK) ON e.District = f.District
    LEFT JOIN dbo.SI_Ward w WITH (NOLOCK) ON w.State = e.State AND w.District = e.District AND w.Ward = e.Ward
    LEFT JOIN dbo.SI_Territory h WITH (NOLOCK) ON h.Territory = d.Territory
    LEFT JOIN dbo.SI_Zone i WITH (NOLOCK) ON i.Code = h.Zone
    INNER JOIN dbo.IN_Inventory k WITH (NOLOCK) ON a.InvtID = k.InvtID
    LEFT JOIN dbo.vs_ProductHierarchy l WITH (NOLOCK) ON k.NodeID = l.BrandCode
    INNER JOIN dbo.IN_SKU m WITH (NOLOCK) ON m.Code = k.SKU
    LEFT JOIN #tblCnvfact n ON n.InvtID = a.InvtID AND b.OrderDate BETWEEN n.FromDate AND n.ToDate
    WHERE b.OrderDate BETWEEN @FromDate AND @ToDate
) x
GROUP BY OrderDate, OrderNumber, TCCode, TCName, SalesRegionCode, SalesRegion, SalesAreaCode, SalesArea,
         ProvinceCode, Province, WardCode, Ward,
         PACode, PAName, PAType, PALCode, PALName, PASCode, PASName,
         DMSCode, OutletCode, OutletName, Address, ChannelName, Segment, SubSegment, ShiftName,
         ProductCode, ProductName, SubCatCode, SubCatName, BrandCode, BrandName, SKUCode, SKUName,
         x.Unit, Price, IsEvent, EventType, OrderRemark, x.CoefficientCnv, x.ReportUnit;

DROP TABLE #PABase;
DROP TABLE #PA;
DROP TABLE #PAControl;
DROP TABLE #Tmp_PDASalesOrdDetPG;
DROP TABLE #Tmp_PDASalesOrdPG;
DROP TABLE #tblCnvfact;

SELECT * FROM @Result;
