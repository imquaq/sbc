/* Báo cáo Field Check - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.pr_OM_FieldCheckReport).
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

DECLARE @date DATE = @StartDate;

/* Kết quả trả về ADF. Độ dài cột để rộng để không lỗi cắt chuỗi khi dữ liệu nguồn dài */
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

/* Cấp quản lý PA -> PAL -> PAS tại ngày đầu kỳ (giữ nguyên store gốc) */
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
    Cycle          = @Cycle,                  -- [Cycle]
    CycleNbr       = @CycleNbr,               -- [Cycle Nbr]
    RegionCode     = f.RegionCode,            -- [Mã Miền]
    RegionName     = f.RegionName,            -- [Tên Miền]
    AreaCode       = f.AreaCode,              -- [Mã Vùng]
    AreaName       = f.AreaName,              -- [Tên Vùng]
    ProvinceCode   = f.ProvinceCode,          -- [Mã Tỉnh]
    Province       = f.Province,              -- [Tỉnh/TP]
    DistrictCode   = f.DistrictCode,          -- [Mã Quận/Huyện]
    District       = f.District,              -- [Quận/Huyện]
    PACode         = f.PACode,                -- [Mã PA]
    PAName         = f.PAName,                -- [Tên PA]
    PAType         = f.PAType,                -- [Loại PA]
    PALCode        = f.PALCode,               -- [Mã PAL]
    PALName        = f.PALName,               -- [Tên PAL]
    PASCode        = f.PASCode,               -- [Mã PAS]
    PASName        = f.PASName,               -- [Tên PAS]
    VisitDate      = CAST(f.VisitDate AS DATE),  -- [Ngày Viếng Thăm]
    CheckinTime    = CAST(NULL AS TIME(0)),   -- [Check-in]
    CheckoutTime   = CAST(NULL AS TIME(0)),   -- [Check-out]
    CustID         = f.CustID,                -- [Mã Điểm Bán]
    CustName       = f.CustName,              -- [Tên Điểm Bán]
    Address        = f.[Address],             -- [Địa chỉ]
    ExecutorCode   = f.ExecutorCode,          -- [Mã Người Thực Hiện]
    Executor       = f.Executor,              -- [Người Thực Hiện]
    ScoringResults = f.ScoringResults,        -- [Kết Quả Chấm Điểm]
    ActAch1        = f.ActAch1,               -- [% Thực đạt]
    Status         = CASE WHEN f.[Status] = 'C' THEN N'Xác nhận'
                          WHEN f.[Status] = 'H' THEN N'Chưa xác nhận'
                          WHEN f.[Status] = 'V' THEN N'Từ chối' END,  -- [Trạng Thái]
    -- Phần tiêu chí (dạng dọc)
    FieldCheckID   = f.FieldCheckID,          -- [Mã Phiếu Field Check]
    CheckID        = f.CheckID,               -- [Mã Lượt Chấm]
    GeneralID      = f.GeneralID,             -- [Mã Nhóm Tiêu Chí]
    General        = CONCAT(dbo.ConvertToRoman(f.GeneralID), '. ', f.General),  -- [Nhóm Tiêu Chí]
    CriteriaID     = f.CriteriaID,            -- [Mã Tiêu Chí]
    Criteria       = f.Criteria,              -- [Tiêu Chí]
    Response       = STRING_AGG(CAST(f.Response AS NVARCHAR(MAX)), N' - ')  -- [Kết Quả Tiêu Chí]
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
