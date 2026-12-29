DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'SET NOCOUNT ON;

SELECT
    CompInvtID   = oti.CompInvtID,
    CompInvtName = oti.CompInvtName,
    CompID       = oti.CompID,
    CompName     = otv.CompName,
    Unit         = oti.Unit,
    Status       = CASE WHEN oti.Status = ''A''  THEN N''Đang Hoạt Động''
                        WHEN oti.Status <> ''A'' THEN N''''
                   END,

    StatusCode   = oti.Status
FROM dbo.OM_CompetitorInvt oti WITH (NOLOCK)
LEFT JOIN dbo.OM_CompetitorVendor otv WITH (NOLOCK) ON otv.CompID = oti.CompID;
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_CompetitorSKU',
       JOB_DESC    = N'Danh sách SKU (Đối thủ)',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'MASTERDATA',
       JOB_ORDER   = 1,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.pr_OM_CompetitorInvt',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_COMPETITOR_SKU_DS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 1;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 1, N'SDE_PA_CompetitorSKU', N'Danh sách SKU (Đối thủ)', N'SDE', N'MASTERDATA', 1, @SrcQuery, N'PROC dbo.pr_OM_CompetitorInvt', N'PA_APP', N'STG.PA_COMPETITOR_SKU_DS',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 1);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_COMPETITOR_SKU] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_CompetitorSKU',
       JOB_DESC    = N'Danh sách SKU (Đối thủ)',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'MASTERDATA',
       JOB_ORDER   = 1,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_COMPETITOR_SKU_DS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_COMPETITOR_SKU_D',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 101;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 101, N'SIL_PA_CompetitorSKU', N'Danh sách SKU (Đối thủ)', N'SIL', N'MASTERDATA', 1, @SrcQuery, N'STG.PA_COMPETITOR_SKU_DS', N'SYNAPSE', N'DWH.PA_COMPETITOR_SKU_D',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 101);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'SET NOCOUNT ON;

SELECT
    ClassID      = ISNULL(i.ClassID, ''''),
    InvtID       = ISNULL(i.InvtID, ''''),
    InvtName     = ISNULL(i.Descr, ''''),
    NameForSales = ISNULL(i.Descr1, ''''),
    StockingUnit = ISNULL(i.StkUnit, ''''),
    SalesUnit    = ISNULL(i.DfltSOUnit, ''''),
    ReportUnit   = ISNULL(i.ReportUnit, ''''),
    CompanyName  = ISNULL(hi.CompanyName, ''''),
    CategoryName = ISNULL(hi.CateName, ''''),
    SubCatName   = ISNULL(hi.SubCatName, ''''),
    BrandName    = ISNULL(hi.BrandName, ''''),
    PackType     = ISNULL(i.PackType, ''''),
    PackSize     = ISNULL(i.Size, ''''),
    Capacity     = ISNULL(i.Capacity, ''''),
    SKUCode      = ISNULL(i.SKU, ''''),
    SKUName      = ISNULL(k.Descr, ''''),
    Status       = CASE WHEN i.Status = ''AC'' THEN N''Đang Hoạt Động''
                        WHEN i.Status = ''IN'' THEN N''Ngưng Hoạt Động''
                        ELSE i.Status END,

    SubCatCode   = hi.SubCatCode,
    BrandCode    = hi.BrandCode,
    StatusCode   = i.Status
FROM dbo.IN_Inventory i WITH (NOLOCK)
INNER JOIN dbo.IN_ProductClass pc WITH (NOLOCK) ON pc.ClassID = i.ClassID
LEFT JOIN dbo.vs_ProductHierarchy hi WITH (NOLOCK) ON hi.BrandCode = i.NodeID
LEFT JOIN dbo.IN_SKU k WITH (NOLOCK) ON k.Code = i.SKU;
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_SKU',
       JOB_DESC    = N'Danh sách SKU (SBC)',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'MASTERDATA',
       JOB_ORDER   = 2,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.pr_IN_InventoryList',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_SKU_DS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 2;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 2, N'SDE_PA_SKU', N'Danh sách SKU (SBC)', N'SDE', N'MASTERDATA', 2, @SrcQuery, N'PROC dbo.pr_IN_InventoryList', N'PA_APP', N'STG.PA_SKU_DS',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 2);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_SKU] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_SKU',
       JOB_DESC    = N'Danh sách SKU (SBC)',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'MASTERDATA',
       JOB_ORDER   = 2,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_SKU_DS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_SKU_D',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 102;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 102, N'SIL_PA_SKU', N'Danh sách SKU (SBC)', N'SIL', N'MASTERDATA', 2, @SrcQuery, N'STG.PA_SKU_DS', N'SYNAPSE', N'DWH.PA_SKU_D',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 102);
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

CREATE TABLE #PA (userid VARCHAR(100), patype VARCHAR(MAX), Manager VARCHAR(30), Fromtime DATE, Totime DATE);

DECLARE @Result TABLE (
    SalesAreaCode NVARCHAR(100), SalesAreaName NVARCHAR(500), BranchCode NVARCHAR(100), BranchName NVARCHAR(500),
    ProvinceCode NVARCHAR(100), ProvinceName NVARCHAR(500), DistrictCode NVARCHAR(100), DistrictName NVARCHAR(500),
    PACode NVARCHAR(50), PAName NVARCHAR(500), PAType NVARCHAR(500),
    PALCode NVARCHAR(100), PALName NVARCHAR(500), PASCode NVARCHAR(100), PASName NVARCHAR(500),
    CustId NVARCHAR(50), CustName NVARCHAR(500), ConsumerName NVARCHAR(500), Phone NVARCHAR(100),
    ContactName NVARCHAR(500), Email NVARCHAR(500), Territory NVARCHAR(500), Addr NVARCHAR(MAX),
    Note NVARCHAR(MAX), SurveyDate DATE, SurveyTime TIME(0),
    SurveyCode NVARCHAR(50), SurveyName NVARCHAR(MAX), NoQuestions INT, Question NVARCHAR(MAX), Answers NVARCHAR(MAX)
);

DECLARE @MonthStart DATE = DATEFROMPARTS(YEAR(@FromDate), MONTH(@FromDate), 1);
DECLARE @F DATE, @T DATE;

WHILE @MonthStart <= @ToDate
BEGIN
    SET @F = CASE WHEN @MonthStart > @FromDate THEN @MonthStart ELSE @FromDate END;
    SET @T = CASE WHEN EOMONTH(@MonthStart) < @ToDate THEN EOMONTH(@MonthStart) ELSE @ToDate END;

    TRUNCATE TABLE #PA;
    INSERT INTO #PA (userid, patype)
    EXEC dbo.PR_PAmanage_His @Username = @ScopeUser, @sday = @F, @eday = @T;

    IF @F < ''20230801''
    BEGIN
        UPDATE o SET o.Manager = pa.Manager, o.Fromtime = pa.fromtime, o.Totime = pa.totime, o.patype = pa.UserTypes
        FROM #PA o
        LEFT JOIN dbo.vs_Users_His_ByTime pa WITH (NOLOCK) ON pa.UserName = o.userid
             AND (@F BETWEEN pa.fromtime AND pa.totime OR @T BETWEEN pa.fromtime AND pa.totime
                  OR pa.fromtime BETWEEN @F AND @T OR pa.totime BETWEEN @F AND @T)
        WHERE CAST(pa.fromtime AS DATE) <> CAST(pa.totime AS DATE);
    END
    ELSE IF FORMAT(@F, ''yyyyMM'') = FORMAT(GETDATE(), ''yyyyMM'')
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
        SalesAreaCode = f.Territory,
        SalesAreaName = e.Descr,
        BranchCode    = a.BranchID,
        BranchName    = g.CpnyName,
        ProvinceCode  = LEFT(f.State, 10),
        ProvinceName  = h.Descr,
        DistrictCode  = LEFT(f.District, 10),
        DistrictName  = i.Name,
        PACode        = a.SlsperID,
        PAName        = f.FirstName,
        PAType        = rpa.[Desc],
        PALCode       = palu.UserName,
        PALName       = palu.FirstName,
        PASCode       = pasu.UserName,
        PASName       = pasu.FirstName,
        CustId        = cu.CustId,
        CustName      = cu.CustName,
        ConsumerName  = cs.ConsumerName,
        Phone         = cs.Phone,
        ContactName   = cs.ContactName,
        Email         = cs.Email,
        Territory     = ct.Descr,
        Addr          = cs.Addr,
        Note          = cs.Note,
        SurveyDate    = CAST(a.SurveyDate AS DATE),
        SurveyTime    = CAST(a.SurveyDate AS TIME(0)),
        SurveyCode    = a.ListID,
        SurveyName    = b.Descr,
        NoQuestions   = CAST(a.NumberQuestions AS INT),
        Question      = c.Question,
        Answers       = a.Answers
    FROM dbo.OM_PDASurveyPG a WITH (NOLOCK)
    INNER JOIN dbo.SI_SrvQuestionList b WITH (NOLOCK) ON a.ListID = b.ListID
    INNER JOIN dbo.SI_SrvQuestion c WITH (NOLOCK) ON c.Number = a.NumberQuestions AND c.ListID = a.ListID
    INNER JOIN dbo.vs_PA_2 d WITH (NOLOCK) ON d.PACode = a.SlsperID
    INNER JOIN #PA pa ON pa.userid = d.PACode
    INNER JOIN dbo.Users f WITH (NOLOCK) ON f.UserName = a.SlsperID
    LEFT JOIN dbo.SYS_Role rpa WITH (NOLOCK) ON rpa.RoleID = pa.patype
    LEFT JOIN #PA pal ON pa.Manager = pal.userid AND @F BETWEEN pal.Fromtime AND pal.Totime
    LEFT JOIN dbo.Users palu WITH (NOLOCK) ON palu.UserName = pal.userid
    LEFT JOIN #PA pas ON pal.Manager = pas.userid AND @F BETWEEN pas.Fromtime AND pas.Totime
    LEFT JOIN dbo.Users pasu WITH (NOLOCK) ON pasu.UserName = pas.userid
    LEFT JOIN dbo.AR_Customer cu WITH (NOLOCK) ON cu.CustId = a.CustID
    LEFT JOIN dbo.SI_Territory e WITH (NOLOCK) ON e.Territory = f.Territory
    LEFT JOIN dbo.SYS_Company g WITH (NOLOCK) ON g.CpnyID = a.BranchID
    LEFT JOIN dbo.SI_State h WITH (NOLOCK) ON h.State = LEFT(f.State, 10)
    LEFT JOIN dbo.SI_District i WITH (NOLOCK) ON i.District = LEFT(f.District, 10)
    LEFT JOIN dbo.AR_Consumer cs WITH (NOLOCK) ON cs.ConsumerID = a.ConsumerID AND cs.SlsperID = a.SlsperID
    LEFT JOIN dbo.SI_Territory ct WITH (NOLOCK) ON cs.Territory = ct.Territory
    WHERE CAST(a.SurveyDate AS DATE) BETWEEN @F AND @T;

    SET @MonthStart = DATEADD(MONTH, 1, @MonthStart);
END

DROP TABLE #PA;

SELECT * FROM @Result;
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_Survey',
       JOB_DESC    = N'Báo cáo khảo sát PA',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 3,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.pr_ResultSurveyPG',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_SURVEY_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 3;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 3, N'SDE_PA_Survey', N'Báo cáo khảo sát PA', N'SDE', N'DAY', 3, @SrcQuery, N'PROC dbo.pr_ResultSurveyPG', N'PA_APP', N'STG.PA_SURVEY_FS',
       1, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 3);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_SURVEY] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_Survey',
       JOB_DESC    = N'Báo cáo khảo sát PA',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 3,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_SURVEY_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_SURVEY_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 103;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 103, N'SIL_PA_Survey', N'Báo cáo khảo sát PA', N'SIL', N'DAY', 3, @SrcQuery, N'STG.PA_SURVEY_FS', N'SYNAPSE', N'DWH.PA_SURVEY_F',
       1, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 103);
GO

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

DECLARE @FromDate DATE = CONVERT(DATE, @Cycle + ''01'', 112);
DECLARE @ToDate   DATE = EOMONTH(@FromDate);
IF @FromDate > CAST(GETDATE() AS DATE)
BEGIN
    RAISERROR(N''@Cycle không được ở tương lai.'', 16, 1);
    RETURN;
END
IF @ToDate > CAST(GETDATE() AS DATE) SET @ToDate = CAST(GETDATE() AS DATE);

DECLARE @PA TABLE (userid VARCHAR(100), patype VARCHAR(MAX));
INSERT INTO @PA (userid, patype)
EXEC dbo.PR_PAmanage_His @Username = @ScopeUser, @sday = @FromDate, @eday = @ToDate;

DECLARE @Result TABLE (
    Cycle CHAR(6), ReportYear INT, ReportMonth INT,
    SalesRegion NVARCHAR(500), SalesArea NVARCHAR(500), Province NVARCHAR(MAX), District NVARCHAR(MAX),
    PASupCode NVARCHAR(100), PASupName NVARCHAR(500), PALeaderCode NVARCHAR(100), PALeaderName NVARCHAR(500),
    PAType NVARCHAR(500), UserName NVARCHAR(50), FirstName NVARCHAR(500), Status NVARCHAR(200),
    PAAddress NVARCHAR(MAX), Tel NVARCHAR(50), Email NVARCHAR(500),
    CpnyName NVARCHAR(500), CpnyAddress NVARCHAR(MAX),
    StartWork DATE, EndWork DATE, LastUpdate DATETIME2(0), Education NVARCHAR(500), Gender NVARCHAR(50),
    WorkExperience NVARCHAR(500), ContractType NVARCHAR(200), Grading NVARCHAR(100),
    JoinDate DATE, BirthDay DATE, Age INT, Image NVARCHAR(MAX),
    NbrPAin INT, NbrPAout INT, InactiveReason NVARCHAR(200),
    DataSource VARCHAR(20), RegionCode NVARCHAR(100), Territory NVARCHAR(100),
    State NVARCHAR(MAX), DistrictCode NVARCHAR(MAX), CpnyID NVARCHAR(MAX)
);

IF EXISTS (SELECT TOP 1 1 FROM dbo.BL_PAList WITH (NOLOCK) WHERE CycleNbr = @Cycle)
BEGIN

    INSERT INTO @Result
    SELECT
        Cycle          = @Cycle,
        ReportYear     = YEAR(@FromDate),
        ReportMonth    = MONTH(@FromDate),
        SalesRegion    = d.Descr,
        SalesArea      = c.Descr,
        Province       = ISNULL(STUFF((SELECT '', '' + Descr FROM dbo.SI_State WITH (NOLOCK)
                                       WHERE State IN (SELECT part FROM dbo.fr_SplitStringMAX(p.State, '',''))
                                       FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(MAX)''), 1, 2, ''''), ''''),
        District       = ISNULL(STUFF((SELECT '', '' + Name FROM dbo.SI_District WITH (NOLOCK)
                                       WHERE District IN (SELECT part FROM dbo.fr_SplitStringMAX(p.District, '',''))
                                       FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(MAX)''), 1, 2, ''''), ''''),
        PASupCode      = p.PAS,
        PASupName      = p.PASName,
        PALeaderCode   = p.PAL,
        PALeaderName   = p.PALName,
        PAType         = b.[Desc],
        UserName       = p.UserName,
        FirstName      = p.FirstName,
        Status         = p.Status,
        PAAddress      = p.Address,
        Tel            = CAST(p.Tel AS VARCHAR(20)),
        Email          = p.Email,
        CpnyName       = i.CpnyName,
        CpnyAddress    = i.Address,
        StartWork      = p.StartWork,
        EndWork        = NULLIF(p.EndWork, ''1900-01-01''),
        LastUpdate     = p.LastUpdate,
        Education      = p.Education,
        Gender         = p.gender,
        WorkExperience = p.WorkExperience,
        ContractType   = CASE WHEN p.ContractType = ''D'' THEN N''Xác Định Thời Hạn''
                              WHEN p.ContractType = ''U'' THEN N''Không Xác Định Thời Hạn''
                              WHEN p.ContractType = ''P'' THEN N''Tự Do''
                              WHEN p.ContractType = ''S'' THEN N''Thời Vụ''
                              WHEN p.ContractType = ''I'' THEN N''Hợp Đồng Thử Việc''
                              ELSE p.ContractType END,
        Grading        = p.Grading,
        JoinDate       = p.JoinDate,
        BirthDay       = p.BirthDay,
        Age            = p.Age,
        Image          = p.Image,
        NbrPAin        = p.NbrPAin,
        NbrPAout       = p.NbrPAout,
        InactiveReason = p.InactiveReason,

        DataSource     = ''BL_PAList'',
        RegionCode     = p.Region,
        Territory      = p.Territory,
        State          = p.State,
        DistrictCode   = p.District,
        CpnyID         = p.CpnyID
    FROM dbo.BL_PAList p WITH (NOLOCK)
    INNER JOIN @PA z ON z.userid = p.UserName
    LEFT JOIN dbo.SYS_Role b WITH (NOLOCK) ON p.PAType = b.RoleID
    LEFT JOIN dbo.SI_Territory c WITH (NOLOCK) ON c.Territory = p.Territory
    LEFT JOIN dbo.SI_Zone d WITH (NOLOCK) ON c.Zone = d.Code
    LEFT JOIN dbo.SYS_Company i WITH (NOLOCK) ON i.CpnyID = p.CpnyID
    WHERE p.CycleNbr = @Cycle;
END
ELSE
BEGIN

    INSERT INTO @Result
    SELECT
        Cycle          = @Cycle,
        ReportYear     = YEAR(@FromDate),
        ReportMonth    = MONTH(@FromDate),
        SalesRegion    = d.Descr,
        SalesArea      = c.Descr,
        Province       = ISNULL(STUFF((SELECT '', '' + Descr FROM dbo.SI_State WITH (NOLOCK)
                                       WHERE State IN (SELECT part FROM dbo.fr_SplitStringMAX(a.State, '',''))
                                       FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(MAX)''), 1, 2, ''''), ''''),
        District       = ISNULL(STUFF((SELECT '', '' + Name FROM dbo.SI_District WITH (NOLOCK)
                                       WHERE District IN (SELECT part FROM dbo.fr_SplitStringMAX(a.District, '',''))
                                       FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(MAX)''), 1, 2, ''''), ''''),
        PASupCode      = CASE WHEN h.UserTypes = ''PAS'' THEN h.UserName WHEN g.UserTypes = ''PAS'' THEN g.UserName ELSE '''' END,
        PASupName      = CASE WHEN h.UserTypes = ''PAS'' THEN h.FirstName WHEN g.UserTypes = ''PAS'' THEN g.FirstName ELSE '''' END,
        PALeaderCode   = CASE WHEN g.UserTypes = ''PAL'' THEN g.UserName ELSE '''' END,
        PALeaderName   = CASE WHEN g.UserTypes = ''PAL'' THEN g.FirstName ELSE '''' END,
        PAType         = b.[Desc],
        UserName       = a.UserName,
        FirstName      = a.FirstName,
        Status         = CASE WHEN a.EndWork <> ''1900-01-01'' AND a.EndWork < @ToDate THEN N''Ngưng hoạt động''
                              WHEN a.EndWork = ''1900-01-01'' OR a.EndWork >= @ToDate
                                   THEN CASE WHEN a.Status = ''IN'' THEN N''Ngưng hoạt động'' ELSE N''Đang hoạt động'' END
                         END,
        PAAddress      = a.Address,
        Tel            = CAST(a.Tel AS VARCHAR(20)),
        Email          = a.Email,
        CpnyName       = i.CpnyName,
        CpnyAddress    = i.Address,
        StartWork      = a.StartWork,
        EndWork        = NULLIF(a.EndWork, ''1900-01-01''),
        LastUpdate     = a.LUpd_Datetime,
        Education      = j.Descr,
        Gender         = CASE WHEN a.Sex = ''M'' THEN ''Male'' WHEN a.Sex = ''F'' THEN ''Female'' ELSE a.Sex END,
        WorkExperience = a.WorkExperience,
        ContractType   = CASE WHEN a.ContractType = ''D'' THEN N''Xác Định Thời Hạn''
                              WHEN a.ContractType = ''U'' THEN N''Không Xác Định Thời Hạn''
                              WHEN a.ContractType = ''P'' THEN N''Tự Do''
                              WHEN a.ContractType = ''S'' THEN N''Thời Vụ''
                              WHEN a.ContractType = ''I'' THEN N''Hợp Đồng Thử Việc''
                              ELSE a.ContractType END,
        Grading        = a.Grading,
        JoinDate       = a.JoinDate,
        BirthDay       = a.BirthDay,
        Age            = YEAR(GETDATE()) - YEAR(a.BirthDay),
        Image          = CASE WHEN a.Images <> '''' THEN k.TextVal + a.Images + ''?'' + st.Value ELSE '''' END,
        NbrPAin        = CASE WHEN a.JoinDate BETWEEN @FromDate AND @ToDate THEN 1 ELSE 0 END,
        NbrPAout       = CASE WHEN a.EndWork BETWEEN @FromDate AND @ToDate THEN 1 ELSE 0 END,
        InactiveReason = CASE WHEN a.InactiveReason = ''M'' THEN N''Nghỉ thai sản''
                              WHEN a.InactiveReason = ''S'' THEN N''Bệnh''
                              WHEN a.InactiveReason = ''O'' THEN N''Lý Do Khác''
                              WHEN a.InactiveReason = ''Q'' THEN N''Nghỉ Việc''
                              ELSE a.InactiveReason END,

        DataSource     = ''Users'',
        RegionCode     = d.Code,
        Territory      = c.Territory,
        State          = a.State,
        DistrictCode   = a.District,
        CpnyID         = a.CpnyID
    FROM dbo.Users a WITH (NOLOCK)
    INNER JOIN @PA z ON z.userid = a.UserName
    LEFT JOIN dbo.SYS_Role b WITH (NOLOCK) ON a.UserTypes = b.RoleID
    LEFT JOIN dbo.SI_Territory c WITH (NOLOCK) ON c.Territory = a.Territory
    LEFT JOIN dbo.SI_Zone d WITH (NOLOCK) ON c.Zone = d.Code
    LEFT JOIN dbo.Users g WITH (NOLOCK) ON g.UserName = a.Manager
    LEFT JOIN dbo.Users h WITH (NOLOCK) ON h.UserName = g.Manager
    LEFT JOIN dbo.SYS_Company i WITH (NOLOCK) ON i.CpnyID = a.CpnyID
    LEFT JOIN dbo.SA_Education j WITH (NOLOCK) ON j.Code = a.Education
    LEFT JOIN dbo.SYS_Configurations k WITH (NOLOCK) ON k.Code = ''ImagePublic''
    LEFT JOIN dbo.PPC_Setting st WITH (NOLOCK) ON st.[Key] = ''TokenAzureBlob''
    WHERE b.IsMobile = 1
      AND a.JoinDate <= @ToDate
      AND (CASE WHEN a.EndWork < @FromDate AND a.EndWork <> ''1900-01-01'' THEN 1 ELSE 0 END) = 0
      AND a.UserName NOT LIKE N''%test%'';
END

SELECT * FROM @Result;
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_PAListMonthly',
       JOB_DESC    = N'Danh sách PA List (Chốt tháng)',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'MONTH',
       JOB_ORDER   = 4,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.PR_PA_PAList_ByBL',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_PA_LIST_MONTHLY_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 4;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 4, N'SDE_PA_PAListMonthly', N'Danh sách PA List (Chốt tháng)', N'SDE', N'MONTH', 4, @SrcQuery, N'PROC dbo.PR_PA_PAList_ByBL', N'PA_APP', N'STG.PA_PA_LIST_MONTHLY_FS',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 4);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_PA_LIST_MONTHLY] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_PAListMonthly',
       JOB_DESC    = N'Danh sách PA List (Chốt tháng)',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'MONTH',
       JOB_ORDER   = 4,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_PA_LIST_MONTHLY_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_PA_LIST_MONTHLY_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 104;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 104, N'SIL_PA_PAListMonthly', N'Danh sách PA List (Chốt tháng)', N'SIL', N'MONTH', 4, @SrcQuery, N'STG.PA_PA_LIST_MONTHLY_FS', N'SYNAPSE', N'DWH.PA_PA_LIST_MONTHLY_F',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 104);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'SET NOCOUNT ON;

DECLARE @IncludeInactive BIT = 1;
DECLARE @ScopeUser VARCHAR(50) = ''admin'';

DECLARE @ToDate   DATE = CAST(GETDATE() AS DATE);
DECLARE @FromDate DATE = DATEFROMPARTS(YEAR(@ToDate), MONTH(@ToDate), 1);

DECLARE @PA TABLE (userid VARCHAR(100), patype VARCHAR(MAX));
INSERT INTO @PA (userid, patype)
EXEC dbo.PR_PAmanage @Username = @ScopeUser;

SELECT
    SnapshotDate   = @ToDate,
    SalesRegion    = d.Descr,
    SalesArea      = c.Descr,
    Province       = ISNULL(STUFF((SELECT '', '' + Name FROM dbo.SI_District WITH (NOLOCK)
                                   WHERE District IN (SELECT part FROM dbo.fr_SplitStringMAX(a.State, '',''))
                                   FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(MAX)''), 1, 2, ''''), ''''),
    District       = ISNULL(STUFF((SELECT '', '' + Name FROM dbo.SI_Ward WITH (NOLOCK)
                                   WHERE Ward IN (SELECT part FROM dbo.fr_SplitStringMAX(a.District, '',''))
                                   FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(MAX)''), 1, 2, ''''), ''''),
    PASupCode      = CASE WHEN h.UserTypes = ''PAS'' THEN h.UserName WHEN g.UserTypes = ''PAS'' THEN g.UserName ELSE '''' END,
    PASupName      = CASE WHEN h.UserTypes = ''PAS'' THEN h.FirstName WHEN g.UserTypes = ''PAS'' THEN g.FirstName ELSE '''' END,
    PALeaderCode   = CASE WHEN g.UserTypes = ''PAL'' THEN g.UserName ELSE '''' END,
    PALeaderName   = CASE WHEN g.UserTypes = ''PAL'' THEN g.FirstName ELSE '''' END,
    PAType         = b.[Desc],
    UserName       = a.UserName,
    FirstName      = a.FirstName,
    Status         = CASE WHEN a.EndWork <> ''1900-01-01'' AND a.EndWork < @ToDate THEN N''Ngưng hoạt động''
                          WHEN a.EndWork = ''1900-01-01'' OR a.EndWork >= @ToDate
                               THEN CASE WHEN a.Status = ''IN'' THEN N''Ngưng hoạt động'' ELSE N''Đang hoạt động'' END
                     END,
    PAAddress      = a.Address,
    Tel            = CAST(a.Tel AS VARCHAR(20)),
    Email          = a.Email,
    CpnyName       = i.CpnyName,
    CpnyAddress    = i.Address,
    StartWork      = a.StartWork,
    EndWork        = NULLIF(a.EndWork, ''1900-01-01''),
    LastUpdate     = a.LUpd_Datetime,
    Education      = j.Descr,
    Gender         = CASE WHEN a.Sex = ''M'' THEN ''Male'' WHEN a.Sex = ''F'' THEN ''Female'' ELSE a.Sex END,
    WorkExperience = a.WorkExperience,
    ContractType   = CASE WHEN a.ContractType = ''D'' THEN N''Xác Định Thời Hạn''
                          WHEN a.ContractType = ''U'' THEN N''Không Xác Định Thời Hạn''
                          WHEN a.ContractType = ''P'' THEN N''Tự Do''
                          WHEN a.ContractType = ''S'' THEN N''Thời Vụ''
                          WHEN a.ContractType = ''I'' THEN N''Hợp Đồng Thử Việc''
                          ELSE a.ContractType END,
    Grading        = a.Grading,
    JoinDate       = a.JoinDate,
    BirthDay       = a.BirthDay,
    Age            = YEAR(GETDATE()) - YEAR(a.BirthDay),
    Image          = CASE WHEN a.Images <> '''' THEN k.TextVal + a.Images + ''?'' + st.Value ELSE '''' END,
    NbrPAin        = CASE WHEN a.JoinDate BETWEEN @FromDate AND @ToDate THEN 1 ELSE 0 END,
    NbrPAout       = CASE WHEN a.EndWork BETWEEN @FromDate AND @ToDate THEN 1 ELSE 0 END,
    InactiveReason = CASE WHEN a.InactiveReason = ''M'' THEN N''Nghỉ thai sản''
                          WHEN a.InactiveReason = ''S'' THEN N''Bệnh''
                          WHEN a.InactiveReason = ''O'' THEN N''Lý Do Khác''
                          WHEN a.InactiveReason = ''Q'' THEN N''Nghỉ Việc''
                          ELSE a.InactiveReason END,

    RegionCode     = d.Code,
    Territory      = c.Territory,
    State          = a.State,
    DistrictCode   = a.District,
    CpnyID         = a.CpnyID
FROM dbo.Users a WITH (NOLOCK)
INNER JOIN @PA z ON z.userid = a.UserName
LEFT JOIN dbo.SYS_Role b WITH (NOLOCK) ON a.UserTypes = b.RoleID
LEFT JOIN dbo.SI_Territory c WITH (NOLOCK) ON c.Territory = a.Territory
LEFT JOIN dbo.SI_Zone d WITH (NOLOCK) ON c.Zone = d.Code
LEFT JOIN dbo.Users g WITH (NOLOCK) ON g.UserName = a.Manager
LEFT JOIN dbo.Users h WITH (NOLOCK) ON h.UserName = g.Manager
LEFT JOIN dbo.SYS_Company i WITH (NOLOCK) ON i.CpnyID = a.CpnyID
LEFT JOIN dbo.SA_Education j WITH (NOLOCK) ON j.Code = a.Education
LEFT JOIN dbo.SYS_Configurations k WITH (NOLOCK) ON k.Code = ''ImagePublic''
LEFT JOIN dbo.PPC_Setting st WITH (NOLOCK) ON st.[Key] = ''TokenAzureBlob''
WHERE b.IsMobile = 1
  AND (@IncludeInactive = 1
       OR (a.JoinDate <= @ToDate
           AND (CASE WHEN a.EndWork < @FromDate AND a.EndWork <> ''1900-01-01'' THEN 1 ELSE 0 END) = 0));
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_PAListCurrent',
       JOB_DESC    = N'Danh sách PA List (Hiện tại)',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'MASTERDATA',
       JOB_ORDER   = 5,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.PR_PA_PAList',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_PA_LIST_CURRENT_DS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 5;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 5, N'SDE_PA_PAListCurrent', N'Danh sách PA List (Hiện tại)', N'SDE', N'MASTERDATA', 5, @SrcQuery, N'PROC dbo.PR_PA_PAList', N'PA_APP', N'STG.PA_PA_LIST_CURRENT_DS',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 5);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_PA_LIST_CURRENT] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_PAListCurrent',
       JOB_DESC    = N'Danh sách PA List (Hiện tại)',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'MASTERDATA',
       JOB_ORDER   = 5,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_PA_LIST_CURRENT_DS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_PA_LIST_CURRENT_D',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 105;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 105, N'SIL_PA_PAListCurrent', N'Danh sách PA List (Hiện tại)', N'SIL', N'MASTERDATA', 5, @SrcQuery, N'STG.PA_PA_LIST_CURRENT_DS', N'SYNAPSE', N'DWH.PA_PA_LIST_CURRENT_D',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 105);
GO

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
    Status NVARCHAR(50), CoachingID NVARCHAR(50), CheckID INT,
    GeneralID INT, General NVARCHAR(MAX), CriteriaID INT, Criteria NVARCHAR(MAX), Response NVARCHAR(MAX)
);

CREATE TABLE #UserPA (PA VARCHAR(50), PAtype VARCHAR(30));
INSERT INTO #UserPA (PA, PAtype)
EXEC dbo.PR_PAmanage_His @Username = @ScopeUser, @sday = @StartDate, @eday = @EndDate;

SELECT
    PACode  = a.UserName,
    PAName  = pau.FirstName,
    PAType  = rpa.[Desc],
    PALCode = CASE WHEN @date <= palu.EndWork OR palu.EndWork = ''1900-01-01''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.UserTypes = ''PAS'' THEN ''Vacancy'' ELSE palu.UserName END)
                   ELSE ''Vacancy'' END,
    PALName = CASE WHEN @date <= palu.EndWork OR palu.EndWork = ''1900-01-01''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.UserTypes = ''PAS'' THEN ''Vacancy'' ELSE palu.FirstName END)
                   ELSE ''Vacancy'' END,
    PASCode = CASE WHEN @date <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.UserTypes = ''PAS''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.UserName WHEN pal.UserTypes = ''PAS'' THEN palu.UserName ELSE pasu.UserName END)
                   ELSE ''Vacancy'' END,
    PASName = CASE WHEN @date <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.UserTypes = ''PAS''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.FirstName WHEN pal.UserTypes = ''PAS'' THEN palu.FirstName ELSE pasu.FirstName END)
                   ELSE ''Vacancy'' END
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
    Province       = STUFF((SELECT '','' + s.Descr FROM dbo.SI_State s WITH (NOLOCK)
                            WHERE s.State IN (SELECT part FROM dbo.fr_SplitStringMAX(u.State, '',''))
                            FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(MAX)''), 1, 1, ''''),
    DistrictCode   = u.District,
    District       = STUFF((SELECT '','' + f.Name FROM dbo.SI_District f WITH (NOLOCK)
                            WHERE f.District IN (SELECT part FROM dbo.fr_SplitStringMAX(u.District, '',''))
                            FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(MAX)''), 1, 1, ''''),
    a.PACode, a.PAName, a.PAType, a.PALCode, a.PALName, a.PASCode, a.PASName,
    VisitDate      = fcd.VisitDate,
    CustID         = fcd.CustID,
    CustName       = cu.CustName,
    [Address]      = IIF(cu.Addr1 = ''NULL'', '''', cu.Addr1) + '', '' + IIF(cu.Addr2 = ''NULL'', '''', cu.Addr2),
    ExecutorCode   = fcd.UserID,
    Executor       = fu.FirstName,
    ScoringResults = r.Descr,
    ActAch1        = fcd.Process,
    [Status]       = fcd.Status,
    CoachingID     = fcd.CoaChingID,
    CheckID        = fcd.id,
    GeneralID      = fc.id,
    General        = fc.Descr,
    CriteriaID     = fr.ID,
    Criteria       = fr.Descr,
    Response       = fp.Descr
INTO #TempCoaching
FROM #Role_PA a
INNER JOIN dbo.OM_CoachingAccordingToCustomer fcd WITH (NOLOCK) ON fcd.SlsPerID = a.PACode
INNER JOIN dbo.OM_CoachingAccordingToCustomerDet det WITH (NOLOCK) ON fcd.CoaChingID = det.HeaderID AND fcd.ID = det.ID
INNER JOIN dbo.OM_FCGeneralCriteria fc WITH (NOLOCK) ON fc.HeaderID = fcd.CoaChingID AND fc.HeaderType = ''CC'' AND det.GeneralID = fc.id
LEFT JOIN dbo.OM_FCRank r WITH (NOLOCK) ON r.HeaderID = fcd.CoaChingID AND r.LineRef = fcd.RankID AND r.HeaderType = ''CC''
LEFT JOIN dbo.OM_FCCriteria fr WITH (NOLOCK) ON fr.GeneralID = fc.ID AND fr.HeaderID = fc.HeaderID AND fr.HeaderType = ''CC'' AND det.CriteriaID = fr.ID
LEFT JOIN dbo.OM_FCRespone fp WITH (NOLOCK) ON fp.GeneralID = fc.ID AND fp.HeaderID = fc.HeaderID AND fp.HeaderType = ''CC''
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
    Status         = CASE WHEN f.[Status] = ''C'' THEN N''Xác nhận''
                          WHEN f.[Status] = ''H'' THEN N''Chưa xác nhận''
                          WHEN f.[Status] = ''V'' THEN N''Từ chối'' END,

    CoachingID     = f.CoachingID,
    CheckID        = f.CheckID,
    GeneralID      = f.GeneralID,
    General        = CONCAT(dbo.ConvertToRoman(f.GeneralID), ''. '', f.General),
    CriteriaID     = f.CriteriaID,
    Criteria       = f.Criteria,
    Response       = STRING_AGG(CAST(f.Response AS NVARCHAR(MAX)), N'' - '')
FROM #TempCoaching f
GROUP BY f.RegionCode, f.RegionName, f.AreaCode, f.AreaName, f.ProvinceCode, f.Province,
         f.DistrictCode, f.District, f.PACode, f.PAName, f.PAType, f.PALCode, f.PALName,
         f.PASCode, f.PASName, f.VisitDate, f.CustID, f.CustName, f.[Address],
         f.ExecutorCode, f.Executor, f.ScoringResults, f.ActAch1, f.[Status],
         f.CoachingID, f.CheckID, f.GeneralID, f.General, f.CriteriaID, f.Criteria;

DROP TABLE #UserPA;
DROP TABLE #Role_PA;
DROP TABLE #TempCoaching;

SELECT * FROM @Result;
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_Coaching',
       JOB_DESC    = N'Báo cáo Coaching',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'MONTH',
       JOB_ORDER   = 6,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.pr_OM_CoachingReport',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_COACHING_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 6;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 6, N'SDE_PA_Coaching', N'Báo cáo Coaching', N'SDE', N'MONTH', 6, @SrcQuery, N'PROC dbo.pr_OM_CoachingReport', N'PA_APP', N'STG.PA_COACHING_FS',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 6);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_COACHING] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_Coaching',
       JOB_DESC    = N'Báo cáo Coaching',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'MONTH',
       JOB_ORDER   = 6,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_COACHING_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_COACHING_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 106;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 106, N'SIL_PA_Coaching', N'Báo cáo Coaching', N'SIL', N'MONTH', 6, @SrcQuery, N'STG.PA_COACHING_FS', N'SYNAPSE', N'DWH.PA_COACHING_F',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 106);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'SET NOCOUNT ON;

DECLARE @LangID INT = 1
DECLARE @token    VARCHAR(MAX);
DECLARE @AC       NVARCHAR(100) = dbo.fr_GetLang(@LangID, ''AC'');
DECLARE @InActive NVARCHAR(100) = dbo.fr_GetLang(@LangID, ''InActive'');
DECLARE @Hold     NVARCHAR(100) = dbo.fr_GetLang(@LangID, ''Hold'');
DECLARE @None     NVARCHAR(100) = dbo.fr_GetLang(@LangID, ''None'');

SELECT @token = a.Value FROM dbo.PPC_Setting a WITH (NOLOCK) WHERE a.[Key] = ''TokenAzureBlob'';

SELECT
    SalesRegionCode      = sz.Code,
    SalesRegionName      = sz.Descr,
    SalesAreaCode        = st.Territory,
    SalesAreaName        = st.Descr,
    ProvinceCode         = c.District,
    ProvinceName         = ISNULL(di.DistrictName,
                             (SELECT STRING_AGG(vd.Name, '','') FROM dbo.SI_District vd WITH (NOLOCK)
                              WHERE vd.District IN (SELECT part FROM dbo.fr_SplitStringMAX(c.District, '','')))),
    WardCode             = w.Ward,
    WardName             = ISNULL(w.Name,
                             (SELECT STRING_AGG(vd.Name, '','') FROM dbo.SI_Ward vd WITH (NOLOCK)
                              WHERE vd.Ward IN (SELECT part FROM dbo.fr_SplitStringMAX(c.Ward, '','')))),
    BranchID             = ISNULL(c.BranchID, c.EventBranch),
    BranchName           = co.CpnyName,
    CustID               = c.CustId,
    CustName             = c.CustName,
    ContactPerson        = ISNULL(c.Attn, ''''),
    MultiplePA           = CASE WHEN c.MultiplePA = 1 THEN ''Yes'' ELSE ''No'' END,
    RefCustID            = c.RefCustID,
    Address              = ISNULL(c.Addr1 + '', '', '''') + ISNULL(c.Addr2 + '', '', '''') + ISNULL(w.Name + '', '', '''')
                           + ISNULL(di.DistrictName + '', '', '''') + ISNULL(sat.Descr, ''''),
    Phone                = c.Phone,
    Channel              = ch.Descr,
    ShopType             = sty.Descr,
    Segment              = s.Descr,
    SubSegment           = sm.Descr,
    OutletClassification = c.OutletClassification,
    OutletSegment        = c.OutletSegment,
    TaxRegNbr            = c.TaxRegNbr,
    CrtdUser             = c.Crtd_User,
    CrtdDatetime         = c.Crtd_Datetime,
    LUpdUser             = c.LUpd_User,
    LUpdDatetime         = c.LUpd_Datetime,
    Status               = CASE WHEN c.Status = ''A'' THEN @AC
                                WHEN c.Status = ''I'' THEN @InActive
                                WHEN c.Status = ''H'' THEN @Hold
                                ELSE @None END,
    Image                = cf.TextVal + c.ProfilePic + ''?'' + @token,
    Latitude             = TRY_CAST(ISNULL(AL.Lat, 0) AS DECIMAL(11, 7)),
    Longitude            = TRY_CAST(ISNULL(AL.Lng, 0) AS DECIMAL(11, 7)),
    IsEvent              = CASE WHEN c.isEvent = ''1'' THEN N''Có'' ELSE N'''' END,
    EventCode            = ISNULL(c.EventType, ''G''),
    EventType            = CASE WHEN c.EventType = ''G'' THEN N''Điểm bán GT''
                                WHEN c.EventType = ''M'' THEN N''Hội Họp''
                                WHEN c.EventType = ''E'' THEN N''Sự kiện''
                                ELSE N''Điểm bán GT'' END,

    StatusCode           = c.Status
FROM dbo.AR_Customer c WITH (NOLOCK)
LEFT JOIN dbo.AR_customerLocation AL WITH (NOLOCK) ON AL.CustID = c.CustId AND c.BranchID = AL.BranchID
LEFT JOIN dbo.vs_Company co WITH (NOLOCK) ON c.BranchID = co.CpnyID
LEFT JOIN dbo.SYS_Company cy WITH (NOLOCK) ON c.BranchID = cy.CpnyID
LEFT JOIN dbo.SI_Territory st WITH (NOLOCK) ON st.Territory = cy.Territory
LEFT JOIN dbo.SI_Zone sz WITH (NOLOCK) ON sz.Code = st.Zone
LEFT JOIN dbo.AR_ShopType sty WITH (NOLOCK) ON sty.Code = c.ShopType
LEFT JOIN dbo.AR_Channel ch WITH (NOLOCK) ON ch.Code = c.Channel
LEFT JOIN dbo.SI_Ward w WITH (NOLOCK) ON w.Ward = c.Ward
LEFT JOIN dbo.vs_Geography di WITH (NOLOCK) ON c.District = di.District
LEFT JOIN dbo.SI_State sat WITH (NOLOCK) ON c.State = sat.State
LEFT JOIN dbo.SI_Segment s WITH (NOLOCK) ON s.Code = c.Segment
LEFT JOIN dbo.SI_SubSegment sm WITH (NOLOCK) ON sm.Code = c.SubSegment
LEFT JOIN dbo.SYS_Configurations cf WITH (NOLOCK) ON cf.Code = ''ImagePublic'';
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_Outlet',
       JOB_DESC    = N'Danh sách Điểm bán',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'MASTERDATA',
       JOB_ORDER   = 7,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.pr_OM_MasterCustList_Rawdata',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_OUTLET_DS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 7;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 7, N'SDE_PA_Outlet', N'Danh sách Điểm bán', N'SDE', N'MASTERDATA', 7, @SrcQuery, N'PROC dbo.pr_OM_MasterCustList_Rawdata', N'PA_APP', N'STG.PA_OUTLET_DS',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 7);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_OUTLET] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_Outlet',
       JOB_DESC    = N'Danh sách Điểm bán',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'MASTERDATA',
       JOB_ORDER   = 7,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_OUTLET_DS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_OUTLET_D',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 107;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 107, N'SIL_PA_Outlet', N'Danh sách Điểm bán', N'SIL', N'MASTERDATA', 7, @SrcQuery, N'STG.PA_OUTLET_DS', N'SYNAPSE', N'DWH.PA_OUTLET_D',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 107);
GO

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
    PALCode = CASE WHEN @date <= palu.EndWork OR palu.EndWork = ''1900-01-01''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.UserTypes = ''PAS'' THEN ''Vacancy'' ELSE palu.UserName END)
                   ELSE ''Vacancy'' END,
    PALName = CASE WHEN @date <= palu.EndWork OR palu.EndWork = ''1900-01-01''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.UserTypes = ''PAS'' THEN ''Vacancy'' ELSE palu.FirstName END)
                   ELSE ''Vacancy'' END,
    PASCode = CASE WHEN @date <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.UserTypes = ''PAS''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.UserName WHEN pal.UserTypes = ''PAS'' THEN palu.UserName ELSE pasu.UserName END)
                   ELSE ''Vacancy'' END,
    PASName = CASE WHEN @date <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.UserTypes = ''PAS''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.FirstName WHEN pal.UserTypes = ''PAS'' THEN palu.FirstName ELSE pasu.FirstName END)
                   ELSE ''Vacancy'' END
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
    Province       = STUFF((SELECT '','' + s.Descr FROM dbo.SI_State s WITH (NOLOCK)
                            WHERE s.State IN (SELECT part FROM dbo.fr_SplitStringMAX(u.State, '',''))
                            FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(MAX)''), 1, 1, ''''),
    DistrictCode   = u.District,
    District       = STUFF((SELECT '','' + f.Name FROM dbo.SI_District f WITH (NOLOCK)
                            WHERE f.District IN (SELECT part FROM dbo.fr_SplitStringMAX(u.District, '',''))
                            FOR XML PATH(''''), TYPE).value(''.'', ''NVARCHAR(MAX)''), 1, 1, ''''),
    a.PACode, a.PAName, a.PAType, a.PALCode, a.PALName, a.PASCode, a.PASName,
    VisitDate      = fcd.VisitDate,
    CustID         = fcd.CustID,
    CustName       = cu.CustName,
    [Address]      = IIF(cu.Addr1 = ''NULL'', '''', cu.Addr1) + '', '' + IIF(cu.Addr2 = ''NULL'', '''', cu.Addr2),
    ExecutorCode   = fcd.UserID,
    Executor       = fu.FirstName,
    ScoringResults = ISNULL(r.Descr, N''''),
    ActAch1        = fcd.Process,
    [Status]       = fcd.Status,
    FieldCheckID   = fcd.FieldCheckID,
    CheckID        = fcd.id,
    GeneralID      = fc.id,
    General        = ISNULL(fc.Descr, N''''),
    CriteriaID     = fr.ID,
    Criteria       = ISNULL(fr.Descr, N''''),
    Response       = ISNULL(fp.Descr, N'''')
INTO #TempFieldCheck
FROM #Role_PA a
INNER JOIN dbo.OM_FieldCheckAccordingToCustomer fcd WITH (NOLOCK) ON fcd.SlsPerID = a.PACode
INNER JOIN dbo.OM_FieldCheckAccordingToCustomerDet det WITH (NOLOCK) ON fcd.FieldCheckID = det.HeaderID AND fcd.ID = det.ID
INNER JOIN dbo.OM_FCGeneralCriteria fc WITH (NOLOCK) ON fc.HeaderID = fcd.FieldCheckID AND fc.HeaderType = ''FC'' AND det.GeneralID = fc.id
LEFT JOIN dbo.OM_FCRank r WITH (NOLOCK) ON r.HeaderID = fcd.FieldCheckID AND r.LineRef = fcd.RankID AND r.HeaderType = ''FC''
LEFT JOIN dbo.OM_FCCriteria fr WITH (NOLOCK) ON fr.GeneralID = fc.ID AND fr.HeaderID = fc.HeaderID AND fr.HeaderType = ''FC'' AND det.CriteriaID = fr.ID
LEFT JOIN dbo.OM_FCRespone fp WITH (NOLOCK) ON fp.GeneralID = fc.ID AND fp.HeaderID = fc.HeaderID AND fp.HeaderType = ''FC''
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
    Status         = CASE WHEN f.[Status] = ''C'' THEN N''Xác nhận''
                          WHEN f.[Status] = ''H'' THEN N''Chưa xác nhận''
                          WHEN f.[Status] = ''V'' THEN N''Từ chối'' END,

    FieldCheckID   = f.FieldCheckID,
    CheckID        = f.CheckID,
    GeneralID      = f.GeneralID,
    General        = CONCAT(dbo.ConvertToRoman(f.GeneralID), ''. '', f.General),
    CriteriaID     = f.CriteriaID,
    Criteria       = f.Criteria,
    Response       = STRING_AGG(CAST(f.Response AS NVARCHAR(MAX)), N'' - '')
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
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_FieldCheck',
       JOB_DESC    = N'Báo cáo Field Check',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'MONTH',
       JOB_ORDER   = 8,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.pr_OM_FieldCheckReport',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_FIELD_CHECK_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 8;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 8, N'SDE_PA_FieldCheck', N'Báo cáo Field Check', N'SDE', N'MONTH', 8, @SrcQuery, N'PROC dbo.pr_OM_FieldCheckReport', N'PA_APP', N'STG.PA_FIELD_CHECK_FS',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 8);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_FIELD_CHECK] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_FieldCheck',
       JOB_DESC    = N'Báo cáo Field Check',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'MONTH',
       JOB_ORDER   = 8,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_FIELD_CHECK_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_FIELD_CHECK_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 108;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 108, N'SIL_PA_FieldCheck', N'Báo cáo Field Check', N'SIL', N'MONTH', 8, @SrcQuery, N'STG.PA_FIELD_CHECK_FS', N'SYNAPSE', N'DWH.PA_FIELD_CHECK_F',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 108);
GO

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
SET    JOB_NAME    = N'SDE_PA_KPITarget',
       JOB_DESC    = N'Raw Data Chỉ tiêu của PA',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'MONTH',
       JOB_ORDER   = 9,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.PR_RawdataKPITarget',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_KPI_TARGET_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 9;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 9, N'SDE_PA_KPITarget', N'Raw Data Chỉ tiêu của PA', N'SDE', N'MONTH', 9, @SrcQuery, N'PROC dbo.PR_RawdataKPITarget', N'PA_APP', N'STG.PA_KPI_TARGET_FS',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 9);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_KPI_TARGET] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_KPITarget',
       JOB_DESC    = N'Raw Data Chỉ tiêu của PA',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'MONTH',
       JOB_ORDER   = 9,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_KPI_TARGET_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_KPI_TARGET_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 109;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 109, N'SIL_PA_KPITarget', N'Raw Data Chỉ tiêu của PA', N'SIL', N'MONTH', 9, @SrcQuery, N'STG.PA_KPI_TARGET_FS', N'SYNAPSE', N'DWH.PA_KPI_TARGET_F',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 109);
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
    BranchCode NVARCHAR(50), BranchName NVARCHAR(500), SalesRegion NVARCHAR(500), SalesArea NVARCHAR(500),
    Province NVARCHAR(MAX), Ward NVARCHAR(MAX), Outlet NVARCHAR(50), OutletName NVARCHAR(500),
    PACode NVARCHAR(50), PAName NVARCHAR(500), PAType NVARCHAR(500),
    PALCode NVARCHAR(100), PALName NVARCHAR(500), PASCode NVARCHAR(100), PASName NVARCHAR(500),
    WorkingDay DATE, WorkingShiftCode NVARCHAR(50), StartTime TIME(0), EndTime TIME(0),
    PAAbsent NVARCHAR(500), OutletOperation VARCHAR(20), CheckinTime TIME(0), CheckoutTime TIME(0),
    TotalWorkingHours FLOAT,
    CheckinLatitude DECIMAL(11, 7), CheckinLongitude DECIMAL(11, 7),
    CheckoutLatitude DECIMAL(11, 7), CheckoutLongitude DECIMAL(11, 7),
    CheckinNote NVARCHAR(MAX), CheckoutNote NVARCHAR(MAX),
    IsEvent NVARCHAR(10), EventCode NVARCHAR(10), EventType NVARCHAR(100)
);

SELECT a.Id, a.SlsperID, a.Type, a.FromDate, a.ToDate, a.LeaveType, b.ShiftID
INTO #leave
FROM dbo.PPC_Leave a WITH (NOLOCK)
LEFT JOIN dbo.PPC_LeaveShift b WITH (NOLOCK) ON a.Id = b.LeaveID
WHERE a.statusCode = ''A'' AND a.Type <> '''' AND a.LeaveType <> ''''
  AND a.FromDate <= @ToDate AND a.ToDate >= @FromDate;

CREATE TABLE #PA (userid VARCHAR(100), patype VARCHAR(MAX));
INSERT INTO #PA (userid, patype)
EXEC dbo.PR_PAmanage_His @Username = @ScopeUser, @sday = @FromDate, @eday = @ToDate;

SELECT *
INTO #tmp_SalesRouteDetPG
FROM (
    SELECT a.BranchID, a.CustID, a.SlsPerID, a.LineRef, a.VisitDate, a.ShiftID
    FROM dbo.OM_SalesRouteDetPG a WITH (NOLOCK)
    INNER JOIN dbo.OM_SalesRouteMasterPG b WITH (NOLOCK)
            ON a.SlsPerID = b.SlsPerID AND a.CustID = b.CustID AND a.SalesRouteID = b.SalesRouteID
           AND a.VisitDate BETWEEN b.StartDate AND b.EndDate
           AND a.SlsFreq = b.SlsFreq AND a.SlsFreqType = b.SlsFreqType AND a.WeekOfVisit = b.WeekOfVisit
           AND CASE WHEN a.DayOfWeek = ''Mon'' THEN CHARINDEX(a.ShiftID, b.ShiftMon)
                    WHEN a.DayOfWeek = ''Tue'' THEN CHARINDEX(a.ShiftID, b.ShiftTue)
                    WHEN a.DayOfWeek = ''Wed'' THEN CHARINDEX(a.ShiftID, b.ShiftWed)
                    WHEN a.DayOfWeek = ''Thu'' THEN CHARINDEX(a.ShiftID, b.ShiftThu)
                    WHEN a.DayOfWeek = ''Fri'' THEN CHARINDEX(a.ShiftID, b.ShiftFri)
                    WHEN a.DayOfWeek = ''Sat'' THEN CHARINDEX(a.ShiftID, b.ShiftSat)
                    WHEN a.DayOfWeek = ''Sun'' THEN CHARINDEX(a.ShiftID, b.ShiftSun)
                    ELSE 0 END > 0
    INNER JOIN #PA z ON a.SlsPerID = z.userid
    INNER JOIN dbo.vs_PA u ON u.PACode = a.SlsPerID
           AND (CAST(u.EndWork AS DATE) >= CAST(a.VisitDate AS DATE) OR CAST(u.EndWork AS DATE) = CAST(GETDATE() AS DATE))
    INNER JOIN dbo.AR_Customer cu WITH (NOLOCK) ON cu.CustId = a.CustID
    WHERE a.VisitDate BETWEEN @FromDate AND @ToDate

    UNION

    SELECT a.BranchID, a.CustID, a.SlsPerID, a.LineRef, a.VisitDate, a.ShiftID
    FROM dbo.OM_SalesRouteDetPG_Old a WITH (NOLOCK)
    INNER JOIN dbo.OM_SalesRouteMasterPG b WITH (NOLOCK)
            ON a.SlsPerID = b.SlsPerID AND a.CustID = b.CustID AND a.SalesRouteID = b.SalesRouteID
           AND a.VisitDate BETWEEN b.StartDate AND b.EndDate
           AND a.SlsFreq = b.SlsFreq AND a.SlsFreqType = b.SlsFreqType AND a.WeekOfVisit = b.WeekOfVisit
           AND CASE WHEN a.DayOfWeek = ''Mon'' THEN CHARINDEX(a.ShiftID, b.ShiftMon)
                    WHEN a.DayOfWeek = ''Tue'' THEN CHARINDEX(a.ShiftID, b.ShiftTue)
                    WHEN a.DayOfWeek = ''Wed'' THEN CHARINDEX(a.ShiftID, b.ShiftWed)
                    WHEN a.DayOfWeek = ''Thu'' THEN CHARINDEX(a.ShiftID, b.ShiftThu)
                    WHEN a.DayOfWeek = ''Fri'' THEN CHARINDEX(a.ShiftID, b.ShiftFri)
                    WHEN a.DayOfWeek = ''Sat'' THEN CHARINDEX(a.ShiftID, b.ShiftSat)
                    WHEN a.DayOfWeek = ''Sun'' THEN CHARINDEX(a.ShiftID, b.ShiftSun)
                    ELSE 0 END > 0
    INNER JOIN #PA z ON a.SlsPerID = z.userid
    INNER JOIN dbo.vs_PA u ON u.PACode = a.SlsPerID
           AND (CAST(u.EndWork AS DATE) >= CAST(a.VisitDate AS DATE) OR CAST(u.EndWork AS DATE) = CAST(GETDATE() AS DATE))
    INNER JOIN dbo.AR_Customer cu WITH (NOLOCK) ON cu.CustId = a.CustID
    WHERE a.VisitDate BETWEEN @FromDate AND @ToDate

    UNION

    SELECT a.BranchID, a.CustID, a.SlsPerID, LineRef = NULL, a.VisitDate, a.ShiftID
    FROM dbo.PPC_PGVisit a WITH (NOLOCK)
    INNER JOIN #PA z ON a.SlsPerID = z.userid
    INNER JOIN dbo.vs_PA u ON u.PACode = a.SlsPerID
    INNER JOIN dbo.AR_Customer cu WITH (NOLOCK) ON cu.CustId = a.CustID
    WHERE a.VisitDate BETWEEN @FromDate AND @ToDate AND u.PATypeCode LIKE ''%HOA%''

    UNION

    SELECT a.BranchID, a.CustID, a.SlsPerID, LineRef = NULL, a.VisitDate, a.ShiftID
    FROM dbo.PPC_PGVisit_Old a WITH (NOLOCK)
    INNER JOIN #PA z ON a.SlsPerID = z.userid
    INNER JOIN dbo.vs_PA u ON u.PACode = a.SlsPerID
    INNER JOIN dbo.AR_Customer cu WITH (NOLOCK) ON cu.CustId = a.CustID
    WHERE a.VisitDate BETWEEN @FromDate AND @ToDate AND u.PATypeCode LIKE ''%HOA%''
) tmp;
CREATE INDEX ix_tmp_SalesRouteDetPG ON #tmp_SalesRouteDetPG (BranchID, CustID, SlsPerID, VisitDate, ShiftID);

SELECT *
INTO #tmp_PGVisit
FROM (
    SELECT v.BranchID, v.CustID, v.SlsPerID, v.ShiftID, v.VisitDate, v.Checkin, v.Checkout, v.CheckinNote, v.CheckoutNote,
           v.LUpd_Datetime, v.CheckinLat, v.CheckinLng, v.CheckoutLat, v.CheckoutLng, v.Status
    FROM dbo.PPC_PGVisit v WITH (NOLOCK)
    INNER JOIN #tmp_SalesRouteDetPG a ON a.CustID = v.CustID AND a.VisitDate = v.VisitDate AND a.SlsPerID = v.SlsPerID
                                     AND a.ShiftID = v.ShiftID AND a.BranchID = v.BranchID
    UNION
    SELECT v.BranchID, v.CustID, v.SlsPerID, v.ShiftID, v.VisitDate, v.Checkin, v.Checkout, v.CheckinNote, v.CheckoutNote,
           v.LUpd_Datetime, v.CheckinLat, v.CheckinLng, v.CheckoutLat, v.CheckoutLng, v.Status
    FROM dbo.PPC_PGVisit_Old v WITH (NOLOCK)
    INNER JOIN #tmp_SalesRouteDetPG a ON a.CustID = v.CustID AND a.VisitDate = v.VisitDate AND a.SlsPerID = v.SlsPerID
                                     AND a.ShiftID = v.ShiftID AND a.BranchID = v.BranchID
) tmp;
CREATE INDEX ix_tmp_PGVisit ON #tmp_PGVisit (BranchID, CustID, SlsPerID, ShiftID, VisitDate);

SELECT DISTINCT
    BranchID  = a.BranchID,
    VisitDate = a.VisitDate,
    SlsPerID  = a.SlsPerID,
    a.CustID,
    PAName  = pau.FirstName,
    PAType  = rpa.[Desc],
    PALCode = CASE WHEN a.VisitDate <= palu.EndWork OR palu.EndWork = ''1900-01-01''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.UserTypes = ''PAS'' THEN ''Vacancy'' ELSE palu.UserName END)
                   ELSE ''Vacancy'' END,
    PALName = CASE WHEN a.VisitDate <= palu.EndWork OR palu.EndWork = ''1900-01-01''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.UserTypes = ''PAS'' THEN ''Vacancy'' ELSE palu.FirstName END)
                   ELSE ''Vacancy'' END,
    PASCode = CASE WHEN a.VisitDate <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.UserTypes = ''PAS''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.UserName WHEN pal.UserTypes = ''PAS'' THEN palu.UserName ELSE pasu.UserName END)
                   ELSE ''Vacancy'' END,
    PASName = CASE WHEN a.VisitDate <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.UserTypes = ''PAS''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.FirstName WHEN pal.UserTypes = ''PAS'' THEN palu.FirstName ELSE pasu.FirstName END)
                   ELSE ''Vacancy'' END
INTO #PAControl
FROM #tmp_SalesRouteDetPG a
LEFT JOIN dbo.OM_SalesRouteMasterPG b WITH (NOLOCK) ON a.BranchID = b.BranchID AND a.CustID = b.CustID AND a.LineRef = b.LineRef
                                                   AND a.SlsPerID = b.SlsperID AND a.VisitDate BETWEEN b.StartDate AND b.EndDate
LEFT JOIN dbo.OM_SalesRouteHeaderPG c WITH (NOLOCK) ON c.BranchID = a.BranchID AND a.LineRef = c.Code AND a.SlsPerID = c.PGID
INNER JOIN #PA z ON a.SlsPerID = z.userid
INNER JOIN dbo.AR_Customer cu WITH (NOLOCK) ON cu.CustId = a.CustID
LEFT JOIN dbo.vs_Users_His_ByTime pa WITH (NOLOCK) ON pa.UserName = a.SlsPerID AND a.VisitDate BETWEEN pa.fromtime AND pa.totime
LEFT JOIN dbo.Users pau WITH (NOLOCK) ON pau.UserName = pa.UserName
LEFT JOIN dbo.SYS_Role rpa WITH (NOLOCK) ON rpa.RoleID = pau.UserTypes
LEFT JOIN dbo.vs_Users_His_ByTime pal WITH (NOLOCK) ON pa.Manager = pal.UserName AND a.VisitDate BETWEEN pal.fromtime AND pal.totime
LEFT JOIN dbo.Users palu WITH (NOLOCK) ON palu.UserName = pal.UserName
LEFT JOIN dbo.vs_Users_His_ByTime pas WITH (NOLOCK) ON pal.Manager = pas.UserName
LEFT JOIN dbo.Users pasu WITH (NOLOCK) ON pasu.UserName = pas.UserName
WHERE ((b.BranchID IS NOT NULL AND c.BranchID IS NOT NULL) OR pau.UserTypes LIKE ''%HOA%'');
CREATE INDEX ix_PAControl ON #PAControl (BranchID, CustID, SlsPerID, VisitDate);

INSERT INTO @Result
SELECT
    BranchCode,
    BranchName,
    SalesRegion,
    SalesArea,
    Province = (SELECT STRING_AGG(vv.Name, '','') FROM dbo.SI_District vv WITH (NOLOCK)
                WHERE vv.District IN (SELECT part FROM dbo.fr_SplitStringMAX(A.ProvinceCodes, '',''))),
    Ward     = (SELECT STRING_AGG(vv.Name, '','') FROM dbo.SI_Ward vv WITH (NOLOCK)
                WHERE vv.Ward IN (SELECT part FROM dbo.fr_SplitStringMAX(A.WardCodes, '',''))),
    Outlet,
    OutletName,
    PACode,
    PAName,
    PAType,
    PALCode,
    PALName,
    PASCode,
    PASName,
    WorkingDay,
    WorkingShiftCode,
    StartTime,
    EndTime,
    PAAbsent,
    OutletOperation,
    CheckinTime,
    CheckoutTime,
    TotalWorkingHours,
    CheckinLatitude,
    CheckinLongitude,
    CheckoutLatitude,
    CheckoutLongitude,
    CheckinNote,
    CheckoutNote,
    IsEvent,
    EventCode,
    EventType
FROM (
    SELECT DISTINCT
        BranchCode        = cu.BranchID,
        BranchName        = cp.CpnyName,
        SalesRegion       = zz.Descr,
        SalesArea         = tr.Descr,
        ProvinceCodes     = cu.District,
        WardCodes         = cu.Ward,
        Outlet            = a.CustID,
        OutletName        = cu.CustName,
        PACode            = a.SlsPerID,
        PAName            = z.PAName,
        PAType            = z.PAType,
        PALCode           = z.PALCode,
        PALName           = z.PALName,
        PASCode           = z.PASCode,
        PASName           = z.PASName,
        WorkingDay        = CAST(a.VisitDate AS DATE),
        WorkingShiftCode  = a.ShiftID,
        StartTime         = CAST(s.FromHour AS TIME(0)),
        EndTime           = CAST(s.ToHour AS TIME(0)),
        PAAbsent          = ISNULL(lt.Descr, ''''),
        OutletOperation   = CASE WHEN v.Status = ''CL'' THEN ''Closed'' ELSE ''Open'' END,
        CheckinTime       = CASE WHEN v.Status = ''CL'' THEN CAST(v.LUpd_Datetime AS TIME(0)) ELSE CAST(v.Checkin AS TIME(0)) END,
        CheckoutTime      = CASE WHEN v.Status = ''CL'' THEN NULL ELSE CAST(v.Checkout AS TIME(0)) END,
        TotalWorkingHours = CASE WHEN v.Status = ''CL'' THEN 0
                                 ELSE ROUND(CAST(DATEDIFF(MINUTE, v.Checkin, v.Checkout) AS FLOAT) / 60, 2) END,
        CheckinLatitude   = TRY_CAST(v.CheckinLat AS DECIMAL(11, 7)),
        CheckinLongitude  = TRY_CAST(v.CheckinLng AS DECIMAL(11, 7)),
        CheckoutLatitude  = CASE WHEN v.Status = ''CL'' THEN NULL ELSE TRY_CAST(v.CheckoutLat AS DECIMAL(11, 7)) END,
        CheckoutLongitude = CASE WHEN v.Status = ''CL'' THEN NULL ELSE TRY_CAST(v.CheckoutLng AS DECIMAL(11, 7)) END,
        CheckinNote       = v.CheckinNote,
        CheckoutNote      = v.CheckoutNote,
        IsEvent           = CASE WHEN cu.isEvent = ''1'' THEN N''Có'' ELSE N'''' END,
        EventCode         = IIF(ISNULL(cu.EventType, '''') = '''', ''G'', cu.EventType),
        EventType         = CASE WHEN cu.EventType = ''G'' THEN N''Điểm bán GT''
                                 WHEN cu.EventType = ''M'' THEN N''Hội Họp''
                                 WHEN cu.EventType = ''E'' THEN N''Sự kiện''
                                 ELSE N''Điểm bán GT'' END
    FROM #PAControl z
    INNER JOIN #tmp_SalesRouteDetPG a ON z.SlsPerID = a.SlsPerID AND z.VisitDate = a.VisitDate
                                     AND z.BranchID = a.BranchID AND a.CustID = z.CustID
    LEFT JOIN #tmp_PGVisit v ON a.CustID = v.CustID AND a.VisitDate = v.VisitDate AND a.SlsPerID = v.SlsPerID
                            AND a.ShiftID = v.ShiftID AND a.BranchID = v.BranchID
    LEFT JOIN dbo.AR_ShiftPG s WITH (NOLOCK) ON s.ShiftID = a.ShiftID
    INNER JOIN dbo.AR_Customer cu WITH (NOLOCK) ON cu.CustId = a.CustID
    LEFT JOIN dbo.SYS_Company cp WITH (NOLOCK) ON cp.CpnyID = cu.BranchID
    LEFT JOIN dbo.AR_Territory tr WITH (NOLOCK) ON tr.Territory = cp.Territory
    LEFT JOIN dbo.SI_Zone zz WITH (NOLOCK) ON zz.Code = tr.Zone
    LEFT JOIN #leave ld ON a.SlsPerID = ld.SlsperID AND a.VisitDate BETWEEN ld.FromDate AND ld.ToDate
                       AND (ld.Type = ''D'' OR (ld.Type <> ''D'' AND a.ShiftID = ld.ShiftID))
    LEFT JOIN dbo.PPC_LeaveType lt WITH (NOLOCK) ON ld.LeaveType = lt.Code
) A;

DROP TABLE #PA;
DROP TABLE #leave;
DROP TABLE #PAControl;
DROP TABLE #tmp_PGVisit;
DROP TABLE #tmp_SalesRouteDetPG;

SELECT * FROM @Result;
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_CheckinCheckout',
       JOB_DESC    = N'Raw data Check-in / Check-out PA',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 10,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.PR_RawdataPACheckinAndCheckout',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_CHECKIN_CHECKOUT_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 10;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 10, N'SDE_PA_CheckinCheckout', N'Raw data Check-in / Check-out PA', N'SDE', N'DAY', 10, @SrcQuery, N'PROC dbo.PR_RawdataPACheckinAndCheckout', N'PA_APP', N'STG.PA_CHECKIN_CHECKOUT_FS',
       1, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 10);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_CHECKIN_CHECKOUT] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_CheckinCheckout',
       JOB_DESC    = N'Raw data Check-in / Check-out PA',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 10,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_CHECKIN_CHECKOUT_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_CHECKIN_CHECKOUT_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 110;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 110, N'SIL_PA_CheckinCheckout', N'Raw data Check-in / Check-out PA', N'SIL', N'DAY', 10, @SrcQuery, N'STG.PA_CHECKIN_CHECKOUT_FS', N'SYNAPSE', N'DWH.PA_CHECKIN_CHECKOUT_F',
       1, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 110);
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
SET    JOB_NAME    = N'SDE_PA_SalesVolume',
       JOB_DESC    = N'Raw Data Sản lượng bán ra',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 11,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.PR_RawdataSalesVolumn',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_SALES_VOLUME_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 11;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 11, N'SDE_PA_SalesVolume', N'Raw Data Sản lượng bán ra', N'SDE', N'DAY', 11, @SrcQuery, N'PROC dbo.PR_RawdataSalesVolumn', N'PA_APP', N'STG.PA_SALES_VOLUME_FS',
       1, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 11);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_SALES_VOLUME] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_SalesVolume',
       JOB_DESC    = N'Raw Data Sản lượng bán ra',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 11,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_SALES_VOLUME_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_SALES_VOLUME_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 111;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 111, N'SIL_PA_SalesVolume', N'Raw Data Sản lượng bán ra', N'SIL', N'DAY', 11, @SrcQuery, N'STG.PA_SALES_VOLUME_FS', N'SYNAPSE', N'DWH.PA_SALES_VOLUME_F',
       1, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 111);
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
SET    JOB_NAME    = N'SDE_PA_ShareOfTable',
       JOB_DESC    = N'Raw Data Share of Table',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 12,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.PR_RawdataShareOfTable',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_SHARE_OF_TABLE_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 12;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 12, N'SDE_PA_ShareOfTable', N'Raw Data Share of Table', N'SDE', N'DAY', 12, @SrcQuery, N'PROC dbo.PR_RawdataShareOfTable', N'PA_APP', N'STG.PA_SHARE_OF_TABLE_FS',
       1, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 12);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_SHARE_OF_TABLE] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_ShareOfTable',
       JOB_DESC    = N'Raw Data Share of Table',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 12,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_SHARE_OF_TABLE_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_SHARE_OF_TABLE_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 112;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 112, N'SIL_PA_ShareOfTable', N'Raw Data Share of Table', N'SIL', N'DAY', 12, @SrcQuery, N'STG.PA_SHARE_OF_TABLE_FS', N'SYNAPSE', N'DWH.PA_SHARE_OF_TABLE_F',
       1, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 112);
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
    HaveEdit    = CASE WHEN ISNULL(xx.RoleLevel, '''') <> ''A'' THEN ''Yes'' ELSE ''No'' END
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
    PALCode = CASE WHEN b.VisitDate <= palu.EndWork OR palu.EndWork = ''1900-01-01''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.UserTypes = ''PAS'' THEN ''Vacancy'' ELSE palu.UserName END)
                   ELSE ''Vacancy'' END,
    PALName = CASE WHEN b.VisitDate <= palu.EndWork OR palu.EndWork = ''1900-01-01''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN '''' WHEN pal.UserTypes = ''PAS'' THEN ''Vacancy'' ELSE palu.FirstName END)
                   ELSE ''Vacancy'' END,
    PASCode = CASE WHEN b.VisitDate <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.UserTypes = ''PAS''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.UserName WHEN pal.UserTypes = ''PAS'' THEN palu.UserName ELSE pasu.UserName END)
                   ELSE ''Vacancy'' END,
    PASName = CASE WHEN b.VisitDate <= pasu.EndWork OR pasu.EndWork = ''1900-01-01'' OR pal.UserTypes = ''PAS''
                   THEN (CASE WHEN pau.UserTypes = ''PAL'' THEN palu.FirstName WHEN pal.UserTypes = ''PAS'' THEN palu.FirstName ELSE pasu.FirstName END)
                   ELSE ''Vacancy'' END,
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
LEFT JOIN dbo.SYS_Company d WITH (NOLOCK) ON d.CpnyID = c.CpnyID AND d.CpnyType = ''NPP''
INNER JOIN dbo.AR_Customer e WITH (NOLOCK) ON e.CustId = a.CustID AND e.BranchID = a.BranchID
LEFT JOIN dbo.SI_Ward wd WITH (NOLOCK) ON wd.State = e.State AND wd.District = e.District AND wd.Ward = e.Ward
LEFT JOIN dbo.SI_District f WITH (NOLOCK) ON e.District = f.District
LEFT JOIN dbo.SI_Territory h WITH (NOLOCK) ON h.Territory = d.Territory;
CREATE INDEX ix_PAVisitDetail ON #PAVisitDetail (SalesID);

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

INSERT INTO @Result
SELECT
    AreaCode        = i.SalesAreaCode,
    AreaName        = i.SalesAreaName,
    BranchID        = i.BranchID,
    CpnyName        = c.CpnyName,
    PASCode         = i.PASCode,
    PASName         = i.PASName,
    PALCode         = i.PALCode,
    PALName         = i.PALName,
    ProvinceName    = i.ProvinceName,
    DistrictName    = i.DistrictName,
    PATypeName      = i.PAType,
    PACode          = i.PACode,
    PAName          = i.PAName,
    VisitDate       = i.VisitDate,
    CustID          = i.OutletCode,
    CustName        = i.OutletName,
    SKU             = m.Code,
    InvtID          = d.InvtID,
    Descr           = t.Descr,
    ReportUnit      = t.ReportUnit,
    OpenStock       = ISNULL(d.openStock, 0),
    AddStock        = ISNULL(e.addStock, 0),
    SellStock       = ISNULL(a.Volume, 0),
    CloseStock      = ISNULL(d.openStock, 0) + ISNULL(e.addStock, 0) - ISNULL(a.Volume, 0),
    ExpDate         = CAST(d.ExpDate AS DATE),
    SalesAdd        = CASE WHEN a.SalesID = 0 THEN ''Yes'' ELSE ''No'' END,
    EditSalesVolume = a.HaveEdit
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
';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SDE_PA_InventoryEndShift',
       JOB_DESC    = N'Raw Data Tồn kho cuối ca',
       STAGE_GROUP = N'SDE',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 13,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'PROC dbo.PR_RawdataInventoryReport',
       SRC_TYPE    = N'PA_APP',
       TGT_TABLE   = N'STG.PA_INVENTORY_END_SHIFT_FS',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 13;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 13, N'SDE_PA_InventoryEndShift', N'Raw Data Tồn kho cuối ca', N'SDE', N'DAY', 13, @SrcQuery, N'PROC dbo.PR_RawdataInventoryReport', N'PA_APP', N'STG.PA_INVENTORY_END_SHIFT_FS',
       1, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 13);
GO

DECLARE @SrcQuery NVARCHAR(MAX);
SET @SrcQuery = N'EXEC [ADF].[MERGE_PA_INVENTORY_END_SHIFT] @PipelineRunId = ''{RunId}'';';

UPDATE ADF.PA_JOB
SET    JOB_NAME    = N'SIL_PA_InventoryEndShift',
       JOB_DESC    = N'Raw Data Tồn kho cuối ca',
       STAGE_GROUP = N'SIL',
       JOB_TYPE    = N'DAY',
       JOB_ORDER   = 13,
       SRC_QUERY   = @SrcQuery,
       SRC_TABLE   = N'STG.PA_INVENTORY_END_SHIFT_FS',
       SRC_TYPE    = N'SYNAPSE',
       TGT_TABLE   = N'DWH.PA_INVENTORY_END_SHIFT_F',
       UPDATED_AT  = SYSDATETIME()
WHERE  JOB_ID = 113;

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 113, N'SIL_PA_InventoryEndShift', N'Raw Data Tồn kho cuối ca', N'SIL', N'DAY', 13, @SrcQuery, N'STG.PA_INVENTORY_END_SHIFT_FS', N'SYNAPSE', N'DWH.PA_INVENTORY_END_SHIFT_F',
       1, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 113);
GO

SELECT STAGE_GROUP, COUNT(*) AS SO_JOB
FROM   ADF.PA_JOB
WHERE  JOB_ID BETWEEN 1 AND 113
GROUP BY STAGE_GROUP;
GO
