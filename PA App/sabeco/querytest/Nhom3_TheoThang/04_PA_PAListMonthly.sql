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
DECLARE @FromDate DATE = CONVERT(DATE, @Cycle + '01', 112);
DECLARE @ToDate   DATE = EOMONTH(@FromDate);
IF @FromDate > CAST(GETDATE() AS DATE)
BEGIN
    RAISERROR(N'@Cycle không được ở tương lai.', 16, 1);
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
        Province       = ISNULL(STUFF((SELECT ', ' + Descr FROM dbo.SI_State WITH (NOLOCK)
                                       WHERE State IN (SELECT part FROM dbo.fr_SplitStringMAX(p.State, ','))
                                       FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 2, ''), ''),
        District       = ISNULL(STUFF((SELECT ', ' + Name FROM dbo.SI_District WITH (NOLOCK)
                                       WHERE District IN (SELECT part FROM dbo.fr_SplitStringMAX(p.District, ','))
                                       FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 2, ''), ''),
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
        EndWork        = NULLIF(p.EndWork, '1900-01-01'),
        LastUpdate     = p.LastUpdate,
        Education      = p.Education,
        Gender         = p.gender,
        WorkExperience = p.WorkExperience,
        ContractType   = CASE WHEN p.ContractType = 'D' THEN N'Xác Định Thời Hạn'
                              WHEN p.ContractType = 'U' THEN N'Không Xác Định Thời Hạn'
                              WHEN p.ContractType = 'P' THEN N'Tự Do'
                              WHEN p.ContractType = 'S' THEN N'Thời Vụ'
                              WHEN p.ContractType = 'I' THEN N'Hợp Đồng Thử Việc'
                              ELSE p.ContractType END,
        Grading        = p.Grading,
        JoinDate       = p.JoinDate,
        BirthDay       = p.BirthDay,
        Age            = p.Age,
        Image          = p.Image,
        NbrPAin        = p.NbrPAin,
        NbrPAout       = p.NbrPAout,
        InactiveReason = p.InactiveReason,
        DataSource     = 'BL_PAList',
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
        Province       = ISNULL(STUFF((SELECT ', ' + Descr FROM dbo.SI_State WITH (NOLOCK)
                                       WHERE State IN (SELECT part FROM dbo.fr_SplitStringMAX(a.State, ','))
                                       FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 2, ''), ''),
        District       = ISNULL(STUFF((SELECT ', ' + Name FROM dbo.SI_District WITH (NOLOCK)
                                       WHERE District IN (SELECT part FROM dbo.fr_SplitStringMAX(a.District, ','))
                                       FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 2, ''), ''),
        PASupCode      = CASE WHEN h.UserTypes = 'PAS' THEN h.UserName WHEN g.UserTypes = 'PAS' THEN g.UserName ELSE '' END,
        PASupName      = CASE WHEN h.UserTypes = 'PAS' THEN h.FirstName WHEN g.UserTypes = 'PAS' THEN g.FirstName ELSE '' END,
        PALeaderCode   = CASE WHEN g.UserTypes = 'PAL' THEN g.UserName ELSE '' END,
        PALeaderName   = CASE WHEN g.UserTypes = 'PAL' THEN g.FirstName ELSE '' END,
        PAType         = b.[Desc],
        UserName       = a.UserName,
        FirstName      = a.FirstName,
        Status         = CASE WHEN a.EndWork <> '1900-01-01' AND a.EndWork < @ToDate THEN N'Ngưng hoạt động'
                              WHEN a.EndWork = '1900-01-01' OR a.EndWork >= @ToDate
                                   THEN CASE WHEN a.Status = 'IN' THEN N'Ngưng hoạt động' ELSE N'Đang hoạt động' END
                         END,
        PAAddress      = a.Address,
        Tel            = CAST(a.Tel AS VARCHAR(20)),
        Email          = a.Email,
        CpnyName       = i.CpnyName,
        CpnyAddress    = i.Address,
        StartWork      = a.StartWork,
        EndWork        = NULLIF(a.EndWork, '1900-01-01'),
        LastUpdate     = a.LUpd_Datetime,
        Education      = j.Descr,
        Gender         = CASE WHEN a.Sex = 'M' THEN 'Male' WHEN a.Sex = 'F' THEN 'Female' ELSE a.Sex END,
        WorkExperience = a.WorkExperience,
        ContractType   = CASE WHEN a.ContractType = 'D' THEN N'Xác Định Thời Hạn'
                              WHEN a.ContractType = 'U' THEN N'Không Xác Định Thời Hạn'
                              WHEN a.ContractType = 'P' THEN N'Tự Do'
                              WHEN a.ContractType = 'S' THEN N'Thời Vụ'
                              WHEN a.ContractType = 'I' THEN N'Hợp Đồng Thử Việc'
                              ELSE a.ContractType END,
        Grading        = a.Grading,
        JoinDate       = a.JoinDate,
        BirthDay       = a.BirthDay,
        Age            = YEAR(GETDATE()) - YEAR(a.BirthDay),
        Image          = CASE WHEN a.Images <> '' THEN k.TextVal + a.Images + '?' + st.Value ELSE '' END,
        NbrPAin        = CASE WHEN a.JoinDate BETWEEN @FromDate AND @ToDate THEN 1 ELSE 0 END,
        NbrPAout       = CASE WHEN a.EndWork BETWEEN @FromDate AND @ToDate THEN 1 ELSE 0 END,
        InactiveReason = CASE WHEN a.InactiveReason = 'M' THEN N'Nghỉ thai sản'
                              WHEN a.InactiveReason = 'S' THEN N'Bệnh'
                              WHEN a.InactiveReason = 'O' THEN N'Lý Do Khác'
                              WHEN a.InactiveReason = 'Q' THEN N'Nghỉ Việc'
                              ELSE a.InactiveReason END,
        DataSource     = 'Users',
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
    LEFT JOIN dbo.SYS_Configurations k WITH (NOLOCK) ON k.Code = 'ImagePublic'
    LEFT JOIN dbo.PPC_Setting st WITH (NOLOCK) ON st.[Key] = 'TokenAzureBlob'
    WHERE b.IsMobile = 1
      AND a.JoinDate <= @ToDate
      AND (CASE WHEN a.EndWork < @FromDate AND a.EndWork <> '1900-01-01' THEN 1 ELSE 0 END) = 0
      AND a.UserName NOT LIKE N'%test%';
END
SELECT * FROM @Result;
