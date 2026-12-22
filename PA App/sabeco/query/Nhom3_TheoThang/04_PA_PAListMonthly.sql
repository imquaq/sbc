/* Danh sách PA List (Chốt tháng) - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.PR_PA_PAList_ByBL).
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

/* Độ dài cột để rộng để không lỗi cắt chuỗi khi dữ liệu nguồn dài */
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
    /* Tháng đã chốt: lấy từ BL_PAList */
    INSERT INTO @Result
    SELECT
        Cycle          = @Cycle,                   -- [Cycle]
        ReportYear     = YEAR(@FromDate),          -- [Year]
        ReportMonth    = MONTH(@FromDate),         -- [Month]
        SalesRegion    = d.Descr,                  -- [Sales Region]
        SalesArea      = c.Descr,                  -- [Sales Area]
        Province       = ISNULL(STUFF((SELECT ', ' + Descr FROM dbo.SI_State WITH (NOLOCK)
                                       WHERE State IN (SELECT part FROM dbo.fr_SplitStringMAX(p.State, ','))
                                       FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 2, ''), ''),  -- [Province]
        District       = ISNULL(STUFF((SELECT ', ' + Name FROM dbo.SI_District WITH (NOLOCK)
                                       WHERE District IN (SELECT part FROM dbo.fr_SplitStringMAX(p.District, ','))
                                       FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 2, ''), ''),  -- [District]
        PASupCode      = p.PAS,                    -- [PA Sup Code]
        PASupName      = p.PASName,                -- [PA Sup Name]
        PALeaderCode   = p.PAL,                    -- [PA Leader Code]
        PALeaderName   = p.PALName,                -- [PA Leader Name]
        PAType         = b.[Desc],                 -- [PA Type]
        UserName       = p.UserName,               -- [PA Code]
        FirstName      = p.FirstName,              -- [PA Name]
        Status         = p.Status,                 -- [Status]
        PAAddress      = p.Address,                -- [PA Address]
        Tel            = CAST(p.Tel AS VARCHAR(20)),  -- [Tel]
        Email          = p.Email,                  -- [Email]
        CpnyName       = i.CpnyName,               -- [TC/Branch Name]
        CpnyAddress    = i.Address,                -- [TC/Branch Address]
        StartWork      = p.StartWork,              -- [Sign contract date]
        EndWork        = NULLIF(p.EndWork, '1900-01-01'),  -- [End Date]
        LastUpdate     = p.LastUpdate,             -- [Last Updated]
        Education      = p.Education,              -- [Education Level]
        Gender         = p.gender,                 -- [Gender]
        WorkExperience = p.WorkExperience,         -- [Year Of Experience In SABECO]
        ContractType   = CASE WHEN p.ContractType = 'D' THEN N'Xác Định Thời Hạn'
                              WHEN p.ContractType = 'U' THEN N'Không Xác Định Thời Hạn'
                              WHEN p.ContractType = 'P' THEN N'Tự Do'
                              WHEN p.ContractType = 'S' THEN N'Thời Vụ'
                              WHEN p.ContractType = 'I' THEN N'Hợp Đồng Thử Việc'
                              ELSE p.ContractType END,  -- [Contract Type]
        Grading        = p.Grading,                -- [Grading]
        JoinDate       = p.JoinDate,               -- [Start Date]
        BirthDay       = p.BirthDay,               -- [Birthday]
        Age            = p.Age,                    -- [Age]
        Image          = p.Image,                  -- [Image]
        NbrPAin        = p.NbrPAin,                -- [IN]
        NbrPAout       = p.NbrPAout,               -- [OUT]
        InactiveReason = p.InactiveReason,         -- [Inactive Reason]
        -- Cột kỹ thuật (ngoài spec)
        DataSource     = 'BL_PAList',              -- [Data Source]
        RegionCode     = p.Region,                 -- [Sales Region Code]
        Territory      = p.Territory,              -- [Sales Area Code]
        State          = p.State,                  -- [Province Code]
        DistrictCode   = p.District,               -- [District Code]
        CpnyID         = p.CpnyID                  -- [TC/Branch Code]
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
    /* Tháng chưa chốt: tính từ Users */
    INSERT INTO @Result
    SELECT
        Cycle          = @Cycle,                   -- [Cycle]
        ReportYear     = YEAR(@FromDate),          -- [Year]
        ReportMonth    = MONTH(@FromDate),         -- [Month]
        SalesRegion    = d.Descr,                  -- [Sales Region]
        SalesArea      = c.Descr,                  -- [Sales Area]
        Province       = ISNULL(STUFF((SELECT ', ' + Descr FROM dbo.SI_State WITH (NOLOCK)
                                       WHERE State IN (SELECT part FROM dbo.fr_SplitStringMAX(a.State, ','))
                                       FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 2, ''), ''),  -- [Province]
        District       = ISNULL(STUFF((SELECT ', ' + Name FROM dbo.SI_District WITH (NOLOCK)
                                       WHERE District IN (SELECT part FROM dbo.fr_SplitStringMAX(a.District, ','))
                                       FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 2, ''), ''),  -- [District]
        PASupCode      = CASE WHEN h.UserTypes = 'PAS' THEN h.UserName WHEN g.UserTypes = 'PAS' THEN g.UserName ELSE '' END,   -- [PA Sup Code]
        PASupName      = CASE WHEN h.UserTypes = 'PAS' THEN h.FirstName WHEN g.UserTypes = 'PAS' THEN g.FirstName ELSE '' END, -- [PA Sup Name]
        PALeaderCode   = CASE WHEN g.UserTypes = 'PAL' THEN g.UserName ELSE '' END,   -- [PA Leader Code]
        PALeaderName   = CASE WHEN g.UserTypes = 'PAL' THEN g.FirstName ELSE '' END,  -- [PA Leader Name]
        PAType         = b.[Desc],                 -- [PA Type]
        UserName       = a.UserName,               -- [PA Code]
        FirstName      = a.FirstName,              -- [PA Name]
        Status         = CASE WHEN a.EndWork <> '1900-01-01' AND a.EndWork < @ToDate THEN N'Ngưng hoạt động'
                              WHEN a.EndWork = '1900-01-01' OR a.EndWork >= @ToDate
                                   THEN CASE WHEN a.Status = 'IN' THEN N'Ngưng hoạt động' ELSE N'Đang hoạt động' END
                         END,                      -- [Status]
        PAAddress      = a.Address,                -- [PA Address]
        Tel            = CAST(a.Tel AS VARCHAR(20)),  -- [Tel]
        Email          = a.Email,                  -- [Email]
        CpnyName       = i.CpnyName,               -- [TC/Branch Name]
        CpnyAddress    = i.Address,                -- [TC/Branch Address]
        StartWork      = a.StartWork,              -- [Sign contract date]
        EndWork        = NULLIF(a.EndWork, '1900-01-01'),  -- [End Date]
        LastUpdate     = a.LUpd_Datetime,          -- [Last Updated]
        Education      = j.Descr,                  -- [Education Level]
        Gender         = CASE WHEN a.Sex = 'M' THEN 'Male' WHEN a.Sex = 'F' THEN 'Female' ELSE a.Sex END,  -- [Gender]
        WorkExperience = a.WorkExperience,         -- [Year Of Experience In SABECO]
        ContractType   = CASE WHEN a.ContractType = 'D' THEN N'Xác Định Thời Hạn'
                              WHEN a.ContractType = 'U' THEN N'Không Xác Định Thời Hạn'
                              WHEN a.ContractType = 'P' THEN N'Tự Do'
                              WHEN a.ContractType = 'S' THEN N'Thời Vụ'
                              WHEN a.ContractType = 'I' THEN N'Hợp Đồng Thử Việc'
                              ELSE a.ContractType END,  -- [Contract Type]
        Grading        = a.Grading,                -- [Grading]
        JoinDate       = a.JoinDate,               -- [Start Date]
        BirthDay       = a.BirthDay,               -- [Birthday]
        Age            = YEAR(GETDATE()) - YEAR(a.BirthDay),  -- [Age]
        Image          = CASE WHEN a.Images <> '' THEN k.TextVal + a.Images + '?' + st.Value ELSE '' END,  -- [Image]
        NbrPAin        = CASE WHEN a.JoinDate BETWEEN @FromDate AND @ToDate THEN 1 ELSE 0 END,  -- [IN]
        NbrPAout       = CASE WHEN a.EndWork BETWEEN @FromDate AND @ToDate THEN 1 ELSE 0 END,   -- [OUT]
        InactiveReason = CASE WHEN a.InactiveReason = 'M' THEN N'Nghỉ thai sản'
                              WHEN a.InactiveReason = 'S' THEN N'Bệnh'
                              WHEN a.InactiveReason = 'O' THEN N'Lý Do Khác'
                              WHEN a.InactiveReason = 'Q' THEN N'Nghỉ Việc'
                              ELSE a.InactiveReason END,  -- [Inactive Reason]
        -- Cột kỹ thuật (ngoài spec)
        DataSource     = 'Users',                  -- [Data Source]
        RegionCode     = d.Code,                   -- [Sales Region Code]
        Territory      = c.Territory,              -- [Sales Area Code]
        State          = a.State,                  -- [Province Code]
        DistrictCode   = a.District,               -- [District Code]
        CpnyID         = a.CpnyID                  -- [TC/Branch Code]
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
