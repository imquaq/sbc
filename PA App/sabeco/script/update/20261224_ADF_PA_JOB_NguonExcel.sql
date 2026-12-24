DECLARE @ColCnt INT;
SET @ColCnt = (SELECT COUNT(*) FROM sys.columns
               WHERE object_id = OBJECT_ID(N'ADF.PA_JOB') AND name IN (N'SRC_TYPE', N'SRC_PATH', N'SRC_FILE', N'SRC_SHEET', N'SRC_START_CELL'));
IF @ColCnt = 0
    ALTER TABLE ADF.PA_JOB ADD
        SRC_TYPE       NVARCHAR(20)  NULL,
        SRC_PATH       NVARCHAR(500) NULL,
        SRC_FILE       NVARCHAR(260) NULL,
        SRC_SHEET      NVARCHAR(100) NULL,
        SRC_START_CELL NVARCHAR(10)  NULL;
GO
UPDATE ADF.PA_JOB
SET    SRC_TYPE = CASE WHEN STAGE_GROUP = N'SIL' THEN N'SYNAPSE' ELSE N'PA_APP' END
WHERE  SRC_TYPE IS NULL;
GO
IF OBJECT_ID(N'ADF.PA_JOB_COLUMN') IS NULL
CREATE TABLE ADF.PA_JOB_COLUMN
(
    JOB_ID          INT             NOT NULL,
    EXCEL_COL       NVARCHAR(3)     NULL,
    SRC_COLUMN      NVARCHAR(500)   NOT NULL,
    STG_COLUMN      NVARCHAR(128)   NOT NULL,
    UPDATED_AT      DATETIME2(0)    NOT NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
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
    DECLARE @LogType NVARCHAR(20);
    IF @Status NOT IN (N'DONE', N'FAILED')
        THROW 50010, N'@Status chỉ nhận DONE hoặc FAILED.', 1;
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = @Status,
           FINISHED_AT   = SYSDATETIME(),
           MESSAGE       = NULLIF(LEFT(@Message, 4000), N''),
           UPDATED_AT    = SYSDATETIME()
    WHERE  REQUEST_ID = @RequestId;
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
