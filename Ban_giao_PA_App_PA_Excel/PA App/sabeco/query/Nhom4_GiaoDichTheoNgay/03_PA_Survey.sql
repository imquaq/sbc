/* Báo cáo khảo sát PA - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.pr_ResultSurveyPG).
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

CREATE TABLE #PA (userid VARCHAR(100), patype VARCHAR(MAX), Manager VARCHAR(30), Fromtime DATE, Totime DATE);

/* Độ dài cột để rộng để không lỗi cắt chuỗi khi dữ liệu nguồn dài */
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

    /* Xác định Manager theo tháng (giữ nguyên store gốc) */
    IF @F < '20230801'
    BEGIN
        UPDATE o SET o.Manager = pa.Manager, o.Fromtime = pa.fromtime, o.Totime = pa.totime, o.patype = pa.UserTypes
        FROM #PA o
        LEFT JOIN dbo.vs_Users_His_ByTime pa WITH (NOLOCK) ON pa.UserName = o.userid
             AND (@F BETWEEN pa.fromtime AND pa.totime OR @T BETWEEN pa.fromtime AND pa.totime
                  OR pa.fromtime BETWEEN @F AND @T OR pa.totime BETWEEN @F AND @T)
        WHERE CAST(pa.fromtime AS DATE) <> CAST(pa.totime AS DATE);
    END
    ELSE IF FORMAT(@F, 'yyyyMM') = FORMAT(GETDATE(), 'yyyyMM')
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
        SalesAreaCode = f.Territory,              -- [Sales Area Code]
        SalesAreaName = e.Descr,                  -- [Sales Area Name]
        BranchCode    = a.BranchID,               -- [Branch Code]
        BranchName    = g.CpnyName,               -- [Branch Name]
        ProvinceCode  = LEFT(f.State, 10),        -- [Province Code]
        ProvinceName  = h.Descr,                  -- [Province Name]
        DistrictCode  = LEFT(f.District, 10),     -- [District Code]
        DistrictName  = i.Name,                   -- [District Name]
        PACode        = a.SlsperID,               -- [PA Code]
        PAName        = f.FirstName,              -- [PA Name]
        PAType        = rpa.[Desc],               -- [PA Type]
        PALCode       = palu.UserName,            -- [PAL Code]
        PALName       = palu.FirstName,           -- [PAL Name]
        PASCode       = pasu.UserName,            -- [PAS Code]
        PASName       = pasu.FirstName,           -- [PA SName]
        CustId        = cu.CustId,                -- [Mã Điểm Bán]
        CustName      = cu.CustName,              -- [Tên Điểm Bán]
        ConsumerName  = cs.ConsumerName,          -- [Tên NTD]
        Phone         = cs.Phone,                 -- [Số Điện Thoại]
        ContactName   = cs.ContactName,           -- [Người Liên Hệ]
        Email         = cs.Email,                 -- [Thư Điện Tử]
        Territory     = ct.Descr,                 -- [Vùng Bán Hàng]
        Addr          = cs.Addr,                  -- [Địa Chỉ]
        Note          = cs.Note,                  -- [Ghi Chú]
        SurveyDate    = CAST(a.SurveyDate AS DATE),   -- [Survey Date]
        SurveyTime    = CAST(a.SurveyDate AS TIME(0)),  -- [SurveyTime]
        SurveyCode    = a.ListID,                 -- [Survey Code]
        SurveyName    = b.Descr,                  -- [Survey Name]
        NoQuestions   = CAST(a.NumberQuestions AS INT),  -- [Question No]
        Question      = c.Question,               -- [Question]
        Answers       = a.Answers                 -- [Answer]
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
