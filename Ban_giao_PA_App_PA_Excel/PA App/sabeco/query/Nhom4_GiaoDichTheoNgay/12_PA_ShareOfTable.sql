/* Raw Data Share of Table - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.PR_RawdataShareOfTable).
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

CREATE TABLE #PABase (userid VARCHAR(100), patype VARCHAR(1000));
INSERT INTO #PABase (userid, patype)
EXEC dbo.PR_PAmanage @Username = @ScopeUser;

CREATE TABLE #PA (userid VARCHAR(100), patype VARCHAR(1000), Manager VARCHAR(30), Fromtime DATE, Totime DATE);

/* Lượt viếng thăm (bảng hiện tại + bảng _Old) */
SELECT *
INTO #tmp_PGVisit
FROM (
    SELECT a.BranchID, a.ID, a.CustID, a.SlsPerID, a.VisitDate, a.Checkin, a.Checkout, a.CheckinNote, a.CheckOutNote, a.ShiftID
    FROM dbo.PPC_PGVisit a WITH (NOLOCK)
    INNER JOIN #PABase z ON z.userid = a.SlsPerID
    INNER JOIN dbo.AR_Customer c WITH (NOLOCK) ON a.CustID = c.CustId
    INNER JOIN dbo.vs_PA u WITH (NOLOCK) ON u.PACode = a.SlsPerID
    WHERE a.VisitDate BETWEEN @FromDate AND @ToDate AND c.Channel <> 'OC001002'
    UNION
    SELECT a.BranchID, a.ID, a.CustID, a.SlsPerID, a.VisitDate, a.Checkin, a.Checkout, a.CheckinNote, a.CheckOutNote, a.ShiftID
    FROM dbo.PPC_PGVisit_Old a WITH (NOLOCK)
    INNER JOIN #PABase z ON z.userid = a.SlsPerID
    INNER JOIN dbo.AR_Customer c WITH (NOLOCK) ON a.CustID = c.CustId
    INNER JOIN dbo.vs_PA u WITH (NOLOCK) ON u.PACode = a.SlsPerID
    WHERE a.VisitDate BETWEEN @FromDate AND @ToDate AND c.Channel <> 'OC001002'
) tmp;
CREATE INDEX ix_tmp_PGVisit ON #tmp_PGVisit (ID);

SELECT *
INTO #tmp_ShareOfTable
FROM (
    SELECT r.VisitID, r.ConversionTable, r.QtySaiGon, r.QtyCompetitor, r.QtySoftDrink, r.QtyShareTable, r.QtyOther,
           r.TotQty, r.TotMarketShare, r.LUpd_DateTime
    FROM dbo.PPC_ShareOfTable r WITH (NOLOCK)
    INNER JOIN #tmp_PGVisit a ON r.VisitID = a.ID
    UNION
    SELECT r.VisitID, r.ConversionTable, r.QtySaiGon, r.QtyCompetitor, r.QtySoftDrink, r.QtyShareTable, r.QtyOther,
           r.TotQty, r.TotMarketShare, r.LUpd_DateTime
    FROM dbo.PPC_ShareOfTable_Old r WITH (NOLOCK)
    INNER JOIN #tmp_PGVisit a ON r.VisitID = a.ID
) tmp;

/* Tỉnh/TP theo vs_Geography (giữ cách tính của store gốc) */
SELECT c.CustID, g.Province, g.ProvinceName,
       District     = STRING_AGG(g.District, ', '),
       DistrictName = STRING_AGG(g.DistrictName, ', ')
INTO #Geo
FROM dbo.AR_Customer c WITH (NOLOCK)
CROSS APPLY STRING_SPLIT(c.District, ',') AS d
LEFT JOIN dbo.vs_Geography g WITH (NOLOCK) ON LTRIM(RTRIM(d.value)) = g.District AND c.State = g.Province AND c.Territory = g.AreaCode
WHERE c.CustID IN (SELECT CustID FROM #tmp_PGVisit)
GROUP BY c.CustID, g.RegionCode, g.RegionName, g.AreaCode, g.AreaName, g.Province, g.ProvinceName;

/* Độ dài cột để rộng để không lỗi cắt chuỗi khi dữ liệu nguồn dài */
DECLARE @Result TABLE (
    SalesRegionCode NVARCHAR(100), SalesRegionName NVARCHAR(500), SalesAreaCode NVARCHAR(100), SalesAreaName NVARCHAR(500),
    BranchCode NVARCHAR(50), BranchName NVARCHAR(500), ProvinceCode NVARCHAR(MAX), ProvinceName NVARCHAR(MAX),
    DistrictCode NVARCHAR(100), DistrictName NVARCHAR(500),
    PASCode NVARCHAR(100), PASName NVARCHAR(500), PALCode NVARCHAR(100), PALName NVARCHAR(500),
    PACode NVARCHAR(50), PAName NVARCHAR(500), PAType NVARCHAR(500),
    OutletCode NVARCHAR(50), OutletName NVARCHAR(500), ChannelCode NVARCHAR(100), ChannelName NVARCHAR(500),
    SubSegmentCode NVARCHAR(100), SubSegmentName NVARCHAR(500),
    TableConvert FLOAT, SaigonBeer FLOAT, Competitors FLOAT, SoftDrink FLOAT, SharedTable FLOAT, Others FLOAT,
    TotalOfTable FLOAT, ShareOfTable DECIMAL(18, 2), PctConversion DECIMAL(18, 2), TotalBeerTable FLOAT,
    PctBSGShareOfBeerTable DECIMAL(18, 2),
    CreateDate DATE, WorkingShiftCode NVARCHAR(50), StartTime TIME(0), EndTime TIME(0), CreateTime TIME(0),
    CheckinTime TIME(0), CheckinNote NVARCHAR(MAX), CheckoutTime TIME(0), CheckoutNote NVARCHAR(MAX)
);

/* Cấp quản lý PA -> PAL -> PAS: xử lý từng tháng */
DECLARE @MonthStart DATE = DATEFROMPARTS(YEAR(@FromDate), MONTH(@FromDate), 1);
DECLARE @F DATE, @T DATE;

WHILE @MonthStart <= @ToDate
BEGIN
    SET @F = CASE WHEN @MonthStart > @FromDate THEN @MonthStart ELSE @FromDate END;
    SET @T = CASE WHEN EOMONTH(@MonthStart) < @ToDate THEN EOMONTH(@MonthStart) ELSE @ToDate END;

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

    INSERT INTO @Result
    SELECT
        SalesRegionCode = zo.Code,                -- [Sales Region Code]
        SalesRegionName = zo.Descr,               -- [Sales Region Name]
        SalesAreaCode   = tr.Territory,           -- [Sales Area Code]
        SalesAreaName   = tr.Descr,               -- [Sales Area Name]
        BranchCode      = cp.CpnyID,              -- [Branch Code]
        BranchName      = cp.CpnyName,            -- [Branch Name]
        ProvinceCode    = g.District,             -- [Province Code]
        ProvinceName    = g.DistrictName,         -- [Province Name]
        DistrictCode    = wa.Ward,                -- [District Code]
        DistrictName    = wa.Name,                -- [District Name]
        PASCode = CASE WHEN a.VisitDate < pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pal.patype = 'PAS' OR pau.UserTypes = 'PAS'
                       THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.UserName WHEN pau.UserTypes = 'PAS' THEN pau.UserName ELSE pasu.UserName END)
                       ELSE 'Vacancy' END,        -- [PAS Code]
        PASName = CASE WHEN a.VisitDate < pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pal.patype = 'PAS' OR pau.UserTypes = 'PAS'
                       THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.FirstName WHEN pau.UserTypes = 'PAS' THEN pau.FirstName ELSE pasu.FirstName END)
                       ELSE 'Vacancy' END,        -- [PAS Name]
        PALCode = CASE WHEN a.VisitDate < palu.EndWork OR palu.EndWork = '1900-01-01' OR pau.UserTypes = 'PAS'
                       THEN (CASE WHEN pau.UserTypes = 'PAL' THEN pau.UserName WHEN pau.UserTypes = 'PAS' THEN '' WHEN pal.patype = 'PAS' THEN 'Vacancy' ELSE palu.UserName END)
                       ELSE 'Vacancy' END,        -- [PAL Code]
        PALName = CASE WHEN a.VisitDate < palu.EndWork OR palu.EndWork = '1900-01-01' OR pau.UserTypes = 'PAS'
                       THEN (CASE WHEN pau.UserTypes = 'PAL' THEN pau.FirstName WHEN pau.UserTypes = 'PAS' THEN '' WHEN pal.patype = 'PAS' THEN 'Vacancy' ELSE palu.FirstName END)
                       ELSE 'Vacancy' END,        -- [PAL Name]
        PACode          = u.PACode,               -- [PA Code]
        PAName          = u.PAName,               -- [PA Name]
        PAType          = u.PATypeName,           -- [PA Type]
        OutletCode      = a.CustID,               -- [Outlet Code]
        OutletName      = c.CustName,             -- [Outlet Name]
        ChannelCode     = ch.Code,                -- [Channel Code]
        ChannelName     = ch.Descr,               -- [Channel Name]
        SubSegmentCode  = ss.Code,                -- [SubSegment Code]
        SubSegmentName  = ss.Descr,               -- [SubSegment Name]
        TableConvert    = r.ConversionTable,      -- [Table Convert]
        SaigonBeer      = r.QtySaiGon,            -- [Saigon Beer]
        Competitors     = r.QtyCompetitor,        -- [Competitors]
        SoftDrink       = r.QtySoftDrink,         -- [Soft Drink]
        SharedTable     = r.QtyShareTable,        -- [Shared Table]
        Others          = r.QtyOther,             -- [Others]
        TotalOfTable    = r.TotQty,               -- [Total of Table]
        ShareOfTable    = ROUND(r.TotMarketShare, 2),  -- [Share of Table]
        PctConversion   = ROUND(CASE WHEN ISNULL(r.QtySaiGon, 0) + ISNULL(r.QtyCompetitor, 0) + ISNULL(r.QtyShareTable, 0) <> 0
                                     THEN CAST(r.ConversionTable AS FLOAT) / (r.QtySaiGon + r.QtyCompetitor + r.QtyShareTable) * 100
                                     ELSE 0 END, 2),  -- [% Convertion]
        TotalBeerTable  = CAST(ISNULL(r.QtySaiGon, 0) + ISNULL(r.QtyCompetitor, 0) + ISNULL(r.QtyShareTable, 0) AS FLOAT),  -- [Total Beer Table]
        PctBSGShareOfBeerTable = ROUND(IIF(r.QtySaiGon + r.QtyCompetitor + r.QtyShareTable <> 0,
                                            (r.QtySaiGon + 0.5 * r.QtyShareTable) / CAST(r.QtySaiGon + r.QtyCompetitor + r.QtyShareTable AS FLOAT),
                                            0) * 100, 2),  -- [% BSG Share of Beer table]
        CreateDate       = CAST(a.VisitDate AS DATE),  -- [Create Date]
        WorkingShiftCode = s.ShiftID,             -- [Working Shift Code]
        StartTime        = CAST(s.FromHour AS TIME(0)),  -- [Start Time]
        EndTime          = CAST(s.ToHour AS TIME(0)),    -- [End Time]
        CreateTime       = CAST(r.LUpd_DateTime AS TIME(0)),  -- [Create Time]
        CheckinTime      = CAST(a.Checkin AS TIME(0)),   -- [Check-in Time]
        CheckinNote      = a.CheckinNote,         -- [Check-in Note]
        CheckoutTime     = CAST(a.Checkout AS TIME(0)),  -- [Check-out Time]
        CheckoutNote     = a.CheckOutNote         -- [Check-out Note]
    FROM #tmp_ShareOfTable r
    INNER JOIN #tmp_PGVisit a ON r.VisitID = a.ID
    INNER JOIN dbo.AR_Customer c WITH (NOLOCK) ON a.CustID = c.CustId
    INNER JOIN dbo.vs_PA u WITH (NOLOCK) ON u.PACode = a.SlsPerID
    INNER JOIN #PA z ON z.userid = a.SlsPerID AND a.VisitDate BETWEEN z.Fromtime AND z.Totime
    LEFT JOIN dbo.Users pau WITH (NOLOCK) ON pau.UserName = z.userid
    LEFT JOIN #PA pal ON z.Manager = pal.userid AND a.VisitDate BETWEEN pal.Fromtime AND pal.Totime
    LEFT JOIN dbo.Users palu WITH (NOLOCK) ON palu.UserName = pal.userid
    LEFT JOIN #PA pas ON pal.Manager = pas.userid AND a.VisitDate BETWEEN pas.Fromtime AND pas.Totime
    LEFT JOIN dbo.Users pasu WITH (NOLOCK) ON pasu.UserName = pas.userid
    LEFT JOIN dbo.AR_Channel ch WITH (NOLOCK) ON ch.Code = c.Channel
    LEFT JOIN dbo.SI_SubSegment ss WITH (NOLOCK) ON c.SubSegment = ss.Code AND c.Segment = ss.Segment
    LEFT JOIN #Geo g ON c.CustID = g.CustID
    LEFT JOIN dbo.SI_Ward wa WITH (NOLOCK) ON wa.Ward = c.Ward AND wa.District = c.District AND wa.State = c.State
    LEFT JOIN dbo.AR_ShiftPG s WITH (NOLOCK) ON s.ShiftID = a.ShiftID
    LEFT JOIN dbo.SYS_Company cp WITH (NOLOCK) ON cp.CpnyID = a.BranchID
    LEFT JOIN dbo.SI_Territory tr WITH (NOLOCK) ON tr.Territory = cp.Territory
    LEFT JOIN dbo.SI_Zone zo WITH (NOLOCK) ON zo.Code = tr.Zone
    WHERE a.VisitDate BETWEEN @F AND @T;

    SET @MonthStart = DATEADD(MONTH, 1, @MonthStart);
END

DROP TABLE #PABase;
DROP TABLE #PA;
DROP TABLE #tmp_PGVisit;
DROP TABLE #tmp_ShareOfTable;
DROP TABLE #Geo;

SELECT * FROM @Result;
