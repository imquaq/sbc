IF OBJECT_ID(N'ADF.PA_WRITE_LOG', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_WRITE_LOG;
GO
CREATE PROC ADF.PA_WRITE_LOG @RunId [NVARCHAR](100), @LogSource [NVARCHAR](20), @SourceName [NVARCHAR](100),
                             @LogType [NVARCHAR](20), @StepName [NVARCHAR](100), @RowCnt [BIGINT],
                             @DupKeyCnt [BIGINT], @DupRowCnt [BIGINT], @ErrorCode [INT], @Message [NVARCHAR](4000) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @JobId INT;
    BEGIN TRY
        IF @LogSource = N'MERGE'
            SET @JobId = (SELECT MAX(j.JOB_ID)
                          FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
                          WHERE  r.JOB_ID = j.JOB_ID
                            AND  r.RUN_ID = @RunId
                            AND  r.STATUS = N'RUNNING'
                            AND  j.STAGE_GROUP = N'SIL'
                            AND  CHARINDEX(@SourceName, j.SRC_QUERY) > 0);
        INSERT INTO ADF.PA_LOG
              (RUN_ID, LOG_SOURCE, SOURCE_NAME, JOB_ID, LOG_TYPE, STEP_NAME,
               ROW_CNT, DUP_KEY_CNT, DUP_ROW_CNT, ERROR_CODE, MESSAGE, LOGGED_AT)
        SELECT NULLIF(@RunId, N''), @LogSource, @SourceName, @JobId, @LogType, @StepName,
               @RowCnt, @DupKeyCnt, @DupRowCnt, @ErrorCode, NULLIF(@Message, N''), SYSDATETIME();
    END TRY
    BEGIN CATCH
        SET @Message = NULL;
    END CATCH
END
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

IF OBJECT_ID(N'ADF.PA_GET_RUN_JOBS', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_GET_RUN_JOBS;
GO
CREATE PROC ADF.PA_GET_RUN_JOBS @StageGroup [NVARCHAR](10), @RunId [NVARCHAR](100), @RequestedBy [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Today DATE;
    DECLARE @Now   DATETIME2(0);
    DECLARE @i      INT;
    DECLARE @MaxCol INT;
    SET @Today = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);
    SET @Now   = SYSDATETIME();
    SET @RequestedBy = ISNULL(@RequestedBy, N'');
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'FAILED',
           RUN_ID        = @RunId,
           FINISHED_AT   = @Now,
           MESSAGE       = N'Lỗi: FROM_DATE lớn hơn TO_DATE',
           UPDATED_AT    = @Now
    FROM   ADF.PA_JOB AS j
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
      AND  j.STAGE_GROUP = @StageGroup
      AND  ADF.PA_RUN_REQUEST.RUN_DATE = @Today
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING'
      AND  ((@RequestedBy = N'' AND ADF.PA_RUN_REQUEST.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR ADF.PA_RUN_REQUEST.REQUESTED_BY = @RequestedBy)
      AND  ADF.PA_RUN_REQUEST.FROM_DATE > ADF.PA_RUN_REQUEST.TO_DATE;
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'FAILED',
           RUN_ID        = @RunId,
           FINISHED_AT   = @Now,
           MESSAGE       = N'Lỗi: job chưa có SRC_QUERY (SDE: SELECT / EXEC trên PA App; SIL: EXEC proc merge)',
           UPDATED_AT    = @Now
    FROM   ADF.PA_JOB AS j
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
      AND  j.STAGE_GROUP = @StageGroup
      AND  ADF.PA_RUN_REQUEST.RUN_DATE = @Today
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING'
      AND  ((@RequestedBy = N'' AND ADF.PA_RUN_REQUEST.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR ADF.PA_RUN_REQUEST.REQUESTED_BY = @RequestedBy)
      AND  NOT (j.STAGE_GROUP = N'SDE' AND ISNULL(j.SRC_TYPE, N'') = N'EXCEL')
      AND  LTRIM(RTRIM(ISNULL(j.SRC_QUERY, N''))) = N'';
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'FAILED',
           RUN_ID        = @RunId,
           FINISHED_AT   = @Now,
           MESSAGE       = CASE WHEN j.JOB_TYPE = N'MONTH' THEN N'Lỗi: job theo tháng phải có CYCLE dạng yyyyMM, vd 202611'
                                ELSE N'Lỗi: JOB_TYPE phải là MASTERDATA, DAY hoặc MONTH' END,
           UPDATED_AT    = @Now
    FROM   ADF.PA_JOB AS j
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
      AND  @StageGroup = N'SDE'
      AND  j.STAGE_GROUP = N'SDE'
      AND  ADF.PA_RUN_REQUEST.RUN_DATE = @Today
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING'
      AND  ((@RequestedBy = N'' AND ADF.PA_RUN_REQUEST.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR ADF.PA_RUN_REQUEST.REQUESTED_BY = @RequestedBy)
      AND  (   j.JOB_TYPE NOT IN (N'MASTERDATA', N'DAY', N'MONTH')
            OR (j.JOB_TYPE = N'MONTH'
                AND (   ISNULL(ADF.PA_RUN_REQUEST.CYCLE, '') NOT LIKE '[0-9][0-9][0-9][0-9][0-9][0-9]'
                     OR TRY_CONVERT(DATE, ADF.PA_RUN_REQUEST.CYCLE + '01', 112) IS NULL)));
    IF OBJECT_ID(N'tempdb..#Map') IS NOT NULL DROP TABLE #Map;
    CREATE TABLE #Map
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT y.JOB_ID, y.IS_EXCEL, y.SRC_COLUMN, y.STG_COLUMN, y.COL_NO - y.START_NO + 1 AS ORDINAL,
           ROW_NUMBER() OVER (PARTITION BY y.JOB_ID ORDER BY y.COL_NO, y.STG_COLUMN) AS RN,
           ROW_NUMBER() OVER (PARTITION BY y.JOB_ID, y.STG_COLUMN ORDER BY y.COL_NO) AS STG_RN,
           ROW_NUMBER() OVER (PARTITION BY y.JOB_ID, CASE WHEN y.IS_EXCEL = 1 THEN y.EXCEL_COL ELSE y.SRC_COLUMN END ORDER BY y.STG_COLUMN) AS SRC_RN
    FROM  (SELECT x.JOB_ID, x.IS_EXCEL, x.EXCEL_COL, x.SRC_COLUMN, x.STG_COLUMN,
           CASE WHEN x.EXCEL_COL LIKE N'[A-Z]' THEN ASCII(x.EXCEL_COL) - 64
                WHEN x.EXCEL_COL LIKE N'[A-Z][A-Z]' THEN (ASCII(LEFT(x.EXCEL_COL, 1)) - 64) * 26 + ASCII(RIGHT(x.EXCEL_COL, 1)) - 64 END AS COL_NO,
           CASE WHEN x.START_COL LIKE N'[A-Z]' THEN ASCII(x.START_COL) - 64
                WHEN x.START_COL LIKE N'[A-Z][A-Z]' THEN (ASCII(LEFT(x.START_COL, 1)) - 64) * 26 + ASCII(RIGHT(x.START_COL, 1)) - 64 END AS START_NO
           FROM  (SELECT c.JOB_ID,
                         CASE WHEN j.SRC_TYPE = N'EXCEL' THEN 1 ELSE 0 END AS IS_EXCEL,
                         UPPER(LTRIM(RTRIM(ISNULL(c.EXCEL_COL, N'')))) AS EXCEL_COL,
                         LTRIM(RTRIM(c.SRC_COLUMN)) AS SRC_COLUMN,
                         LTRIM(RTRIM(c.STG_COLUMN)) AS STG_COLUMN,
                         UPPER(LEFT(LTRIM(j.SRC_START_CELL), PATINDEX(N'%[0-9]%', LTRIM(j.SRC_START_CELL) + N'0') - 1)) AS START_COL
                  FROM   ADF.PA_JOB_COLUMN AS c, ADF.PA_JOB AS j
                  WHERE  c.JOB_ID = j.JOB_ID
                    AND  j.STAGE_GROUP = N'SDE'
                    AND  j.IS_ACTIVE_FLG = 1
                    AND  @StageGroup = N'SDE') AS x) AS y;
    IF OBJECT_ID(N'tempdb..#Cfg') IS NOT NULL DROP TABLE #Cfg;
    CREATE TABLE #Cfg
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT j.JOB_ID,
           CASE WHEN ISNULL(j.SRC_TYPE, N'PA_APP') NOT IN (N'PA_APP', N'EXCEL')
                THEN N'Lỗi: SRC_TYPE của job SDE phải là PA_APP hoặc EXCEL'
                WHEN j.SRC_TYPE = N'EXCEL'
                 AND (   LTRIM(ISNULL(j.SRC_PATH, N'')) = N'' OR LTRIM(ISNULL(j.SRC_FILE, N'')) = N''
                      OR LTRIM(ISNULL(j.SRC_SHEET, N'')) = N'' OR LTRIM(ISNULL(j.SRC_START_CELL, N'')) = N'')
                THEN N'Lỗi: job Excel chưa khai trong ADF.PA_JOB:'
                     + CASE WHEN LTRIM(ISNULL(j.SRC_PATH, N''))       = N'' THEN N' SRC_PATH'       ELSE N'' END
                     + CASE WHEN LTRIM(ISNULL(j.SRC_FILE, N''))       = N'' THEN N' SRC_FILE'       ELSE N'' END
                     + CASE WHEN LTRIM(ISNULL(j.SRC_SHEET, N''))      = N'' THEN N' SRC_SHEET'      ELSE N'' END
                     + CASE WHEN LTRIM(ISNULL(j.SRC_START_CELL, N'')) = N'' THEN N' SRC_START_CELL' ELSE N'' END
                WHEN j.SRC_TYPE = N'EXCEL' AND (LTRIM(j.SRC_PATH) LIKE N'/%' OR CHARINDEX(N'\', j.SRC_PATH) > 0)
                THEN N'Lỗi: SRC_PATH phải có dạng container hoặc container/thư mục, vd pa-excel/RAW'
                WHEN j.SRC_TYPE = N'EXCEL'
                 AND SUBSTRING(UPPER(LTRIM(RTRIM(j.SRC_PATH))) + N'/', CHARINDEX(N'/', LTRIM(RTRIM(j.SRC_PATH)) + N'/') + 1, 7) = N'BACKUP/'
                THEN N'Lỗi: SRC_PATH không được nằm trong thư mục BACKUP (nơi pipeline lưu bản sao theo ngày), hãy khai thư mục chứa file gốc'
                WHEN j.SRC_TYPE = N'EXCEL'
                 AND (   NOT (UPPER(LTRIM(RTRIM(j.SRC_START_CELL))) LIKE N'[A-Z][1-9]%' OR UPPER(LTRIM(RTRIM(j.SRC_START_CELL))) LIKE N'[A-Z][A-Z][1-9]%')
                      OR SUBSTRING(LTRIM(RTRIM(j.SRC_START_CELL)), 3, 10) LIKE N'%[^0-9]%')
                THEN N'Lỗi: SRC_START_CELL phải là 1 ô, vd A1 hoặc A5'
                WHEN j.SRC_TYPE = N'EXCEL' AND ISNULL(m.COL_CNT, 0) = 0
                THEN N'Lỗi: job Excel chưa khai mapping cột trong ADF.PA_JOB_COLUMN'
                WHEN m.BLANK_CNT > 0
                THEN N'Lỗi: ADF.PA_JOB_COLUMN có dòng để trống SRC_COLUMN hoặc STG_COLUMN'
                WHEN j.SRC_TYPE = N'EXCEL' AND m.BAD_COL_CNT > 0
                THEN N'Lỗi: EXCEL_COL trong ADF.PA_JOB_COLUMN phải là chữ cái cột từ A đến ZZ, không nằm bên trái SRC_START_CELL'
                WHEN m.DUP_CNT > 0
                THEN N'Lỗi: ADF.PA_JOB_COLUMN khai trùng cột nguồn hoặc trùng STG_COLUMN' END AS ERR
    FROM   ADF.PA_JOB AS j
    LEFT JOIN (SELECT JOB_ID, COUNT(*) AS COL_CNT,
                      SUM(CASE WHEN SRC_COLUMN = N'' OR STG_COLUMN = N'' THEN 1 ELSE 0 END) AS BLANK_CNT,
                      SUM(CASE WHEN ORDINAL IS NULL OR ORDINAL < 1 THEN 1 ELSE 0 END)       AS BAD_COL_CNT,
                      SUM(CASE WHEN STG_RN > 1 OR SRC_RN > 1 THEN 1 ELSE 0 END)             AS DUP_CNT
               FROM   #Map
               GROUP BY JOB_ID) AS m
           ON m.JOB_ID = j.JOB_ID
    WHERE  j.STAGE_GROUP = N'SDE'
      AND  j.IS_ACTIVE_FLG = 1
      AND  @StageGroup = N'SDE';
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'FAILED',
           RUN_ID        = @RunId,
           FINISHED_AT   = @Now,
           MESSAGE       = f.ERR,
           UPDATED_AT    = @Now
    FROM   #Cfg AS f
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = f.JOB_ID
      AND  f.ERR IS NOT NULL
      AND  ADF.PA_RUN_REQUEST.RUN_DATE = @Today
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING'
      AND  ((@RequestedBy = N'' AND ADF.PA_RUN_REQUEST.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR ADF.PA_RUN_REQUEST.REQUESTED_BY = @RequestedBy);
    DROP TABLE #Cfg;
    INSERT INTO ADF.PA_LOG
          (RUN_ID, LOG_SOURCE, SOURCE_NAME, JOB_ID, LOG_TYPE, STEP_NAME,
           ROW_CNT, DUP_KEY_CNT, DUP_ROW_CNT, ERROR_CODE, MESSAGE, LOGGED_AT)
    SELECT r.RUN_ID, N'JOB', j.JOB_NAME, r.JOB_ID, N'ERROR', N'Kiểm tra yêu cầu',
           NULL, NULL, NULL, NULL, r.MESSAGE, @Now
    FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
    WHERE  r.JOB_ID = j.JOB_ID
      AND  j.STAGE_GROUP = @StageGroup
      AND  r.RUN_ID = @RunId
      AND  r.STATUS = N'FAILED'
      AND  r.FINISHED_AT = @Now;
    IF OBJECT_ID(N'tempdb..#SdeDone') IS NOT NULL DROP TABLE #SdeDone;
    CREATE TABLE #SdeDone
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT DISTINCT d.JOB_ID + 100 AS SIL_JOB_ID, d.RUN_DATE, d.REQUESTED_AT, d.FROM_DATE, d.TO_DATE, d.CYCLE
    FROM   ADF.PA_RUN_REQUEST AS d, ADF.PA_JOB AS sj
    WHERE  d.JOB_ID = sj.JOB_ID
      AND  sj.STAGE_GROUP = N'SDE'
      AND  d.RUN_ID = @RunId
      AND  d.STATUS = N'DONE'
      AND  @StageGroup = N'SIL';
    IF OBJECT_ID(N'tempdb..#Pick') IS NOT NULL DROP TABLE #Pick;
    CREATE TABLE #Pick
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT REQUEST_ID, JOB_ID, FROM_DATE, TO_DATE, CYCLE
    FROM  (SELECT u.REQUEST_ID, u.JOB_ID, u.FROM_DATE, u.TO_DATE, u.CYCLE,
                  ROW_NUMBER() OVER (PARTITION BY u.PICK_KEY ORDER BY u.MATCH_NO, u.REQUESTED_AT, u.REQUEST_ID) AS RN
           FROM  (SELECT r.REQUEST_ID, r.JOB_ID, r.FROM_DATE, r.TO_DATE, r.CYCLE, r.REQUESTED_AT,
                         j.TGT_TABLE AS PICK_KEY, 0 AS MATCH_NO
                  FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
                  WHERE  r.JOB_ID = j.JOB_ID
                    AND  @StageGroup = N'SDE'
                    AND  j.STAGE_GROUP = N'SDE'
                    AND  r.RUN_DATE = @Today
                    AND  r.STATUS = N'PENDING'
                    AND  ((@RequestedBy = N'' AND r.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR r.REQUESTED_BY = @RequestedBy)
                    AND  r.IS_ACTIVE_FLG = 1
                    AND  j.IS_ACTIVE_FLG = 1
                  UNION ALL
                  SELECT r.REQUEST_ID, r.JOB_ID, s.FROM_DATE, s.TO_DATE, s.CYCLE, r.REQUESTED_AT,
                         CAST(j.JOB_ID AS NVARCHAR(128)) AS PICK_KEY,
                         CASE WHEN ISNULL(r.FROM_DATE, '19000101') = ISNULL(s.FROM_DATE, '19000101')
                               AND ISNULL(r.TO_DATE,   '19000101') = ISNULL(s.TO_DATE,   '19000101')
                               AND ISNULL(r.CYCLE, '')             = ISNULL(s.CYCLE, '')
                              THEN 0 ELSE 1 END AS MATCH_NO
                  FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j, #SdeDone AS s
                  WHERE  r.JOB_ID = j.JOB_ID
                    AND  s.SIL_JOB_ID = j.JOB_ID
                    AND  s.RUN_DATE = r.RUN_DATE
                    AND  (@RequestedBy = N'' OR s.REQUESTED_AT = r.REQUESTED_AT)
                    AND  @StageGroup = N'SIL'
                    AND  j.STAGE_GROUP = N'SIL'
                    AND  r.STATUS = N'PENDING'
                    AND  ((@RequestedBy = N'' AND r.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR r.REQUESTED_BY = @RequestedBy)
                    AND  r.IS_ACTIVE_FLG = 1
                    AND  j.IS_ACTIVE_FLG = 1) AS u) AS x
    WHERE  RN = 1;
    DROP TABLE #SdeDone;
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'RUNNING',
           RUN_ID        = @RunId,
           FROM_DATE     = k.FROM_DATE,
           TO_DATE       = k.TO_DATE,
           CYCLE         = k.CYCLE,
           STARTED_AT    = @Now,
           FINISHED_AT   = NULL,
           MESSAGE       = N'Đang chạy',
           UPDATED_AT    = @Now
    FROM   #Pick AS k
    WHERE  ADF.PA_RUN_REQUEST.REQUEST_ID = k.REQUEST_ID
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING';
    IF OBJECT_ID(N'tempdb..#Trans') IS NOT NULL DROP TABLE #Trans;
    CREATE TABLE #Trans
    (
        JOB_ID INT           NOT NULL,
        TXT    NVARCHAR(MAX) NULL
    )
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
    INSERT INTO #Trans (JOB_ID, TXT)
    SELECT DISTINCT m.JOB_ID, CAST(N'' AS NVARCHAR(MAX))
    FROM   #Map AS m, #Pick AS k
    WHERE  m.JOB_ID = k.JOB_ID;
    SET @i      = 1;
    SET @MaxCol = (SELECT ISNULL(MAX(m.RN), 0) FROM #Map AS m, #Pick AS k WHERE m.JOB_ID = k.JOB_ID);
    WHILE @i <= @MaxCol
    BEGIN
        UPDATE #Trans
        SET    TXT = #Trans.TXT + N',{"source":{'
                   + CASE WHEN m.IS_EXCEL = 1 THEN N'"ordinal":' + CAST(m.ORDINAL AS NVARCHAR(10))
                          ELSE N'"name":"' + REPLACE(REPLACE(m.SRC_COLUMN, N'\', N'\\'), N'"', N'\"') + N'"' END
                   + N'},"sink":{"name":"' + REPLACE(REPLACE(m.STG_COLUMN, N'\', N'\\'), N'"', N'\"') + N'"}}'
        FROM   #Map AS m
        WHERE  #Trans.JOB_ID = m.JOB_ID
          AND  m.RN = @i;
        SET @i = @i + 1;
    END
    DROP TABLE #Map;
    SELECT k.REQUEST_ID, j.JOB_ID, j.JOB_NAME, j.STAGE_GROUP,
           REPLACE(REPLACE(REPLACE(REPLACE(j.SRC_QUERY,
                   N'{FromDate}', ISNULL(CONVERT(NVARCHAR(10), k.FROM_DATE, 23), N'')),
                   N'{ToDate}',   ISNULL(CONVERT(NVARCHAR(10), k.TO_DATE, 23), N'')),
                   N'{Cycle}',    ISNULL(k.CYCLE, N'')),
                   N'{RunId}',    ISNULL(@RunId, N'')) AS SRC_QUERY,
           j.SRC_TABLE, j.TGT_TABLE,
           k.FROM_DATE, k.TO_DATE, k.CYCLE,
           ISNULL(j.SRC_TYPE, N'PA_APP') AS SRC_TYPE,
           CASE WHEN RIGHT(LTRIM(RTRIM(j.SRC_PATH)), 1) = N'/' THEN LEFT(LTRIM(RTRIM(j.SRC_PATH)), LEN(LTRIM(RTRIM(j.SRC_PATH))) - 1)
                ELSE LTRIM(RTRIM(j.SRC_PATH)) END AS SRC_PATH,
           LTRIM(RTRIM(j.SRC_FILE)) AS SRC_FILE, j.SRC_SHEET,
           CASE WHEN j.SRC_TYPE = N'EXCEL'
                THEN ROW_NUMBER() OVER (PARTITION BY j.SRC_TYPE, REPLACE(LTRIM(RTRIM(j.SRC_PATH)) + N'|', N'/|', N'|'), LTRIM(RTRIM(j.SRC_FILE)) ORDER BY j.JOB_ID)
                ELSE 0 END AS FILE_NO,
           UPPER(LTRIM(RTRIM(j.SRC_START_CELL))) AS SRC_START_CELL,
           CASE WHEN j.SRC_TYPE = N'EXCEL' AND r.REQUEST_TYPE = N'SCHEDULE' AND c.CFG_AT < j.LOADED_AT
                THEN ISNULL(j.LOADED_FILE_KEY, N'') ELSE N'' END AS LOADED_FILE_KEY,
           CASE WHEN t.TXT IS NULL THEN N'{"type":"TabularTranslator"}'
                ELSE N'{"type":"TabularTranslator","mappings":[' + SUBSTRING(t.TXT, 2, LEN(t.TXT)) + N']'
                     + CASE WHEN j.SRC_TYPE = N'EXCEL'
                            THEN N',"typeConversion":true,"typeConversionSettings":{"dateTimeFormat":"yyyy-MM-dd HH:mm:ss","culture":"en-US"}'
                            ELSE N'' END + N'}' END AS TRANSLATOR
    FROM   #Pick AS k
    INNER JOIN ADF.PA_JOB AS j
            ON j.JOB_ID = k.JOB_ID
    INNER JOIN ADF.PA_RUN_REQUEST AS r
            ON r.REQUEST_ID = k.REQUEST_ID
    LEFT JOIN #Trans AS t
           ON t.JOB_ID = k.JOB_ID
    LEFT JOIN (SELECT x.JOB_ID, MAX(x.UPDATED_AT) AS CFG_AT
               FROM  (SELECT JOB_ID, UPDATED_AT FROM ADF.PA_JOB WHERE STAGE_GROUP = N'SDE'
                      UNION ALL
                      SELECT JOB_ID - 100, UPDATED_AT FROM ADF.PA_JOB WHERE STAGE_GROUP = N'SIL'
                      UNION ALL
                      SELECT JOB_ID, UPDATED_AT FROM ADF.PA_JOB_COLUMN) AS x
               GROUP BY x.JOB_ID) AS c
           ON c.JOB_ID = k.JOB_ID
    WHERE  r.RUN_ID = @RunId
      AND  r.STATUS = N'RUNNING'
    ORDER BY j.JOB_ORDER;
    DROP TABLE #Trans;
    DROP TABLE #Pick;
END
GO

IF OBJECT_ID(N'ADF.PA_SET_RUN_STATUS', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_SET_RUN_STATUS;
GO
CREATE PROC ADF.PA_SET_RUN_STATUS @RequestId [BIGINT], @Status [NVARCHAR](20), @Message [NVARCHAR](4000), @RowCnt [BIGINT] AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @LogType      NVARCHAR(20);
    DECLARE @SdeRequestId BIGINT;
    IF @Status NOT IN (N'DONE', N'FAILED')
        THROW 50010, N'@Status chỉ nhận DONE hoặc FAILED.', 1;
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = @Status,
           FINISHED_AT   = SYSDATETIME(),
           MESSAGE       = NULLIF(LEFT(@Message, 4000), N''),
           UPDATED_AT    = SYSDATETIME()
    WHERE  REQUEST_ID = @RequestId;
    IF @Status = N'DONE'
    BEGIN
        BEGIN TRY
            SET @SdeRequestId = (SELECT MAX(d.REQUEST_ID)
                                 FROM   ADF.PA_RUN_REQUEST AS d, ADF.PA_RUN_REQUEST AS r
                                 WHERE  r.REQUEST_ID = @RequestId
                                   AND  d.JOB_ID = r.JOB_ID - 100
                                   AND  d.RUN_ID = r.RUN_ID
                                   AND  d.STATUS = N'DONE'
                                   AND  d.SRC_FILE_KEY IS NOT NULL);
            UPDATE ADF.PA_JOB
            SET    LOADED_FILE_KEY = d.SRC_FILE_KEY,
                   LOADED_AT       = d.STARTED_AT
            FROM   ADF.PA_RUN_REQUEST AS d
            WHERE  ADF.PA_JOB.JOB_ID = d.JOB_ID
              AND  ADF.PA_JOB.SRC_TYPE = N'EXCEL'
              AND  d.REQUEST_ID = @SdeRequestId;
        END TRY
        BEGIN CATCH
            SET @LogType = NULL;
        END CATCH
    END
    BEGIN TRY
        SET @LogType = CASE WHEN @Status = N'DONE' THEN N'SUCCESS' ELSE N'ERROR' END;
        INSERT INTO ADF.PA_LOG
              (RUN_ID, LOG_SOURCE, SOURCE_NAME, JOB_ID, LOG_TYPE, STEP_NAME,
               ROW_CNT, DUP_KEY_CNT, DUP_ROW_CNT, ERROR_CODE, MESSAGE, LOGGED_AT)
        SELECT r.RUN_ID, N'JOB', j.JOB_NAME, r.JOB_ID, @LogType,
               CASE WHEN j.STAGE_GROUP = N'SDE' AND j.SRC_TYPE = N'EXCEL' THEN N'Copy Excel -> STG'
                    WHEN j.STAGE_GROUP = N'SDE' THEN N'Copy PA App -> STG' ELSE N'Merge STG -> DWH' END,
               @RowCnt, NULL, NULL, NULL, NULLIF(LEFT(@Message, 4000), N''), SYSDATETIME()
        FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
        WHERE  r.JOB_ID = j.JOB_ID
          AND  r.REQUEST_ID = @RequestId
          AND  NOT EXISTS (SELECT 1 FROM ADF.PA_LOG AS g
                           WHERE g.RUN_ID = r.RUN_ID
                             AND g.LOG_SOURCE = N'JOB'
                             AND g.JOB_ID = r.JOB_ID
                             AND g.LOG_TYPE = @LogType
                             AND g.STEP_NAME IN (N'Copy PA App -> STG', N'Copy Excel -> STG', N'Merge STG -> DWH'));
    END TRY
    BEGIN CATCH
        SET @LogType = NULL;
    END CATCH
END
GO

IF OBJECT_ID(N'ADF.PA_SET_PIPELINE_RUN', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_SET_PIPELINE_RUN;
GO
CREATE PROC ADF.PA_SET_PIPELINE_RUN @RunId [NVARCHAR](100), @Status [NVARCHAR](20), @Message [NVARCHAR](4000) AS
BEGIN
    SET NOCOUNT ON;
    IF @Status NOT IN (N'DONE', N'FAILED')
        THROW 50011, N'@Status chỉ nhận DONE hoặc FAILED.', 1;
    DECLARE @Now     DATETIME2(0);
    DECLARE @Name    NVARCHAR(100);
    DECLARE @LogType NVARCHAR(20);
    DECLARE @LogMsg  NVARCHAR(4000);
    DECLARE @LogCnt  INT;
    SET @Now = SYSDATETIME();
    INSERT INTO ADF.PA_PIPELINE_RUN
          (RUN_ID, PIPELINE_NAME, TRIGGER_NAME, TRIGGER_TYPE, RUN_DATE, STATUS, STARTED_AT, FINISHED_AT,
           REQ_CREATED_CNT, REQ_EXPIRED_CNT, REQ_STUCK_CNT,
           SDE_PICKED_CNT, SDE_DONE_CNT, SDE_FAILED_CNT, SIL_PICKED_CNT, SIL_DONE_CNT, SIL_FAILED_CNT,
           MESSAGE, UPDATED_AT)
    SELECT @RunId, N'PA MASTER PIPELINE', NULL, NULL,
           CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE), N'RUNNING', @Now, NULL,
           NULL, NULL, NULL,
           NULL, NULL, NULL, NULL, NULL, NULL,
           N'Đang chạy (không qua bước Prepare)', @Now
    WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_PIPELINE_RUN WHERE RUN_ID = @RunId);
    SET @Name = (SELECT MAX(PIPELINE_NAME) FROM ADF.PA_PIPELINE_RUN WHERE RUN_ID = @RunId);
    IF @Status = N'FAILED'
    BEGIN
        UPDATE ADF.PA_PIPELINE_RUN
        SET    STATUS     = N'FAILED',
               MESSAGE    = LEFT(CASE WHEN STATUS = N'FAILED' AND MESSAGE IS NOT NULL THEN MESSAGE + N' | ' ELSE N'' END
                                 + ISNULL(NULLIF(@Message, N''), N'Lỗi: không rõ nội dung lỗi'), 4000),
               FINISHED_AT = @Now,
               UPDATED_AT = @Now
        WHERE  RUN_ID = @RunId;
        SET @LogMsg = ISNULL(NULLIF(@Message, N''), N'Lỗi: không rõ nội dung lỗi');
        EXEC ADF.PA_WRITE_LOG @RunId, N'PIPELINE', @Name, N'ERROR', NULL, NULL, NULL, NULL, NULL, @LogMsg;
    END
    ELSE
    BEGIN
        IF OBJECT_ID(N'tempdb..#Cnt') IS NOT NULL DROP TABLE #Cnt;
        CREATE TABLE #Cnt
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT @RunId AS RUN_ID,
               ISNULL(SUM(CASE WHEN j.STAGE_GROUP = N'SDE' AND r.STATUS = N'SKIPPED' THEN 1 ELSE 0 END), 0) AS SKIP_CNT,
               ISNULL(SUM(CASE WHEN j.STAGE_GROUP = N'SDE' AND r.STATUS <> N'SKIPPED' THEN 1 ELSE 0 END), 0) AS SDE_PICKED_CNT,
               ISNULL(SUM(CASE WHEN j.STAGE_GROUP = N'SDE' AND r.STATUS = N'DONE'   THEN 1 ELSE 0 END), 0) AS SDE_DONE_CNT,
               ISNULL(SUM(CASE WHEN j.STAGE_GROUP = N'SDE' AND r.STATUS = N'FAILED' THEN 1 ELSE 0 END), 0) AS SDE_FAILED_CNT,
               ISNULL(SUM(CASE WHEN j.STAGE_GROUP = N'SIL' AND r.STATUS <> N'SKIPPED' THEN 1 ELSE 0 END), 0) AS SIL_PICKED_CNT,
               ISNULL(SUM(CASE WHEN j.STAGE_GROUP = N'SIL' AND r.STATUS = N'DONE'   THEN 1 ELSE 0 END), 0) AS SIL_DONE_CNT,
               ISNULL(SUM(CASE WHEN j.STAGE_GROUP = N'SIL' AND r.STATUS = N'FAILED' THEN 1 ELSE 0 END), 0) AS SIL_FAILED_CNT
        FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
        WHERE  r.JOB_ID = j.JOB_ID
          AND  r.RUN_ID = @RunId;
        UPDATE ADF.PA_PIPELINE_RUN
        SET    SDE_PICKED_CNT = c.SDE_PICKED_CNT,
               SDE_DONE_CNT   = c.SDE_DONE_CNT,
               SDE_FAILED_CNT = c.SDE_FAILED_CNT,
               SIL_PICKED_CNT = c.SIL_PICKED_CNT,
               SIL_DONE_CNT   = c.SIL_DONE_CNT,
               SIL_FAILED_CNT = c.SIL_FAILED_CNT,
               STATUS         = CASE WHEN ADF.PA_PIPELINE_RUN.STATUS = N'FAILED'
                                       OR c.SDE_FAILED_CNT + c.SIL_FAILED_CNT > 0 THEN N'FAILED'
                                     ELSE N'DONE' END,
               MESSAGE        = CASE WHEN ADF.PA_PIPELINE_RUN.STATUS = N'FAILED' THEN ADF.PA_PIPELINE_RUN.MESSAGE
                                     WHEN c.SDE_FAILED_CNT + c.SIL_FAILED_CNT > 0
                                          THEN N'Lỗi: có ' + CAST(c.SDE_FAILED_CNT + c.SIL_FAILED_CNT AS NVARCHAR(10))
                                               + N' yêu cầu FAILED - xem ADF.PA_RUN_REQUEST theo RUN_ID'
                                     ELSE N'Xong: SDE ' + CAST(c.SDE_DONE_CNT AS NVARCHAR(10)) + N'/' + CAST(c.SDE_PICKED_CNT AS NVARCHAR(10))
                                          + N', SIL ' + CAST(c.SIL_DONE_CNT AS NVARCHAR(10)) + N'/' + CAST(c.SIL_PICKED_CNT AS NVARCHAR(10))
                                          + CASE WHEN c.SKIP_CNT > 0 THEN N', bỏ qua ' + CAST(c.SKIP_CNT AS NVARCHAR(10)) + N' job Excel (file không đổi)' ELSE N'' END END,
               FINISHED_AT    = @Now,
               UPDATED_AT     = @Now
        FROM   #Cnt AS c
        WHERE  ADF.PA_PIPELINE_RUN.RUN_ID = c.RUN_ID;
        DROP TABLE #Cnt;
        SET @LogType = (SELECT MAX(CASE WHEN STATUS = N'DONE' THEN N'SUCCESS' ELSE N'ERROR' END) FROM ADF.PA_PIPELINE_RUN WHERE RUN_ID = @RunId);
        SET @LogMsg  = (SELECT MAX(MESSAGE) FROM ADF.PA_PIPELINE_RUN WHERE RUN_ID = @RunId);
        SET @LogCnt  = (SELECT COUNT(*) FROM ADF.PA_LOG
                        WHERE RUN_ID = @RunId AND LOG_SOURCE = N'PIPELINE' AND LOG_TYPE = @LogType);
        IF @LogCnt = 0
            EXEC ADF.PA_WRITE_LOG @RunId, N'PIPELINE', @Name, @LogType, NULL, NULL, NULL, NULL, NULL, @LogMsg;
    END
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

IF OBJECT_ID(N'ADF.PA_CLOSE_MANUAL_REQUEST', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_CLOSE_MANUAL_REQUEST;
GO
CREATE PROC ADF.PA_CLOSE_MANUAL_REQUEST @RequestedBy [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now DATETIME2(0);
    DECLARE @Err NVARCHAR(4000);
    SET @Now = SYSDATETIME();
    IF ISNULL(@RequestedBy, N'') NOT LIKE N'PIPELINE:_%'
        THROW 50021, N'@RequestedBy phải có dạng PIPELINE:<RunId của PA MANUAL PIPELINE>.', 1;
    SET @Err = (SELECT MAX(LEFT(j.JOB_NAME + N': ' + r.MESSAGE, 4000))
                FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
                WHERE  r.JOB_ID = j.JOB_ID
                  AND  r.REQUESTED_BY = @RequestedBy
                  AND  r.STATUS IN (N'FAILED', N'EXPIRED')
                  AND  r.MESSAGE <> N'Lỗi: chưa được chạy - SDE đi cặp lỗi hoặc PA MASTER PIPELINE lỗi');
    INSERT INTO ADF.PA_LOG
          (RUN_ID, LOG_SOURCE, SOURCE_NAME, JOB_ID, LOG_TYPE, STEP_NAME,
           ROW_CNT, DUP_KEY_CNT, DUP_ROW_CNT, ERROR_CODE, MESSAGE, LOGGED_AT)
    SELECT REPLACE(@RequestedBy, N'PIPELINE:', N''), N'JOB', j.JOB_NAME, r.JOB_ID, N'ERROR', N'Kết thúc chạy tay',
           NULL, NULL, NULL, NULL, N'Lỗi: chưa được chạy - SDE đi cặp lỗi hoặc PA MASTER PIPELINE lỗi', @Now
    FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
    WHERE  r.JOB_ID = j.JOB_ID
      AND  r.REQUESTED_BY = @RequestedBy
      AND  r.STATUS = N'PENDING';
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS      = N'FAILED',
           FINISHED_AT = @Now,
           MESSAGE     = N'Lỗi: chưa được chạy - SDE đi cặp lỗi hoặc PA MASTER PIPELINE lỗi',
           UPDATED_AT  = @Now
    WHERE  REQUESTED_BY = @RequestedBy
      AND  STATUS = N'PENDING';
    SELECT COUNT(*) AS TOTAL_CNT,
           ISNULL(SUM(CASE WHEN STATUS = N'DONE' THEN 0 ELSE 1 END), 0) AS NOT_DONE_CNT,
           ISNULL(@Err, N'Xem ADF.PA_RUN_REQUEST và PA MASTER PIPELINE trên ADF Monitor') AS MESSAGE
    FROM   ADF.PA_RUN_REQUEST
    WHERE  REQUESTED_BY = @RequestedBy;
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

IF OBJECT_ID(N'ADF.PA_CHECK_EXCEL_HEADER', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_CHECK_EXCEL_HEADER;
GO
CREATE PROC ADF.PA_CHECK_EXCEL_HEADER @JobId [INT] AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Tgt      NVARCHAR(128);
    DECLARE @ColCnt   INT;
    DECLARE @i        INT;
    DECLARE @n        NVARCHAR(10);
    DECLARE @ExcelCol NVARCHAR(3);
    DECLARE @SrcCol   NVARCHAR(500);
    DECLARE @StgCol   NVARCHAR(300);
    DECLARE @Exp      NVARCHAR(1000);
    DECLARE @Norm     NVARCHAR(1000);
    DECLARE @Cmp      NVARCHAR(1500);
    DECLARE @List     NVARCHAR(4000);
    DECLARE @SelCols  NVARCHAR(MAX);
    DECLARE @SumMatch NVARCHAR(MAX);
    DECLARE @SumAny   NVARCHAR(MAX);
    DECLARE @MsgExpr  NVARCHAR(MAX);
    DECLARE @DelCond  NVARCHAR(MAX);
    DECLARE @Blank    NVARCHAR(MAX);
    DECLARE @Sql      NVARCHAR(MAX);
    DECLARE @MatchCnt INT;
    DECLARE @AnyCnt   INT;
    DECLARE @Bad      NVARCHAR(4000);
    DECLARE @Msg      NVARCHAR(2048);
    SET @Tgt    = (SELECT MAX(TGT_TABLE) FROM ADF.PA_JOB WHERE JOB_ID = @JobId AND STAGE_GROUP = N'SDE' AND SRC_TYPE = N'EXCEL');
    SET @ColCnt = (SELECT COUNT(*) FROM ADF.PA_JOB_COLUMN WHERE JOB_ID = @JobId);
    IF @Tgt IS NULL OR @Tgt NOT LIKE N'STG.%' OR OBJECT_ID(@Tgt) IS NULL
        THROW 50040, N'Không tìm thấy job SDE Excel, hoặc TGT_TABLE không phải bảng STG có thật.', 1;
    IF @ColCnt = 0
        THROW 50041, N'Job Excel chưa khai mapping trong ADF.PA_JOB_COLUMN.', 1;
    IF OBJECT_ID(N'tempdb..#Col') IS NOT NULL DROP TABLE #Col;
    CREATE TABLE #Col
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT UPPER(LTRIM(RTRIM(EXCEL_COL))) AS EXCEL_COL,
           LTRIM(RTRIM(SRC_COLUMN))       AS SRC_COLUMN,
           LTRIM(RTRIM(STG_COLUMN))       AS STG_COLUMN,
           CAST(ROW_NUMBER() OVER (ORDER BY LEN(LTRIM(RTRIM(EXCEL_COL))), UPPER(LTRIM(RTRIM(EXCEL_COL))), STG_COLUMN) AS INT) AS RN
    FROM   ADF.PA_JOB_COLUMN
    WHERE  JOB_ID = @JobId;
    SET @i        = 1;
    SET @List     = N'|';
    SET @SelCols  = N'';
    SET @SumMatch = N'0';
    SET @SumAny   = N'0';
    SET @MsgExpr  = N'CAST(N'''' AS NVARCHAR(MAX))';
    SET @DelCond  = N'1 = 1';
    SET @Blank    = N'1 = 1';
    WHILE @i <= @ColCnt
    BEGIN
        SET @n        = CAST(@i AS NVARCHAR(10));
        SET @ExcelCol = (SELECT MAX(EXCEL_COL)  FROM #Col WHERE RN = @i);
        SET @SrcCol   = (SELECT MAX(SRC_COLUMN) FROM #Col WHERE RN = @i);
        SET @StgCol   = (SELECT MAX(STG_COLUMN) FROM #Col WHERE RN = @i);
        SET @StgCol   = N'[' + REPLACE(@StgCol, N']', N']]') + N']';
        SET @Exp  = REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(@SrcCol, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), NCHAR(9), N''), N' ', N'');
        SET @Norm = N'REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(' + @StgCol + N', N''''), NCHAR(13), N''''), NCHAR(10), N''''), NCHAR(160), N''''), NCHAR(9), N''''), N'' '', N'''')';
        IF RIGHT(@Exp, 1) = N'*'
        BEGIN
            SET @Exp = LEFT(@Exp, LEN(@Exp) - 1);
            SET @Cmp = N'LEFT(@@, ' + CAST(LEN(@Exp) AS NVARCHAR(10)) + N') = N''' + REPLACE(@Exp, N'''', N'''''') + N'''';
        END
        ELSE
            SET @Cmp = N'@@ = N''' + REPLACE(@Exp, N'''', N'''''') + N'''';
        SET @List     = LEFT(@List + @Exp + N'|', 4000);
        SET @SelCols  = @SelCols + @Norm + N' AS C' + @n + N', ' + @StgCol + N' AS R' + @n + N', ';
        SET @SumMatch = @SumMatch + N' + CASE WHEN ' + REPLACE(@Cmp, N'@@', N'C' + @n) + N' THEN 1 ELSE 0 END';
        SET @SumAny   = @SumAny + N' + CASE WHEN C' + @n + N' <> N'''' AND CHARINDEX(N''|'' + C' + @n + N' + N''|'', L) > 0 THEN 1 ELSE 0 END';
        SET @MsgExpr  = @MsgExpr + N' + CASE WHEN ' + REPLACE(@Cmp, N'@@', N'C' + @n) + N' THEN N'''' ELSE N''Cột ' + @ExcelCol
                      + N': cần "' + REPLACE(LEFT(@SrcCol, 80), N'''', N'''''') + N'", đang là "'' + '
                      + N'LEFT(REPLACE(REPLACE(ISNULL(R' + @n + N', N''(trống)''), NCHAR(13), N''''), NCHAR(10), N'' ''), 60) + N''"; '' END';
        SET @DelCond  = @DelCond + N' AND ' + REPLACE(@Cmp, N'@@', @Norm);
        SET @Blank    = @Blank + N' AND ' + @Norm + N' = N''''';
        SET @i        = @i + 1;
    END
    IF OBJECT_ID(N'tempdb..#Res') IS NOT NULL DROP TABLE #Res;
    CREATE TABLE #Res
    (
        MATCH_CNT INT            NULL,
        ANY_CNT   INT            NULL,
        MSG       NVARCHAR(4000) NULL
    )
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
    SET @Sql = N'INSERT INTO #Res (MATCH_CNT, ANY_CNT, MSG)
SELECT z.MATCH_CNT, z.ANY_CNT, z.MSG
FROM  (SELECT TOP 1 y.MATCH_CNT, y.ANY_CNT, y.MSG
       FROM  (SELECT ' + @SumMatch + N' AS MATCH_CNT, ' + @SumAny + N' AS ANY_CNT, LEFT(' + @MsgExpr + N', 4000) AS MSG
              FROM  (SELECT ' + @SelCols + N'N''' + REPLACE(@List, N'''', N'''''') + N''' AS L FROM ' + @Tgt + N') AS x) AS y
       ORDER BY y.MATCH_CNT DESC, y.ANY_CNT DESC) AS z;';
    EXEC (@Sql);
    SET @MatchCnt = (SELECT MAX(MATCH_CNT) FROM #Res);
    SET @AnyCnt   = (SELECT MAX(ANY_CNT) FROM #Res);
    SET @Bad      = (SELECT MAX(MSG) FROM #Res);
    DROP TABLE #Res;
    DROP TABLE #Col;
    IF @MatchCnt IS NULL
        THROW 50042, N'Sheet không có dữ liệu: kiểm tra SRC_SHEET, SRC_START_CELL trong ADF.PA_JOB.', 1;
    IF @MatchCnt < @ColCnt AND @MatchCnt = 0 AND @AnyCnt = 0
        THROW 50043, N'Không tìm thấy dòng tiêu đề: kiểm tra SRC_SHEET, SRC_START_CELL trong ADF.PA_JOB (ô bắt đầu phải nằm ở dòng tiêu đề).', 1;
    IF @MatchCnt < @ColCnt
    BEGIN
        SET @Msg = LEFT(N'Tiêu đề Excel lệch ' + CAST(@ColCnt - @MatchCnt AS NVARCHAR(10)) + N'/' + CAST(@ColCnt AS NVARCHAR(10))
                        + N' cột so với ADF.PA_JOB_COLUMN. ' + ISNULL(@Bad, N''), 2000);
        THROW 50044, @Msg, 1;
    END
    SET @Sql = N'DELETE FROM ' + @Tgt + N' WHERE (' + @DelCond + N') OR (' + @Blank + N');';
    EXEC (@Sql);
END
GO

IF OBJECT_ID(N'ADF.PA_SET_FILE_KEY', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_SET_FILE_KEY;
GO
CREATE PROC ADF.PA_SET_FILE_KEY @RequestId [BIGINT], @FileKey [NVARCHAR](1000) AS
BEGIN
    SET NOCOUNT ON;
    UPDATE ADF.PA_RUN_REQUEST
    SET    SRC_FILE_KEY = NULLIF(@FileKey, N''),
           UPDATED_AT   = SYSDATETIME()
    WHERE  REQUEST_ID = @RequestId;
END
GO

IF OBJECT_ID(N'ADF.PA_SKIP_RUN_REQUEST', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_SKIP_RUN_REQUEST;
GO
CREATE PROC ADF.PA_SKIP_RUN_REQUEST @RequestId [BIGINT] AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now     DATETIME2(0);
    DECLARE @Msg     NVARCHAR(200);
    DECLARE @JobId   INT;
    DECLARE @RunDate DATE;
    DECLARE @RunId   NVARCHAR(100);
    SET @Now     = SYSDATETIME();
    SET @Msg     = N'Bỏ qua: file không đổi từ lần nạp thành công trước';
    SET @JobId   = (SELECT MAX(JOB_ID)   FROM ADF.PA_RUN_REQUEST WHERE REQUEST_ID = @RequestId AND STATUS = N'RUNNING');
    SET @RunDate = (SELECT MAX(RUN_DATE) FROM ADF.PA_RUN_REQUEST WHERE REQUEST_ID = @RequestId AND STATUS = N'RUNNING');
    SET @RunId   = (SELECT MAX(RUN_ID)   FROM ADF.PA_RUN_REQUEST WHERE REQUEST_ID = @RequestId AND STATUS = N'RUNNING');
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS      = N'SKIPPED',
           RUN_ID      = @RunId,
           STARTED_AT  = ISNULL(STARTED_AT, @Now),
           FINISHED_AT = @Now,
           MESSAGE     = @Msg,
           UPDATED_AT  = @Now
    WHERE  @JobId IS NOT NULL
      AND  (   (REQUEST_ID = @RequestId AND STATUS = N'RUNNING')
            OR (JOB_ID = @JobId + 100 AND RUN_DATE = @RunDate AND STATUS = N'PENDING' AND REQUEST_TYPE = N'SCHEDULE'));
    INSERT INTO ADF.PA_LOG
          (RUN_ID, LOG_SOURCE, SOURCE_NAME, JOB_ID, LOG_TYPE, STEP_NAME,
           ROW_CNT, DUP_KEY_CNT, DUP_ROW_CNT, ERROR_CODE, MESSAGE, LOGGED_AT)
    SELECT @RunId, N'JOB', j.JOB_NAME, j.JOB_ID, N'SUCCESS', N'Kiểm tra file Excel',
           NULL, NULL, NULL, NULL, @Msg, @Now
    FROM   ADF.PA_JOB AS j
    WHERE  j.JOB_ID = @JobId;
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_COMPETITOR_SKU', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_COMPETITOR_SKU;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_COMPETITOR_SKU] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_COMPETITOR_SKU_DS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_COMPETITOR_SKU_DS
                         WHERE [CompInvtID] IS NULL
                            OR LTRIM(RTRIM([CompInvtID])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không đánh dấu xóa toàn bộ bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([CompInvtID]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_COMPETITOR_SKU_DS AS s
        GROUP BY s.[CompInvtID]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_COMPETITOR_SKU', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[CompInvtID], x.[CompInvtName], x.[CompID], x.[CompName], x.[Unit], x.[Status],
               x.[StatusCode]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[CompInvtID]
                                      ORDER BY s.[CompInvtName], s.[CompID], s.[CompName], s.[Unit], s.[Status],
                                               s.[StatusCode]) AS RowNo
            FROM STG.PA_COMPETITOR_SKU_DS AS s
        ) AS x
        WHERE x.RowNo = 1;
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_COMPETITOR_SKU_D
        SET    [CompInvtName] = s.[CompInvtName],
               [CompID] = s.[CompID],
               [CompName] = s.[CompName],
               [Unit] = s.[Unit],
               [Status] = s.[Status],
               [StatusCode] = s.[StatusCode],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_COMPETITOR_SKU_D.[CompInvtID] = s.[CompInvtID]
          AND (   DWH.PA_COMPETITOR_SKU_D.IsDeleted = 1
               OR  (   DWH.PA_COMPETITOR_SKU_D.[CompInvtName] <> s.[CompInvtName]
               OR (DWH.PA_COMPETITOR_SKU_D.[CompInvtName] IS NULL AND s.[CompInvtName] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[CompInvtName] IS NOT NULL AND s.[CompInvtName] IS NULL) )
               OR  (   DWH.PA_COMPETITOR_SKU_D.[CompID] <> s.[CompID]
               OR (DWH.PA_COMPETITOR_SKU_D.[CompID] IS NULL AND s.[CompID] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[CompID] IS NOT NULL AND s.[CompID] IS NULL) )
               OR  (   DWH.PA_COMPETITOR_SKU_D.[CompName] <> s.[CompName]
               OR (DWH.PA_COMPETITOR_SKU_D.[CompName] IS NULL AND s.[CompName] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[CompName] IS NOT NULL AND s.[CompName] IS NULL) )
               OR  (   DWH.PA_COMPETITOR_SKU_D.[Unit] <> s.[Unit]
               OR (DWH.PA_COMPETITOR_SKU_D.[Unit] IS NULL AND s.[Unit] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[Unit] IS NOT NULL AND s.[Unit] IS NULL) )
               OR  (   DWH.PA_COMPETITOR_SKU_D.[Status] <> s.[Status]
               OR (DWH.PA_COMPETITOR_SKU_D.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_COMPETITOR_SKU_D.[StatusCode] <> s.[StatusCode]
               OR (DWH.PA_COMPETITOR_SKU_D.[StatusCode] IS NULL AND s.[StatusCode] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[StatusCode] IS NOT NULL AND s.[StatusCode] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_COMPETITOR_SKU_D
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[CompInvtID] = DWH.PA_COMPETITOR_SKU_D.[CompInvtID]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_COMPETITOR_SKU_D
              ([CompInvtID], [CompInvtName], [CompID], [CompName], [Unit], [Status], [StatusCode], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[CompInvtID], s.[CompInvtName], s.[CompID], s.[CompName], s.[Unit], s.[Status], s.[StatusCode], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_COMPETITOR_SKU_D AS t
                           WHERE t.[CompInvtID] = s.[CompInvtID]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_COMPETITOR_SKU', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_SKU', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_SKU;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_SKU] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_SKU_DS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_SKU_DS
                         WHERE [InvtID] IS NULL
                            OR LTRIM(RTRIM([InvtID])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không đánh dấu xóa toàn bộ bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([InvtID]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_SKU_DS AS s
        GROUP BY s.[InvtID]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SKU', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[ClassID], x.[InvtID], x.[InvtName], x.[NameForSales], x.[StockingUnit], x.[SalesUnit],
               x.[ReportUnit], x.[CompanyName], x.[CategoryName], x.[SubCatName], x.[BrandName], x.[PackType],
               x.[PackSize], x.[Capacity], x.[SKUCode], x.[SKUName], x.[Status], x.[SubCatCode],
               x.[BrandCode], x.[StatusCode]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[InvtID]
                                      ORDER BY s.[ClassID], s.[InvtName], s.[NameForSales], s.[StockingUnit], s.[SalesUnit],
                                               s.[ReportUnit], s.[CompanyName], s.[CategoryName], s.[SubCatName], s.[BrandName],
                                               s.[PackType], s.[PackSize], s.[Capacity], s.[SKUCode], s.[SKUName],
                                               s.[Status], s.[SubCatCode], s.[BrandCode], s.[StatusCode]) AS RowNo
            FROM STG.PA_SKU_DS AS s
        ) AS x
        WHERE x.RowNo = 1;
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_SKU_D
        SET    [ClassID] = s.[ClassID],
               [InvtName] = s.[InvtName],
               [NameForSales] = s.[NameForSales],
               [StockingUnit] = s.[StockingUnit],
               [SalesUnit] = s.[SalesUnit],
               [ReportUnit] = s.[ReportUnit],
               [CompanyName] = s.[CompanyName],
               [CategoryName] = s.[CategoryName],
               [SubCatName] = s.[SubCatName],
               [BrandName] = s.[BrandName],
               [PackType] = s.[PackType],
               [PackSize] = s.[PackSize],
               [Capacity] = s.[Capacity],
               [SKUCode] = s.[SKUCode],
               [SKUName] = s.[SKUName],
               [Status] = s.[Status],
               [SubCatCode] = s.[SubCatCode],
               [BrandCode] = s.[BrandCode],
               [StatusCode] = s.[StatusCode],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_SKU_D.[InvtID] = s.[InvtID]
          AND (   DWH.PA_SKU_D.IsDeleted = 1
               OR  (   DWH.PA_SKU_D.[ClassID] <> s.[ClassID]
               OR (DWH.PA_SKU_D.[ClassID] IS NULL AND s.[ClassID] IS NOT NULL)
               OR (DWH.PA_SKU_D.[ClassID] IS NOT NULL AND s.[ClassID] IS NULL) )
               OR  (   DWH.PA_SKU_D.[InvtName] <> s.[InvtName]
               OR (DWH.PA_SKU_D.[InvtName] IS NULL AND s.[InvtName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[InvtName] IS NOT NULL AND s.[InvtName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[NameForSales] <> s.[NameForSales]
               OR (DWH.PA_SKU_D.[NameForSales] IS NULL AND s.[NameForSales] IS NOT NULL)
               OR (DWH.PA_SKU_D.[NameForSales] IS NOT NULL AND s.[NameForSales] IS NULL) )
               OR  (   DWH.PA_SKU_D.[StockingUnit] <> s.[StockingUnit]
               OR (DWH.PA_SKU_D.[StockingUnit] IS NULL AND s.[StockingUnit] IS NOT NULL)
               OR (DWH.PA_SKU_D.[StockingUnit] IS NOT NULL AND s.[StockingUnit] IS NULL) )
               OR  (   DWH.PA_SKU_D.[SalesUnit] <> s.[SalesUnit]
               OR (DWH.PA_SKU_D.[SalesUnit] IS NULL AND s.[SalesUnit] IS NOT NULL)
               OR (DWH.PA_SKU_D.[SalesUnit] IS NOT NULL AND s.[SalesUnit] IS NULL) )
               OR  (   DWH.PA_SKU_D.[ReportUnit] <> s.[ReportUnit]
               OR (DWH.PA_SKU_D.[ReportUnit] IS NULL AND s.[ReportUnit] IS NOT NULL)
               OR (DWH.PA_SKU_D.[ReportUnit] IS NOT NULL AND s.[ReportUnit] IS NULL) )
               OR  (   DWH.PA_SKU_D.[CompanyName] <> s.[CompanyName]
               OR (DWH.PA_SKU_D.[CompanyName] IS NULL AND s.[CompanyName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[CompanyName] IS NOT NULL AND s.[CompanyName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[CategoryName] <> s.[CategoryName]
               OR (DWH.PA_SKU_D.[CategoryName] IS NULL AND s.[CategoryName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[CategoryName] IS NOT NULL AND s.[CategoryName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[SubCatName] <> s.[SubCatName]
               OR (DWH.PA_SKU_D.[SubCatName] IS NULL AND s.[SubCatName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[SubCatName] IS NOT NULL AND s.[SubCatName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[BrandName] <> s.[BrandName]
               OR (DWH.PA_SKU_D.[BrandName] IS NULL AND s.[BrandName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[BrandName] IS NOT NULL AND s.[BrandName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[PackType] <> s.[PackType]
               OR (DWH.PA_SKU_D.[PackType] IS NULL AND s.[PackType] IS NOT NULL)
               OR (DWH.PA_SKU_D.[PackType] IS NOT NULL AND s.[PackType] IS NULL) )
               OR  (   DWH.PA_SKU_D.[PackSize] <> s.[PackSize]
               OR (DWH.PA_SKU_D.[PackSize] IS NULL AND s.[PackSize] IS NOT NULL)
               OR (DWH.PA_SKU_D.[PackSize] IS NOT NULL AND s.[PackSize] IS NULL) )
               OR  (   DWH.PA_SKU_D.[Capacity] <> s.[Capacity]
               OR (DWH.PA_SKU_D.[Capacity] IS NULL AND s.[Capacity] IS NOT NULL)
               OR (DWH.PA_SKU_D.[Capacity] IS NOT NULL AND s.[Capacity] IS NULL) )
               OR  (   DWH.PA_SKU_D.[SKUCode] <> s.[SKUCode]
               OR (DWH.PA_SKU_D.[SKUCode] IS NULL AND s.[SKUCode] IS NOT NULL)
               OR (DWH.PA_SKU_D.[SKUCode] IS NOT NULL AND s.[SKUCode] IS NULL) )
               OR  (   DWH.PA_SKU_D.[SKUName] <> s.[SKUName]
               OR (DWH.PA_SKU_D.[SKUName] IS NULL AND s.[SKUName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[SKUName] IS NOT NULL AND s.[SKUName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[Status] <> s.[Status]
               OR (DWH.PA_SKU_D.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_SKU_D.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_SKU_D.[SubCatCode] <> s.[SubCatCode]
               OR (DWH.PA_SKU_D.[SubCatCode] IS NULL AND s.[SubCatCode] IS NOT NULL)
               OR (DWH.PA_SKU_D.[SubCatCode] IS NOT NULL AND s.[SubCatCode] IS NULL) )
               OR  (   DWH.PA_SKU_D.[BrandCode] <> s.[BrandCode]
               OR (DWH.PA_SKU_D.[BrandCode] IS NULL AND s.[BrandCode] IS NOT NULL)
               OR (DWH.PA_SKU_D.[BrandCode] IS NOT NULL AND s.[BrandCode] IS NULL) )
               OR  (   DWH.PA_SKU_D.[StatusCode] <> s.[StatusCode]
               OR (DWH.PA_SKU_D.[StatusCode] IS NULL AND s.[StatusCode] IS NOT NULL)
               OR (DWH.PA_SKU_D.[StatusCode] IS NOT NULL AND s.[StatusCode] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_SKU_D
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[InvtID] = DWH.PA_SKU_D.[InvtID]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_SKU_D
              ([ClassID], [InvtID], [InvtName], [NameForSales], [StockingUnit], [SalesUnit], [ReportUnit], [CompanyName], [CategoryName], [SubCatName], [BrandName], [PackType], [PackSize], [Capacity], [SKUCode], [SKUName], [Status], [SubCatCode], [BrandCode], [StatusCode], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[ClassID], s.[InvtID], s.[InvtName], s.[NameForSales], s.[StockingUnit], s.[SalesUnit], s.[ReportUnit], s.[CompanyName], s.[CategoryName], s.[SubCatName], s.[BrandName], s.[PackType], s.[PackSize], s.[Capacity], s.[SKUCode], s.[SKUName], s.[Status], s.[SubCatCode], s.[BrandCode], s.[StatusCode], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_SKU_D AS t
                           WHERE t.[InvtID] = s.[InvtID]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SKU', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_SURVEY', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_SURVEY;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_SURVEY] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @ScopeFrom DATE;
    DECLARE @ScopeTo   DATE;
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_SURVEY_FS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_SURVEY_FS
                         WHERE [SurveyDate] IS NULL
                            OR [PACode] IS NULL
                            OR [SurveyCode] IS NULL
                            OR [SurveyTime] IS NULL
                            OR [NoQuestions] IS NULL
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([SurveyCode])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([SurveyDate], [PACode], [SurveyCode], [SurveyTime], [NoQuestions]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_SURVEY_FS AS s
        GROUP BY s.[SurveyDate], s.[PACode], s.[SurveyCode], ISNULL(s.[CustId], N''), s.[SurveyTime], s.[NoQuestions]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SURVEY', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[SalesAreaCode], x.[SalesAreaName], x.[BranchCode], x.[BranchName], x.[ProvinceCode], x.[ProvinceName],
               x.[DistrictCode], x.[DistrictName], x.[PACode], x.[PAName], x.[PAType], x.[PALCode],
               x.[PALName], x.[PASCode], x.[PASName], x.[CustId], x.[CustName], x.[ConsumerName],
               x.[Phone], x.[ContactName], x.[Email], x.[Territory], x.[Addr], x.[Note],
               x.[SurveyDate], x.[SurveyTime], x.[SurveyCode], x.[SurveyName], x.[NoQuestions], x.[Question],
               x.[Answers]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[SurveyDate], s.[PACode], s.[SurveyCode], ISNULL(s.[CustId], N''), s.[SurveyTime], s.[NoQuestions]
                                      ORDER BY s.[SalesAreaCode], s.[SalesAreaName], s.[BranchCode], s.[BranchName], s.[ProvinceCode],
                                               s.[ProvinceName], s.[DistrictCode], s.[DistrictName], s.[PAName], s.[PAType],
                                               s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[CustName],
                                               s.[ConsumerName], s.[Phone], s.[ContactName], s.[Email], s.[Territory]) AS RowNo
            FROM STG.PA_SURVEY_FS AS s
        ) AS x
        WHERE x.RowNo = 1;
        SET @ScopeFrom = (SELECT MIN([SurveyDate]) FROM STG.PA_SURVEY_FS);
        SET @ScopeTo   = (SELECT MAX([SurveyDate]) FROM STG.PA_SURVEY_FS);
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_SURVEY_F
        SET    [SalesAreaCode] = s.[SalesAreaCode],
               [SalesAreaName] = s.[SalesAreaName],
               [BranchCode] = s.[BranchCode],
               [BranchName] = s.[BranchName],
               [ProvinceCode] = s.[ProvinceCode],
               [ProvinceName] = s.[ProvinceName],
               [DistrictCode] = s.[DistrictCode],
               [DistrictName] = s.[DistrictName],
               [PAName] = s.[PAName],
               [PAType] = s.[PAType],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [CustName] = s.[CustName],
               [ConsumerName] = s.[ConsumerName],
               [Phone] = s.[Phone],
               [ContactName] = s.[ContactName],
               [Email] = s.[Email],
               [Territory] = s.[Territory],
               [Addr] = s.[Addr],
               [Note] = s.[Note],
               [SurveyName] = s.[SurveyName],
               [Question] = s.[Question],
               [Answers] = s.[Answers],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_SURVEY_F.[SurveyDate] = s.[SurveyDate]
          AND DWH.PA_SURVEY_F.[PACode] = s.[PACode]
          AND DWH.PA_SURVEY_F.[SurveyCode] = s.[SurveyCode]
          AND ISNULL(DWH.PA_SURVEY_F.[CustId], N'') = ISNULL(s.[CustId], N'')
          AND DWH.PA_SURVEY_F.[SurveyTime] = s.[SurveyTime]
          AND DWH.PA_SURVEY_F.[NoQuestions] = s.[NoQuestions]
          AND (   DWH.PA_SURVEY_F.IsDeleted = 1
               OR  (   DWH.PA_SURVEY_F.[SalesAreaCode] <> s.[SalesAreaCode]
               OR (DWH.PA_SURVEY_F.[SalesAreaCode] IS NULL AND s.[SalesAreaCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[SalesAreaCode] IS NOT NULL AND s.[SalesAreaCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[SalesAreaName] <> s.[SalesAreaName]
               OR (DWH.PA_SURVEY_F.[SalesAreaName] IS NULL AND s.[SalesAreaName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[SalesAreaName] IS NOT NULL AND s.[SalesAreaName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[BranchCode] <> s.[BranchCode]
               OR (DWH.PA_SURVEY_F.[BranchCode] IS NULL AND s.[BranchCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[BranchCode] IS NOT NULL AND s.[BranchCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[BranchName] <> s.[BranchName]
               OR (DWH.PA_SURVEY_F.[BranchName] IS NULL AND s.[BranchName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[BranchName] IS NOT NULL AND s.[BranchName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_SURVEY_F.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[ProvinceName] <> s.[ProvinceName]
               OR (DWH.PA_SURVEY_F.[ProvinceName] IS NULL AND s.[ProvinceName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[ProvinceName] IS NOT NULL AND s.[ProvinceName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_SURVEY_F.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[DistrictName] <> s.[DistrictName]
               OR (DWH.PA_SURVEY_F.[DistrictName] IS NULL AND s.[DistrictName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[DistrictName] IS NOT NULL AND s.[DistrictName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PAName] <> s.[PAName]
               OR (DWH.PA_SURVEY_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PAType] <> s.[PAType]
               OR (DWH.PA_SURVEY_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_SURVEY_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PALName] <> s.[PALName]
               OR (DWH.PA_SURVEY_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_SURVEY_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PASName] <> s.[PASName]
               OR (DWH.PA_SURVEY_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[CustName] <> s.[CustName]
               OR (DWH.PA_SURVEY_F.[CustName] IS NULL AND s.[CustName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[CustName] IS NOT NULL AND s.[CustName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[ConsumerName] <> s.[ConsumerName]
               OR (DWH.PA_SURVEY_F.[ConsumerName] IS NULL AND s.[ConsumerName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[ConsumerName] IS NOT NULL AND s.[ConsumerName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Phone] <> s.[Phone]
               OR (DWH.PA_SURVEY_F.[Phone] IS NULL AND s.[Phone] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Phone] IS NOT NULL AND s.[Phone] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[ContactName] <> s.[ContactName]
               OR (DWH.PA_SURVEY_F.[ContactName] IS NULL AND s.[ContactName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[ContactName] IS NOT NULL AND s.[ContactName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Email] <> s.[Email]
               OR (DWH.PA_SURVEY_F.[Email] IS NULL AND s.[Email] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Email] IS NOT NULL AND s.[Email] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Territory] <> s.[Territory]
               OR (DWH.PA_SURVEY_F.[Territory] IS NULL AND s.[Territory] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Territory] IS NOT NULL AND s.[Territory] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Addr] <> s.[Addr]
               OR (DWH.PA_SURVEY_F.[Addr] IS NULL AND s.[Addr] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Addr] IS NOT NULL AND s.[Addr] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Note] <> s.[Note]
               OR (DWH.PA_SURVEY_F.[Note] IS NULL AND s.[Note] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Note] IS NOT NULL AND s.[Note] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[SurveyName] <> s.[SurveyName]
               OR (DWH.PA_SURVEY_F.[SurveyName] IS NULL AND s.[SurveyName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[SurveyName] IS NOT NULL AND s.[SurveyName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Question] <> s.[Question]
               OR (DWH.PA_SURVEY_F.[Question] IS NULL AND s.[Question] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Question] IS NOT NULL AND s.[Question] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Answers] <> s.[Answers]
               OR (DWH.PA_SURVEY_F.[Answers] IS NULL AND s.[Answers] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Answers] IS NOT NULL AND s.[Answers] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_SURVEY_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_SURVEY_F.[SurveyDate] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[SurveyDate] = DWH.PA_SURVEY_F.[SurveyDate]
                             AND s.[PACode] = DWH.PA_SURVEY_F.[PACode]
                             AND s.[SurveyCode] = DWH.PA_SURVEY_F.[SurveyCode]
                             AND ISNULL(s.[CustId], N'') = ISNULL(DWH.PA_SURVEY_F.[CustId], N'')
                             AND s.[SurveyTime] = DWH.PA_SURVEY_F.[SurveyTime]
                             AND s.[NoQuestions] = DWH.PA_SURVEY_F.[NoQuestions]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_SURVEY_F
              ([SalesAreaCode], [SalesAreaName], [BranchCode], [BranchName], [ProvinceCode], [ProvinceName], [DistrictCode], [DistrictName], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [CustId], [CustName], [ConsumerName], [Phone], [ContactName], [Email], [Territory], [Addr], [Note], [SurveyDate], [SurveyTime], [SurveyCode], [SurveyName], [NoQuestions], [Question], [Answers], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[SalesAreaCode], s.[SalesAreaName], s.[BranchCode], s.[BranchName], s.[ProvinceCode], s.[ProvinceName], s.[DistrictCode], s.[DistrictName], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[CustId], s.[CustName], s.[ConsumerName], s.[Phone], s.[ContactName], s.[Email], s.[Territory], s.[Addr], s.[Note], s.[SurveyDate], s.[SurveyTime], s.[SurveyCode], s.[SurveyName], s.[NoQuestions], s.[Question], s.[Answers], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_SURVEY_F AS t
                           WHERE t.[SurveyDate] = s.[SurveyDate]
                             AND t.[PACode] = s.[PACode]
                             AND t.[SurveyCode] = s.[SurveyCode]
                             AND ISNULL(t.[CustId], N'') = ISNULL(s.[CustId], N'')
                             AND t.[SurveyTime] = s.[SurveyTime]
                             AND t.[NoQuestions] = s.[NoQuestions]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SURVEY', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_PA_LIST_MONTHLY', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_PA_LIST_MONTHLY;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_PA_LIST_MONTHLY] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @ScopeFrom CHAR(6);
    DECLARE @ScopeTo   CHAR(6);
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_PA_LIST_MONTHLY_FS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_PA_LIST_MONTHLY_FS
                         WHERE [Cycle] IS NULL
                            OR [UserName] IS NULL
                            OR LTRIM(RTRIM([Cycle])) = N''
                            OR LTRIM(RTRIM([UserName])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([Cycle], [UserName]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_PA_LIST_MONTHLY_FS AS s
        GROUP BY s.[Cycle], s.[UserName]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_PA_LIST_MONTHLY', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[Cycle], x.[ReportYear], x.[ReportMonth], x.[SalesRegion], x.[SalesArea], x.[Province],
               x.[District], x.[PASupCode], x.[PASupName], x.[PALeaderCode], x.[PALeaderName], x.[PAType],
               x.[UserName], x.[FirstName], x.[Status], x.[PAAddress], x.[Tel], x.[Email],
               x.[CpnyName], x.[CpnyAddress], x.[StartWork], x.[EndWork], x.[LastUpdate], x.[Education],
               x.[Gender], x.[WorkExperience], x.[ContractType], x.[Grading], x.[JoinDate], x.[BirthDay],
               x.[Age], x.[Image], x.[NbrPAin], x.[NbrPAout], x.[InactiveReason], x.[DataSource],
               x.[RegionCode], x.[Territory], x.[State], x.[DistrictCode], x.[CpnyID]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[Cycle], s.[UserName]
                                      ORDER BY s.[ReportYear], s.[ReportMonth], s.[SalesRegion], s.[SalesArea], s.[PASupCode],
                                               s.[PASupName], s.[PALeaderCode], s.[PALeaderName], s.[PAType], s.[FirstName],
                                               s.[Status], s.[Tel], s.[Email], s.[CpnyName], s.[StartWork],
                                               s.[EndWork], s.[LastUpdate], s.[Education], s.[Gender], s.[WorkExperience],
                                               s.[ContractType], s.[Grading], s.[JoinDate], s.[BirthDay], s.[Age],
                                               s.[NbrPAin], s.[NbrPAout], s.[InactiveReason], s.[DataSource], s.[RegionCode],
                                               s.[Territory]) AS RowNo
            FROM STG.PA_PA_LIST_MONTHLY_FS AS s
        ) AS x
        WHERE x.RowNo = 1;
        SET @ScopeFrom = (SELECT MIN([Cycle]) FROM STG.PA_PA_LIST_MONTHLY_FS);
        SET @ScopeTo   = (SELECT MAX([Cycle]) FROM STG.PA_PA_LIST_MONTHLY_FS);
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_PA_LIST_MONTHLY_F
        SET    [ReportYear] = s.[ReportYear],
               [ReportMonth] = s.[ReportMonth],
               [SalesRegion] = s.[SalesRegion],
               [SalesArea] = s.[SalesArea],
               [Province] = s.[Province],
               [District] = s.[District],
               [PASupCode] = s.[PASupCode],
               [PASupName] = s.[PASupName],
               [PALeaderCode] = s.[PALeaderCode],
               [PALeaderName] = s.[PALeaderName],
               [PAType] = s.[PAType],
               [FirstName] = s.[FirstName],
               [Status] = s.[Status],
               [PAAddress] = s.[PAAddress],
               [Tel] = s.[Tel],
               [Email] = s.[Email],
               [CpnyName] = s.[CpnyName],
               [CpnyAddress] = s.[CpnyAddress],
               [StartWork] = s.[StartWork],
               [EndWork] = s.[EndWork],
               [LastUpdate] = s.[LastUpdate],
               [Education] = s.[Education],
               [Gender] = s.[Gender],
               [WorkExperience] = s.[WorkExperience],
               [ContractType] = s.[ContractType],
               [Grading] = s.[Grading],
               [JoinDate] = s.[JoinDate],
               [BirthDay] = s.[BirthDay],
               [Age] = s.[Age],
               [Image] = s.[Image],
               [NbrPAin] = s.[NbrPAin],
               [NbrPAout] = s.[NbrPAout],
               [InactiveReason] = s.[InactiveReason],
               [DataSource] = s.[DataSource],
               [RegionCode] = s.[RegionCode],
               [Territory] = s.[Territory],
               [State] = s.[State],
               [DistrictCode] = s.[DistrictCode],
               [CpnyID] = s.[CpnyID],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_PA_LIST_MONTHLY_F.[Cycle] = s.[Cycle]
          AND DWH.PA_PA_LIST_MONTHLY_F.[UserName] = s.[UserName]
          AND (   DWH.PA_PA_LIST_MONTHLY_F.IsDeleted = 1
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[ReportYear] <> s.[ReportYear]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ReportYear] IS NULL AND s.[ReportYear] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ReportYear] IS NOT NULL AND s.[ReportYear] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[ReportMonth] <> s.[ReportMonth]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ReportMonth] IS NULL AND s.[ReportMonth] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ReportMonth] IS NOT NULL AND s.[ReportMonth] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[SalesRegion] <> s.[SalesRegion]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[SalesRegion] IS NULL AND s.[SalesRegion] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[SalesRegion] IS NOT NULL AND s.[SalesRegion] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[SalesArea] <> s.[SalesArea]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[SalesArea] IS NULL AND s.[SalesArea] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[SalesArea] IS NOT NULL AND s.[SalesArea] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Province] <> s.[Province]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[District] <> s.[District]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[District] IS NULL AND s.[District] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[District] IS NOT NULL AND s.[District] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PASupCode] <> s.[PASupCode]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PASupCode] IS NULL AND s.[PASupCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PASupCode] IS NOT NULL AND s.[PASupCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PASupName] <> s.[PASupName]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PASupName] IS NULL AND s.[PASupName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PASupName] IS NOT NULL AND s.[PASupName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PALeaderCode] <> s.[PALeaderCode]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PALeaderCode] IS NULL AND s.[PALeaderCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PALeaderCode] IS NOT NULL AND s.[PALeaderCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PALeaderName] <> s.[PALeaderName]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PALeaderName] IS NULL AND s.[PALeaderName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PALeaderName] IS NOT NULL AND s.[PALeaderName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PAType] <> s.[PAType]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[FirstName] <> s.[FirstName]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[FirstName] IS NULL AND s.[FirstName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[FirstName] IS NOT NULL AND s.[FirstName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Status] <> s.[Status]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PAAddress] <> s.[PAAddress]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PAAddress] IS NULL AND s.[PAAddress] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PAAddress] IS NOT NULL AND s.[PAAddress] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Tel] <> s.[Tel]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Tel] IS NULL AND s.[Tel] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Tel] IS NOT NULL AND s.[Tel] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Email] <> s.[Email]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Email] IS NULL AND s.[Email] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Email] IS NOT NULL AND s.[Email] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[CpnyName] <> s.[CpnyName]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyName] IS NULL AND s.[CpnyName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyName] IS NOT NULL AND s.[CpnyName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[CpnyAddress] <> s.[CpnyAddress]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyAddress] IS NULL AND s.[CpnyAddress] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyAddress] IS NOT NULL AND s.[CpnyAddress] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[StartWork] <> s.[StartWork]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[StartWork] IS NULL AND s.[StartWork] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[StartWork] IS NOT NULL AND s.[StartWork] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[EndWork] <> s.[EndWork]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[EndWork] IS NULL AND s.[EndWork] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[EndWork] IS NOT NULL AND s.[EndWork] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[LastUpdate] <> s.[LastUpdate]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[LastUpdate] IS NULL AND s.[LastUpdate] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[LastUpdate] IS NOT NULL AND s.[LastUpdate] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Education] <> s.[Education]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Education] IS NULL AND s.[Education] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Education] IS NOT NULL AND s.[Education] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Gender] <> s.[Gender]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Gender] IS NULL AND s.[Gender] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Gender] IS NOT NULL AND s.[Gender] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[WorkExperience] <> s.[WorkExperience]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[WorkExperience] IS NULL AND s.[WorkExperience] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[WorkExperience] IS NOT NULL AND s.[WorkExperience] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[ContractType] <> s.[ContractType]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ContractType] IS NULL AND s.[ContractType] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ContractType] IS NOT NULL AND s.[ContractType] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Grading] <> s.[Grading]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Grading] IS NULL AND s.[Grading] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Grading] IS NOT NULL AND s.[Grading] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[JoinDate] <> s.[JoinDate]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[JoinDate] IS NULL AND s.[JoinDate] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[JoinDate] IS NOT NULL AND s.[JoinDate] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[BirthDay] <> s.[BirthDay]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[BirthDay] IS NULL AND s.[BirthDay] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[BirthDay] IS NOT NULL AND s.[BirthDay] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Age] <> s.[Age]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Age] IS NULL AND s.[Age] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Age] IS NOT NULL AND s.[Age] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Image] <> s.[Image]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Image] IS NULL AND s.[Image] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Image] IS NOT NULL AND s.[Image] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[NbrPAin] <> s.[NbrPAin]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[NbrPAin] IS NULL AND s.[NbrPAin] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[NbrPAin] IS NOT NULL AND s.[NbrPAin] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[NbrPAout] <> s.[NbrPAout]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[NbrPAout] IS NULL AND s.[NbrPAout] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[NbrPAout] IS NOT NULL AND s.[NbrPAout] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[InactiveReason] <> s.[InactiveReason]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[InactiveReason] IS NULL AND s.[InactiveReason] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[InactiveReason] IS NOT NULL AND s.[InactiveReason] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[DataSource] <> s.[DataSource]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[DataSource] IS NULL AND s.[DataSource] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[DataSource] IS NOT NULL AND s.[DataSource] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[RegionCode] <> s.[RegionCode]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[RegionCode] IS NULL AND s.[RegionCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[RegionCode] IS NOT NULL AND s.[RegionCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Territory] <> s.[Territory]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Territory] IS NULL AND s.[Territory] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Territory] IS NOT NULL AND s.[Territory] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[State] <> s.[State]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[State] IS NULL AND s.[State] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[State] IS NOT NULL AND s.[State] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[CpnyID] <> s.[CpnyID]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyID] IS NULL AND s.[CpnyID] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyID] IS NOT NULL AND s.[CpnyID] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_PA_LIST_MONTHLY_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_PA_LIST_MONTHLY_F.[Cycle] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[Cycle] = DWH.PA_PA_LIST_MONTHLY_F.[Cycle]
                             AND s.[UserName] = DWH.PA_PA_LIST_MONTHLY_F.[UserName]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_PA_LIST_MONTHLY_F
              ([Cycle], [ReportYear], [ReportMonth], [SalesRegion], [SalesArea], [Province], [District], [PASupCode], [PASupName], [PALeaderCode], [PALeaderName], [PAType], [UserName], [FirstName], [Status], [PAAddress], [Tel], [Email], [CpnyName], [CpnyAddress], [StartWork], [EndWork], [LastUpdate], [Education], [Gender], [WorkExperience], [ContractType], [Grading], [JoinDate], [BirthDay], [Age], [Image], [NbrPAin], [NbrPAout], [InactiveReason], [DataSource], [RegionCode], [Territory], [State], [DistrictCode], [CpnyID], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[Cycle], s.[ReportYear], s.[ReportMonth], s.[SalesRegion], s.[SalesArea], s.[Province], s.[District], s.[PASupCode], s.[PASupName], s.[PALeaderCode], s.[PALeaderName], s.[PAType], s.[UserName], s.[FirstName], s.[Status], s.[PAAddress], s.[Tel], s.[Email], s.[CpnyName], s.[CpnyAddress], s.[StartWork], s.[EndWork], s.[LastUpdate], s.[Education], s.[Gender], s.[WorkExperience], s.[ContractType], s.[Grading], s.[JoinDate], s.[BirthDay], s.[Age], s.[Image], s.[NbrPAin], s.[NbrPAout], s.[InactiveReason], s.[DataSource], s.[RegionCode], s.[Territory], s.[State], s.[DistrictCode], s.[CpnyID], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_PA_LIST_MONTHLY_F AS t
                           WHERE t.[Cycle] = s.[Cycle]
                             AND t.[UserName] = s.[UserName]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_PA_LIST_MONTHLY', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_PA_LIST_CURRENT', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_PA_LIST_CURRENT;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_PA_LIST_CURRENT] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_PA_LIST_CURRENT_DS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_PA_LIST_CURRENT_DS
                         WHERE [UserName] IS NULL
                            OR LTRIM(RTRIM([UserName])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không đánh dấu xóa toàn bộ bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([UserName]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_PA_LIST_CURRENT_DS AS s
        GROUP BY s.[UserName]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_PA_LIST_CURRENT', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[SnapshotDate], x.[SalesRegion], x.[SalesArea], x.[Province], x.[District], x.[PASupCode],
               x.[PASupName], x.[PALeaderCode], x.[PALeaderName], x.[PAType], x.[UserName], x.[FirstName],
               x.[Status], x.[PAAddress], x.[Tel], x.[Email], x.[CpnyName], x.[CpnyAddress],
               x.[StartWork], x.[EndWork], x.[LastUpdate], x.[Education], x.[Gender], x.[WorkExperience],
               x.[ContractType], x.[Grading], x.[JoinDate], x.[BirthDay], x.[Age], x.[Image],
               x.[NbrPAin], x.[NbrPAout], x.[InactiveReason], x.[RegionCode], x.[Territory], x.[State],
               x.[DistrictCode], x.[CpnyID]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[UserName]
                                      ORDER BY s.[SnapshotDate], s.[StartWork], s.[EndWork], s.[LastUpdate], s.[JoinDate],
                                               s.[BirthDay], s.[Age], s.[NbrPAin], s.[NbrPAout]) AS RowNo
            FROM STG.PA_PA_LIST_CURRENT_DS AS s
        ) AS x
        WHERE x.RowNo = 1;
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_PA_LIST_CURRENT_D
        SET    [SnapshotDate] = s.[SnapshotDate],
               [SalesRegion] = s.[SalesRegion],
               [SalesArea] = s.[SalesArea],
               [Province] = s.[Province],
               [District] = s.[District],
               [PASupCode] = s.[PASupCode],
               [PASupName] = s.[PASupName],
               [PALeaderCode] = s.[PALeaderCode],
               [PALeaderName] = s.[PALeaderName],
               [PAType] = s.[PAType],
               [FirstName] = s.[FirstName],
               [Status] = s.[Status],
               [PAAddress] = s.[PAAddress],
               [Tel] = s.[Tel],
               [Email] = s.[Email],
               [CpnyName] = s.[CpnyName],
               [CpnyAddress] = s.[CpnyAddress],
               [StartWork] = s.[StartWork],
               [EndWork] = s.[EndWork],
               [LastUpdate] = s.[LastUpdate],
               [Education] = s.[Education],
               [Gender] = s.[Gender],
               [WorkExperience] = s.[WorkExperience],
               [ContractType] = s.[ContractType],
               [Grading] = s.[Grading],
               [JoinDate] = s.[JoinDate],
               [BirthDay] = s.[BirthDay],
               [Age] = s.[Age],
               [Image] = s.[Image],
               [NbrPAin] = s.[NbrPAin],
               [NbrPAout] = s.[NbrPAout],
               [InactiveReason] = s.[InactiveReason],
               [RegionCode] = s.[RegionCode],
               [Territory] = s.[Territory],
               [State] = s.[State],
               [DistrictCode] = s.[DistrictCode],
               [CpnyID] = s.[CpnyID],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_PA_LIST_CURRENT_D.[UserName] = s.[UserName]
          AND (   DWH.PA_PA_LIST_CURRENT_D.IsDeleted = 1
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[SnapshotDate] <> s.[SnapshotDate]
               OR (DWH.PA_PA_LIST_CURRENT_D.[SnapshotDate] IS NULL AND s.[SnapshotDate] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[SnapshotDate] IS NOT NULL AND s.[SnapshotDate] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[SalesRegion] <> s.[SalesRegion]
               OR (DWH.PA_PA_LIST_CURRENT_D.[SalesRegion] IS NULL AND s.[SalesRegion] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[SalesRegion] IS NOT NULL AND s.[SalesRegion] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[SalesArea] <> s.[SalesArea]
               OR (DWH.PA_PA_LIST_CURRENT_D.[SalesArea] IS NULL AND s.[SalesArea] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[SalesArea] IS NOT NULL AND s.[SalesArea] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Province] <> s.[Province]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[District] <> s.[District]
               OR (DWH.PA_PA_LIST_CURRENT_D.[District] IS NULL AND s.[District] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[District] IS NOT NULL AND s.[District] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PASupCode] <> s.[PASupCode]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PASupCode] IS NULL AND s.[PASupCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PASupCode] IS NOT NULL AND s.[PASupCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PASupName] <> s.[PASupName]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PASupName] IS NULL AND s.[PASupName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PASupName] IS NOT NULL AND s.[PASupName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PALeaderCode] <> s.[PALeaderCode]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PALeaderCode] IS NULL AND s.[PALeaderCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PALeaderCode] IS NOT NULL AND s.[PALeaderCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PALeaderName] <> s.[PALeaderName]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PALeaderName] IS NULL AND s.[PALeaderName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PALeaderName] IS NOT NULL AND s.[PALeaderName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PAType] <> s.[PAType]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[FirstName] <> s.[FirstName]
               OR (DWH.PA_PA_LIST_CURRENT_D.[FirstName] IS NULL AND s.[FirstName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[FirstName] IS NOT NULL AND s.[FirstName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Status] <> s.[Status]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PAAddress] <> s.[PAAddress]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PAAddress] IS NULL AND s.[PAAddress] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PAAddress] IS NOT NULL AND s.[PAAddress] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Tel] <> s.[Tel]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Tel] IS NULL AND s.[Tel] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Tel] IS NOT NULL AND s.[Tel] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Email] <> s.[Email]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Email] IS NULL AND s.[Email] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Email] IS NOT NULL AND s.[Email] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[CpnyName] <> s.[CpnyName]
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyName] IS NULL AND s.[CpnyName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyName] IS NOT NULL AND s.[CpnyName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[CpnyAddress] <> s.[CpnyAddress]
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyAddress] IS NULL AND s.[CpnyAddress] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyAddress] IS NOT NULL AND s.[CpnyAddress] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[StartWork] <> s.[StartWork]
               OR (DWH.PA_PA_LIST_CURRENT_D.[StartWork] IS NULL AND s.[StartWork] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[StartWork] IS NOT NULL AND s.[StartWork] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[EndWork] <> s.[EndWork]
               OR (DWH.PA_PA_LIST_CURRENT_D.[EndWork] IS NULL AND s.[EndWork] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[EndWork] IS NOT NULL AND s.[EndWork] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[LastUpdate] <> s.[LastUpdate]
               OR (DWH.PA_PA_LIST_CURRENT_D.[LastUpdate] IS NULL AND s.[LastUpdate] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[LastUpdate] IS NOT NULL AND s.[LastUpdate] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Education] <> s.[Education]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Education] IS NULL AND s.[Education] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Education] IS NOT NULL AND s.[Education] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Gender] <> s.[Gender]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Gender] IS NULL AND s.[Gender] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Gender] IS NOT NULL AND s.[Gender] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[WorkExperience] <> s.[WorkExperience]
               OR (DWH.PA_PA_LIST_CURRENT_D.[WorkExperience] IS NULL AND s.[WorkExperience] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[WorkExperience] IS NOT NULL AND s.[WorkExperience] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[ContractType] <> s.[ContractType]
               OR (DWH.PA_PA_LIST_CURRENT_D.[ContractType] IS NULL AND s.[ContractType] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[ContractType] IS NOT NULL AND s.[ContractType] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Grading] <> s.[Grading]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Grading] IS NULL AND s.[Grading] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Grading] IS NOT NULL AND s.[Grading] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[JoinDate] <> s.[JoinDate]
               OR (DWH.PA_PA_LIST_CURRENT_D.[JoinDate] IS NULL AND s.[JoinDate] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[JoinDate] IS NOT NULL AND s.[JoinDate] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[BirthDay] <> s.[BirthDay]
               OR (DWH.PA_PA_LIST_CURRENT_D.[BirthDay] IS NULL AND s.[BirthDay] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[BirthDay] IS NOT NULL AND s.[BirthDay] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Age] <> s.[Age]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Age] IS NULL AND s.[Age] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Age] IS NOT NULL AND s.[Age] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Image] <> s.[Image]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Image] IS NULL AND s.[Image] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Image] IS NOT NULL AND s.[Image] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[NbrPAin] <> s.[NbrPAin]
               OR (DWH.PA_PA_LIST_CURRENT_D.[NbrPAin] IS NULL AND s.[NbrPAin] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[NbrPAin] IS NOT NULL AND s.[NbrPAin] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[NbrPAout] <> s.[NbrPAout]
               OR (DWH.PA_PA_LIST_CURRENT_D.[NbrPAout] IS NULL AND s.[NbrPAout] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[NbrPAout] IS NOT NULL AND s.[NbrPAout] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[InactiveReason] <> s.[InactiveReason]
               OR (DWH.PA_PA_LIST_CURRENT_D.[InactiveReason] IS NULL AND s.[InactiveReason] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[InactiveReason] IS NOT NULL AND s.[InactiveReason] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[RegionCode] <> s.[RegionCode]
               OR (DWH.PA_PA_LIST_CURRENT_D.[RegionCode] IS NULL AND s.[RegionCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[RegionCode] IS NOT NULL AND s.[RegionCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Territory] <> s.[Territory]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Territory] IS NULL AND s.[Territory] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Territory] IS NOT NULL AND s.[Territory] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[State] <> s.[State]
               OR (DWH.PA_PA_LIST_CURRENT_D.[State] IS NULL AND s.[State] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[State] IS NOT NULL AND s.[State] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_PA_LIST_CURRENT_D.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[CpnyID] <> s.[CpnyID]
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyID] IS NULL AND s.[CpnyID] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyID] IS NOT NULL AND s.[CpnyID] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_PA_LIST_CURRENT_D
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[UserName] = DWH.PA_PA_LIST_CURRENT_D.[UserName]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_PA_LIST_CURRENT_D
              ([SnapshotDate], [SalesRegion], [SalesArea], [Province], [District], [PASupCode], [PASupName], [PALeaderCode], [PALeaderName], [PAType], [UserName], [FirstName], [Status], [PAAddress], [Tel], [Email], [CpnyName], [CpnyAddress], [StartWork], [EndWork], [LastUpdate], [Education], [Gender], [WorkExperience], [ContractType], [Grading], [JoinDate], [BirthDay], [Age], [Image], [NbrPAin], [NbrPAout], [InactiveReason], [RegionCode], [Territory], [State], [DistrictCode], [CpnyID], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[SnapshotDate], s.[SalesRegion], s.[SalesArea], s.[Province], s.[District], s.[PASupCode], s.[PASupName], s.[PALeaderCode], s.[PALeaderName], s.[PAType], s.[UserName], s.[FirstName], s.[Status], s.[PAAddress], s.[Tel], s.[Email], s.[CpnyName], s.[CpnyAddress], s.[StartWork], s.[EndWork], s.[LastUpdate], s.[Education], s.[Gender], s.[WorkExperience], s.[ContractType], s.[Grading], s.[JoinDate], s.[BirthDay], s.[Age], s.[Image], s.[NbrPAin], s.[NbrPAout], s.[InactiveReason], s.[RegionCode], s.[Territory], s.[State], s.[DistrictCode], s.[CpnyID], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_PA_LIST_CURRENT_D AS t
                           WHERE t.[UserName] = s.[UserName]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_PA_LIST_CURRENT', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_COACHING', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_COACHING;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_COACHING] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @ScopeFrom CHAR(6);
    DECLARE @ScopeTo   CHAR(6);
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_COACHING_FS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_COACHING_FS
                         WHERE [CoachingID] IS NULL
                            OR [CheckID] IS NULL
                            OR [PACode] IS NULL
                            OR [CustID] IS NULL
                            OR [GeneralID] IS NULL
                            OR [CriteriaID] IS NULL
                            OR LTRIM(RTRIM([CoachingID])) = N''
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([CustID])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([CoachingID], [CheckID], [PACode], [CustID], [GeneralID], [CriteriaID]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_COACHING_FS AS s
        GROUP BY s.[CoachingID], s.[CheckID], s.[PACode], s.[CustID], s.[GeneralID], s.[CriteriaID]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_COACHING', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[Cycle], x.[CycleNbr], x.[RegionCode], x.[RegionName], x.[AreaCode], x.[AreaName],
               x.[ProvinceCode], x.[Province], x.[DistrictCode], x.[District], x.[PACode], x.[PAName],
               x.[PAType], x.[PALCode], x.[PALName], x.[PASCode], x.[PASName], x.[VisitDate],
               x.[CheckinTime], x.[CheckoutTime], x.[CustID], x.[CustName], x.[Address], x.[ExecutorCode],
               x.[Executor], x.[ScoringResults], x.[ActAch1], x.[Status], x.[CoachingID], x.[CheckID],
               x.[GeneralID], x.[General], x.[CriteriaID], x.[Criteria], x.[Response]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[CoachingID], s.[CheckID], s.[PACode], s.[CustID], s.[GeneralID], s.[CriteriaID]
                                      ORDER BY s.[Cycle], s.[CycleNbr], s.[RegionCode], s.[RegionName], s.[AreaCode],
                                               s.[AreaName], s.[PAName], s.[PAType], s.[PALCode], s.[PALName],
                                               s.[PASCode], s.[PASName], s.[VisitDate], s.[CheckinTime], s.[CheckoutTime],
                                               s.[CustName], s.[ExecutorCode], s.[Executor], s.[ScoringResults], s.[ActAch1],
                                               s.[Status]) AS RowNo
            FROM STG.PA_COACHING_FS AS s
        ) AS x
        WHERE x.RowNo = 1;
        SET @ScopeFrom = (SELECT MIN([Cycle]) FROM STG.PA_COACHING_FS);
        SET @ScopeTo   = (SELECT MAX([Cycle]) FROM STG.PA_COACHING_FS);
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_COACHING_F
        SET    [Cycle] = s.[Cycle],
               [CycleNbr] = s.[CycleNbr],
               [RegionCode] = s.[RegionCode],
               [RegionName] = s.[RegionName],
               [AreaCode] = s.[AreaCode],
               [AreaName] = s.[AreaName],
               [ProvinceCode] = s.[ProvinceCode],
               [Province] = s.[Province],
               [DistrictCode] = s.[DistrictCode],
               [District] = s.[District],
               [PAName] = s.[PAName],
               [PAType] = s.[PAType],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [VisitDate] = s.[VisitDate],
               [CheckinTime] = s.[CheckinTime],
               [CheckoutTime] = s.[CheckoutTime],
               [CustName] = s.[CustName],
               [Address] = s.[Address],
               [ExecutorCode] = s.[ExecutorCode],
               [Executor] = s.[Executor],
               [ScoringResults] = s.[ScoringResults],
               [ActAch1] = s.[ActAch1],
               [Status] = s.[Status],
               [General] = s.[General],
               [Criteria] = s.[Criteria],
               [Response] = s.[Response],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_COACHING_F.[CoachingID] = s.[CoachingID]
          AND DWH.PA_COACHING_F.[CheckID] = s.[CheckID]
          AND DWH.PA_COACHING_F.[PACode] = s.[PACode]
          AND DWH.PA_COACHING_F.[CustID] = s.[CustID]
          AND DWH.PA_COACHING_F.[GeneralID] = s.[GeneralID]
          AND DWH.PA_COACHING_F.[CriteriaID] = s.[CriteriaID]
          AND (   DWH.PA_COACHING_F.IsDeleted = 1
               OR  (   DWH.PA_COACHING_F.[Cycle] <> s.[Cycle]
               OR (DWH.PA_COACHING_F.[Cycle] IS NULL AND s.[Cycle] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[Cycle] IS NOT NULL AND s.[Cycle] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[CycleNbr] <> s.[CycleNbr]
               OR (DWH.PA_COACHING_F.[CycleNbr] IS NULL AND s.[CycleNbr] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[CycleNbr] IS NOT NULL AND s.[CycleNbr] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[RegionCode] <> s.[RegionCode]
               OR (DWH.PA_COACHING_F.[RegionCode] IS NULL AND s.[RegionCode] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[RegionCode] IS NOT NULL AND s.[RegionCode] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[RegionName] <> s.[RegionName]
               OR (DWH.PA_COACHING_F.[RegionName] IS NULL AND s.[RegionName] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[RegionName] IS NOT NULL AND s.[RegionName] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[AreaCode] <> s.[AreaCode]
               OR (DWH.PA_COACHING_F.[AreaCode] IS NULL AND s.[AreaCode] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[AreaCode] IS NOT NULL AND s.[AreaCode] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[AreaName] <> s.[AreaName]
               OR (DWH.PA_COACHING_F.[AreaName] IS NULL AND s.[AreaName] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[AreaName] IS NOT NULL AND s.[AreaName] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_COACHING_F.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[Province] <> s.[Province]
               OR (DWH.PA_COACHING_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_COACHING_F.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[District] <> s.[District]
               OR (DWH.PA_COACHING_F.[District] IS NULL AND s.[District] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[District] IS NOT NULL AND s.[District] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[PAName] <> s.[PAName]
               OR (DWH.PA_COACHING_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[PAType] <> s.[PAType]
               OR (DWH.PA_COACHING_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_COACHING_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[PALName] <> s.[PALName]
               OR (DWH.PA_COACHING_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_COACHING_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[PASName] <> s.[PASName]
               OR (DWH.PA_COACHING_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[VisitDate] <> s.[VisitDate]
               OR (DWH.PA_COACHING_F.[VisitDate] IS NULL AND s.[VisitDate] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[VisitDate] IS NOT NULL AND s.[VisitDate] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[CheckinTime] <> s.[CheckinTime]
               OR (DWH.PA_COACHING_F.[CheckinTime] IS NULL AND s.[CheckinTime] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[CheckinTime] IS NOT NULL AND s.[CheckinTime] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[CheckoutTime] <> s.[CheckoutTime]
               OR (DWH.PA_COACHING_F.[CheckoutTime] IS NULL AND s.[CheckoutTime] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[CheckoutTime] IS NOT NULL AND s.[CheckoutTime] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[CustName] <> s.[CustName]
               OR (DWH.PA_COACHING_F.[CustName] IS NULL AND s.[CustName] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[CustName] IS NOT NULL AND s.[CustName] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[Address] <> s.[Address]
               OR (DWH.PA_COACHING_F.[Address] IS NULL AND s.[Address] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[Address] IS NOT NULL AND s.[Address] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[ExecutorCode] <> s.[ExecutorCode]
               OR (DWH.PA_COACHING_F.[ExecutorCode] IS NULL AND s.[ExecutorCode] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[ExecutorCode] IS NOT NULL AND s.[ExecutorCode] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[Executor] <> s.[Executor]
               OR (DWH.PA_COACHING_F.[Executor] IS NULL AND s.[Executor] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[Executor] IS NOT NULL AND s.[Executor] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[ScoringResults] <> s.[ScoringResults]
               OR (DWH.PA_COACHING_F.[ScoringResults] IS NULL AND s.[ScoringResults] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[ScoringResults] IS NOT NULL AND s.[ScoringResults] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[ActAch1] <> s.[ActAch1]
               OR (DWH.PA_COACHING_F.[ActAch1] IS NULL AND s.[ActAch1] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[ActAch1] IS NOT NULL AND s.[ActAch1] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[Status] <> s.[Status]
               OR (DWH.PA_COACHING_F.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[General] <> s.[General]
               OR (DWH.PA_COACHING_F.[General] IS NULL AND s.[General] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[General] IS NOT NULL AND s.[General] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[Criteria] <> s.[Criteria]
               OR (DWH.PA_COACHING_F.[Criteria] IS NULL AND s.[Criteria] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[Criteria] IS NOT NULL AND s.[Criteria] IS NULL) )
               OR  (   DWH.PA_COACHING_F.[Response] <> s.[Response]
               OR (DWH.PA_COACHING_F.[Response] IS NULL AND s.[Response] IS NOT NULL)
               OR (DWH.PA_COACHING_F.[Response] IS NOT NULL AND s.[Response] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_COACHING_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_COACHING_F.[Cycle] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[CoachingID] = DWH.PA_COACHING_F.[CoachingID]
                             AND s.[CheckID] = DWH.PA_COACHING_F.[CheckID]
                             AND s.[PACode] = DWH.PA_COACHING_F.[PACode]
                             AND s.[CustID] = DWH.PA_COACHING_F.[CustID]
                             AND s.[GeneralID] = DWH.PA_COACHING_F.[GeneralID]
                             AND s.[CriteriaID] = DWH.PA_COACHING_F.[CriteriaID]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_COACHING_F
              ([Cycle], [CycleNbr], [RegionCode], [RegionName], [AreaCode], [AreaName], [ProvinceCode], [Province], [DistrictCode], [District], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [VisitDate], [CheckinTime], [CheckoutTime], [CustID], [CustName], [Address], [ExecutorCode], [Executor], [ScoringResults], [ActAch1], [Status], [CoachingID], [CheckID], [GeneralID], [General], [CriteriaID], [Criteria], [Response], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[Cycle], s.[CycleNbr], s.[RegionCode], s.[RegionName], s.[AreaCode], s.[AreaName], s.[ProvinceCode], s.[Province], s.[DistrictCode], s.[District], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[VisitDate], s.[CheckinTime], s.[CheckoutTime], s.[CustID], s.[CustName], s.[Address], s.[ExecutorCode], s.[Executor], s.[ScoringResults], s.[ActAch1], s.[Status], s.[CoachingID], s.[CheckID], s.[GeneralID], s.[General], s.[CriteriaID], s.[Criteria], s.[Response], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_COACHING_F AS t
                           WHERE t.[CoachingID] = s.[CoachingID]
                             AND t.[CheckID] = s.[CheckID]
                             AND t.[PACode] = s.[PACode]
                             AND t.[CustID] = s.[CustID]
                             AND t.[GeneralID] = s.[GeneralID]
                             AND t.[CriteriaID] = s.[CriteriaID]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_COACHING', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_OUTLET', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_OUTLET;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_OUTLET] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_OUTLET_DS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_OUTLET_DS
                         WHERE [CustID] IS NULL
                            OR LTRIM(RTRIM([CustID])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không đánh dấu xóa toàn bộ bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([CustID]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_OUTLET_DS AS s
        GROUP BY ISNULL(s.[BranchID], N''), s.[CustID]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_OUTLET', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[SalesRegionCode], x.[SalesRegionName], x.[SalesAreaCode], x.[SalesAreaName], x.[ProvinceCode], x.[ProvinceName],
               x.[WardCode], x.[WardName], x.[BranchID], x.[BranchName], x.[CustID], x.[CustName],
               x.[ContactPerson], x.[MultiplePA], x.[RefCustID], x.[Address], x.[Phone], x.[Channel],
               x.[ShopType], x.[Segment], x.[SubSegment], x.[OutletClassification], x.[OutletSegment], x.[TaxRegNbr],
               x.[CrtdUser], x.[CrtdDatetime], x.[LUpdUser], x.[LUpdDatetime], x.[Status], x.[Image],
               x.[Latitude], x.[Longitude], x.[IsEvent], x.[EventCode], x.[EventType], x.[StatusCode]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY ISNULL(s.[BranchID], N''), s.[CustID]
                                      ORDER BY s.[SalesRegionCode], s.[SalesRegionName], s.[SalesAreaCode], s.[SalesAreaName], s.[ProvinceCode],
                                               s.[ProvinceName], s.[WardCode], s.[WardName], s.[BranchName], s.[CustName],
                                               s.[ContactPerson], s.[MultiplePA], s.[RefCustID], s.[Address], s.[Phone],
                                               s.[Channel], s.[ShopType], s.[Segment], s.[SubSegment], s.[OutletClassification],
                                               s.[OutletSegment], s.[TaxRegNbr], s.[CrtdUser], s.[CrtdDatetime], s.[LUpdUser],
                                               s.[LUpdDatetime], s.[Status], s.[Image], s.[Latitude], s.[Longitude],
                                               s.[IsEvent], s.[EventCode], s.[EventType], s.[StatusCode]) AS RowNo
            FROM STG.PA_OUTLET_DS AS s
        ) AS x
        WHERE x.RowNo = 1;
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_OUTLET_D
        SET    [SalesRegionCode] = s.[SalesRegionCode],
               [SalesRegionName] = s.[SalesRegionName],
               [SalesAreaCode] = s.[SalesAreaCode],
               [SalesAreaName] = s.[SalesAreaName],
               [ProvinceCode] = s.[ProvinceCode],
               [ProvinceName] = s.[ProvinceName],
               [WardCode] = s.[WardCode],
               [WardName] = s.[WardName],
               [BranchName] = s.[BranchName],
               [CustName] = s.[CustName],
               [ContactPerson] = s.[ContactPerson],
               [MultiplePA] = s.[MultiplePA],
               [RefCustID] = s.[RefCustID],
               [Address] = s.[Address],
               [Phone] = s.[Phone],
               [Channel] = s.[Channel],
               [ShopType] = s.[ShopType],
               [Segment] = s.[Segment],
               [SubSegment] = s.[SubSegment],
               [OutletClassification] = s.[OutletClassification],
               [OutletSegment] = s.[OutletSegment],
               [TaxRegNbr] = s.[TaxRegNbr],
               [CrtdUser] = s.[CrtdUser],
               [CrtdDatetime] = s.[CrtdDatetime],
               [LUpdUser] = s.[LUpdUser],
               [LUpdDatetime] = s.[LUpdDatetime],
               [Status] = s.[Status],
               [Image] = s.[Image],
               [Latitude] = s.[Latitude],
               [Longitude] = s.[Longitude],
               [IsEvent] = s.[IsEvent],
               [EventCode] = s.[EventCode],
               [EventType] = s.[EventType],
               [StatusCode] = s.[StatusCode],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  ISNULL(DWH.PA_OUTLET_D.[BranchID], N'') = ISNULL(s.[BranchID], N'')
          AND DWH.PA_OUTLET_D.[CustID] = s.[CustID]
          AND (   DWH.PA_OUTLET_D.IsDeleted = 1
               OR  (   DWH.PA_OUTLET_D.[SalesRegionCode] <> s.[SalesRegionCode]
               OR (DWH.PA_OUTLET_D.[SalesRegionCode] IS NULL AND s.[SalesRegionCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[SalesRegionCode] IS NOT NULL AND s.[SalesRegionCode] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[SalesRegionName] <> s.[SalesRegionName]
               OR (DWH.PA_OUTLET_D.[SalesRegionName] IS NULL AND s.[SalesRegionName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[SalesRegionName] IS NOT NULL AND s.[SalesRegionName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[SalesAreaCode] <> s.[SalesAreaCode]
               OR (DWH.PA_OUTLET_D.[SalesAreaCode] IS NULL AND s.[SalesAreaCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[SalesAreaCode] IS NOT NULL AND s.[SalesAreaCode] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[SalesAreaName] <> s.[SalesAreaName]
               OR (DWH.PA_OUTLET_D.[SalesAreaName] IS NULL AND s.[SalesAreaName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[SalesAreaName] IS NOT NULL AND s.[SalesAreaName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_OUTLET_D.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[ProvinceName] <> s.[ProvinceName]
               OR (DWH.PA_OUTLET_D.[ProvinceName] IS NULL AND s.[ProvinceName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[ProvinceName] IS NOT NULL AND s.[ProvinceName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[WardCode] <> s.[WardCode]
               OR (DWH.PA_OUTLET_D.[WardCode] IS NULL AND s.[WardCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[WardCode] IS NOT NULL AND s.[WardCode] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[WardName] <> s.[WardName]
               OR (DWH.PA_OUTLET_D.[WardName] IS NULL AND s.[WardName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[WardName] IS NOT NULL AND s.[WardName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[BranchName] <> s.[BranchName]
               OR (DWH.PA_OUTLET_D.[BranchName] IS NULL AND s.[BranchName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[BranchName] IS NOT NULL AND s.[BranchName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[CustName] <> s.[CustName]
               OR (DWH.PA_OUTLET_D.[CustName] IS NULL AND s.[CustName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[CustName] IS NOT NULL AND s.[CustName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[ContactPerson] <> s.[ContactPerson]
               OR (DWH.PA_OUTLET_D.[ContactPerson] IS NULL AND s.[ContactPerson] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[ContactPerson] IS NOT NULL AND s.[ContactPerson] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[MultiplePA] <> s.[MultiplePA]
               OR (DWH.PA_OUTLET_D.[MultiplePA] IS NULL AND s.[MultiplePA] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[MultiplePA] IS NOT NULL AND s.[MultiplePA] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[RefCustID] <> s.[RefCustID]
               OR (DWH.PA_OUTLET_D.[RefCustID] IS NULL AND s.[RefCustID] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[RefCustID] IS NOT NULL AND s.[RefCustID] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Address] <> s.[Address]
               OR (DWH.PA_OUTLET_D.[Address] IS NULL AND s.[Address] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Address] IS NOT NULL AND s.[Address] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Phone] <> s.[Phone]
               OR (DWH.PA_OUTLET_D.[Phone] IS NULL AND s.[Phone] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Phone] IS NOT NULL AND s.[Phone] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Channel] <> s.[Channel]
               OR (DWH.PA_OUTLET_D.[Channel] IS NULL AND s.[Channel] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Channel] IS NOT NULL AND s.[Channel] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[ShopType] <> s.[ShopType]
               OR (DWH.PA_OUTLET_D.[ShopType] IS NULL AND s.[ShopType] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[ShopType] IS NOT NULL AND s.[ShopType] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Segment] <> s.[Segment]
               OR (DWH.PA_OUTLET_D.[Segment] IS NULL AND s.[Segment] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Segment] IS NOT NULL AND s.[Segment] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[SubSegment] <> s.[SubSegment]
               OR (DWH.PA_OUTLET_D.[SubSegment] IS NULL AND s.[SubSegment] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[SubSegment] IS NOT NULL AND s.[SubSegment] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[OutletClassification] <> s.[OutletClassification]
               OR (DWH.PA_OUTLET_D.[OutletClassification] IS NULL AND s.[OutletClassification] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[OutletClassification] IS NOT NULL AND s.[OutletClassification] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[OutletSegment] <> s.[OutletSegment]
               OR (DWH.PA_OUTLET_D.[OutletSegment] IS NULL AND s.[OutletSegment] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[OutletSegment] IS NOT NULL AND s.[OutletSegment] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[TaxRegNbr] <> s.[TaxRegNbr]
               OR (DWH.PA_OUTLET_D.[TaxRegNbr] IS NULL AND s.[TaxRegNbr] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[TaxRegNbr] IS NOT NULL AND s.[TaxRegNbr] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[CrtdUser] <> s.[CrtdUser]
               OR (DWH.PA_OUTLET_D.[CrtdUser] IS NULL AND s.[CrtdUser] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[CrtdUser] IS NOT NULL AND s.[CrtdUser] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[CrtdDatetime] <> s.[CrtdDatetime]
               OR (DWH.PA_OUTLET_D.[CrtdDatetime] IS NULL AND s.[CrtdDatetime] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[CrtdDatetime] IS NOT NULL AND s.[CrtdDatetime] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[LUpdUser] <> s.[LUpdUser]
               OR (DWH.PA_OUTLET_D.[LUpdUser] IS NULL AND s.[LUpdUser] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[LUpdUser] IS NOT NULL AND s.[LUpdUser] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[LUpdDatetime] <> s.[LUpdDatetime]
               OR (DWH.PA_OUTLET_D.[LUpdDatetime] IS NULL AND s.[LUpdDatetime] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[LUpdDatetime] IS NOT NULL AND s.[LUpdDatetime] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Status] <> s.[Status]
               OR (DWH.PA_OUTLET_D.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Image] <> s.[Image]
               OR (DWH.PA_OUTLET_D.[Image] IS NULL AND s.[Image] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Image] IS NOT NULL AND s.[Image] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Latitude] <> s.[Latitude]
               OR (DWH.PA_OUTLET_D.[Latitude] IS NULL AND s.[Latitude] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Latitude] IS NOT NULL AND s.[Latitude] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Longitude] <> s.[Longitude]
               OR (DWH.PA_OUTLET_D.[Longitude] IS NULL AND s.[Longitude] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Longitude] IS NOT NULL AND s.[Longitude] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[IsEvent] <> s.[IsEvent]
               OR (DWH.PA_OUTLET_D.[IsEvent] IS NULL AND s.[IsEvent] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[IsEvent] IS NOT NULL AND s.[IsEvent] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[EventCode] <> s.[EventCode]
               OR (DWH.PA_OUTLET_D.[EventCode] IS NULL AND s.[EventCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[EventCode] IS NOT NULL AND s.[EventCode] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[EventType] <> s.[EventType]
               OR (DWH.PA_OUTLET_D.[EventType] IS NULL AND s.[EventType] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[EventType] IS NOT NULL AND s.[EventType] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[StatusCode] <> s.[StatusCode]
               OR (DWH.PA_OUTLET_D.[StatusCode] IS NULL AND s.[StatusCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[StatusCode] IS NOT NULL AND s.[StatusCode] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_OUTLET_D
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE ISNULL(s.[BranchID], N'') = ISNULL(DWH.PA_OUTLET_D.[BranchID], N'')
                             AND s.[CustID] = DWH.PA_OUTLET_D.[CustID]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_OUTLET_D
              ([SalesRegionCode], [SalesRegionName], [SalesAreaCode], [SalesAreaName], [ProvinceCode], [ProvinceName], [WardCode], [WardName], [BranchID], [BranchName], [CustID], [CustName], [ContactPerson], [MultiplePA], [RefCustID], [Address], [Phone], [Channel], [ShopType], [Segment], [SubSegment], [OutletClassification], [OutletSegment], [TaxRegNbr], [CrtdUser], [CrtdDatetime], [LUpdUser], [LUpdDatetime], [Status], [Image], [Latitude], [Longitude], [IsEvent], [EventCode], [EventType], [StatusCode], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[SalesRegionCode], s.[SalesRegionName], s.[SalesAreaCode], s.[SalesAreaName], s.[ProvinceCode], s.[ProvinceName], s.[WardCode], s.[WardName], s.[BranchID], s.[BranchName], s.[CustID], s.[CustName], s.[ContactPerson], s.[MultiplePA], s.[RefCustID], s.[Address], s.[Phone], s.[Channel], s.[ShopType], s.[Segment], s.[SubSegment], s.[OutletClassification], s.[OutletSegment], s.[TaxRegNbr], s.[CrtdUser], s.[CrtdDatetime], s.[LUpdUser], s.[LUpdDatetime], s.[Status], s.[Image], s.[Latitude], s.[Longitude], s.[IsEvent], s.[EventCode], s.[EventType], s.[StatusCode], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_OUTLET_D AS t
                           WHERE ISNULL(t.[BranchID], N'') = ISNULL(s.[BranchID], N'')
                             AND t.[CustID] = s.[CustID]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_OUTLET', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_FIELD_CHECK', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_FIELD_CHECK;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_FIELD_CHECK] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @ScopeFrom CHAR(6);
    DECLARE @ScopeTo   CHAR(6);
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_FIELD_CHECK_FS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_FIELD_CHECK_FS
                         WHERE [FieldCheckID] IS NULL
                            OR [CheckID] IS NULL
                            OR [PACode] IS NULL
                            OR [CustID] IS NULL
                            OR [GeneralID] IS NULL
                            OR [CriteriaID] IS NULL
                            OR LTRIM(RTRIM([FieldCheckID])) = N''
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([CustID])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([FieldCheckID], [CheckID], [PACode], [CustID], [GeneralID], [CriteriaID]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_FIELD_CHECK_FS AS s
        GROUP BY s.[FieldCheckID], s.[CheckID], s.[PACode], s.[CustID], s.[GeneralID], s.[CriteriaID]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_FIELD_CHECK', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[Cycle], x.[CycleNbr], x.[RegionCode], x.[RegionName], x.[AreaCode], x.[AreaName],
               x.[ProvinceCode], x.[Province], x.[DistrictCode], x.[District], x.[PACode], x.[PAName],
               x.[PAType], x.[PALCode], x.[PALName], x.[PASCode], x.[PASName], x.[VisitDate],
               x.[CheckinTime], x.[CheckoutTime], x.[CustID], x.[CustName], x.[Address], x.[ExecutorCode],
               x.[Executor], x.[ScoringResults], x.[ActAch1], x.[Status], x.[FieldCheckID], x.[CheckID],
               x.[GeneralID], x.[General], x.[CriteriaID], x.[Criteria], x.[Response]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[FieldCheckID], s.[CheckID], s.[PACode], s.[CustID], s.[GeneralID], s.[CriteriaID]
                                      ORDER BY s.[Cycle], s.[CycleNbr], s.[RegionCode], s.[RegionName], s.[AreaCode],
                                               s.[AreaName], s.[PAName], s.[PAType], s.[PALCode], s.[PALName],
                                               s.[PASCode], s.[PASName], s.[VisitDate], s.[CheckinTime], s.[CheckoutTime],
                                               s.[CustName], s.[ExecutorCode], s.[Executor], s.[ScoringResults], s.[ActAch1],
                                               s.[Status]) AS RowNo
            FROM STG.PA_FIELD_CHECK_FS AS s
        ) AS x
        WHERE x.RowNo = 1;
        SET @ScopeFrom = (SELECT MIN([Cycle]) FROM STG.PA_FIELD_CHECK_FS);
        SET @ScopeTo   = (SELECT MAX([Cycle]) FROM STG.PA_FIELD_CHECK_FS);
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_FIELD_CHECK_F
        SET    [Cycle] = s.[Cycle],
               [CycleNbr] = s.[CycleNbr],
               [RegionCode] = s.[RegionCode],
               [RegionName] = s.[RegionName],
               [AreaCode] = s.[AreaCode],
               [AreaName] = s.[AreaName],
               [ProvinceCode] = s.[ProvinceCode],
               [Province] = s.[Province],
               [DistrictCode] = s.[DistrictCode],
               [District] = s.[District],
               [PAName] = s.[PAName],
               [PAType] = s.[PAType],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [VisitDate] = s.[VisitDate],
               [CheckinTime] = s.[CheckinTime],
               [CheckoutTime] = s.[CheckoutTime],
               [CustName] = s.[CustName],
               [Address] = s.[Address],
               [ExecutorCode] = s.[ExecutorCode],
               [Executor] = s.[Executor],
               [ScoringResults] = s.[ScoringResults],
               [ActAch1] = s.[ActAch1],
               [Status] = s.[Status],
               [General] = s.[General],
               [Criteria] = s.[Criteria],
               [Response] = s.[Response],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_FIELD_CHECK_F.[FieldCheckID] = s.[FieldCheckID]
          AND DWH.PA_FIELD_CHECK_F.[CheckID] = s.[CheckID]
          AND DWH.PA_FIELD_CHECK_F.[PACode] = s.[PACode]
          AND DWH.PA_FIELD_CHECK_F.[CustID] = s.[CustID]
          AND DWH.PA_FIELD_CHECK_F.[GeneralID] = s.[GeneralID]
          AND DWH.PA_FIELD_CHECK_F.[CriteriaID] = s.[CriteriaID]
          AND (   DWH.PA_FIELD_CHECK_F.IsDeleted = 1
               OR  (   DWH.PA_FIELD_CHECK_F.[Cycle] <> s.[Cycle]
               OR (DWH.PA_FIELD_CHECK_F.[Cycle] IS NULL AND s.[Cycle] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Cycle] IS NOT NULL AND s.[Cycle] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[CycleNbr] <> s.[CycleNbr]
               OR (DWH.PA_FIELD_CHECK_F.[CycleNbr] IS NULL AND s.[CycleNbr] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[CycleNbr] IS NOT NULL AND s.[CycleNbr] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[RegionCode] <> s.[RegionCode]
               OR (DWH.PA_FIELD_CHECK_F.[RegionCode] IS NULL AND s.[RegionCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[RegionCode] IS NOT NULL AND s.[RegionCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[RegionName] <> s.[RegionName]
               OR (DWH.PA_FIELD_CHECK_F.[RegionName] IS NULL AND s.[RegionName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[RegionName] IS NOT NULL AND s.[RegionName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[AreaCode] <> s.[AreaCode]
               OR (DWH.PA_FIELD_CHECK_F.[AreaCode] IS NULL AND s.[AreaCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[AreaCode] IS NOT NULL AND s.[AreaCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[AreaName] <> s.[AreaName]
               OR (DWH.PA_FIELD_CHECK_F.[AreaName] IS NULL AND s.[AreaName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[AreaName] IS NOT NULL AND s.[AreaName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_FIELD_CHECK_F.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Province] <> s.[Province]
               OR (DWH.PA_FIELD_CHECK_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_FIELD_CHECK_F.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[District] <> s.[District]
               OR (DWH.PA_FIELD_CHECK_F.[District] IS NULL AND s.[District] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[District] IS NOT NULL AND s.[District] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PAName] <> s.[PAName]
               OR (DWH.PA_FIELD_CHECK_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PAType] <> s.[PAType]
               OR (DWH.PA_FIELD_CHECK_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_FIELD_CHECK_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PALName] <> s.[PALName]
               OR (DWH.PA_FIELD_CHECK_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_FIELD_CHECK_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PASName] <> s.[PASName]
               OR (DWH.PA_FIELD_CHECK_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[VisitDate] <> s.[VisitDate]
               OR (DWH.PA_FIELD_CHECK_F.[VisitDate] IS NULL AND s.[VisitDate] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[VisitDate] IS NOT NULL AND s.[VisitDate] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[CheckinTime] <> s.[CheckinTime]
               OR (DWH.PA_FIELD_CHECK_F.[CheckinTime] IS NULL AND s.[CheckinTime] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[CheckinTime] IS NOT NULL AND s.[CheckinTime] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[CheckoutTime] <> s.[CheckoutTime]
               OR (DWH.PA_FIELD_CHECK_F.[CheckoutTime] IS NULL AND s.[CheckoutTime] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[CheckoutTime] IS NOT NULL AND s.[CheckoutTime] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[CustName] <> s.[CustName]
               OR (DWH.PA_FIELD_CHECK_F.[CustName] IS NULL AND s.[CustName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[CustName] IS NOT NULL AND s.[CustName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Address] <> s.[Address]
               OR (DWH.PA_FIELD_CHECK_F.[Address] IS NULL AND s.[Address] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Address] IS NOT NULL AND s.[Address] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[ExecutorCode] <> s.[ExecutorCode]
               OR (DWH.PA_FIELD_CHECK_F.[ExecutorCode] IS NULL AND s.[ExecutorCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[ExecutorCode] IS NOT NULL AND s.[ExecutorCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Executor] <> s.[Executor]
               OR (DWH.PA_FIELD_CHECK_F.[Executor] IS NULL AND s.[Executor] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Executor] IS NOT NULL AND s.[Executor] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[ScoringResults] <> s.[ScoringResults]
               OR (DWH.PA_FIELD_CHECK_F.[ScoringResults] IS NULL AND s.[ScoringResults] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[ScoringResults] IS NOT NULL AND s.[ScoringResults] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[ActAch1] <> s.[ActAch1]
               OR (DWH.PA_FIELD_CHECK_F.[ActAch1] IS NULL AND s.[ActAch1] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[ActAch1] IS NOT NULL AND s.[ActAch1] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Status] <> s.[Status]
               OR (DWH.PA_FIELD_CHECK_F.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[General] <> s.[General]
               OR (DWH.PA_FIELD_CHECK_F.[General] IS NULL AND s.[General] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[General] IS NOT NULL AND s.[General] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Criteria] <> s.[Criteria]
               OR (DWH.PA_FIELD_CHECK_F.[Criteria] IS NULL AND s.[Criteria] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Criteria] IS NOT NULL AND s.[Criteria] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Response] <> s.[Response]
               OR (DWH.PA_FIELD_CHECK_F.[Response] IS NULL AND s.[Response] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Response] IS NOT NULL AND s.[Response] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_FIELD_CHECK_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_FIELD_CHECK_F.[Cycle] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[FieldCheckID] = DWH.PA_FIELD_CHECK_F.[FieldCheckID]
                             AND s.[CheckID] = DWH.PA_FIELD_CHECK_F.[CheckID]
                             AND s.[PACode] = DWH.PA_FIELD_CHECK_F.[PACode]
                             AND s.[CustID] = DWH.PA_FIELD_CHECK_F.[CustID]
                             AND s.[GeneralID] = DWH.PA_FIELD_CHECK_F.[GeneralID]
                             AND s.[CriteriaID] = DWH.PA_FIELD_CHECK_F.[CriteriaID]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_FIELD_CHECK_F
              ([Cycle], [CycleNbr], [RegionCode], [RegionName], [AreaCode], [AreaName], [ProvinceCode], [Province], [DistrictCode], [District], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [VisitDate], [CheckinTime], [CheckoutTime], [CustID], [CustName], [Address], [ExecutorCode], [Executor], [ScoringResults], [ActAch1], [Status], [FieldCheckID], [CheckID], [GeneralID], [General], [CriteriaID], [Criteria], [Response], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[Cycle], s.[CycleNbr], s.[RegionCode], s.[RegionName], s.[AreaCode], s.[AreaName], s.[ProvinceCode], s.[Province], s.[DistrictCode], s.[District], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[VisitDate], s.[CheckinTime], s.[CheckoutTime], s.[CustID], s.[CustName], s.[Address], s.[ExecutorCode], s.[Executor], s.[ScoringResults], s.[ActAch1], s.[Status], s.[FieldCheckID], s.[CheckID], s.[GeneralID], s.[General], s.[CriteriaID], s.[Criteria], s.[Response], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_FIELD_CHECK_F AS t
                           WHERE t.[FieldCheckID] = s.[FieldCheckID]
                             AND t.[CheckID] = s.[CheckID]
                             AND t.[PACode] = s.[PACode]
                             AND t.[CustID] = s.[CustID]
                             AND t.[GeneralID] = s.[GeneralID]
                             AND t.[CriteriaID] = s.[CriteriaID]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_FIELD_CHECK', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_KPI_TARGET', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_KPI_TARGET;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_KPI_TARGET] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @ScopeFrom CHAR(6);
    DECLARE @ScopeTo   CHAR(6);
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_KPI_TARGET_FS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_KPI_TARGET_FS
                         WHERE [Cycle] IS NULL
                            OR [PACode] IS NULL
                            OR [PALCode] IS NULL
                            OR [PASCode] IS NULL
                            OR [TCCode] IS NULL
                            OR [SKUCode] IS NULL
                            OR LTRIM(RTRIM([Cycle])) = N''
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([PASCode])) = N''
                            OR LTRIM(RTRIM([TCCode])) = N''
                            OR LTRIM(RTRIM([SKUCode])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([Cycle], [PACode], [PALCode], [PASCode], [TCCode], [SKUCode]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_KPI_TARGET_FS AS s
        GROUP BY s.[Cycle], s.[PACode], s.[PALCode], s.[PASCode], s.[TCCode], s.[OutletCode], s.[SKUCode], ISNULL(s.[PAType], N'')
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_KPI_TARGET', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[Cycle], x.[CycleNbr], x.[ReportMonth], x.[TCCode], x.[TCName], x.[SalesRegionCode],
               x.[SalesRegion], x.[SalesAreaCode], x.[SalesArea], x.[ProvinceCode], x.[Province], x.[DistrictCode],
               x.[District], x.[PACode], x.[PAName], x.[PAType], x.[PALCode], x.[PALName],
               x.[PASCode], x.[PASName], x.[OutletCode], x.[OutletName], x.[DMSCode], x.[SubCatCode],
               x.[SubCatName], x.[BrandCode], x.[BrandName], x.[SKUCode], x.[SKUName], x.[Unit],
               x.[Target], x.[ConversionFactor], x.[ReportTarget]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[Cycle], s.[PACode], s.[PALCode], s.[PASCode], s.[TCCode], s.[OutletCode], s.[SKUCode], ISNULL(s.[PAType], N'')
                                      ORDER BY s.[CycleNbr], s.[ReportMonth], s.[TCName], s.[SalesRegionCode], s.[SalesRegion],
                                               s.[SalesAreaCode], s.[SalesArea], s.[ProvinceCode], s.[Province], s.[DistrictCode],
                                               s.[District], s.[PAName], s.[PALName], s.[PASName],
                                               s.[OutletName], s.[DMSCode], s.[SubCatCode], s.[SubCatName], s.[BrandCode],
                                               s.[BrandName], s.[SKUName], s.[Unit], s.[Target], s.[ConversionFactor],
                                               s.[ReportTarget]) AS RowNo
            FROM STG.PA_KPI_TARGET_FS AS s
        ) AS x
        WHERE x.RowNo = 1;
        SET @ScopeFrom = (SELECT MIN([Cycle]) FROM STG.PA_KPI_TARGET_FS);
        SET @ScopeTo   = (SELECT MAX([Cycle]) FROM STG.PA_KPI_TARGET_FS);
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_KPI_TARGET_F
        SET    [CycleNbr] = s.[CycleNbr],
               [ReportMonth] = s.[ReportMonth],
               [TCName] = s.[TCName],
               [SalesRegionCode] = s.[SalesRegionCode],
               [SalesRegion] = s.[SalesRegion],
               [SalesAreaCode] = s.[SalesAreaCode],
               [SalesArea] = s.[SalesArea],
               [ProvinceCode] = s.[ProvinceCode],
               [Province] = s.[Province],
               [DistrictCode] = s.[DistrictCode],
               [District] = s.[District],
               [PAName] = s.[PAName],
               [PALName] = s.[PALName],
               [PASName] = s.[PASName],
               [OutletName] = s.[OutletName],
               [DMSCode] = s.[DMSCode],
               [SubCatCode] = s.[SubCatCode],
               [SubCatName] = s.[SubCatName],
               [BrandCode] = s.[BrandCode],
               [BrandName] = s.[BrandName],
               [SKUName] = s.[SKUName],
               [Unit] = s.[Unit],
               [Target] = s.[Target],
               [ConversionFactor] = s.[ConversionFactor],
               [ReportTarget] = s.[ReportTarget],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_KPI_TARGET_F.[Cycle] = s.[Cycle]
          AND DWH.PA_KPI_TARGET_F.[PACode] = s.[PACode]
          AND DWH.PA_KPI_TARGET_F.[PALCode] = s.[PALCode]
          AND DWH.PA_KPI_TARGET_F.[PASCode] = s.[PASCode]
          AND DWH.PA_KPI_TARGET_F.[TCCode] = s.[TCCode]
          AND DWH.PA_KPI_TARGET_F.[OutletCode] = s.[OutletCode]
          AND DWH.PA_KPI_TARGET_F.[SKUCode] = s.[SKUCode]
          AND ISNULL(DWH.PA_KPI_TARGET_F.[PAType], N'') = ISNULL(s.[PAType], N'')
          AND (   DWH.PA_KPI_TARGET_F.IsDeleted = 1
               OR  (   DWH.PA_KPI_TARGET_F.[CycleNbr] <> s.[CycleNbr]
               OR (DWH.PA_KPI_TARGET_F.[CycleNbr] IS NULL AND s.[CycleNbr] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[CycleNbr] IS NOT NULL AND s.[CycleNbr] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[ReportMonth] <> s.[ReportMonth]
               OR (DWH.PA_KPI_TARGET_F.[ReportMonth] IS NULL AND s.[ReportMonth] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[ReportMonth] IS NOT NULL AND s.[ReportMonth] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[TCName] <> s.[TCName]
               OR (DWH.PA_KPI_TARGET_F.[TCName] IS NULL AND s.[TCName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[TCName] IS NOT NULL AND s.[TCName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SalesRegionCode] <> s.[SalesRegionCode]
               OR (DWH.PA_KPI_TARGET_F.[SalesRegionCode] IS NULL AND s.[SalesRegionCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SalesRegionCode] IS NOT NULL AND s.[SalesRegionCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SalesRegion] <> s.[SalesRegion]
               OR (DWH.PA_KPI_TARGET_F.[SalesRegion] IS NULL AND s.[SalesRegion] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SalesRegion] IS NOT NULL AND s.[SalesRegion] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SalesAreaCode] <> s.[SalesAreaCode]
               OR (DWH.PA_KPI_TARGET_F.[SalesAreaCode] IS NULL AND s.[SalesAreaCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SalesAreaCode] IS NOT NULL AND s.[SalesAreaCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SalesArea] <> s.[SalesArea]
               OR (DWH.PA_KPI_TARGET_F.[SalesArea] IS NULL AND s.[SalesArea] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SalesArea] IS NOT NULL AND s.[SalesArea] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_KPI_TARGET_F.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[Province] <> s.[Province]
               OR (DWH.PA_KPI_TARGET_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_KPI_TARGET_F.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[District] <> s.[District]
               OR (DWH.PA_KPI_TARGET_F.[District] IS NULL AND s.[District] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[District] IS NOT NULL AND s.[District] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[PAName] <> s.[PAName]
               OR (DWH.PA_KPI_TARGET_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[PALName] <> s.[PALName]
               OR (DWH.PA_KPI_TARGET_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[PASName] <> s.[PASName]
               OR (DWH.PA_KPI_TARGET_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[OutletName] <> s.[OutletName]
               OR (DWH.PA_KPI_TARGET_F.[OutletName] IS NULL AND s.[OutletName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[OutletName] IS NOT NULL AND s.[OutletName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[DMSCode] <> s.[DMSCode]
               OR (DWH.PA_KPI_TARGET_F.[DMSCode] IS NULL AND s.[DMSCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[DMSCode] IS NOT NULL AND s.[DMSCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SubCatCode] <> s.[SubCatCode]
               OR (DWH.PA_KPI_TARGET_F.[SubCatCode] IS NULL AND s.[SubCatCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SubCatCode] IS NOT NULL AND s.[SubCatCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SubCatName] <> s.[SubCatName]
               OR (DWH.PA_KPI_TARGET_F.[SubCatName] IS NULL AND s.[SubCatName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SubCatName] IS NOT NULL AND s.[SubCatName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[BrandCode] <> s.[BrandCode]
               OR (DWH.PA_KPI_TARGET_F.[BrandCode] IS NULL AND s.[BrandCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[BrandCode] IS NOT NULL AND s.[BrandCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[BrandName] <> s.[BrandName]
               OR (DWH.PA_KPI_TARGET_F.[BrandName] IS NULL AND s.[BrandName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[BrandName] IS NOT NULL AND s.[BrandName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SKUName] <> s.[SKUName]
               OR (DWH.PA_KPI_TARGET_F.[SKUName] IS NULL AND s.[SKUName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SKUName] IS NOT NULL AND s.[SKUName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[Unit] <> s.[Unit]
               OR (DWH.PA_KPI_TARGET_F.[Unit] IS NULL AND s.[Unit] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[Unit] IS NOT NULL AND s.[Unit] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[Target] <> s.[Target]
               OR (DWH.PA_KPI_TARGET_F.[Target] IS NULL AND s.[Target] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[Target] IS NOT NULL AND s.[Target] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[ConversionFactor] <> s.[ConversionFactor]
               OR (DWH.PA_KPI_TARGET_F.[ConversionFactor] IS NULL AND s.[ConversionFactor] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[ConversionFactor] IS NOT NULL AND s.[ConversionFactor] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[ReportTarget] <> s.[ReportTarget]
               OR (DWH.PA_KPI_TARGET_F.[ReportTarget] IS NULL AND s.[ReportTarget] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[ReportTarget] IS NOT NULL AND s.[ReportTarget] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_KPI_TARGET_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_KPI_TARGET_F.[Cycle] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[Cycle] = DWH.PA_KPI_TARGET_F.[Cycle]
                             AND s.[PACode] = DWH.PA_KPI_TARGET_F.[PACode]
                             AND s.[PALCode] = DWH.PA_KPI_TARGET_F.[PALCode]
                             AND s.[PASCode] = DWH.PA_KPI_TARGET_F.[PASCode]
                             AND s.[TCCode] = DWH.PA_KPI_TARGET_F.[TCCode]
                             AND s.[OutletCode] = DWH.PA_KPI_TARGET_F.[OutletCode]
                             AND s.[SKUCode] = DWH.PA_KPI_TARGET_F.[SKUCode]
                             AND ISNULL(s.[PAType], N'') = ISNULL(DWH.PA_KPI_TARGET_F.[PAType], N''));
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_KPI_TARGET_F
              ([Cycle], [CycleNbr], [ReportMonth], [TCCode], [TCName], [SalesRegionCode], [SalesRegion], [SalesAreaCode], [SalesArea], [ProvinceCode], [Province], [DistrictCode], [District], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [OutletCode], [OutletName], [DMSCode], [SubCatCode], [SubCatName], [BrandCode], [BrandName], [SKUCode], [SKUName], [Unit], [Target], [ConversionFactor], [ReportTarget], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[Cycle], s.[CycleNbr], s.[ReportMonth], s.[TCCode], s.[TCName], s.[SalesRegionCode], s.[SalesRegion], s.[SalesAreaCode], s.[SalesArea], s.[ProvinceCode], s.[Province], s.[DistrictCode], s.[District], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[OutletCode], s.[OutletName], s.[DMSCode], s.[SubCatCode], s.[SubCatName], s.[BrandCode], s.[BrandName], s.[SKUCode], s.[SKUName], s.[Unit], s.[Target], s.[ConversionFactor], s.[ReportTarget], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_KPI_TARGET_F AS t
                           WHERE t.[Cycle] = s.[Cycle]
                             AND t.[PACode] = s.[PACode]
                             AND t.[PALCode] = s.[PALCode]
                             AND t.[PASCode] = s.[PASCode]
                             AND t.[TCCode] = s.[TCCode]
                             AND t.[OutletCode] = s.[OutletCode]
                             AND t.[SKUCode] = s.[SKUCode]
                             AND ISNULL(t.[PAType], N'') = ISNULL(s.[PAType], N''));
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_KPI_TARGET', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_CHECKIN_CHECKOUT', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_CHECKIN_CHECKOUT;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_CHECKIN_CHECKOUT] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @ScopeFrom DATE;
    DECLARE @ScopeTo   DATE;
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_CHECKIN_CHECKOUT_FS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_CHECKIN_CHECKOUT_FS
                         WHERE [WorkingDay] IS NULL
                            OR [PACode] IS NULL
                            OR [Outlet] IS NULL
                            OR [WorkingShiftCode] IS NULL
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([Outlet])) = N''
                            OR LTRIM(RTRIM([WorkingShiftCode])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([WorkingDay], [PACode], [Outlet], [WorkingShiftCode]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_CHECKIN_CHECKOUT_FS AS s
        GROUP BY s.[WorkingDay], s.[PACode], s.[Outlet], s.[WorkingShiftCode], ISNULL(s.[BranchCode], N'')
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_CHECKIN_CHECKOUT', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[BranchCode], x.[BranchName], x.[SalesRegion], x.[SalesArea], x.[Province], x.[Ward],
               x.[Outlet], x.[OutletName], x.[PACode], x.[PAName], x.[PAType], x.[PALCode],
               x.[PALName], x.[PASCode], x.[PASName], x.[WorkingDay], x.[WorkingShiftCode], x.[StartTime],
               x.[EndTime], x.[PAAbsent], x.[OutletOperation], x.[CheckinTime], x.[CheckoutTime], x.[TotalWorkingHours],
               x.[CheckinLatitude], x.[CheckinLongitude], x.[CheckoutLatitude], x.[CheckoutLongitude], x.[CheckinNote], x.[CheckoutNote],
               x.[IsEvent], x.[EventCode], x.[EventType]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[WorkingDay], s.[PACode], s.[Outlet], s.[WorkingShiftCode], ISNULL(s.[BranchCode], N'')
                                      ORDER BY s.[BranchName], s.[SalesRegion], s.[SalesArea], s.[OutletName], s.[PAName],
                                               s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName],
                                               s.[StartTime], s.[EndTime], s.[PAAbsent], s.[OutletOperation], s.[CheckinTime],
                                               s.[CheckoutTime], s.[TotalWorkingHours], s.[CheckinLatitude], s.[CheckinLongitude], s.[CheckoutLatitude],
                                               s.[CheckoutLongitude], s.[IsEvent], s.[EventCode], s.[EventType]) AS RowNo
            FROM STG.PA_CHECKIN_CHECKOUT_FS AS s
        ) AS x
        WHERE x.RowNo = 1;
        SET @ScopeFrom = (SELECT MIN([WorkingDay]) FROM STG.PA_CHECKIN_CHECKOUT_FS);
        SET @ScopeTo   = (SELECT MAX([WorkingDay]) FROM STG.PA_CHECKIN_CHECKOUT_FS);
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_CHECKIN_CHECKOUT_F
        SET    [BranchName] = s.[BranchName],
               [SalesRegion] = s.[SalesRegion],
               [SalesArea] = s.[SalesArea],
               [Province] = s.[Province],
               [Ward] = s.[Ward],
               [OutletName] = s.[OutletName],
               [PAName] = s.[PAName],
               [PAType] = s.[PAType],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [StartTime] = s.[StartTime],
               [EndTime] = s.[EndTime],
               [PAAbsent] = s.[PAAbsent],
               [OutletOperation] = s.[OutletOperation],
               [CheckinTime] = s.[CheckinTime],
               [CheckoutTime] = s.[CheckoutTime],
               [TotalWorkingHours] = s.[TotalWorkingHours],
               [CheckinLatitude] = s.[CheckinLatitude],
               [CheckinLongitude] = s.[CheckinLongitude],
               [CheckoutLatitude] = s.[CheckoutLatitude],
               [CheckoutLongitude] = s.[CheckoutLongitude],
               [CheckinNote] = s.[CheckinNote],
               [CheckoutNote] = s.[CheckoutNote],
               [IsEvent] = s.[IsEvent],
               [EventCode] = s.[EventCode],
               [EventType] = s.[EventType],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_CHECKIN_CHECKOUT_F.[WorkingDay] = s.[WorkingDay]
          AND DWH.PA_CHECKIN_CHECKOUT_F.[PACode] = s.[PACode]
          AND DWH.PA_CHECKIN_CHECKOUT_F.[Outlet] = s.[Outlet]
          AND DWH.PA_CHECKIN_CHECKOUT_F.[WorkingShiftCode] = s.[WorkingShiftCode]
          AND ISNULL(DWH.PA_CHECKIN_CHECKOUT_F.[BranchCode], N'') = ISNULL(s.[BranchCode], N'')
          AND (   DWH.PA_CHECKIN_CHECKOUT_F.IsDeleted = 1
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[BranchName] <> s.[BranchName]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[BranchName] IS NULL AND s.[BranchName] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[BranchName] IS NOT NULL AND s.[BranchName] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[SalesRegion] <> s.[SalesRegion]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[SalesRegion] IS NULL AND s.[SalesRegion] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[SalesRegion] IS NOT NULL AND s.[SalesRegion] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[SalesArea] <> s.[SalesArea]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[SalesArea] IS NULL AND s.[SalesArea] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[SalesArea] IS NOT NULL AND s.[SalesArea] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[Province] <> s.[Province]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[Ward] <> s.[Ward]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[Ward] IS NULL AND s.[Ward] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[Ward] IS NOT NULL AND s.[Ward] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[OutletName] <> s.[OutletName]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[OutletName] IS NULL AND s.[OutletName] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[OutletName] IS NOT NULL AND s.[OutletName] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PAName] <> s.[PAName]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PAType] <> s.[PAType]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PALName] <> s.[PALName]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PASName] <> s.[PASName]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[StartTime] <> s.[StartTime]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[StartTime] IS NULL AND s.[StartTime] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[StartTime] IS NOT NULL AND s.[StartTime] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[EndTime] <> s.[EndTime]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EndTime] IS NULL AND s.[EndTime] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EndTime] IS NOT NULL AND s.[EndTime] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PAAbsent] <> s.[PAAbsent]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAAbsent] IS NULL AND s.[PAAbsent] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAAbsent] IS NOT NULL AND s.[PAAbsent] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[OutletOperation] <> s.[OutletOperation]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[OutletOperation] IS NULL AND s.[OutletOperation] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[OutletOperation] IS NOT NULL AND s.[OutletOperation] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckinTime] <> s.[CheckinTime]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinTime] IS NULL AND s.[CheckinTime] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinTime] IS NOT NULL AND s.[CheckinTime] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutTime] <> s.[CheckoutTime]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutTime] IS NULL AND s.[CheckoutTime] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutTime] IS NOT NULL AND s.[CheckoutTime] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[TotalWorkingHours] <> s.[TotalWorkingHours]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[TotalWorkingHours] IS NULL AND s.[TotalWorkingHours] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[TotalWorkingHours] IS NOT NULL AND s.[TotalWorkingHours] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLatitude] <> s.[CheckinLatitude]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLatitude] IS NULL AND s.[CheckinLatitude] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLatitude] IS NOT NULL AND s.[CheckinLatitude] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLongitude] <> s.[CheckinLongitude]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLongitude] IS NULL AND s.[CheckinLongitude] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLongitude] IS NOT NULL AND s.[CheckinLongitude] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLatitude] <> s.[CheckoutLatitude]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLatitude] IS NULL AND s.[CheckoutLatitude] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLatitude] IS NOT NULL AND s.[CheckoutLatitude] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLongitude] <> s.[CheckoutLongitude]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLongitude] IS NULL AND s.[CheckoutLongitude] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLongitude] IS NOT NULL AND s.[CheckoutLongitude] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckinNote] <> s.[CheckinNote]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinNote] IS NULL AND s.[CheckinNote] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinNote] IS NOT NULL AND s.[CheckinNote] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutNote] <> s.[CheckoutNote]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutNote] IS NULL AND s.[CheckoutNote] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutNote] IS NOT NULL AND s.[CheckoutNote] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[IsEvent] <> s.[IsEvent]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[IsEvent] IS NULL AND s.[IsEvent] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[IsEvent] IS NOT NULL AND s.[IsEvent] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[EventCode] <> s.[EventCode]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EventCode] IS NULL AND s.[EventCode] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EventCode] IS NOT NULL AND s.[EventCode] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[EventType] <> s.[EventType]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EventType] IS NULL AND s.[EventType] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EventType] IS NOT NULL AND s.[EventType] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_CHECKIN_CHECKOUT_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_CHECKIN_CHECKOUT_F.[WorkingDay] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[WorkingDay] = DWH.PA_CHECKIN_CHECKOUT_F.[WorkingDay]
                             AND s.[PACode] = DWH.PA_CHECKIN_CHECKOUT_F.[PACode]
                             AND s.[Outlet] = DWH.PA_CHECKIN_CHECKOUT_F.[Outlet]
                             AND s.[WorkingShiftCode] = DWH.PA_CHECKIN_CHECKOUT_F.[WorkingShiftCode]
                             AND ISNULL(s.[BranchCode], N'') = ISNULL(DWH.PA_CHECKIN_CHECKOUT_F.[BranchCode], N''));
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_CHECKIN_CHECKOUT_F
              ([BranchCode], [BranchName], [SalesRegion], [SalesArea], [Province], [Ward], [Outlet], [OutletName], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [WorkingDay], [WorkingShiftCode], [StartTime], [EndTime], [PAAbsent], [OutletOperation], [CheckinTime], [CheckoutTime], [TotalWorkingHours], [CheckinLatitude], [CheckinLongitude], [CheckoutLatitude], [CheckoutLongitude], [CheckinNote], [CheckoutNote], [IsEvent], [EventCode], [EventType], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[BranchCode], s.[BranchName], s.[SalesRegion], s.[SalesArea], s.[Province], s.[Ward], s.[Outlet], s.[OutletName], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[WorkingDay], s.[WorkingShiftCode], s.[StartTime], s.[EndTime], s.[PAAbsent], s.[OutletOperation], s.[CheckinTime], s.[CheckoutTime], s.[TotalWorkingHours], s.[CheckinLatitude], s.[CheckinLongitude], s.[CheckoutLatitude], s.[CheckoutLongitude], s.[CheckinNote], s.[CheckoutNote], s.[IsEvent], s.[EventCode], s.[EventType], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_CHECKIN_CHECKOUT_F AS t
                           WHERE t.[WorkingDay] = s.[WorkingDay]
                             AND t.[PACode] = s.[PACode]
                             AND t.[Outlet] = s.[Outlet]
                             AND t.[WorkingShiftCode] = s.[WorkingShiftCode]
                             AND ISNULL(t.[BranchCode], N'') = ISNULL(s.[BranchCode], N''));
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_CHECKIN_CHECKOUT', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_SALES_VOLUME', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_SALES_VOLUME;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_SALES_VOLUME] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @ScopeFrom DATE;
    DECLARE @ScopeTo   DATE;
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_SALES_VOLUME_FS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_SALES_VOLUME_FS
                         WHERE [OrderNumber] IS NULL
                            OR [TCCode] IS NULL
                            OR [PACode] IS NULL
                            OR [ProductCode] IS NULL
                            OR [SOUnit] IS NULL
                            OR [Price] IS NULL
                            OR LTRIM(RTRIM([OrderNumber])) = N''
                            OR LTRIM(RTRIM([TCCode])) = N''
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([ProductCode])) = N''
                            OR LTRIM(RTRIM([SOUnit])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([OrderNumber], [TCCode], [PACode], [ProductCode], [SOUnit], [Price]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_SALES_VOLUME_FS AS s
        GROUP BY s.[OrderNumber], s.[TCCode], s.[PACode], s.[ProductCode], s.[SOUnit], s.[Price]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SALES_VOLUME', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[OrderDate], x.[OrderNumber], x.[TCCode], x.[TCName], x.[SalesRegionCode], x.[SalesRegion],
               x.[SalesAreaCode], x.[SalesArea], x.[ProvinceCode], x.[Province], x.[WardCode], x.[Ward],
               x.[PACode], x.[PAName], x.[PAType], x.[PALCode], x.[PALName], x.[PASCode],
               x.[PASName], x.[DMSCode], x.[OutletCode], x.[OutletName], x.[Address], x.[ChannelName],
               x.[Segment], x.[SubSegment], x.[ShiftName], x.[ProductCode], x.[ProductName], x.[SubCatCode],
               x.[SubCatName], x.[BrandCode], x.[BrandName], x.[SKUCode], x.[SKUName], x.[SalesVolume],
               x.[SOUnit], x.[CoefficientCnv], x.[ReportActual], x.[ReportUnit], x.[Price], x.[IsEvent],
               x.[EventType], x.[OrderRemark]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[OrderNumber], s.[TCCode], s.[PACode], s.[ProductCode], s.[SOUnit], s.[Price]
                                      ORDER BY s.[OrderDate], s.[TCName], s.[SalesRegionCode], s.[SalesRegion], s.[SalesAreaCode],
                                               s.[SalesArea], s.[ProvinceCode], s.[Province], s.[WardCode], s.[Ward],
                                               s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode],
                                               s.[PASName], s.[DMSCode], s.[OutletCode], s.[OutletName], s.[ChannelName],
                                               s.[Segment], s.[SubSegment], s.[ShiftName], s.[ProductName], s.[SubCatCode],
                                               s.[SubCatName], s.[BrandCode], s.[BrandName], s.[SKUCode], s.[SKUName],
                                               s.[SalesVolume], s.[CoefficientCnv], s.[ReportActual], s.[ReportUnit], s.[IsEvent],
                                               s.[EventType]) AS RowNo
            FROM STG.PA_SALES_VOLUME_FS AS s
        ) AS x
        WHERE x.RowNo = 1;
        SET @ScopeFrom = (SELECT MIN([OrderDate]) FROM STG.PA_SALES_VOLUME_FS);
        SET @ScopeTo   = (SELECT MAX([OrderDate]) FROM STG.PA_SALES_VOLUME_FS);
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_SALES_VOLUME_F
        SET    [OrderDate] = s.[OrderDate],
               [TCName] = s.[TCName],
               [SalesRegionCode] = s.[SalesRegionCode],
               [SalesRegion] = s.[SalesRegion],
               [SalesAreaCode] = s.[SalesAreaCode],
               [SalesArea] = s.[SalesArea],
               [ProvinceCode] = s.[ProvinceCode],
               [Province] = s.[Province],
               [WardCode] = s.[WardCode],
               [Ward] = s.[Ward],
               [PAName] = s.[PAName],
               [PAType] = s.[PAType],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [DMSCode] = s.[DMSCode],
               [OutletCode] = s.[OutletCode],
               [OutletName] = s.[OutletName],
               [Address] = s.[Address],
               [ChannelName] = s.[ChannelName],
               [Segment] = s.[Segment],
               [SubSegment] = s.[SubSegment],
               [ShiftName] = s.[ShiftName],
               [ProductName] = s.[ProductName],
               [SubCatCode] = s.[SubCatCode],
               [SubCatName] = s.[SubCatName],
               [BrandCode] = s.[BrandCode],
               [BrandName] = s.[BrandName],
               [SKUCode] = s.[SKUCode],
               [SKUName] = s.[SKUName],
               [SalesVolume] = s.[SalesVolume],
               [CoefficientCnv] = s.[CoefficientCnv],
               [ReportActual] = s.[ReportActual],
               [ReportUnit] = s.[ReportUnit],
               [IsEvent] = s.[IsEvent],
               [EventType] = s.[EventType],
               [OrderRemark] = s.[OrderRemark],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_SALES_VOLUME_F.[OrderNumber] = s.[OrderNumber]
          AND DWH.PA_SALES_VOLUME_F.[TCCode] = s.[TCCode]
          AND DWH.PA_SALES_VOLUME_F.[PACode] = s.[PACode]
          AND DWH.PA_SALES_VOLUME_F.[ProductCode] = s.[ProductCode]
          AND DWH.PA_SALES_VOLUME_F.[SOUnit] = s.[SOUnit]
          AND DWH.PA_SALES_VOLUME_F.[Price] = s.[Price]
          AND (   DWH.PA_SALES_VOLUME_F.IsDeleted = 1
               OR  (   DWH.PA_SALES_VOLUME_F.[OrderDate] <> s.[OrderDate]
               OR (DWH.PA_SALES_VOLUME_F.[OrderDate] IS NULL AND s.[OrderDate] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[OrderDate] IS NOT NULL AND s.[OrderDate] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[TCName] <> s.[TCName]
               OR (DWH.PA_SALES_VOLUME_F.[TCName] IS NULL AND s.[TCName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[TCName] IS NOT NULL AND s.[TCName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SalesRegionCode] <> s.[SalesRegionCode]
               OR (DWH.PA_SALES_VOLUME_F.[SalesRegionCode] IS NULL AND s.[SalesRegionCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SalesRegionCode] IS NOT NULL AND s.[SalesRegionCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SalesRegion] <> s.[SalesRegion]
               OR (DWH.PA_SALES_VOLUME_F.[SalesRegion] IS NULL AND s.[SalesRegion] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SalesRegion] IS NOT NULL AND s.[SalesRegion] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SalesAreaCode] <> s.[SalesAreaCode]
               OR (DWH.PA_SALES_VOLUME_F.[SalesAreaCode] IS NULL AND s.[SalesAreaCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SalesAreaCode] IS NOT NULL AND s.[SalesAreaCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SalesArea] <> s.[SalesArea]
               OR (DWH.PA_SALES_VOLUME_F.[SalesArea] IS NULL AND s.[SalesArea] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SalesArea] IS NOT NULL AND s.[SalesArea] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_SALES_VOLUME_F.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[Province] <> s.[Province]
               OR (DWH.PA_SALES_VOLUME_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[WardCode] <> s.[WardCode]
               OR (DWH.PA_SALES_VOLUME_F.[WardCode] IS NULL AND s.[WardCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[WardCode] IS NOT NULL AND s.[WardCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[Ward] <> s.[Ward]
               OR (DWH.PA_SALES_VOLUME_F.[Ward] IS NULL AND s.[Ward] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[Ward] IS NOT NULL AND s.[Ward] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PAName] <> s.[PAName]
               OR (DWH.PA_SALES_VOLUME_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PAType] <> s.[PAType]
               OR (DWH.PA_SALES_VOLUME_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_SALES_VOLUME_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PALName] <> s.[PALName]
               OR (DWH.PA_SALES_VOLUME_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_SALES_VOLUME_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PASName] <> s.[PASName]
               OR (DWH.PA_SALES_VOLUME_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[DMSCode] <> s.[DMSCode]
               OR (DWH.PA_SALES_VOLUME_F.[DMSCode] IS NULL AND s.[DMSCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[DMSCode] IS NOT NULL AND s.[DMSCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[OutletCode] <> s.[OutletCode]
               OR (DWH.PA_SALES_VOLUME_F.[OutletCode] IS NULL AND s.[OutletCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[OutletCode] IS NOT NULL AND s.[OutletCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[OutletName] <> s.[OutletName]
               OR (DWH.PA_SALES_VOLUME_F.[OutletName] IS NULL AND s.[OutletName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[OutletName] IS NOT NULL AND s.[OutletName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[Address] <> s.[Address]
               OR (DWH.PA_SALES_VOLUME_F.[Address] IS NULL AND s.[Address] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[Address] IS NOT NULL AND s.[Address] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ChannelName] <> s.[ChannelName]
               OR (DWH.PA_SALES_VOLUME_F.[ChannelName] IS NULL AND s.[ChannelName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ChannelName] IS NOT NULL AND s.[ChannelName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[Segment] <> s.[Segment]
               OR (DWH.PA_SALES_VOLUME_F.[Segment] IS NULL AND s.[Segment] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[Segment] IS NOT NULL AND s.[Segment] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SubSegment] <> s.[SubSegment]
               OR (DWH.PA_SALES_VOLUME_F.[SubSegment] IS NULL AND s.[SubSegment] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SubSegment] IS NOT NULL AND s.[SubSegment] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ShiftName] <> s.[ShiftName]
               OR (DWH.PA_SALES_VOLUME_F.[ShiftName] IS NULL AND s.[ShiftName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ShiftName] IS NOT NULL AND s.[ShiftName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ProductName] <> s.[ProductName]
               OR (DWH.PA_SALES_VOLUME_F.[ProductName] IS NULL AND s.[ProductName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ProductName] IS NOT NULL AND s.[ProductName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SubCatCode] <> s.[SubCatCode]
               OR (DWH.PA_SALES_VOLUME_F.[SubCatCode] IS NULL AND s.[SubCatCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SubCatCode] IS NOT NULL AND s.[SubCatCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SubCatName] <> s.[SubCatName]
               OR (DWH.PA_SALES_VOLUME_F.[SubCatName] IS NULL AND s.[SubCatName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SubCatName] IS NOT NULL AND s.[SubCatName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[BrandCode] <> s.[BrandCode]
               OR (DWH.PA_SALES_VOLUME_F.[BrandCode] IS NULL AND s.[BrandCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[BrandCode] IS NOT NULL AND s.[BrandCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[BrandName] <> s.[BrandName]
               OR (DWH.PA_SALES_VOLUME_F.[BrandName] IS NULL AND s.[BrandName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[BrandName] IS NOT NULL AND s.[BrandName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SKUCode] <> s.[SKUCode]
               OR (DWH.PA_SALES_VOLUME_F.[SKUCode] IS NULL AND s.[SKUCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SKUCode] IS NOT NULL AND s.[SKUCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SKUName] <> s.[SKUName]
               OR (DWH.PA_SALES_VOLUME_F.[SKUName] IS NULL AND s.[SKUName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SKUName] IS NOT NULL AND s.[SKUName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SalesVolume] <> s.[SalesVolume]
               OR (DWH.PA_SALES_VOLUME_F.[SalesVolume] IS NULL AND s.[SalesVolume] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SalesVolume] IS NOT NULL AND s.[SalesVolume] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[CoefficientCnv] <> s.[CoefficientCnv]
               OR (DWH.PA_SALES_VOLUME_F.[CoefficientCnv] IS NULL AND s.[CoefficientCnv] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[CoefficientCnv] IS NOT NULL AND s.[CoefficientCnv] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ReportActual] <> s.[ReportActual]
               OR (DWH.PA_SALES_VOLUME_F.[ReportActual] IS NULL AND s.[ReportActual] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ReportActual] IS NOT NULL AND s.[ReportActual] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ReportUnit] <> s.[ReportUnit]
               OR (DWH.PA_SALES_VOLUME_F.[ReportUnit] IS NULL AND s.[ReportUnit] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ReportUnit] IS NOT NULL AND s.[ReportUnit] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[IsEvent] <> s.[IsEvent]
               OR (DWH.PA_SALES_VOLUME_F.[IsEvent] IS NULL AND s.[IsEvent] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[IsEvent] IS NOT NULL AND s.[IsEvent] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[EventType] <> s.[EventType]
               OR (DWH.PA_SALES_VOLUME_F.[EventType] IS NULL AND s.[EventType] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[EventType] IS NOT NULL AND s.[EventType] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[OrderRemark] <> s.[OrderRemark]
               OR (DWH.PA_SALES_VOLUME_F.[OrderRemark] IS NULL AND s.[OrderRemark] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[OrderRemark] IS NOT NULL AND s.[OrderRemark] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_SALES_VOLUME_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_SALES_VOLUME_F.[OrderDate] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[OrderNumber] = DWH.PA_SALES_VOLUME_F.[OrderNumber]
                             AND s.[TCCode] = DWH.PA_SALES_VOLUME_F.[TCCode]
                             AND s.[PACode] = DWH.PA_SALES_VOLUME_F.[PACode]
                             AND s.[ProductCode] = DWH.PA_SALES_VOLUME_F.[ProductCode]
                             AND s.[SOUnit] = DWH.PA_SALES_VOLUME_F.[SOUnit]
                             AND s.[Price] = DWH.PA_SALES_VOLUME_F.[Price]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_SALES_VOLUME_F
              ([OrderDate], [OrderNumber], [TCCode], [TCName], [SalesRegionCode], [SalesRegion], [SalesAreaCode], [SalesArea], [ProvinceCode], [Province], [WardCode], [Ward], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [DMSCode], [OutletCode], [OutletName], [Address], [ChannelName], [Segment], [SubSegment], [ShiftName], [ProductCode], [ProductName], [SubCatCode], [SubCatName], [BrandCode], [BrandName], [SKUCode], [SKUName], [SalesVolume], [SOUnit], [CoefficientCnv], [ReportActual], [ReportUnit], [Price], [IsEvent], [EventType], [OrderRemark], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[OrderDate], s.[OrderNumber], s.[TCCode], s.[TCName], s.[SalesRegionCode], s.[SalesRegion], s.[SalesAreaCode], s.[SalesArea], s.[ProvinceCode], s.[Province], s.[WardCode], s.[Ward], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[DMSCode], s.[OutletCode], s.[OutletName], s.[Address], s.[ChannelName], s.[Segment], s.[SubSegment], s.[ShiftName], s.[ProductCode], s.[ProductName], s.[SubCatCode], s.[SubCatName], s.[BrandCode], s.[BrandName], s.[SKUCode], s.[SKUName], s.[SalesVolume], s.[SOUnit], s.[CoefficientCnv], s.[ReportActual], s.[ReportUnit], s.[Price], s.[IsEvent], s.[EventType], s.[OrderRemark], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_SALES_VOLUME_F AS t
                           WHERE t.[OrderNumber] = s.[OrderNumber]
                             AND t.[TCCode] = s.[TCCode]
                             AND t.[PACode] = s.[PACode]
                             AND t.[ProductCode] = s.[ProductCode]
                             AND t.[SOUnit] = s.[SOUnit]
                             AND t.[Price] = s.[Price]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SALES_VOLUME', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_SHARE_OF_TABLE', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_SHARE_OF_TABLE;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_SHARE_OF_TABLE] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @ScopeFrom DATE;
    DECLARE @ScopeTo   DATE;
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_SHARE_OF_TABLE_FS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_SHARE_OF_TABLE_FS
                         WHERE [CreateDate] IS NULL
                            OR [PACode] IS NULL
                            OR [OutletCode] IS NULL
                            OR [WorkingShiftCode] IS NULL
                            OR [BranchCode] IS NULL
                            OR [CreateTime] IS NULL
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([OutletCode])) = N''
                            OR LTRIM(RTRIM([WorkingShiftCode])) = N''
                            OR LTRIM(RTRIM([BranchCode])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([CreateDate], [PACode], [OutletCode], [WorkingShiftCode], [BranchCode], [CreateTime]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_SHARE_OF_TABLE_FS AS s
        GROUP BY s.[CreateDate], s.[PACode], s.[OutletCode], s.[WorkingShiftCode], s.[BranchCode], s.[CreateTime]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - vẫn nạp đủ mọi dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SHARE_OF_TABLE', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @ScopeFrom = (SELECT MIN([CreateDate]) FROM STG.PA_SHARE_OF_TABLE_FS);
        SET @ScopeTo   = (SELECT MAX([CreateDate]) FROM STG.PA_SHARE_OF_TABLE_FS);
        BEGIN TRAN;
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_SHARE_OF_TABLE_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_SHARE_OF_TABLE_F.[CreateDate] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM STG.PA_SHARE_OF_TABLE_FS AS s
                           WHERE s.[CreateDate] = DWH.PA_SHARE_OF_TABLE_F.[CreateDate]
                             AND s.[PACode] = DWH.PA_SHARE_OF_TABLE_F.[PACode]
                             AND s.[OutletCode] = DWH.PA_SHARE_OF_TABLE_F.[OutletCode]
                             AND s.[WorkingShiftCode] = DWH.PA_SHARE_OF_TABLE_F.[WorkingShiftCode]
                             AND s.[BranchCode] = DWH.PA_SHARE_OF_TABLE_F.[BranchCode]
                             AND s.[CreateTime] = DWH.PA_SHARE_OF_TABLE_F.[CreateTime]);
        SET @Step = N'Xóa dòng trùng khóa ở DWH';
        DELETE FROM DWH.PA_SHARE_OF_TABLE_F
        WHERE  EXISTS (SELECT 1 FROM STG.PA_SHARE_OF_TABLE_FS AS s
                       WHERE s.[CreateDate] = DWH.PA_SHARE_OF_TABLE_F.[CreateDate]
                         AND s.[PACode] = DWH.PA_SHARE_OF_TABLE_F.[PACode]
                         AND s.[OutletCode] = DWH.PA_SHARE_OF_TABLE_F.[OutletCode]
                         AND s.[WorkingShiftCode] = DWH.PA_SHARE_OF_TABLE_F.[WorkingShiftCode]
                         AND s.[BranchCode] = DWH.PA_SHARE_OF_TABLE_F.[BranchCode]
                         AND s.[CreateTime] = DWH.PA_SHARE_OF_TABLE_F.[CreateTime]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_SHARE_OF_TABLE_F
              ([SalesRegionCode], [SalesRegionName], [SalesAreaCode], [SalesAreaName], [BranchCode], [BranchName], [ProvinceCode], [ProvinceName], [DistrictCode], [DistrictName], [PASCode], [PASName], [PALCode], [PALName], [PACode], [PAName], [PAType], [OutletCode], [OutletName], [ChannelCode], [ChannelName], [SubSegmentCode], [SubSegmentName], [TableConvert], [SaigonBeer], [Competitors], [SoftDrink], [SharedTable], [Others], [TotalOfTable], [ShareOfTable], [PctConversion], [TotalBeerTable], [PctBSGShareOfBeerTable], [CreateDate], [WorkingShiftCode], [StartTime], [EndTime], [CreateTime], [CheckinTime], [CheckinNote], [CheckoutTime], [CheckoutNote], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[SalesRegionCode], s.[SalesRegionName], s.[SalesAreaCode], s.[SalesAreaName], s.[BranchCode], s.[BranchName], s.[ProvinceCode], s.[ProvinceName], s.[DistrictCode], s.[DistrictName], s.[PASCode], s.[PASName], s.[PALCode], s.[PALName], s.[PACode], s.[PAName], s.[PAType], s.[OutletCode], s.[OutletName], s.[ChannelCode], s.[ChannelName], s.[SubSegmentCode], s.[SubSegmentName], s.[TableConvert], s.[SaigonBeer], s.[Competitors], s.[SoftDrink], s.[SharedTable], s.[Others], s.[TotalOfTable], s.[ShareOfTable], s.[PctConversion], s.[TotalBeerTable], s.[PctBSGShareOfBeerTable], s.[CreateDate], s.[WorkingShiftCode], s.[StartTime], s.[EndTime], s.[CreateTime], s.[CheckinTime], s.[CheckinNote], s.[CheckoutTime], s.[CheckoutNote], 0, @Now, @Now, NULL
        FROM   STG.PA_SHARE_OF_TABLE_FS AS s;
        COMMIT TRAN;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SHARE_OF_TABLE', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_INVENTORY_END_SHIFT', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_INVENTORY_END_SHIFT;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_INVENTORY_END_SHIFT] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @ScopeFrom DATE;
    DECLARE @ScopeTo   DATE;
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra STG';
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_INVENTORY_END_SHIFT_FS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_INVENTORY_END_SHIFT_FS
                         WHERE [VisitDate] IS NULL
                            OR [BranchID] IS NULL
                            OR [PACode] IS NULL
                            OR [CustID] IS NULL
                            OR [InvtID] IS NULL
                            OR [ExpDate] IS NULL
                            OR LTRIM(RTRIM([BranchID])) = N''
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([CustID])) = N''
                            OR LTRIM(RTRIM([InvtID])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([VisitDate], [BranchID], [PACode], [CustID], [InvtID], [ExpDate]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_INVENTORY_END_SHIFT_FS AS s
        GROUP BY s.[VisitDate], s.[BranchID], s.[PACode], s.[CustID], s.[InvtID], s.[ExpDate]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_INVENTORY_END_SHIFT', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[AreaCode], x.[AreaName], x.[BranchID], x.[CpnyName], x.[PASCode], x.[PASName], x.[PALCode], x.[PALName],
               x.[ProvinceName], x.[DistrictName], x.[PATypeName], x.[PACode], x.[PAName], x.[VisitDate], x.[CustID],
               x.[CustName], x.[SKU], x.[InvtID], x.[Descr], x.[ReportUnit], x.[OpenStock], x.[AddStock], x.[SellStock],
               x.[CloseStock], x.[ExpDate], x.[SalesAdd], x.[EditSalesVolume]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[VisitDate], s.[BranchID], s.[PACode], s.[CustID], s.[InvtID], s.[ExpDate]
                                      ORDER BY s.[CloseStock] DESC, s.[OpenStock] DESC, s.[AddStock] DESC, s.[SellStock] DESC,
                                               s.[SalesAdd] DESC, s.[EditSalesVolume] DESC,
                                               s.[PAName], s.[PASCode], s.[PALCode], s.[SKU]) AS RowNo
            FROM STG.PA_INVENTORY_END_SHIFT_FS AS s
        ) AS x
        WHERE x.RowNo = 1;
        SET @ScopeFrom = (SELECT MIN([VisitDate]) FROM STG.PA_INVENTORY_END_SHIFT_FS);
        SET @ScopeTo   = (SELECT MAX([VisitDate]) FROM STG.PA_INVENTORY_END_SHIFT_FS);
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_INVENTORY_END_SHIFT_F
        SET    [AreaCode] = s.[AreaCode],
               [AreaName] = s.[AreaName],
               [CpnyName] = s.[CpnyName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [ProvinceName] = s.[ProvinceName],
               [DistrictName] = s.[DistrictName],
               [PATypeName] = s.[PATypeName],
               [PAName] = s.[PAName],
               [CustName] = s.[CustName],
               [SKU] = s.[SKU],
               [Descr] = s.[Descr],
               [ReportUnit] = s.[ReportUnit],
               [OpenStock] = s.[OpenStock],
               [AddStock] = s.[AddStock],
               [SellStock] = s.[SellStock],
               [CloseStock] = s.[CloseStock],
               [SalesAdd] = s.[SalesAdd],
               [EditSalesVolume] = s.[EditSalesVolume],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_INVENTORY_END_SHIFT_F.[VisitDate] = s.[VisitDate]
          AND DWH.PA_INVENTORY_END_SHIFT_F.[BranchID] = s.[BranchID]
          AND DWH.PA_INVENTORY_END_SHIFT_F.[PACode] = s.[PACode]
          AND DWH.PA_INVENTORY_END_SHIFT_F.[CustID] = s.[CustID]
          AND DWH.PA_INVENTORY_END_SHIFT_F.[InvtID] = s.[InvtID]
          AND DWH.PA_INVENTORY_END_SHIFT_F.[ExpDate] = s.[ExpDate]
          AND (   DWH.PA_INVENTORY_END_SHIFT_F.IsDeleted = 1
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[AreaCode] <> s.[AreaCode]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AreaCode] IS NULL AND s.[AreaCode] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AreaCode] IS NOT NULL AND s.[AreaCode] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[AreaName] <> s.[AreaName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AreaName] IS NULL AND s.[AreaName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AreaName] IS NOT NULL AND s.[AreaName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[CpnyName] <> s.[CpnyName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CpnyName] IS NULL AND s.[CpnyName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CpnyName] IS NOT NULL AND s.[CpnyName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PASName] <> s.[PASName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PALName] <> s.[PALName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[ProvinceName] <> s.[ProvinceName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[ProvinceName] IS NULL AND s.[ProvinceName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[ProvinceName] IS NOT NULL AND s.[ProvinceName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[DistrictName] <> s.[DistrictName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[DistrictName] IS NULL AND s.[DistrictName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[DistrictName] IS NOT NULL AND s.[DistrictName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PATypeName] <> s.[PATypeName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PATypeName] IS NULL AND s.[PATypeName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PATypeName] IS NOT NULL AND s.[PATypeName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PAName] <> s.[PAName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[CustName] <> s.[CustName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CustName] IS NULL AND s.[CustName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CustName] IS NOT NULL AND s.[CustName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[SKU] <> s.[SKU]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SKU] IS NULL AND s.[SKU] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SKU] IS NOT NULL AND s.[SKU] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[Descr] <> s.[Descr]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[Descr] IS NULL AND s.[Descr] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[Descr] IS NOT NULL AND s.[Descr] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[ReportUnit] <> s.[ReportUnit]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[ReportUnit] IS NULL AND s.[ReportUnit] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[ReportUnit] IS NOT NULL AND s.[ReportUnit] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[OpenStock] <> s.[OpenStock]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[OpenStock] IS NULL AND s.[OpenStock] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[OpenStock] IS NOT NULL AND s.[OpenStock] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[AddStock] <> s.[AddStock]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AddStock] IS NULL AND s.[AddStock] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AddStock] IS NOT NULL AND s.[AddStock] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[SellStock] <> s.[SellStock]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SellStock] IS NULL AND s.[SellStock] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SellStock] IS NOT NULL AND s.[SellStock] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[CloseStock] <> s.[CloseStock]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CloseStock] IS NULL AND s.[CloseStock] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CloseStock] IS NOT NULL AND s.[CloseStock] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[SalesAdd] <> s.[SalesAdd]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SalesAdd] IS NULL AND s.[SalesAdd] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SalesAdd] IS NOT NULL AND s.[SalesAdd] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[EditSalesVolume] <> s.[EditSalesVolume]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[EditSalesVolume] IS NULL AND s.[EditSalesVolume] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[EditSalesVolume] IS NOT NULL AND s.[EditSalesVolume] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_INVENTORY_END_SHIFT_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_INVENTORY_END_SHIFT_F.[VisitDate] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[VisitDate] = DWH.PA_INVENTORY_END_SHIFT_F.[VisitDate]
                             AND s.[BranchID] = DWH.PA_INVENTORY_END_SHIFT_F.[BranchID]
                             AND s.[PACode] = DWH.PA_INVENTORY_END_SHIFT_F.[PACode]
                             AND s.[CustID] = DWH.PA_INVENTORY_END_SHIFT_F.[CustID]
                             AND s.[InvtID] = DWH.PA_INVENTORY_END_SHIFT_F.[InvtID]
                             AND s.[ExpDate] = DWH.PA_INVENTORY_END_SHIFT_F.[ExpDate]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_INVENTORY_END_SHIFT_F
              ([AreaCode], [AreaName], [BranchID], [CpnyName], [PASCode], [PASName], [PALCode], [PALName], [ProvinceName], [DistrictName], [PATypeName], [PACode], [PAName], [VisitDate], [CustID], [CustName], [SKU], [InvtID], [Descr], [ReportUnit], [OpenStock], [AddStock], [SellStock], [CloseStock], [ExpDate], [SalesAdd], [EditSalesVolume], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[AreaCode], s.[AreaName], s.[BranchID], s.[CpnyName], s.[PASCode], s.[PASName], s.[PALCode], s.[PALName], s.[ProvinceName], s.[DistrictName], s.[PATypeName], s.[PACode], s.[PAName], s.[VisitDate], s.[CustID], s.[CustName], s.[SKU], s.[InvtID], s.[Descr], s.[ReportUnit], s.[OpenStock], s.[AddStock], s.[SellStock], s.[CloseStock], s.[ExpDate], s.[SalesAdd], s.[EditSalesVolume], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_INVENTORY_END_SHIFT_F AS t
                           WHERE t.[VisitDate] = s.[VisitDate]
                             AND t.[BranchID] = s.[BranchID]
                             AND t.[PACode] = s.[PACode]
                             AND t.[CustID] = s.[CustID]
                             AND t.[InvtID] = s.[InvtID]
                             AND t.[ExpDate] = s.[ExpDate]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_INVENTORY_END_SHIFT', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO
