/* Raw Data Chỉ tiêu của PA - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.PR_RawdataKPITarget).
   Token: {Cycle} (yyyyMM), ADF.PA_GET_RUN_JOBS thay bằng CYCLE của yêu cầu, vd 202611; để trống = tháng hiện tại.
   @ScopeUser cố định 'admin'. */
SET NOCOUNT ON;

DECLARE @InputCycle VARCHAR(30) = NULLIF('{Cycle}', '');
DECLARE @ScopeUser VARCHAR(50) = 'admin';

IF @InputCycle IS NOT NULL
   AND (@InputCycle NOT LIKE '[0-9][0-9][0-9][0-9][0-9][0-9]' OR TRY_CONVERT(DATE, @InputCycle + '01', 112) IS NULL)
BEGIN
    RAISERROR(N'Cycle phải có dạng yyyyMM, ví dụ 202611.', 16, 1);
    RETURN;
END
DECLARE @Cycle CHAR(6) = ISNULL(@InputCycle, CONVERT(CHAR(6), GETDATE(), 112));   -- kỳ nạp (yyyyMM)

DECLARE @FromDate  DATE = CONVERT(DATE, @Cycle + '01', 112);
DECLARE @CycleNbr  VARCHAR(20);
DECLARE @StartDate DATE;
DECLARE @EndDate   DATE;

SELECT @CycleNbr = a.CycleNbr, @StartDate = a.StartDate, @EndDate = a.EndDate
FROM dbo.SI_Cycle a WITH (NOLOCK)
WHERE @FromDate BETWEEN a.StartDate AND a.EndDate;

IF @StartDate IS NULL
BEGIN
    RAISERROR(N'Không tìm thấy kỳ trong SI_Cycle cho tháng %s.', 16, 1, @Cycle);
    RETURN;
END

/* Kết quả trả về ADF. Độ dài cột để rộng để không lỗi cắt chuỗi khi dữ liệu nguồn dài */
DECLARE @Result TABLE (
    Cycle CHAR(6), CycleNbr VARCHAR(50), ReportMonth VARCHAR(100),
    TCCode NVARCHAR(100), TCName NVARCHAR(500),
    SalesRegionCode NVARCHAR(100), SalesRegion NVARCHAR(500), SalesAreaCode NVARCHAR(100), SalesArea NVARCHAR(500),
    ProvinceCode NVARCHAR(100), Province NVARCHAR(500), DistrictCode NVARCHAR(100), District NVARCHAR(500),
    PACode NVARCHAR(100), PAName NVARCHAR(500), PAType NVARCHAR(500),
    PALCode NVARCHAR(100), PALName NVARCHAR(500), PASCode NVARCHAR(100), PASName NVARCHAR(500),
    OutletCode NVARCHAR(100), OutletName NVARCHAR(500), DMSCode NVARCHAR(100),
    SubCatCode NVARCHAR(100), SubCatName NVARCHAR(500), BrandCode NVARCHAR(100), BrandName NVARCHAR(500),
    SKUCode NVARCHAR(100), SKUName NVARCHAR(500), Unit NVARCHAR(100),
    [Target] FLOAT, ConversionFactor FLOAT, ReportTarget FLOAT
);

SELECT DISTINCT a.SKU, a.NodeID INTO #SKU_Hierarchy FROM dbo.IN_Inventory a WITH (NOLOCK);
CREATE CLUSTERED INDEX ix ON #SKU_Hierarchy (SKU);

CREATE TABLE #User (PA VARCHAR(30), patype VARCHAR(1000), Manager VARCHAR(30), Fromtime DATE, Totime DATE);
INSERT INTO #User (PA, patype)
EXEC dbo.PR_PAmanage_His @Username = @ScopeUser, @sday = @StartDate, @eday = @EndDate;

/* Xác định Manager theo kỳ (giữ nguyên store gốc) */
IF @StartDate < '20230801'
BEGIN
    UPDATE o SET o.Manager = pa.Manager, o.Fromtime = pa.fromtime, o.Totime = pa.totime, o.patype = pa.UserTypes
    FROM #User o
    LEFT JOIN dbo.vs_Users_His_ByTime pa WITH (NOLOCK) ON pa.UserName = o.PA
         AND (@StartDate BETWEEN pa.fromtime AND pa.totime OR @EndDate BETWEEN pa.fromtime AND pa.totime
              OR pa.fromtime BETWEEN @StartDate AND @EndDate OR pa.totime BETWEEN @StartDate AND @EndDate)
    WHERE CAST(pa.fromtime AS DATE) <> CAST(pa.totime AS DATE);
END
ELSE IF FORMAT(@StartDate, 'yyyyMM') = FORMAT(GETDATE(), 'yyyyMM')
BEGIN
    UPDATE o SET o.Manager = u.Manager, o.Fromtime = DATEADD(MONTH, DATEDIFF(MONTH, 0, GETDATE()), 0),
                 o.Totime = EOMONTH(GETDATE()), o.patype = u.UserTypes
    FROM #User o
    INNER JOIN dbo.Users u WITH (NOLOCK) ON o.PA = u.UserName;
END
ELSE
BEGIN
    UPDATE o SET o.Manager = u.Manager, o.Fromtime = @StartDate, o.Totime = @EndDate, o.patype = u.UserTypes
    FROM #User o
    INNER JOIN dbo.UserManageByCycle u WITH (NOLOCK) ON o.PA = u.UserName
    WHERE FORMAT(@StartDate, 'yyyyMM') = u.Cycle;
END

/* Lịch ngày trong kỳ */
SELECT TOP (CASE WHEN @EndDate >= @StartDate THEN DATEDIFF(DAY, @StartDate, @EndDate) + 1 ELSE 0 END)
       d = DATEADD(DAY, ROW_NUMBER() OVER (ORDER BY (SELECT NULL)) - 1, @StartDate)
INTO #Cal
FROM sys.all_columns c1 CROSS JOIN sys.all_columns c2;
CREATE CLUSTERED INDEX ix ON #Cal (d);

SELECT fromtime, totime, UserName, UserTypes, Manager
INTO #His
FROM dbo.vs_Users_His_ByTime WITH (NOLOCK)
WHERE fromtime <= @EndDate AND totime >= @StartDate;
CREATE CLUSTERED INDEX ix ON #His (UserName, fromtime, totime);
CREATE INDEX ix ON #User (PA) INCLUDE (Manager, Fromtime, Totime, patype);

/* Số ngày làm việc của PA theo từng tổ hợp PAL/PAS */
CREATE TABLE #temptable (PACode VARCHAR(30), PAName NVARCHAR(250), PAType NVARCHAR(250),
                         PALCode VARCHAR(30), PALName NVARCHAR(250), PASCode VARCHAR(30),
                         PASName NVARCHAR(250), WorkingDays INT);

INSERT INTO #temptable (PACode, PAName, PAType, PALCode, PALName, PASCode, PASName, WorkingDays)
SELECT
    PACode  = pau.UserName,
    PAName  = pau.FirstName,
    PAType  = rpa.[Desc],
    PALCode = CASE WHEN dd.d <= palu.EndWork OR palu.EndWork = '1900-01-01'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.patype = 'PAS' THEN 'Vacancy' ELSE palu.UserName END)
                   ELSE 'Vacancy' END,
    PALName = CASE WHEN dd.d <= palu.EndWork OR palu.EndWork = '1900-01-01'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.patype = 'PAS' THEN 'Vacancy' ELSE palu.FirstName END)
                   ELSE 'Vacancy' END,
    PASCode = CASE WHEN dd.d <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pal.patype = 'PAS'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.UserName WHEN pal.patype = 'PAS' THEN palu.UserName ELSE pasu.UserName END)
                   ELSE 'Vacancy' END,
    PASName = CASE WHEN dd.d <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pal.patype = 'PAS'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.FirstName WHEN pal.patype = 'PAS' THEN palu.FirstName ELSE pasu.FirstName END)
                   ELSE 'Vacancy' END,
    WorkingDays = 1
FROM #User a
CROSS JOIN #Cal dd
LEFT JOIN dbo.Users pau WITH (NOLOCK) ON pau.UserName = a.PA
LEFT JOIN #His pa ON pa.UserName = a.PA AND dd.d BETWEEN pa.fromtime AND pa.totime
LEFT JOIN dbo.SYS_Role rpa WITH (NOLOCK) ON rpa.RoleID = pa.UserTypes
LEFT JOIN #User pal ON a.Manager = pal.PA AND dd.d BETWEEN pal.Fromtime AND pal.Totime
LEFT JOIN dbo.Users palu WITH (NOLOCK) ON palu.UserName = pal.PA
LEFT JOIN #User pas ON pal.Manager = pas.PA AND dd.d BETWEEN pas.Fromtime AND pas.Totime
LEFT JOIN dbo.Users pasu WITH (NOLOCK) ON pasu.UserName = pas.PA;

SELECT PACode, PAName, PAType, PALCode, PALName, PASCode, PASName,
       WorkingDays = SUM(WorkingDays)
INTO #temptable2
FROM #temptable
GROUP BY PACode, PAName, PAType, PALCode, PALName, PASCode, PASName
HAVING PAName IS NOT NULL
OPTION (HASH GROUP);

SELECT PACode, PAName, WorkingDays = SUM(WorkingDays)
INTO #temptable4
FROM #temptable2
GROUP BY PACode, PAName
HAVING PAName IS NOT NULL;

CREATE CLUSTERED INDEX ix ON #temptable2 (PACode);
CREATE CLUSTERED INDEX ix ON #temptable4 (PACode);

/* Chỉ tiêu phân bổ theo số ngày làm việc (bảng hiện tại + bảng _OLD) */
SELECT *
INTO #temptable3
FROM (
    SELECT a.CycleNbr, a.BranchID, a.CustID, x.PACode, x.PAName, x.PAType, x.PALCode, x.PALName,
           x.PASCode, x.PASName, a.ClassID, [Target] = SUM(a.Target * x.WorkingDays / a4.WorkingDays)
    FROM dbo.PG_KPISales_Class a WITH (NOLOCK)
    INNER JOIN dbo.PG_KPISales_All b WITH (NOLOCK) ON a.KPINbr = b.KPINbr AND a.CustID = b.CustID AND a.SlsperID = b.SlsperID AND a.CycleNbr = b.CycleNbr
    INNER JOIN dbo.PG_KPIHeader z WITH (NOLOCK) ON z.KPINbr = a.KPINbr AND z.CycleNbr = a.CycleNbr
    LEFT JOIN #temptable2 x ON x.PACode = a.SlsperID
    LEFT JOIN #temptable4 a4 ON a4.PACode = a.SlsperID
    WHERE a.CycleNbr = @CycleNbr AND z.Status = 'C' AND a.ClassID <> 'PH008020'
    GROUP BY a.CycleNbr, a.BranchID, a.CustID, x.PACode, x.PAName, x.PAType, x.PALCode, x.PALName,
             x.PASCode, x.PASName, a.ClassID

    UNION

    SELECT a.CycleNbr, a.BranchID, a.CustID, x.PACode, x.PAName, x.PAType, x.PALCode, x.PALName,
           x.PASCode, x.PASName, a.ClassID, [Target] = SUM(a.Target * x.WorkingDays / a4.WorkingDays)
    FROM dbo.PG_KPISales_Class_OLD a WITH (NOLOCK)
    INNER JOIN dbo.PG_KPISales_All_OLD b WITH (NOLOCK) ON a.KPINbr = b.KPINbr AND a.CustID = b.CustID AND a.SlsperID = b.SlsperID AND a.CycleNbr = b.CycleNbr
    INNER JOIN dbo.PG_KPIHeader_OLD z WITH (NOLOCK) ON z.KPINbr = a.KPINbr AND z.CycleNbr = a.CycleNbr
    LEFT JOIN #temptable2 x ON x.PACode = a.SlsperID
    LEFT JOIN #temptable4 a4 ON a4.PACode = a.SlsperID
    WHERE a.CycleNbr = @CycleNbr AND z.Status = 'C' AND a.ClassID <> 'PH008020'
    GROUP BY a.CycleNbr, a.BranchID, a.CustID, x.PACode, x.PAName, x.PAType, x.PALCode, x.PALName,
             x.PASCode, x.PASName, a.ClassID
) k;

INSERT INTO @Result
SELECT
    Cycle            = @Cycle,                  -- [Cycle]
    CycleNbr         = a.CycleNbr,              -- [Cycle Nbr]
    ReportMonth      = CAST(FORMAT(r.StartDate, 'MMM-yy') AS VARCHAR(100)),  -- [Tháng]
    TCCode           = c.CpnyID,                -- [TC Code]
    TCName           = d.CpnyName,              -- [TC Name]
    SalesRegionCode  = h.Zone,                  -- [Sales Region Code]
    SalesRegion      = i.Descr,                 -- [Sales Region]
    SalesAreaCode    = ISNULL(h.Territory, u.Territory),  -- [Sales Area Code]
    SalesArea        = ISNULL(h.Descr, q.Descr),          -- [Sales Area]
    ProvinceCode     = f.District,              -- [Province Code]
    Province         = f.Name,                  -- [Tỉnh/TP]
    DistrictCode     = w.Ward,                  -- [District Code]
    District         = w.Name,                  -- [Quận/Huyện]
    PACode           = a.PACode,                -- [PA Code]
    PAName           = a.PAName,                -- [PA Name]
    PAType           = a.PAType,                -- [PA Type]
    PALCode          = a.PALCode,               -- [PAL Code]
    PALName          = a.PALName,               -- [PAL Name]
    PASCode          = a.PASCode,               -- [PAS Code]
    PASName          = a.PASName,               -- [PAS Name]
    OutletCode       = a.CustID,                -- [Outlet Code]
    OutletName       = e.CustName,              -- [Outlet Name]
    DMSCode          = e.RefCustID,             -- [DMS Code]
    SubCatCode       = l.SubCatCode,            -- [Sub Cat Code]
    SubCatName       = l.SubCatName,            -- [Sub Cat Name]
    BrandCode        = l.BrandCode,             -- [Brand Code]
    BrandName        = l.BrandName,             -- [Brand Name]
    SKUCode          = a.ClassID,               -- [SKU Code]
    SKUName          = m.Descr,                 -- [SKU Name]
    Unit             = m.Unit,                  -- [Đơn Vị]
    [Target]         = a.[Target],              -- [Chỉ Tiêu]
    ConversionFactor = ISNULL(TRY_CAST(NULLIF(LTRIM(RTRIM(m.Coefficient)), '') AS FLOAT), 1),  -- [Hệ số quy đổi]
    ReportTarget     = a.[Target] * ISNULL(TRY_CAST(NULLIF(LTRIM(RTRIM(m.Coefficient)), '') AS FLOAT), 1)  -- [Chỉ tiêu báo cáo]
FROM #temptable3 a
LEFT JOIN dbo.SYS_SubCompany c WITH (NOLOCK) ON c.SubCpnyID = a.BranchID
LEFT JOIN dbo.SYS_Company d WITH (NOLOCK) ON d.CpnyID = c.CpnyID AND d.CpnyType = 'NPP'
LEFT JOIN dbo.AR_Customer e WITH (NOLOCK) ON e.CustId = a.CustID AND a.BranchID = e.BranchID
INNER JOIN dbo.Users u WITH (NOLOCK) ON u.UserName = a.PACode
LEFT JOIN dbo.SI_District f WITH (NOLOCK) ON e.District = f.District
LEFT JOIN dbo.SI_Ward w WITH (NOLOCK) ON w.State = e.State AND w.District = e.District AND w.Ward = e.Ward
LEFT JOIN dbo.SI_Territory h WITH (NOLOCK) ON h.Territory = d.Territory
LEFT JOIN dbo.SI_Zone i WITH (NOLOCK) ON i.Code = h.Zone
LEFT JOIN dbo.SI_Territory q WITH (NOLOCK) ON q.Territory = u.Territory
LEFT JOIN #SKU_Hierarchy k ON a.ClassID = k.SKU
LEFT JOIN dbo.vs_ProductHierarchy l WITH (NOLOCK) ON k.NodeID = l.BrandCode
LEFT JOIN dbo.IN_SKU m WITH (NOLOCK) ON m.Code = a.ClassID
LEFT JOIN dbo.SI_Cycle r WITH (NOLOCK) ON r.CycleNbr = a.CycleNbr;

DROP TABLE #SKU_Hierarchy;
DROP TABLE #temptable;
DROP TABLE #temptable2;
DROP TABLE #temptable3;
DROP TABLE #temptable4;
DROP TABLE #Cal;
DROP TABLE #His;
DROP TABLE #User;

SELECT * FROM @Result;
