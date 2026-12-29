/* Raw data Check-in / Check-out PA - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.PR_RawdataPACheckinAndCheckout).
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

/* Kết quả trả về ADF. Độ dài cột để rộng để không lỗi cắt chuỗi khi dữ liệu nguồn dài */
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
WHERE a.statusCode = 'A' AND a.Type <> '' AND a.LeaveType <> ''
  AND a.FromDate <= @ToDate AND a.ToDate >= @FromDate;

CREATE TABLE #PA (userid VARCHAR(100), patype VARCHAR(MAX));
INSERT INTO #PA (userid, patype)
EXEC dbo.PR_PAmanage_His @Username = @ScopeUser, @sday = @FromDate, @eday = @ToDate;

/* Tuyến làm việc của PA: tuyến hiện tại + tuyến cũ + lượt viếng thăm HOA */
SELECT *
INTO #tmp_SalesRouteDetPG
FROM (
    SELECT a.BranchID, a.CustID, a.SlsPerID, a.LineRef, a.VisitDate, a.ShiftID
    FROM dbo.OM_SalesRouteDetPG a WITH (NOLOCK)
    INNER JOIN dbo.OM_SalesRouteMasterPG b WITH (NOLOCK)
            ON a.SlsPerID = b.SlsPerID AND a.CustID = b.CustID AND a.SalesRouteID = b.SalesRouteID
           AND a.VisitDate BETWEEN b.StartDate AND b.EndDate
           AND a.SlsFreq = b.SlsFreq AND a.SlsFreqType = b.SlsFreqType AND a.WeekOfVisit = b.WeekOfVisit
           AND CASE WHEN a.DayOfWeek = 'Mon' THEN CHARINDEX(a.ShiftID, b.ShiftMon)
                    WHEN a.DayOfWeek = 'Tue' THEN CHARINDEX(a.ShiftID, b.ShiftTue)
                    WHEN a.DayOfWeek = 'Wed' THEN CHARINDEX(a.ShiftID, b.ShiftWed)
                    WHEN a.DayOfWeek = 'Thu' THEN CHARINDEX(a.ShiftID, b.ShiftThu)
                    WHEN a.DayOfWeek = 'Fri' THEN CHARINDEX(a.ShiftID, b.ShiftFri)
                    WHEN a.DayOfWeek = 'Sat' THEN CHARINDEX(a.ShiftID, b.ShiftSat)
                    WHEN a.DayOfWeek = 'Sun' THEN CHARINDEX(a.ShiftID, b.ShiftSun)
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
           AND CASE WHEN a.DayOfWeek = 'Mon' THEN CHARINDEX(a.ShiftID, b.ShiftMon)
                    WHEN a.DayOfWeek = 'Tue' THEN CHARINDEX(a.ShiftID, b.ShiftTue)
                    WHEN a.DayOfWeek = 'Wed' THEN CHARINDEX(a.ShiftID, b.ShiftWed)
                    WHEN a.DayOfWeek = 'Thu' THEN CHARINDEX(a.ShiftID, b.ShiftThu)
                    WHEN a.DayOfWeek = 'Fri' THEN CHARINDEX(a.ShiftID, b.ShiftFri)
                    WHEN a.DayOfWeek = 'Sat' THEN CHARINDEX(a.ShiftID, b.ShiftSat)
                    WHEN a.DayOfWeek = 'Sun' THEN CHARINDEX(a.ShiftID, b.ShiftSun)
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
    WHERE a.VisitDate BETWEEN @FromDate AND @ToDate AND u.PATypeCode LIKE '%HOA%'

    UNION

    SELECT a.BranchID, a.CustID, a.SlsPerID, LineRef = NULL, a.VisitDate, a.ShiftID
    FROM dbo.PPC_PGVisit_Old a WITH (NOLOCK)
    INNER JOIN #PA z ON a.SlsPerID = z.userid
    INNER JOIN dbo.vs_PA u ON u.PACode = a.SlsPerID
    INNER JOIN dbo.AR_Customer cu WITH (NOLOCK) ON cu.CustId = a.CustID
    WHERE a.VisitDate BETWEEN @FromDate AND @ToDate AND u.PATypeCode LIKE '%HOA%'
) tmp;
CREATE INDEX ix_tmp_SalesRouteDetPG ON #tmp_SalesRouteDetPG (BranchID, CustID, SlsPerID, VisitDate, ShiftID);

/* Lượt check-in / check-out thực tế */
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

/* Cấp quản lý PA -> PAL -> PAS tại ngày làm việc */
SELECT DISTINCT
    BranchID  = a.BranchID,
    VisitDate = a.VisitDate,
    SlsPerID  = a.SlsPerID,
    a.CustID,
    PAName  = pau.FirstName,
    PAType  = rpa.[Desc],
    PALCode = CASE WHEN a.VisitDate <= palu.EndWork OR palu.EndWork = '1900-01-01'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.UserTypes = 'PAS' THEN 'Vacancy' ELSE palu.UserName END)
                   ELSE 'Vacancy' END,
    PALName = CASE WHEN a.VisitDate <= palu.EndWork OR palu.EndWork = '1900-01-01'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN '' WHEN pal.UserTypes = 'PAS' THEN 'Vacancy' ELSE palu.FirstName END)
                   ELSE 'Vacancy' END,
    PASCode = CASE WHEN a.VisitDate <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pal.UserTypes = 'PAS'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.UserName WHEN pal.UserTypes = 'PAS' THEN palu.UserName ELSE pasu.UserName END)
                   ELSE 'Vacancy' END,
    PASName = CASE WHEN a.VisitDate <= pasu.EndWork OR pasu.EndWork = '1900-01-01' OR pal.UserTypes = 'PAS'
                   THEN (CASE WHEN pau.UserTypes = 'PAL' THEN palu.FirstName WHEN pal.UserTypes = 'PAS' THEN palu.FirstName ELSE pasu.FirstName END)
                   ELSE 'Vacancy' END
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
WHERE ((b.BranchID IS NOT NULL AND c.BranchID IS NOT NULL) OR pau.UserTypes LIKE '%HOA%');
CREATE INDEX ix_PAControl ON #PAControl (BranchID, CustID, SlsPerID, VisitDate);

INSERT INTO @Result
SELECT
    BranchCode,
    BranchName,
    SalesRegion,
    SalesArea,
    Province = (SELECT STRING_AGG(vv.Name, ',') FROM dbo.SI_District vv WITH (NOLOCK)
                WHERE vv.District IN (SELECT part FROM dbo.fr_SplitStringMAX(A.ProvinceCodes, ','))),  -- [Tỉnh/TP]
    Ward     = (SELECT STRING_AGG(vv.Name, ',') FROM dbo.SI_Ward vv WITH (NOLOCK)
                WHERE vv.Ward IN (SELECT part FROM dbo.fr_SplitStringMAX(A.WardCodes, ','))),          -- [Phường/Xã]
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
        BranchCode        = cu.BranchID,         -- [Branch Code]
        BranchName        = cp.CpnyName,         -- [Branch Name]
        SalesRegion       = zz.Descr,            -- [Sales Region]
        SalesArea         = tr.Descr,            -- [Sales Area]
        ProvinceCodes     = cu.District,
        WardCodes         = cu.Ward,
        Outlet            = a.CustID,            -- [Outlet]
        OutletName        = cu.CustName,         -- [Outlet Name]
        PACode            = a.SlsPerID,          -- [PA Code]
        PAName            = z.PAName,            -- [PA Name]
        PAType            = z.PAType,            -- [PA Type]
        PALCode           = z.PALCode,           -- [PAL Code]
        PALName           = z.PALName,           -- [PAL Name]
        PASCode           = z.PASCode,           -- [PAS Code]
        PASName           = z.PASName,           -- [PAS Name]
        WorkingDay        = CAST(a.VisitDate AS DATE),  -- [Working Day]
        WorkingShiftCode  = a.ShiftID,           -- [Working Shift Code]
        StartTime         = CAST(s.FromHour AS TIME(0)),  -- [Start Time]
        EndTime           = CAST(s.ToHour AS TIME(0)),    -- [End Time]
        PAAbsent          = ISNULL(lt.Descr, ''),  -- [PA Absent]
        OutletOperation   = CASE WHEN v.Status = 'CL' THEN 'Closed' ELSE 'Open' END,  -- [Outlet Operation]
        CheckinTime       = CASE WHEN v.Status = 'CL' THEN CAST(v.LUpd_Datetime AS TIME(0)) ELSE CAST(v.Checkin AS TIME(0)) END,  -- [Checkin Time]
        CheckoutTime      = CASE WHEN v.Status = 'CL' THEN NULL ELSE CAST(v.Checkout AS TIME(0)) END,  -- [Checkout Time]
        TotalWorkingHours = CASE WHEN v.Status = 'CL' THEN 0
                                 ELSE ROUND(CAST(DATEDIFF(MINUTE, v.Checkin, v.Checkout) AS FLOAT) / 60, 2) END,  -- [Total Woking Time(hour)]
        CheckinLatitude   = TRY_CAST(v.CheckinLat AS DECIMAL(11, 7)),  -- [Checkin Latitude]
        CheckinLongitude  = TRY_CAST(v.CheckinLng AS DECIMAL(11, 7)),  -- [Checkin Longitude]
        CheckoutLatitude  = CASE WHEN v.Status = 'CL' THEN NULL ELSE TRY_CAST(v.CheckoutLat AS DECIMAL(11, 7)) END,  -- [Checkout Latitude]
        CheckoutLongitude = CASE WHEN v.Status = 'CL' THEN NULL ELSE TRY_CAST(v.CheckoutLng AS DECIMAL(11, 7)) END,  -- [Checkout Longitude]
        CheckinNote       = v.CheckinNote,       -- [Ghi Chú Checkin]
        CheckoutNote      = v.CheckoutNote,      -- [Ghi Chú Checkout]
        IsEvent           = CASE WHEN cu.isEvent = '1' THEN N'Có' ELSE N'' END,  -- [isEvent]
        EventCode         = IIF(ISNULL(cu.EventType, '') = '', 'G', cu.EventType),  -- [EventCode]
        EventType         = CASE WHEN cu.EventType = 'G' THEN N'Điểm bán GT'
                                 WHEN cu.EventType = 'M' THEN N'Hội Họp'
                                 WHEN cu.EventType = 'E' THEN N'Sự kiện'
                                 ELSE N'Điểm bán GT' END  -- [Loại KH]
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
                       AND (ld.Type = 'D' OR (ld.Type <> 'D' AND a.ShiftID = ld.ShiftID))
    LEFT JOIN dbo.PPC_LeaveType lt WITH (NOLOCK) ON ld.LeaveType = lt.Code
) A;

DROP TABLE #PA;
DROP TABLE #leave;
DROP TABLE #PAControl;
DROP TABLE #tmp_PGVisit;
DROP TABLE #tmp_SalesRouteDetPG;

SELECT * FROM @Result;
