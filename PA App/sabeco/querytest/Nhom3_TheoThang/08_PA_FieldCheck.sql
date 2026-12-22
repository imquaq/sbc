SET NOCOUNT ON;
DECLARE @InputDate VARCHAR(30) = NULLIF('{FromDate}', '');
DECLARE @RunDate DATE = TRY_CONVERT(DATE, @InputDate, 23);
DECLARE @ScopeUser VARCHAR(50) = 'admin';
IF @InputDate IS NOT NULL AND @RunDate IS NULL
BEGIN
    RAISERROR(N'FromDate phải có dạng yyyy-MM-dd, ví dụ 2026-11-15.', 16, 1);
    RETURN;
END
IF @RunDate IS NULL SET @RunDate = CAST(GETDATE() AS DATE);
DECLARE @Cycle CHAR(6) = CONVERT(CHAR(6), @RunDate, 112);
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
DECLARE @date DATE = @StartDate;
DECLARE @Result TABLE (
    Cycle CHAR(6), CycleNbr VARCHAR(20),
    RegionCode NVARCHAR(100), RegionName NVARCHAR(500), AreaCode NVARCHAR(100), AreaName NVARCHAR(500),
    ProvinceCode NVARCHAR(MAX), Province NVARCHAR(MAX), DistrictCode NVARCHAR(MAX), District NVARCHAR(MAX),
    PACode NVARCHAR(50), PAName NVARCHAR(500), PAType NVARCHAR(500),
    PALCode NVARCHAR(100), PALName NVARCHAR(500), PASCode NVARCHAR(100), PASName NVARCHAR(500),
    VisitDate DATE, CheckinTime TIME(0), CheckoutTime TIME(0),
    CustID NVARCHAR(50), CustName NVARCHAR(500), Address NVARCHAR(MAX),
    ExecutorCode NVARCHAR(100), Executor NVARCHAR(500), ScoringResults NVARCHAR(500), ActAch1 NVARCHAR(100),
    Status NVARCHAR(50), FieldCheckID NVARCHAR(50), CheckID INT,
    GeneralID INT, General NVARCHAR(MAX), CriteriaID INT, Criteria NVARCHAR(MAX), Response NVARCHAR(MAX)
);
CREATE TABLE #UserPA (PA VARCHAR(50), PAtype VARCHAR(30));
INSERT INTO #UserPA (PA, PAtype)
EXEC dbo.PR_PAmanage_His @Username = @ScopeUser, @sday = @StartDate, @eday = @EndDate;
SELECT
    PACode  = a.UserName,
    PAName  = pau.FirstName,
    PAType  = rpa.[Desc],
    PALCode = CASE WHEN @date <= palu.EndWork OR palu.EndWork = '1900-01-01'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.UserTypes = 'PAS' THEN 'Vacancy' ELSE palu.UserName END)
                   ELSE 'Vacancy' END,
    PALName = CASE WHEN @date <= palu.EndWork OR palu.EndWork = '1900-01-01'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.UserTypes = 'PAS' THEN 'Vacancy' ELSE palu.FirstName END)
                   ELSE 'Vacancy' END,
    PASCode = CASE WHEN @date <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pal.UserTypes = 'PAS'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.UserName WHEN pal.UserTypes = 'PAS' THEN palu.UserName ELSE pasu.UserName END)
                   ELSE 'Vacancy' END,
    PASName = CASE WHEN @date <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pal.UserTypes = 'PAS'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.FirstName WHEN pal.UserTypes = 'PAS' THEN palu.FirstName ELSE pasu.FirstName END)
                   ELSE 'Vacancy' END
INTO #Role_PA
FROM dbo.Users a WITH (NOLOCK)
INNER JOIN #UserPA xx ON xx.PA = a.UserName
LEFT JOIN dbo.vs_Users_His_ByTime pa WITH (NOLOCK) ON pa.UserName = a.UserName AND @date BETWEEN pa.fromtime AND pa.totime
LEFT JOIN dbo.Users pau WITH (NOLOCK) ON pau.UserName = pa.UserName
LEFT JOIN dbo.SYS_Role rpa WITH (NOLOCK) ON rpa.RoleID = pa.UserTypes
LEFT JOIN dbo.vs_Users_His_ByTime pal WITH (NOLOCK) ON pa.Manager = pal.UserName AND @date BETWEEN pal.fromtime AND pal.totime
LEFT JOIN dbo.Users palu WITH (NOLOCK) ON palu.UserName = pal.UserName
LEFT JOIN dbo.vs_Users_His_ByTime pas WITH (NOLOCK) ON pal.Manager = pas.UserName AND @date BETWEEN pas.fromtime AND pas.totime
LEFT JOIN dbo.Users pasu WITH (NOLOCK) ON pasu.UserName = pas.UserName;
SELECT DISTINCT
    RegionCode     = h.Zone,
    RegionName     = i.Descr,
    AreaCode       = u.Territory,
    AreaName       = h.Descr,
    ProvinceCode   = u.State,
    Province       = STUFF((SELECT ',' + s.Descr FROM dbo.SI_State s WITH (NOLOCK)
                            WHERE s.State IN (SELECT part FROM dbo.fr_SplitStringMAX(u.State, ','))
                            FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 1, ''),
    DistrictCode   = u.District,
    District       = STUFF((SELECT ',' + f.Name FROM dbo.SI_District f WITH (NOLOCK)
                            WHERE f.District IN (SELECT part FROM dbo.fr_SplitStringMAX(u.District, ','))
                            FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 1, ''),
    a.PACode, a.PAName, a.PAType, a.PALCode, a.PALName, a.PASCode, a.PASName,
    VisitDate      = fcd.VisitDate,
    CustID         = fcd.CustID,
    CustName       = cu.CustName,
    [Address]      = IIF(cu.Addr1 = 'NULL', '', cu.Addr1) + ', ' + IIF(cu.Addr2 = 'NULL', '', cu.Addr2),
    ExecutorCode   = fcd.UserID,
    Executor       = fu.FirstName,
    ScoringResults = ISNULL(r.Descr, N''),
    ActAch1        = fcd.Process,
    [Status]       = fcd.Status,
    FieldCheckID   = fcd.FieldCheckID,
    CheckID        = fcd.id,
    GeneralID      = fc.id,
    General        = ISNULL(fc.Descr, N''),
    CriteriaID     = fr.ID,
    Criteria       = ISNULL(fr.Descr, N''),
    Response       = ISNULL(fp.Descr, N'')
INTO #TempFieldCheck
FROM #Role_PA a
INNER JOIN dbo.OM_FieldCheckAccordingToCustomer fcd WITH (NOLOCK) ON fcd.SlsPerID = a.PACode
INNER JOIN dbo.OM_FieldCheckAccordingToCustomerDet det WITH (NOLOCK) ON fcd.FieldCheckID = det.HeaderID AND fcd.ID = det.ID
INNER JOIN dbo.OM_FCGeneralCriteria fc WITH (NOLOCK) ON fc.HeaderID = fcd.FieldCheckID AND fc.HeaderType = 'FC' AND det.GeneralID = fc.id
LEFT JOIN dbo.OM_FCRank r WITH (NOLOCK) ON r.HeaderID = fcd.FieldCheckID AND r.LineRef = fcd.RankID AND r.HeaderType = 'FC'
LEFT JOIN dbo.OM_FCCriteria fr WITH (NOLOCK) ON fr.GeneralID = fc.ID AND fr.HeaderID = fc.HeaderID AND fr.HeaderType = 'FC' AND det.CriteriaID = fr.ID
LEFT JOIN dbo.OM_FCRespone fp WITH (NOLOCK) ON fp.GeneralID = fc.ID AND fp.HeaderID = fc.HeaderID AND fp.HeaderType = 'FC'
                                           AND det.FCResponeID = fp.ID AND det.CriteriaID = fp.CriteriaID
LEFT JOIN dbo.AR_Customer cu WITH (NOLOCK) ON cu.CustId = fcd.CustID
INNER JOIN dbo.Users u WITH (NOLOCK) ON u.UserName = a.PACode
INNER JOIN dbo.Users fu WITH (NOLOCK) ON fu.UserName = fcd.UserID
LEFT JOIN dbo.SI_Territory h WITH (NOLOCK) ON h.Territory = u.Territory
LEFT JOIN dbo.SI_Zone i WITH (NOLOCK) ON i.Code = h.Zone
WHERE fcd.VisitDate BETWEEN @StartDate AND @EndDate;
INSERT INTO @Result
SELECT
    Cycle          = @Cycle,
    CycleNbr       = @CycleNbr,
    RegionCode     = f.RegionCode,
    RegionName     = f.RegionName,
    AreaCode       = f.AreaCode,
    AreaName       = f.AreaName,
    ProvinceCode   = f.ProvinceCode,
    Province       = f.Province,
    DistrictCode   = f.DistrictCode,
    District       = f.District,
    PACode         = f.PACode,
    PAName         = f.PAName,
    PAType         = f.PAType,
    PALCode        = f.PALCode,
    PALName        = f.PALName,
    PASCode        = f.PASCode,
    PASName        = f.PASName,
    VisitDate      = CAST(f.VisitDate AS DATE),
    CheckinTime    = CAST(NULL AS TIME(0)),
    CheckoutTime   = CAST(NULL AS TIME(0)),
    CustID         = f.CustID,
    CustName       = f.CustName,
    Address        = f.[Address],
    ExecutorCode   = f.ExecutorCode,
    Executor       = f.Executor,
    ScoringResults = f.ScoringResults,
    ActAch1        = f.ActAch1,
    Status         = CASE WHEN f.[Status] = 'C' THEN N'Xác nhận'
                          WHEN f.[Status] = 'H' THEN N'Chưa xác nhận'
                          WHEN f.[Status] = 'V' THEN N'Từ chối' END,
    FieldCheckID   = f.FieldCheckID,
    CheckID        = f.CheckID,
    GeneralID      = f.GeneralID,
    General        = CONCAT(dbo.ConvertToRoman(f.GeneralID), '. ', f.General),
    CriteriaID     = f.CriteriaID,
    Criteria       = f.Criteria,
    Response       = STRING_AGG(CAST(f.Response AS NVARCHAR(MAX)), N' - ')
FROM #TempFieldCheck f
GROUP BY f.RegionCode, f.RegionName, f.AreaCode, f.AreaName, f.ProvinceCode, f.Province,
         f.DistrictCode, f.District, f.PACode, f.PAName, f.PAType, f.PALCode, f.PALName,
         f.PASCode, f.PASName, f.VisitDate, f.CustID, f.CustName, f.[Address],
         f.ExecutorCode, f.Executor, f.ScoringResults, f.ActAch1, f.[Status],
         f.FieldCheckID, f.CheckID, f.GeneralID, f.General, f.CriteriaID, f.Criteria;
DROP TABLE #UserPA;
DROP TABLE #Role_PA;
DROP TABLE #TempFieldCheck;
SELECT * FROM @Result;
