/* Danh sách PA List (Hiện tại) - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.PR_PA_PAList).
   Token: không có. Giá trị cố định: @IncludeInactive = 1 (lấy tất cả PA, kể cả đã nghỉ),
   @ScopeUser = 'admin'. */
SET NOCOUNT ON;

DECLARE @IncludeInactive BIT = 1;
DECLARE @ScopeUser VARCHAR(50) = 'admin';

DECLARE @ToDate   DATE = CAST(GETDATE() AS DATE);
DECLARE @FromDate DATE = DATEFROMPARTS(YEAR(@ToDate), MONTH(@ToDate), 1);

DECLARE @PA TABLE (userid VARCHAR(100), patype VARCHAR(MAX));
INSERT INTO @PA (userid, patype)
EXEC dbo.PR_PAmanage @Username = @ScopeUser;

SELECT
    SnapshotDate   = @ToDate,                  -- [Snapshot Date]
    SalesRegion    = d.Descr,                  -- [Sales Region]
    SalesArea      = c.Descr,                  -- [Sales Area]
    Province       = ISNULL(STUFF((SELECT ', ' + Name FROM dbo.SI_District WITH (NOLOCK)
                                   WHERE District IN (SELECT part FROM dbo.fr_SplitStringMAX(a.State, ','))
                                   FOR XML PATH(''), TYPE).value('.', 'NVARCHAR(MAX)'), 1, 2, ''), ''),  -- [Province]
    District       = ISNULL(STUFF((SELECT ', ' + Name FROM dbo.SI_Ward WITH (NOLOCK)
                                   WHERE Ward IN (SELECT part FROM dbo.fr_SplitStringMAX(a.District, ','))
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
  AND (@IncludeInactive = 1
       OR (a.JoinDate <= @ToDate
           AND (CASE WHEN a.EndWork < @FromDate AND a.EndWork <> '1900-01-01' THEN 1 ELSE 0 END) = 0));
