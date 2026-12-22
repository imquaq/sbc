DECLARE @ColCnt INT;
SET @ColCnt = (SELECT COUNT(*) FROM sys.columns
               WHERE object_id = OBJECT_ID(N'ADF.PA_RUN_REQUEST') AND name IN (N'JOB_NAME', N'STAGE_GROUP', N'JOB_TYPE'));
IF @ColCnt = 0
    ALTER TABLE ADF.PA_RUN_REQUEST ADD
        JOB_NAME    NVARCHAR(100) NULL,
        STAGE_GROUP NVARCHAR(10)  NULL,
        JOB_TYPE    NVARCHAR(20)  NULL;
GO
UPDATE ADF.PA_RUN_REQUEST
SET    JOB_NAME    = j.JOB_NAME,
       STAGE_GROUP = j.STAGE_GROUP,
       JOB_TYPE    = j.JOB_TYPE
FROM   ADF.PA_JOB AS j
WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
  AND  ADF.PA_RUN_REQUEST.JOB_NAME IS NULL;
GO
IF OBJECT_ID(N'ADF.PA_PREPARE_RUN_REQUEST', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_PREPARE_RUN_REQUEST;
GO
CREATE PROC ADF.PA_PREPARE_RUN_REQUEST @RunId [NVARCHAR](100), @PipelineName [NVARCHAR](100),
                                       @TriggerName [NVARCHAR](100), @TriggerType [NVARCHAR](50),
                                       @RequestedBy [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Today          DATE;
    DECLARE @Now            DATETIME2(0);
    DECLARE @DayKey         NVARCHAR(10);
    DECLARE @IsLastDay      BIT;
    DECLARE @ExpiredCnt     INT;
    DECLARE @StuckCnt       INT;
    DECLARE @CreatedCnt     INT;
    SET @Today         = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);
    SET @Now           = SYSDATETIME();
    SET @DayKey        = N'%,' + CAST(DAY(@Today) AS NVARCHAR(2)) + N',%';
    SET @IsLastDay     = CASE WHEN @Today = EOMONTH(@Today) THEN 1 ELSE 0 END;
    IF ISNULL(@RunId, N'') = N''
        THROW 50012, N'@RunId không được rỗng (truyền @pipeline().RunId).', 1;
    INSERT INTO ADF.PA_LOG
          (RUN_ID, LOG_SOURCE, SOURCE_NAME, JOB_ID, LOG_TYPE, STEP_NAME,
           ROW_CNT, DUP_KEY_CNT, DUP_ROW_CNT, ERROR_CODE, MESSAGE, LOGGED_AT)
    SELECT RUN_ID, N'PIPELINE', PIPELINE_NAME, NULL, N'ERROR', N'Dọn lần chạy treo',
           NULL, NULL, NULL, NULL, N'Lỗi: RUNNING quá 30 phút, lần chạy bị dừng giữa chừng - xem RUN_ID trên ADF Monitor', @Now
    FROM   ADF.PA_PIPELINE_RUN
    WHERE  STATUS = N'RUNNING'
      AND  RUN_ID <> @RunId
      AND  STARTED_AT < DATEADD(MINUTE, -30, @Now);
    UPDATE ADF.PA_PIPELINE_RUN
    SET    STATUS        = N'FAILED',
           FINISHED_AT   = @Now,
           MESSAGE       = N'Lỗi: RUNNING quá 30 phút, lần chạy bị dừng giữa chừng - xem RUN_ID trên ADF Monitor',
           UPDATED_AT    = @Now
    WHERE  STATUS = N'RUNNING'
      AND  RUN_ID <> @RunId
      AND  STARTED_AT < DATEADD(MINUTE, -30, @Now);
    INSERT INTO ADF.PA_PIPELINE_RUN
          (RUN_ID, PIPELINE_NAME, TRIGGER_NAME, TRIGGER_TYPE, RUN_DATE, STATUS, STARTED_AT, FINISHED_AT,
           REQ_CREATED_CNT, REQ_EXPIRED_CNT, REQ_STUCK_CNT,
           SDE_PICKED_CNT, SDE_DONE_CNT, SDE_FAILED_CNT, SIL_PICKED_CNT, SIL_DONE_CNT, SIL_FAILED_CNT,
           MESSAGE, UPDATED_AT)
    SELECT @RunId, ISNULL(NULLIF(@PipelineName, N''), N'PA MASTER PIPELINE'), NULLIF(@TriggerName, N''), NULLIF(@TriggerType, N''),
           @Today, N'RUNNING', @Now, NULL,
           0, 0, 0,
           NULL, NULL, NULL, NULL, NULL, NULL,
           N'Đang chạy', @Now
    WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_PIPELINE_RUN WHERE RUN_ID = @RunId);
    SET @ExpiredCnt = (SELECT COUNT(*) FROM ADF.PA_RUN_REQUEST
                       WHERE STATUS = N'PENDING' AND RUN_DATE < @Today);
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'EXPIRED',
           FINISHED_AT   = @Now,
           MESSAGE       = N'Hết hạn: hết ngày run, chưa được chạy',
           UPDATED_AT    = @Now
    WHERE  STATUS = N'PENDING'
      AND  RUN_DATE < @Today;
    SET @StuckCnt = (SELECT COUNT(*) FROM ADF.PA_RUN_REQUEST
                     WHERE STATUS = N'RUNNING' AND STARTED_AT < DATEADD(MINUTE, -30, @Now));
    INSERT INTO ADF.PA_LOG
          (RUN_ID, LOG_SOURCE, SOURCE_NAME, JOB_ID, LOG_TYPE, STEP_NAME,
           ROW_CNT, DUP_KEY_CNT, DUP_ROW_CNT, ERROR_CODE, MESSAGE, LOGGED_AT)
    SELECT r.RUN_ID, N'JOB', j.JOB_NAME, r.JOB_ID, N'ERROR', N'Dọn yêu cầu treo',
           NULL, NULL, NULL, NULL, N'Lỗi: RUNNING quá 30 phút, lần chạy bị dừng giữa chừng - xem RUN_ID trên ADF Monitor', @Now
    FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
    WHERE  r.JOB_ID = j.JOB_ID
      AND  r.STATUS = N'RUNNING'
      AND  r.STARTED_AT < DATEADD(MINUTE, -30, @Now);
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'FAILED',
           FINISHED_AT   = @Now,
           MESSAGE       = N'Lỗi: RUNNING quá 30 phút, lần chạy bị dừng giữa chừng - xem RUN_ID trên ADF Monitor',
           UPDATED_AT    = @Now
    WHERE  STATUS = N'RUNNING'
      AND  STARTED_AT < DATEADD(MINUTE, -30, @Now);
    IF OBJECT_ID(N'tempdb..#Job') IS NOT NULL DROP TABLE #Job;
    CREATE TABLE #Job
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT j.JOB_ID, j.MAX_RUNS_PER_DAY,
           CASE WHEN j.JOB_TYPE = N'DAY'
                THEN DATEADD(DAY, -ISNULL(j.DAYS_BACK, 0),
                             DATEADD(MONTH, -ISNULL(j.MONTHS_BACK, 0), @Today)) END AS FROM_DATE,
           CASE WHEN j.JOB_TYPE = N'DAY'
                THEN DATEADD(DAY,  ISNULL(j.DAYS_FORWARD, 0),
                             DATEADD(MONTH, -ISNULL(j.MONTHS_BACK, 0), @Today)) END AS TO_DATE,
           CASE WHEN j.JOB_TYPE = N'MONTH'
                THEN CONVERT(CHAR(6), DATEADD(MONTH, -ISNULL(j.MONTHS_BACK, 0), @Today), 112) END AS CYCLE
    FROM   ADF.PA_JOB AS j
    WHERE  j.IS_ACTIVE_FLG = 1
      AND (   j.RUN_DAYS_OF_MONTH IS NULL
           OR N',' + REPLACE(j.RUN_DAYS_OF_MONTH, N' ', N'') + N',' LIKE @DayKey
           OR (@IsLastDay = 1 AND N',' + UPPER(REPLACE(j.RUN_DAYS_OF_MONTH, N' ', N'')) + N',' LIKE N'%,L,%'));
    IF OBJECT_ID(N'tempdb..#Stat') IS NOT NULL DROP TABLE #Stat;
    CREATE TABLE #Stat
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT r.JOB_ID,
           SUM(CASE WHEN r.REQUEST_TYPE = N'SCHEDULE' THEN 1 ELSE 0 END)                  AS SCHED_CNT,
           SUM(CASE WHEN r.STATUS IN (N'PENDING', N'RUNNING') THEN 1 ELSE 0 END)          AS OPEN_CNT
    FROM   ADF.PA_RUN_REQUEST AS r
    WHERE  r.RUN_DATE = @Today
      AND  r.REQUESTED_BY NOT LIKE N'PIPELINE:%'
    GROUP BY r.JOB_ID;
    IF OBJECT_ID(N'tempdb..#New') IS NOT NULL DROP TABLE #New;
    CREATE TABLE #New
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT k.JOB_ID, k.FROM_DATE, k.TO_DATE, k.CYCLE
    FROM   #Job AS k
    LEFT JOIN #Stat AS s
           ON s.JOB_ID = k.JOB_ID
    WHERE  ISNULL(@RequestedBy, N'') = N''
      AND  ISNULL(s.OPEN_CNT, 0) = 0
      AND  (ISNULL(k.MAX_RUNS_PER_DAY, 0) = 0 OR ISNULL(s.SCHED_CNT, 0) < k.MAX_RUNS_PER_DAY);
    INSERT INTO ADF.PA_RUN_REQUEST
          (RUN_DATE, JOB_ID, JOB_NAME, STAGE_GROUP, JOB_TYPE, REQUEST_TYPE, FROM_DATE, TO_DATE, CYCLE, STATUS, IS_ACTIVE_FLG,
           RUN_ID, STARTED_AT, FINISHED_AT, MESSAGE, REQUESTED_BY, REQUESTED_AT, UPDATED_AT)
    SELECT @Today, n.JOB_ID, j.JOB_NAME, j.STAGE_GROUP, j.JOB_TYPE, N'SCHEDULE', n.FROM_DATE, n.TO_DATE, n.CYCLE, N'PENDING', 1,
           NULL, NULL, NULL, N'Tạo theo lịch', N'SCHEDULE', @Now, @Now
    FROM   #New AS n, ADF.PA_JOB AS j
    WHERE  n.JOB_ID = j.JOB_ID;
    SET @CreatedCnt = (SELECT COUNT(*) FROM #New);
    DROP TABLE #New;
    DROP TABLE #Stat;
    DROP TABLE #Job;
    UPDATE ADF.PA_RUN_REQUEST
    SET    IS_ACTIVE_FLG = j.IS_ACTIVE_FLG,
           UPDATED_AT    = @Now
    FROM   ADF.PA_JOB AS j
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
      AND  ADF.PA_RUN_REQUEST.RUN_DATE = @Today
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING'
      AND  ADF.PA_RUN_REQUEST.IS_ACTIVE_FLG <> j.IS_ACTIVE_FLG;
    UPDATE ADF.PA_RUN_REQUEST
    SET    JOB_NAME    = j.JOB_NAME,
           STAGE_GROUP = j.STAGE_GROUP,
           JOB_TYPE    = j.JOB_TYPE
    FROM   ADF.PA_JOB AS j
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
      AND  ADF.PA_RUN_REQUEST.JOB_NAME IS NULL;
    UPDATE ADF.PA_PIPELINE_RUN
    SET    REQ_CREATED_CNT = ISNULL(REQ_CREATED_CNT, 0) + @CreatedCnt,
           REQ_EXPIRED_CNT = ISNULL(REQ_EXPIRED_CNT, 0) + @ExpiredCnt,
           REQ_STUCK_CNT   = ISNULL(REQ_STUCK_CNT, 0)   + @StuckCnt,
           UPDATED_AT      = @Now
    WHERE  RUN_ID = @RunId;
END
GO
IF OBJECT_ID(N'ADF.PA_CREATE_MANUAL_REQUEST', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_CREATE_MANUAL_REQUEST;
GO
CREATE PROC ADF.PA_CREATE_MANUAL_REQUEST @JobIds [NVARCHAR](4000), @FromDate [NVARCHAR](30), @ToDate [NVARCHAR](30),
                                         @RequestedBy [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Today     DATE;
    DECLARE @Now       DATETIME2(0);
    DECLARE @From      DATE;
    DECLARE @To        DATE;
    DECLARE @Month1    DATE;
    DECLARE @MonthCnt  INT;
    DECLARE @Rest      NVARCHAR(4000);
    DECLARE @Tok       NVARCHAR(4000);
    DECLARE @Id        INT;
    DECLARE @Ids       NVARCHAR(4000);
    DECLARE @BadIds    NVARCHAR(4000);
    DECLARE @OffIds    NVARCHAR(4000);
    DECLARE @OffKeys   NVARCHAR(4000);
    DECLARE @SdeOn     INT;
    DECLARE @SilCnt    INT;
    DECLARE @SilOn     INT;
    DECLARE @Cnt       INT;
    DECLARE @RangeJobs INT;
    DECLARE @OtherJobs INT;
    DECLARE @Err       NVARCHAR(2048);
    SET @Today    = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);
    SET @Now      = SYSDATETIME();
    SET @FromDate = NULLIF(LTRIM(RTRIM(@FromDate)), N'');
    SET @ToDate   = NULLIF(LTRIM(RTRIM(@ToDate)), N'');
    IF ISNULL(@RequestedBy, N'') NOT LIKE N'PIPELINE:_%'
        THROW 50021, N'@RequestedBy phải có dạng PIPELINE:<RunId của PA MANUAL PIPELINE>.', 1;
    SET @Rest   = ISNULL(@JobIds, N'') + N',';
    SET @Ids    = N',';
    SET @BadIds = N'';
    SET @OffIds = N'';
    SET @OffKeys = N'';
    WHILE CHARINDEX(N',', @Rest) > 0
    BEGIN
        SET @Tok  = LTRIM(RTRIM(LEFT(@Rest, CHARINDEX(N',', @Rest) - 1)));
        SET @Rest = SUBSTRING(@Rest, CHARINDEX(N',', @Rest) + 1, 4000);
        IF @Tok <> N''
        BEGIN
            SET @Id  = CASE WHEN @Tok NOT LIKE N'%[^0-9]%' THEN TRY_CONVERT(INT, @Tok) END;
            SET @Cnt = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id AND STAGE_GROUP = N'SDE');
            IF @Cnt <> 1
                SET @BadIds = @BadIds + N' ' + @Tok;
            ELSE
            BEGIN
                SET @SdeOn  = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id AND IS_ACTIVE_FLG = 1);
                SET @SilCnt = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id + 100 AND STAGE_GROUP = N'SIL');
                SET @SilOn  = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id + 100 AND STAGE_GROUP = N'SIL' AND IS_ACTIVE_FLG = 1);
                IF @SdeOn = 0 OR @SilOn = 0
                BEGIN
                    SET @OffIds = @OffIds
                                + CASE WHEN @OffIds = N'' THEN N'' ELSE N'; ' END
                                + N'job ' + CAST(@Id AS NVARCHAR(10)) + N': '
                                + CASE WHEN @SdeOn = 0 AND @SilOn = 0 AND @SilCnt = 1
                                       THEN N'SDE ' + CAST(@Id AS NVARCHAR(10)) + N' và SIL ' + CAST(@Id + 100 AS NVARCHAR(10)) + N' đang tắt'
                                       WHEN @SdeOn = 0 AND @SilCnt = 0
                                       THEN N'SDE ' + CAST(@Id AS NVARCHAR(10)) + N' đang tắt, chưa có SIL ' + CAST(@Id + 100 AS NVARCHAR(10))
                                       WHEN @SdeOn = 0
                                       THEN N'SDE ' + CAST(@Id AS NVARCHAR(10)) + N' đang tắt'
                                       WHEN @SilCnt = 0
                                       THEN N'chưa có SIL ' + CAST(@Id + 100 AS NVARCHAR(10)) + N' trong ADF.PA_JOB'
                                       ELSE N'SIL ' + CAST(@Id + 100 AS NVARCHAR(10)) + N' đang tắt' END;
                    IF @SdeOn = 0
                        SET @OffKeys = @OffKeys + CASE WHEN @OffKeys = N'' THEN N'' ELSE N', ' END + CAST(@Id AS NVARCHAR(10));
                    IF @SilOn = 0 AND @SilCnt = 1
                        SET @OffKeys = @OffKeys + CASE WHEN @OffKeys = N'' THEN N'' ELSE N', ' END + CAST(@Id + 100 AS NVARCHAR(10));
                END
                IF @Ids NOT LIKE N'%,' + CAST(@Id AS NVARCHAR(10)) + N',%'
                    SET @Ids = @Ids + CAST(@Id AS NVARCHAR(10)) + N',';
            END
        END
    END
    IF @BadIds <> N''
    BEGIN
        SET @Err = LEFT(N'job_id không đúng:' + @BadIds + N'. Nhập JOB_ID của job SDE có trong ADF.PA_JOB, nhiều job cách nhau dấu phẩy, vd 11 hoặc 10,11,12. Job SIL đi cặp tự chạy theo.', 2048);
        THROW 50022, @Err, 1;
    END
    IF @Ids = N','
        THROW 50022, N'Chưa nhập job_id: nhập JOB_ID của job SDE, nhiều job cách nhau dấu phẩy, vd 11 hoặc 10,11,12.', 1;
    IF @OffIds <> N''
    BEGIN
        SET @Err = LEFT(N'Không tạo yêu cầu vì có job đang tắt: ' + @OffIds + N'.'
                        + CASE WHEN @OffKeys <> N''
                               THEN N' Bật lại (bật cả SDE và SIL): UPDATE ADF.PA_JOB SET IS_ACTIVE_FLG = 1, UPDATED_AT = SYSDATETIME() WHERE JOB_ID IN (' + @OffKeys + N');'
                               ELSE N' Chạy lại script/01_ADF_PA_Job_Seed.sql để nạp đủ job.' END, 2048);
        THROW 50023, @Err, 1;
    END
    SET @RangeJobs = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE @Ids LIKE N'%,' + CAST(JOB_ID AS NVARCHAR(10)) + N',%'
                                                        AND JOB_TYPE IN (N'DAY', N'MONTH'));
    SET @OtherJobs = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE @Ids LIKE N'%,' + CAST(JOB_ID AS NVARCHAR(10)) + N',%'
                                                        AND JOB_TYPE NOT IN (N'MASTERDATA', N'DAY', N'MONTH'));
    IF @OtherJobs > 0
        THROW 50029, N'JOB_TYPE của job phải là MASTERDATA, DAY hoặc MONTH.', 1;
    SET @MonthCnt = 1;
    IF @RangeJobs > 0
    BEGIN
        IF @FromDate IS NULL
            THROW 50024, N'Phải nhập from dạng yyyyMM hoặc yyyy-MM-dd, vd 202601 hoặc 2026-01-01.', 1;
        SET @ToDate = ISNULL(@ToDate, @FromDate);
        SET @From = CASE WHEN @FromDate LIKE N'[0-9][0-9][0-9][0-9][0-9][0-9]'             THEN TRY_CONVERT(DATE, @FromDate + N'01', 112)
                         WHEN @FromDate LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN TRY_CONVERT(DATE, @FromDate, 23) END;
        SET @To   = CASE WHEN @ToDate   LIKE N'[0-9][0-9][0-9][0-9][0-9][0-9]'             THEN EOMONTH(TRY_CONVERT(DATE, @ToDate + N'01', 112))
                         WHEN @ToDate   LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN TRY_CONVERT(DATE, @ToDate, 23) END;
        IF @From IS NULL OR @To IS NULL
            THROW 50025, N'from, to phải là tháng hoặc ngày có thật, đúng dạng yyyyMM hoặc yyyy-MM-dd, vd 202601 hoặc 2026-01-01.', 1;
        IF @From > @To
            THROW 50026, N'from lớn hơn to.', 1;
        SET @MonthCnt = DATEDIFF(MONTH, @From, @To) + 1;
        SET @Month1   = DATEADD(DAY, 1, EOMONTH(@From, -1));
        IF @MonthCnt > 12
            THROW 50028, N'Mỗi lần tạo tối đa 12 tháng.', 1;
    END
    IF OBJECT_ID(N'tempdb..#Req') IS NOT NULL DROP TABLE #Req;
    CREATE TABLE #Req
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT j.JOB_ID,
           CASE WHEN j.JOB_TYPE = N'DAY'
                THEN CASE WHEN n.N = 0 THEN @From ELSE DATEADD(MONTH, n.N, @Month1) END END AS FROM_DATE,
           CASE WHEN j.JOB_TYPE = N'DAY'
                THEN CASE WHEN n.N = @MonthCnt - 1 THEN @To ELSE EOMONTH(@Month1, n.N) END END AS TO_DATE,
           CASE WHEN j.JOB_TYPE = N'MONTH' THEN CONVERT(CHAR(6), DATEADD(MONTH, n.N, @Month1), 112) END AS CYCLE,
           DATEADD(SECOND, n.N, @Now) AS REQUESTED_AT,
           ROW_NUMBER() OVER (PARTITION BY j.TGT_TABLE ORDER BY n.N, j.JOB_ID) AS RUN_NO
    FROM   ADF.PA_JOB AS j,
          (SELECT 0 AS N UNION ALL SELECT 1 UNION ALL SELECT 2  UNION ALL SELECT 3 UNION ALL
           SELECT 4      UNION ALL SELECT 5 UNION ALL SELECT 6  UNION ALL SELECT 7 UNION ALL
           SELECT 8      UNION ALL SELECT 9 UNION ALL SELECT 10 UNION ALL SELECT 11) AS n
    WHERE  @Ids LIKE N'%,' + CAST(j.JOB_ID AS NVARCHAR(10)) + N',%'
      AND  n.N < CASE WHEN j.JOB_TYPE = N'MASTERDATA' THEN 1 ELSE @MonthCnt END;
    INSERT INTO ADF.PA_RUN_REQUEST
          (RUN_DATE, JOB_ID, JOB_NAME, STAGE_GROUP, JOB_TYPE, REQUEST_TYPE, FROM_DATE, TO_DATE, CYCLE, STATUS, IS_ACTIVE_FLG,
           RUN_ID, STARTED_AT, FINISHED_AT, MESSAGE, REQUESTED_BY, REQUESTED_AT, UPDATED_AT)
    SELECT @Today, j.JOB_ID, j.JOB_NAME, j.STAGE_GROUP, j.JOB_TYPE, N'MANUAL', q.FROM_DATE, q.TO_DATE, q.CYCLE, N'PENDING', 1,
           NULL, NULL, NULL, N'Tạo từ PA MANUAL PIPELINE', @RequestedBy, q.REQUESTED_AT, @Now
    FROM   #Req AS q, ADF.PA_JOB AS j
    WHERE  j.JOB_ID = q.JOB_ID
    UNION ALL
    SELECT @Today, j.JOB_ID, j.JOB_NAME, j.STAGE_GROUP, j.JOB_TYPE, N'MANUAL', q.FROM_DATE, q.TO_DATE, q.CYCLE, N'PENDING', 1,
           NULL, NULL, NULL, N'Tạo từ PA MANUAL PIPELINE', @RequestedBy, q.REQUESTED_AT, @Now
    FROM   #Req AS q, ADF.PA_JOB AS j
    WHERE  j.JOB_ID = q.JOB_ID + 100;
    SELECT RUN_NO, COUNT(*) AS PAIR_CNT
    FROM   #Req
    GROUP BY RUN_NO
    ORDER BY RUN_NO;
    DROP TABLE #Req;
END
GO
IF OBJECT_ID(N'ADF.PA_CREATE_RUN_REQUEST', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_CREATE_RUN_REQUEST;
GO
CREATE PROC ADF.PA_CREATE_RUN_REQUEST @JobIds [NVARCHAR](4000), @FromDate [NVARCHAR](30), @ToDate [NVARCHAR](30),
                                      @RequestedBy [NVARCHAR](100), @RunDate [NVARCHAR](30) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Today     DATE;
    DECLARE @Now       DATETIME2(0);
    DECLARE @RunDay    DATE;
    DECLARE @From      DATE;
    DECLARE @To        DATE;
    DECLARE @Month1    DATE;
    DECLARE @MonthCnt  INT;
    DECLARE @Rest      NVARCHAR(4000);
    DECLARE @Tok       NVARCHAR(4000);
    DECLARE @Id        INT;
    DECLARE @Ids       NVARCHAR(4000);
    DECLARE @BadIds    NVARCHAR(4000);
    DECLARE @OffIds    NVARCHAR(4000);
    DECLARE @OffKeys   NVARCHAR(4000);
    DECLARE @SdeOn     INT;
    DECLARE @SilCnt    INT;
    DECLARE @SilOn     INT;
    DECLARE @Cnt       INT;
    DECLARE @RangeJobs INT;
    DECLARE @OtherJobs INT;
    DECLARE @Err       NVARCHAR(2048);
    SET @Today    = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);
    SET @Now      = SYSDATETIME();
    SET @FromDate = NULLIF(LTRIM(RTRIM(@FromDate)), N'');
    SET @ToDate   = NULLIF(LTRIM(RTRIM(@ToDate)), N'');
    SET @RunDate  = NULLIF(LTRIM(RTRIM(@RunDate)), N'');
    IF ISNULL(@RequestedBy, N'') NOT LIKE N'REQUEST:_%'
        THROW 50021, N'@RequestedBy phải có dạng REQUEST:<RunId của PA CREATE REQUEST>.', 1;
    SET @RunDay = CASE WHEN @RunDate IS NULL THEN @Today
                       WHEN @RunDate LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN TRY_CONVERT(DATE, @RunDate, 23) END;
    IF @RunDay IS NULL
        THROW 50030, N'run_date phải là ngày có thật, đúng dạng yyyy-MM-dd, vd 2026-12-25. Để trống = hôm nay.', 1;
    IF @RunDay < @Today
        THROW 50031, N'run_date không được là ngày đã qua (tính theo giờ VN). Để trống = hôm nay.', 1;
    SET @Rest   = ISNULL(@JobIds, N'') + N',';
    SET @Ids    = N',';
    SET @BadIds = N'';
    SET @OffIds = N'';
    SET @OffKeys = N'';
    WHILE CHARINDEX(N',', @Rest) > 0
    BEGIN
        SET @Tok  = LTRIM(RTRIM(LEFT(@Rest, CHARINDEX(N',', @Rest) - 1)));
        SET @Rest = SUBSTRING(@Rest, CHARINDEX(N',', @Rest) + 1, 4000);
        IF @Tok <> N''
        BEGIN
            SET @Id  = CASE WHEN @Tok NOT LIKE N'%[^0-9]%' THEN TRY_CONVERT(INT, @Tok) END;
            SET @Cnt = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id AND STAGE_GROUP = N'SDE');
            IF @Cnt <> 1
                SET @BadIds = @BadIds + N' ' + @Tok;
            ELSE
            BEGIN
                SET @SdeOn  = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id AND IS_ACTIVE_FLG = 1);
                SET @SilCnt = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id + 100 AND STAGE_GROUP = N'SIL');
                SET @SilOn  = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id + 100 AND STAGE_GROUP = N'SIL' AND IS_ACTIVE_FLG = 1);
                IF @SdeOn = 0 OR @SilOn = 0
                BEGIN
                    SET @OffIds = @OffIds
                                + CASE WHEN @OffIds = N'' THEN N'' ELSE N'; ' END
                                + N'job ' + CAST(@Id AS NVARCHAR(10)) + N': '
                                + CASE WHEN @SdeOn = 0 AND @SilOn = 0 AND @SilCnt = 1
                                       THEN N'SDE ' + CAST(@Id AS NVARCHAR(10)) + N' và SIL ' + CAST(@Id + 100 AS NVARCHAR(10)) + N' đang tắt'
                                       WHEN @SdeOn = 0 AND @SilCnt = 0
                                       THEN N'SDE ' + CAST(@Id AS NVARCHAR(10)) + N' đang tắt, chưa có SIL ' + CAST(@Id + 100 AS NVARCHAR(10))
                                       WHEN @SdeOn = 0
                                       THEN N'SDE ' + CAST(@Id AS NVARCHAR(10)) + N' đang tắt'
                                       WHEN @SilCnt = 0
                                       THEN N'chưa có SIL ' + CAST(@Id + 100 AS NVARCHAR(10)) + N' trong ADF.PA_JOB'
                                       ELSE N'SIL ' + CAST(@Id + 100 AS NVARCHAR(10)) + N' đang tắt' END;
                    IF @SdeOn = 0
                        SET @OffKeys = @OffKeys + CASE WHEN @OffKeys = N'' THEN N'' ELSE N', ' END + CAST(@Id AS NVARCHAR(10));
                    IF @SilOn = 0 AND @SilCnt = 1
                        SET @OffKeys = @OffKeys + CASE WHEN @OffKeys = N'' THEN N'' ELSE N', ' END + CAST(@Id + 100 AS NVARCHAR(10));
                END
                IF @Ids NOT LIKE N'%,' + CAST(@Id AS NVARCHAR(10)) + N',%'
                    SET @Ids = @Ids + CAST(@Id AS NVARCHAR(10)) + N',';
            END
        END
    END
    IF @BadIds <> N''
    BEGIN
        SET @Err = LEFT(N'job_id không đúng:' + @BadIds + N'. Nhập JOB_ID của job SDE có trong ADF.PA_JOB, nhiều job cách nhau dấu phẩy, vd 11 hoặc 10,11,12. Job SIL đi cặp tự chạy theo.', 2048);
        THROW 50022, @Err, 1;
    END
    IF @Ids = N','
        THROW 50022, N'Chưa nhập job_id: nhập JOB_ID của job SDE, nhiều job cách nhau dấu phẩy, vd 11 hoặc 10,11,12.', 1;
    IF @OffIds <> N''
    BEGIN
        SET @Err = LEFT(N'Không tạo yêu cầu vì có job đang tắt: ' + @OffIds + N'.'
                        + CASE WHEN @OffKeys <> N''
                               THEN N' Bật lại (bật cả SDE và SIL): UPDATE ADF.PA_JOB SET IS_ACTIVE_FLG = 1, UPDATED_AT = SYSDATETIME() WHERE JOB_ID IN (' + @OffKeys + N');'
                               ELSE N' Chạy lại script/01_ADF_PA_Job_Seed.sql để nạp đủ job.' END, 2048);
        THROW 50023, @Err, 1;
    END
    SET @RangeJobs = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE @Ids LIKE N'%,' + CAST(JOB_ID AS NVARCHAR(10)) + N',%'
                                                        AND JOB_TYPE IN (N'DAY', N'MONTH'));
    SET @OtherJobs = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE @Ids LIKE N'%,' + CAST(JOB_ID AS NVARCHAR(10)) + N',%'
                                                        AND JOB_TYPE NOT IN (N'MASTERDATA', N'DAY', N'MONTH'));
    IF @OtherJobs > 0
        THROW 50029, N'JOB_TYPE của job phải là MASTERDATA, DAY hoặc MONTH.', 1;
    SET @MonthCnt = 1;
    IF @RangeJobs > 0
    BEGIN
        IF @FromDate IS NULL
            THROW 50024, N'Phải nhập from dạng yyyyMM hoặc yyyy-MM-dd, vd 202601 hoặc 2026-01-01.', 1;
        SET @ToDate = ISNULL(@ToDate, @FromDate);
        SET @From = CASE WHEN @FromDate LIKE N'[0-9][0-9][0-9][0-9][0-9][0-9]'             THEN TRY_CONVERT(DATE, @FromDate + N'01', 112)
                         WHEN @FromDate LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN TRY_CONVERT(DATE, @FromDate, 23) END;
        SET @To   = CASE WHEN @ToDate   LIKE N'[0-9][0-9][0-9][0-9][0-9][0-9]'             THEN EOMONTH(TRY_CONVERT(DATE, @ToDate + N'01', 112))
                         WHEN @ToDate   LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN TRY_CONVERT(DATE, @ToDate, 23) END;
        IF @From IS NULL OR @To IS NULL
            THROW 50025, N'from, to phải là tháng hoặc ngày có thật, đúng dạng yyyyMM hoặc yyyy-MM-dd, vd 202601 hoặc 2026-01-01.', 1;
        IF @From > @To
            THROW 50026, N'from lớn hơn to.', 1;
        SET @MonthCnt = DATEDIFF(MONTH, @From, @To) + 1;
        SET @Month1   = DATEADD(DAY, 1, EOMONTH(@From, -1));
        IF @MonthCnt > 12
            THROW 50028, N'Mỗi lần tạo tối đa 12 tháng.', 1;
    END
    IF OBJECT_ID(N'tempdb..#Req') IS NOT NULL DROP TABLE #Req;
    CREATE TABLE #Req
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT j.JOB_ID, j.JOB_NAME,
           CASE WHEN j.JOB_TYPE = N'DAY'
                THEN CASE WHEN n.N = 0 THEN @From ELSE DATEADD(MONTH, n.N, @Month1) END END AS FROM_DATE,
           CASE WHEN j.JOB_TYPE = N'DAY'
                THEN CASE WHEN n.N = @MonthCnt - 1 THEN @To ELSE EOMONTH(@Month1, n.N) END END AS TO_DATE,
           CASE WHEN j.JOB_TYPE = N'MONTH' THEN CONVERT(CHAR(6), DATEADD(MONTH, n.N, @Month1), 112) END AS CYCLE,
           DATEADD(SECOND, n.N, @Now) AS REQUESTED_AT
    FROM   ADF.PA_JOB AS j,
          (SELECT 0 AS N UNION ALL SELECT 1 UNION ALL SELECT 2  UNION ALL SELECT 3 UNION ALL
           SELECT 4      UNION ALL SELECT 5 UNION ALL SELECT 6  UNION ALL SELECT 7 UNION ALL
           SELECT 8      UNION ALL SELECT 9 UNION ALL SELECT 10 UNION ALL SELECT 11) AS n
    WHERE  @Ids LIKE N'%,' + CAST(j.JOB_ID AS NVARCHAR(10)) + N',%'
      AND  n.N < CASE WHEN j.JOB_TYPE = N'MASTERDATA' THEN 1 ELSE @MonthCnt END;
    INSERT INTO ADF.PA_RUN_REQUEST
          (RUN_DATE, JOB_ID, JOB_NAME, STAGE_GROUP, JOB_TYPE, REQUEST_TYPE, FROM_DATE, TO_DATE, CYCLE, STATUS, IS_ACTIVE_FLG,
           RUN_ID, STARTED_AT, FINISHED_AT, MESSAGE, REQUESTED_BY, REQUESTED_AT, UPDATED_AT)
    SELECT @RunDay, j.JOB_ID, j.JOB_NAME, j.STAGE_GROUP, j.JOB_TYPE, N'MANUAL', q.FROM_DATE, q.TO_DATE, q.CYCLE, N'PENDING', 1,
           NULL, NULL, NULL, N'Tạo từ PA CREATE REQUEST', @RequestedBy, q.REQUESTED_AT, @Now
    FROM   #Req AS q, ADF.PA_JOB AS j
    WHERE  j.JOB_ID = q.JOB_ID
    UNION ALL
    SELECT @RunDay, j.JOB_ID, j.JOB_NAME, j.STAGE_GROUP, j.JOB_TYPE, N'MANUAL', q.FROM_DATE, q.TO_DATE, q.CYCLE, N'PENDING', 1,
           NULL, NULL, NULL, N'Tạo từ PA CREATE REQUEST', @RequestedBy, q.REQUESTED_AT, @Now
    FROM   #Req AS q, ADF.PA_JOB AS j
    WHERE  j.JOB_ID = q.JOB_ID + 100;
    SELECT JOB_ID, JOB_NAME, COUNT(*) AS PAIR_CNT, CONVERT(CHAR(10), @RunDay, 23) AS RUN_DATE
    FROM   #Req
    GROUP BY JOB_ID, JOB_NAME
    ORDER BY JOB_ID;
    DROP TABLE #Req;
END
GO
SELECT COUNT(*) AS SO_YEU_CAU, SUM(CASE WHEN JOB_NAME IS NULL THEN 1 ELSE 0 END) AS CHUA_DIEN FROM ADF.PA_RUN_REQUEST;
SELECT TOP 20 REQUEST_ID, RUN_DATE, JOB_ID, JOB_NAME, STAGE_GROUP, JOB_TYPE, REQUEST_TYPE, FROM_DATE, TO_DATE, CYCLE, STATUS, MESSAGE
FROM   ADF.PA_RUN_REQUEST
ORDER BY REQUESTED_AT DESC, JOB_ID;
GO
