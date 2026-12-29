DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'SET NOCOUNT ON;

DECLARE @InputCycle VARCHAR(30) = NULLIF(''{Cycle}'', '''');
DECLARE @ScopeUser VARCHAR(50) = ''admin'';

IF @InputCycle IS NOT NULL
   AND (@InputCycle NOT LIKE ''[0-9][0-9][0-9][0-9][0-9][0-9]'' OR TRY_CONVERT(DATE, @InputCycle + ''01'', 112) IS NULL)
BEGIN
    RAISERROR(N''Cycle phải có dạng yyyyMM, ví dụ 202611.'', 16, 1);
    RETURN;
END
DECLARE @Cycle CHAR(6) = ISNULL(@InputCycle, CONVERT(CHAR(6), GETDATE(), 112));

DECLARE @FromDate  DATE = CONVERT(DATE, @Cycle + ''01'', 112);
DECLARE @CycleNbr  VARCHAR(20);
DECLARE @StartDate DATE;
DECLARE @EndDate   DATE;

SELECT @CycleNbr = a.CycleNbr, @StartDate = a.StartDate, @EndDate = a.EndDate
FROM dbo.SI_Cycle a WITH (NOLOCK)
WHERE @FromDate BETWEEN a.StartDate AND a.EndDate;

IF @StartDate IS NULL
BEGIN
    RAISERROR(N''Không tìm thấy kỳ trong SI_Cycle cho tháng %s.'', 16, 1, @Cycle);
    RETURN;
END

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

IF @StartDate < ''20230801''
BEGIN
    UPDATE o SET o.Manager = pa.Manager, o.Fromtime = pa.fromtime, o.Totime = pa.totime, o.patype = pa.UserTypes
    FROM #User o
    LEFT JOIN dbo.vs_Users_His_ByTime pa WITH (NOLOCK) ON pa.UserName = o.PA
         AND (@StartDate BETWEEN pa.fromtime AND pa.totime OR @EndDate BETWEEN pa.fromtime AND pa.totime
              OR pa.fromtime BETWEEN @StartDate AND @EndDate OR pa.totime BETWEEN @StartDate AND @EndDate)
    WHERE CAST(pa.fromtime AS DATE) <> CAST(pa.totime AS DATE);
END
ELSE IF FORMAT(@StartDate, ''yyyyMM'') = FORMAT(GETDATE(), ''yyyyMM'')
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
    WHERE FORMAT(@StartDate, ''yyyyMM'') = u.Cycle;
END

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

CREATE TABLE #temptable (PACode VARCHAR(30), PAName NVARCHAR(250), PAType NVARCHAR(250),
                         PALCode VARCHAR(30), PALName NVARCHAR(250), PASCode VARCHAR(30),
                         PASName NVARCHAR(250), WorkingDays INT);

INSERT INTO #temptable (PACode, PAName, PAType, PALCode, PALName, PASCode, PASName, WorkingDays)
SELECT
    PACode  = pau.UserName,
    PAName  = pau.FirstName,
    PAType  = rpa.[Desc],
    PALCode = CASE WHEN dd.d <= palu.EndWork OR palu.EndWork = ''1900-01-01''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.patype = ''PAS'' THEN ''Vacancy'' ELSE palu.UserName END)
                   ELSE ''Vacancy'' END,
    PALName = CASE WHEN dd.d <= palu.EndWork OR palu.EndWork = ''1900-01-01''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.patype = ''PAS'' THEN ''Vacancy'' ELSE palu.FirstName END)
                   ELSE ''Vacancy'' END,
    PASCode = CASE WHEN dd.d <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.patype = ''PAS''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.UserName WHEN pal.patype = ''PAS'' THEN palu.UserName ELSE pasu.UserName END)
                   ELSE ''Vacancy'' END,
    PASName = CASE WHEN dd.d <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.patype = ''PAS''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.FirstName WHEN pal.patype = ''PAS'' THEN palu.FirstName ELSE pasu.FirstName END)
                   ELSE ''Vacancy'' END,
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
    WHERE a.CycleNbr = @CycleNbr AND z.Status = ''C'' AND a.ClassID <> ''PH008020''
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
    WHERE a.CycleNbr = @CycleNbr AND z.Status = ''C'' AND a.ClassID <> ''PH008020''
    GROUP BY a.CycleNbr, a.BranchID, a.CustID, x.PACode, x.PAName, x.PAType, x.PALCode, x.PALName,
             x.PASCode, x.PASName, a.ClassID
) k;

INSERT INTO @Result
SELECT
    Cycle            = @Cycle,
    CycleNbr         = a.CycleNbr,
    ReportMonth      = CAST(FORMAT(r.StartDate, ''MMM-yy'') AS VARCHAR(100)),
    TCCode           = c.CpnyID,
    TCName           = d.CpnyName,
    SalesRegionCode  = h.Zone,
    SalesRegion      = i.Descr,
    SalesAreaCode    = ISNULL(h.Territory, u.Territory),
    SalesArea        = ISNULL(h.Descr, q.Descr),
    ProvinceCode     = f.District,
    Province         = f.Name,
    DistrictCode     = w.Ward,
    District         = w.Name,
    PACode           = a.PACode,
    PAName           = a.PAName,
    PAType           = a.PAType,
    PALCode          = a.PALCode,
    PALName          = a.PALName,
    PASCode          = a.PASCode,
    PASName          = a.PASName,
    OutletCode       = a.CustID,
    OutletName       = e.CustName,
    DMSCode          = e.RefCustID,
    SubCatCode       = l.SubCatCode,
    SubCatName       = l.SubCatName,
    BrandCode        = l.BrandCode,
    BrandName        = l.BrandName,
    SKUCode          = a.ClassID,
    SKUName          = m.Descr,
    Unit             = m.Unit,
    [Target]         = a.[Target],
    ConversionFactor = ISNULL(TRY_CAST(NULLIF(LTRIM(RTRIM(m.Coefficient)), '''') AS FLOAT), 1),
    ReportTarget     = a.[Target] * ISNULL(TRY_CAST(NULLIF(LTRIM(RTRIM(m.Coefficient)), '''') AS FLOAT), 1)
FROM #temptable3 a
LEFT JOIN dbo.SYS_SubCompany c WITH (NOLOCK) ON c.SubCpnyID = a.BranchID
LEFT JOIN dbo.SYS_Company d WITH (NOLOCK) ON d.CpnyID = c.CpnyID AND d.CpnyType = ''NPP''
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
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_KPITarget_PrevMonth',
       JOB_DESC    = N'Raw Data Chỉ tiêu của PA - chốt tháng trước (ngày 5)',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'MONTH',
       JOB_ORDER   = 9,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.PR_RawdataKPITarget',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_KPI_TARGET_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 209;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 209, N'SDE_PA_KPITarget_PrevMonth', N'Raw Data Chỉ tiêu của PA - chốt tháng trước (ngày 5)', N'SDE', N'MONTH', 9, @SrcQuery, N'PROC dbo.PR_RawdataKPITarget', N'PA_APP', N'STG.PA_KPI_TARGET_FS',
       NULL, NULL, 1, N'5', 1,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 209);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_KPI_TARGET] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_KPITarget_PrevMonth',
       JOB_DESC    = N'Raw Data Chỉ tiêu của PA - chốt tháng trước (ngày 5)',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'MONTH',
       JOB_ORDER   = 9,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_KPI_TARGET_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_KPI_TARGET_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 309;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 309, N'SIL_PA_KPITarget_PrevMonth', N'Raw Data Chỉ tiêu của PA - chốt tháng trước (ngày 5)', N'SIL', N'MONTH', 9, @SrcQuery, N'STG.PA_KPI_TARGET_FS', N'SYNAPSE', N'DWH.PA_KPI_TARGET_F',
       NULL, NULL, 1, N'5', 1,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 309);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'SET NOCOUNT ON;

DECLARE @FromDate DATE = CAST(NULLIF(''{FromDate}'', '''') AS DATE);
DECLARE @ToDate DATE = CAST(NULLIF(''{ToDate}'', '''') AS DATE);
DECLARE @ScopeUser VARCHAR(50) = ''admin'';

IF @ToDate IS NULL SET @ToDate = CAST(GETDATE() AS DATE);
IF @FromDate IS NULL SET @FromDate = DATEADD(DAY, -6, @ToDate);
IF @FromDate > @ToDate
BEGIN
    RAISERROR(N''@FromDate phải nhỏ hơn hoặc bằng @ToDate.'', 16, 1);
    RETURN;
END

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

DECLARE @MonthStart DATE = DATEFROMPARTS(YEAR(@FromDate), MONTH(@FromDate), 1);
DECLARE @F DATE, @T DATE;

WHILE @MonthStart <= @ToDate
BEGIN
    SET @F = CASE WHEN @MonthStart > @FromDate THEN @MonthStart ELSE @FromDate END;
    SET @T = CASE WHEN EOMONTH(@MonthStart) < @ToDate THEN EOMONTH(@MonthStart) ELSE @ToDate END;

    IF @F < ''20230801''
    BEGIN
        INSERT INTO #PAControl
        SELECT DISTINCT
            b.BranchID,
            OrderNumber = a.OrderNbr,
            PACode  = a.SlsPerID,
            PAName  = pau.FirstName,
            PAType  = CONVERT(NVARCHAR(255), rpa.[Desc]),
            PALCode = CASE WHEN b.OrderDate <= palu.EndWork OR palu.EndWork = ''1900-01-01'' OR pau.StatusApprove IN (''H'', ''W'')
                           THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.UserTypes = ''PAS'' THEN ''Vacancy'' ELSE palu.UserName END)
                           ELSE ''Vacancy'' END,
            PALName = CASE WHEN b.OrderDate <= palu.EndWork OR palu.EndWork = ''1900-01-01'' OR pau.StatusApprove IN (''H'', ''W'')
                           THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.UserTypes = ''PAS'' THEN ''Vacancy'' ELSE palu.FirstName END)
                           ELSE ''Vacancy'' END,
            PASCode = CASE WHEN b.OrderDate <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pasu.StatusApprove IN (''H'', ''W'') OR pal.UserTypes = ''PAS''
                           THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.UserName WHEN pal.UserTypes = ''PAS'' THEN palu.UserName ELSE pasu.UserName END)
                           ELSE ''Vacancy'' END,
            PASName = CASE WHEN b.OrderDate <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pasu.StatusApprove IN (''H'', ''W'') OR pal.UserTypes = ''PAS''
                           THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.FirstName WHEN pal.UserTypes = ''PAS'' THEN palu.FirstName ELSE pasu.FirstName END)
                           ELSE ''Vacancy'' END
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

        IF FORMAT(@F, ''yyyyMM'') = FORMAT(GETDATE(), ''yyyyMM'')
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
            WHERE FORMAT(@F, ''yyyyMM'') = u.Cycle;
        END

        INSERT INTO #PAControl
        SELECT DISTINCT
            b.BranchID,
            OrderNumber = a.OrderNbr,
            PACode  = a.SlsPerID,
            PAName  = pau.FirstName,
            PAType  = rpa.[Desc],
            PALCode = CASE WHEN b.OrderDate <= palu.EndWork OR palu.EndWork = ''1900-01-01'' OR pau.StatusApprove IN (''H'', ''W'')
                           THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.patype = ''PAS'' THEN ''Vacancy'' ELSE palu.UserName END)
                           ELSE ''Vacancy'' END,
            PALName = CASE WHEN b.OrderDate <= palu.EndWork OR palu.EndWork = ''1900-01-01'' OR pau.StatusApprove IN (''H'', ''W'')
                           THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.patype = ''PAS'' THEN ''Vacancy'' ELSE palu.FirstName END)
                           ELSE ''Vacancy'' END,
            PASCode = CASE WHEN b.OrderDate <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pasu.StatusApprove IN (''H'', ''W'') OR pal.patype = ''PAS''
                           THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.UserName WHEN pal.patype = ''PAS'' THEN palu.UserName ELSE pasu.UserName END)
                           ELSE ''Vacancy'' END,
            PASName = CASE WHEN b.OrderDate <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pasu.StatusApprove IN (''H'', ''W'') OR pal.patype = ''PAS''
                           THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.FirstName WHEN pal.patype = ''PAS'' THEN palu.FirstName ELSE pasu.FirstName END)
                           ELSE ''Vacancy'' END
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

INSERT INTO @Result
SELECT
    OrderDate, OrderNumber, TCCode, TCName, SalesRegionCode, SalesRegion, SalesAreaCode, SalesArea,
    ProvinceCode, Province, WardCode, Ward,
    PACode, PAName, PAType, PALCode, PALName, PASCode, PASName,
    DMSCode, OutletCode, OutletName, Address, ChannelName, Segment, SubSegment, ShiftName,
    ProductCode, ProductName, SubCatCode, SubCatName, BrandCode, BrandName, SKUCode, SKUName,
    SalesVolume    = SUM(x.Volume),
    SOUnit         = x.Unit,
    CoefficientCnv = x.CoefficientCnv,
    ReportActual   = SUM(x.ReportActual),
    ReportUnit     = x.ReportUnit,
    Price, IsEvent, EventType, OrderRemark
FROM (
    SELECT DISTINCT
        OrderDate       = CAST(b.OrderDate AS DATE),
        OrderNumber     = a.OrderNbr,
        TCCode          = c.CpnyID,
        TCName          = d.CpnyName,
        SalesRegionCode = h.Zone,
        SalesRegion     = i.Descr,
        SalesAreaCode   = h.Territory,
        SalesArea       = h.Descr,
        ProvinceCode    = f.District,
        Province        = f.Name,
        WardCode        = w.Ward,
        Ward            = w.Name,
        PACode          = a.SlsPerID,
        PAName          = z.PAName,
        PAType          = z.PAType,
        PALCode         = z.PALCode,
        PALName         = z.PALName,
        PASCode         = z.PASCode,
        PASName         = z.PASName,
        DMSCode         = e.RefCustID,
        OutletCode      = b.CustID,
        OutletName      = e.CustName,
        Address         = IIF(e.Addr1 = ''NULL'', '''', e.Addr1) + '', '' + IIF(e.Addr2 = ''NULL'', '''', e.Addr2),
        ChannelName     = ch.Descr,
        Segment         = se.Descr,
        SubSegment      = sm.Descr,
        ShiftName       = s.ShiftName,
        ProductCode     = a.InvtID,
        ProductName     = k.Descr,
        SubCatCode      = l.SubCatCode,
        SubCatName      = l.SubCatName,
        BrandCode       = l.BrandCode,
        BrandName       = l.BrandName,
        SKUCode         = k.SKU,
        SKUName         = m.Descr,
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
        Price           = IIF(a.CnvFact = 0, 0, IIF(a.SlsUnit <> k.ReportUnit, ROUND(ISNULL(a.SlsPrice, 0) / a.CnvFact, 2), ISNULL(a.SlsPrice, 0))),
        IsEvent         = CASE WHEN e.isEvent = ''1'' THEN N''Có'' ELSE N'''' END,
        EventType       = CASE WHEN e.EventType = ''G'' THEN N''Điểm bán GT''
                               WHEN e.EventType = ''M'' THEN N''Hội Họp''
                               WHEN e.EventType = ''E'' THEN N''Sự kiện''
                               ELSE N'''' END,
        OrderRemark     = b.Remark
    FROM #PAControl z
    INNER JOIN #Tmp_PDASalesOrdDetPG a ON z.PACode = a.SlsPerID AND z.OrderNumber = a.OrderNbr AND z.BranchID = a.BranchID
    INNER JOIN #Tmp_PDASalesOrdPG b ON a.BranchID = b.BranchID AND a.OrderNbr = b.OrderNbr AND a.SlsPerID = b.SlsPerID
    LEFT JOIN dbo.SYS_SubCompany c WITH (NOLOCK) ON c.SubCpnyID = a.BranchID
    LEFT JOIN dbo.SYS_Company d WITH (NOLOCK) ON d.CpnyID = c.CpnyID AND d.CpnyType = ''NPP''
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
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_SalesVolume_PrevMonth',
       JOB_DESC    = N'Raw Data Sản lượng bán ra - chốt tháng trước (ngày 5)',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 11,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.PR_RawdataSalesVolumn',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_SALES_VOLUME_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 211;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 211, N'SDE_PA_SalesVolume_PrevMonth', N'Raw Data Sản lượng bán ra - chốt tháng trước (ngày 5)', N'SDE', N'DAY', 11, @SrcQuery, N'PROC dbo.PR_RawdataSalesVolumn', N'PA_APP', N'STG.PA_SALES_VOLUME_FS',
       4, 26, 1, N'5', 1,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 211);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_SALES_VOLUME] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_SalesVolume_PrevMonth',
       JOB_DESC    = N'Raw Data Sản lượng bán ra - chốt tháng trước (ngày 5)',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 11,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_SALES_VOLUME_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_SALES_VOLUME_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 311;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 311, N'SIL_PA_SalesVolume_PrevMonth', N'Raw Data Sản lượng bán ra - chốt tháng trước (ngày 5)', N'SIL', N'DAY', 11, @SrcQuery, N'STG.PA_SALES_VOLUME_FS', N'SYNAPSE', N'DWH.PA_SALES_VOLUME_F',
       4, 26, 1, N'5', 1,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 311);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'SET NOCOUNT ON;

DECLARE @FromDate DATE = CAST(NULLIF(''{FromDate}'', '''') AS DATE);
DECLARE @ToDate DATE = CAST(NULLIF(''{ToDate}'', '''') AS DATE);
DECLARE @ScopeUser VARCHAR(50) = ''admin'';

IF @ToDate IS NULL SET @ToDate = CAST(GETDATE() AS DATE);
IF @FromDate IS NULL SET @FromDate = DATEADD(DAY, -6, @ToDate);
IF @FromDate > @ToDate
BEGIN
    RAISERROR(N''@FromDate phải nhỏ hơn hoặc bằng @ToDate.'', 16, 1);
    RETURN;
END

CREATE TABLE #PABase (userid VARCHAR(100), patype VARCHAR(1000));
INSERT INTO #PABase (userid, patype)
EXEC dbo.PR_PAmanage @Username = @ScopeUser;

CREATE TABLE #PA (userid VARCHAR(100), patype VARCHAR(1000), Manager VARCHAR(30), Fromtime DATE, Totime DATE);

SELECT *
INTO #tmp_PGVisit
FROM (
    SELECT a.BranchID, a.ID, a.CustID, a.SlsPerID, a.VisitDate, a.Checkin, a.Checkout, a.CheckinNote, a.CheckOutNote, a.ShiftID
    FROM dbo.PPC_PGVisit a WITH (NOLOCK)
    INNER JOIN #PABase z ON z.userid = a.SlsPerID
    INNER JOIN dbo.AR_Customer c WITH (NOLOCK) ON a.CustID = c.CustId
    INNER JOIN dbo.vs_PA u WITH (NOLOCK) ON u.PACode = a.SlsPerID
    WHERE a.VisitDate BETWEEN @FromDate AND @ToDate AND c.Channel <> ''OC001002''
    UNION
    SELECT a.BranchID, a.ID, a.CustID, a.SlsPerID, a.VisitDate, a.Checkin, a.Checkout, a.CheckinNote, a.CheckOutNote, a.ShiftID
    FROM dbo.PPC_PGVisit_Old a WITH (NOLOCK)
    INNER JOIN #PABase z ON z.userid = a.SlsPerID
    INNER JOIN dbo.AR_Customer c WITH (NOLOCK) ON a.CustID = c.CustId
    INNER JOIN dbo.vs_PA u WITH (NOLOCK) ON u.PACode = a.SlsPerID
    WHERE a.VisitDate BETWEEN @FromDate AND @ToDate AND c.Channel <> ''OC001002''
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

SELECT c.CustID, g.Province, g.ProvinceName,
       District     = STRING_AGG(g.District, '', ''),
       DistrictName = STRING_AGG(g.DistrictName, '', '')
INTO #Geo
FROM dbo.AR_Customer c WITH (NOLOCK)
CROSS APPLY STRING_SPLIT(c.District, '','') AS d
LEFT JOIN dbo.vs_Geography g WITH (NOLOCK) ON LTRIM(RTRIM(d.value)) = g.District AND c.State = g.Province AND c.Territory = g.AreaCode
WHERE c.CustID IN (SELECT CustID FROM #tmp_PGVisit)
GROUP BY c.CustID, g.RegionCode, g.RegionName, g.AreaCode, g.AreaName, g.Province, g.ProvinceName;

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

DECLARE @MonthStart DATE = DATEFROMPARTS(YEAR(@FromDate), MONTH(@FromDate), 1);
DECLARE @F DATE, @T DATE;

WHILE @MonthStart <= @ToDate
BEGIN
    SET @F = CASE WHEN @MonthStart > @FromDate THEN @MonthStart ELSE @FromDate END;
    SET @T = CASE WHEN EOMONTH(@MonthStart) < @ToDate THEN EOMONTH(@MonthStart) ELSE @ToDate END;

    TRUNCATE TABLE #PA;
    INSERT INTO #PA (userid, patype) SELECT userid, patype FROM #PABase;

    IF FORMAT(@F, ''yyyyMM'') = FORMAT(GETDATE(), ''yyyyMM'')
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
        WHERE FORMAT(@F, ''yyyyMM'') = u.Cycle;
    END

    INSERT INTO @Result
    SELECT
        SalesRegionCode = zo.Code,
        SalesRegionName = zo.Descr,
        SalesAreaCode   = tr.Territory,
        SalesAreaName   = tr.Descr,
        BranchCode      = cp.CpnyID,
        BranchName      = cp.CpnyName,
        ProvinceCode    = g.District,
        ProvinceName    = g.DistrictName,
        DistrictCode    = wa.Ward,
        DistrictName    = wa.Name,
        PASCode = CASE WHEN a.VisitDate < pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.patype = ''PAS'' OR pau.UserTypes = ''PAS''
                       THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.UserName WHEN pau.UserTypes = ''PAS'' THEN pau.UserName ELSE pasu.UserName END)
                       ELSE ''Vacancy'' END,
        PASName = CASE WHEN a.VisitDate < pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.patype = ''PAS'' OR pau.UserTypes = ''PAS''
                       THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.FirstName WHEN pau.UserTypes = ''PAS'' THEN pau.FirstName ELSE pasu.FirstName END)
                       ELSE ''Vacancy'' END,
        PALCode = CASE WHEN a.VisitDate < palu.EndWork OR palu.EndWork = ''1900-01-01'' OR pau.UserTypes = ''PAS''
                       THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN pau.UserName WHEN pau.UserTypes = ''PAS'' THEN '''' WHEN pal.patype = ''PAS'' THEN ''Vacancy'' ELSE palu.UserName END)
                       ELSE ''Vacancy'' END,
        PALName = CASE WHEN a.VisitDate < palu.EndWork OR palu.EndWork = ''1900-01-01'' OR pau.UserTypes = ''PAS''
                       THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN pau.FirstName WHEN pau.UserTypes = ''PAS'' THEN '''' WHEN pal.patype = ''PAS'' THEN ''Vacancy'' ELSE palu.FirstName END)
                       ELSE ''Vacancy'' END,
        PACode          = u.PACode,
        PAName          = u.PAName,
        PAType          = u.PATypeName,
        OutletCode      = a.CustID,
        OutletName      = c.CustName,
        ChannelCode     = ch.Code,
        ChannelName     = ch.Descr,
        SubSegmentCode  = ss.Code,
        SubSegmentName  = ss.Descr,
        TableConvert    = r.ConversionTable,
        SaigonBeer      = r.QtySaiGon,
        Competitors     = r.QtyCompetitor,
        SoftDrink       = r.QtySoftDrink,
        SharedTable     = r.QtyShareTable,
        Others          = r.QtyOther,
        TotalOfTable    = r.TotQty,
        ShareOfTable    = ROUND(r.TotMarketShare, 2),
        PctConversion   = ROUND(CASE WHEN ISNULL(r.QtySaiGon, 0) + ISNULL(r.QtyCompetitor, 0) + ISNULL(r.QtyShareTable, 0) <> 0
                                     THEN CAST(r.ConversionTable AS FLOAT) / (r.QtySaiGon + r.QtyCompetitor + r.QtyShareTable) * 100
                                     ELSE 0 END, 2),
        TotalBeerTable  = CAST(ISNULL(r.QtySaiGon, 0) + ISNULL(r.QtyCompetitor, 0) + ISNULL(r.QtyShareTable, 0) AS FLOAT),
        PctBSGShareOfBeerTable = ROUND(IIF(r.QtySaiGon + r.QtyCompetitor + r.QtyShareTable <> 0,
                                            (r.QtySaiGon + 0.5 * r.QtyShareTable) / CAST(r.QtySaiGon + r.QtyCompetitor + r.QtyShareTable AS FLOAT),
                                            0) * 100, 2),
        CreateDate       = CAST(a.VisitDate AS DATE),
        WorkingShiftCode = s.ShiftID,
        StartTime        = CAST(s.FromHour AS TIME(0)),
        EndTime          = CAST(s.ToHour AS TIME(0)),
        CreateTime       = CAST(r.LUpd_DateTime AS TIME(0)),
        CheckinTime      = CAST(a.Checkin AS TIME(0)),
        CheckinNote      = a.CheckinNote,
        CheckoutTime     = CAST(a.Checkout AS TIME(0)),
        CheckoutNote     = a.CheckOutNote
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
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_ShareOfTable_PrevMonth',
       JOB_DESC    = N'Raw Data Share of Table - chốt tháng trước (ngày 5)',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 12,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.PR_RawdataShareOfTable',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_SHARE_OF_TABLE_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 212;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 212, N'SDE_PA_ShareOfTable_PrevMonth', N'Raw Data Share of Table - chốt tháng trước (ngày 5)', N'SDE', N'DAY', 12, @SrcQuery, N'PROC dbo.PR_RawdataShareOfTable', N'PA_APP', N'STG.PA_SHARE_OF_TABLE_FS',
       4, 26, 1, N'5', 1,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 212);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_SHARE_OF_TABLE] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_ShareOfTable_PrevMonth',
       JOB_DESC    = N'Raw Data Share of Table - chốt tháng trước (ngày 5)',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 12,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_SHARE_OF_TABLE_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_SHARE_OF_TABLE_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 312;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 312, N'SIL_PA_ShareOfTable_PrevMonth', N'Raw Data Share of Table - chốt tháng trước (ngày 5)', N'SIL', N'DAY', 12, @SrcQuery, N'STG.PA_SHARE_OF_TABLE_FS', N'SYNAPSE', N'DWH.PA_SHARE_OF_TABLE_F',
       4, 26, 1, N'5', 1,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 312);
GO

SELECT JOB_ID, JOB_NAME, STAGE_GROUP, JOB_TYPE, TGT_TABLE, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       MONTHS_BACK, DAYS_BACK, DAYS_FORWARD, IS_ACTIVE_FLG
FROM   ADF.PA_JOB
WHERE  JOB_ID IN (209, 309, 211, 311, 212, 312)
ORDER BY JOB_ID;
GO
