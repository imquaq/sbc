IF OBJECT_ID(N'ADF.PA_GET_RUN_JOBS', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_GET_RUN_JOBS;
GO
CREATE PROC ADF.PA_GET_RUN_JOBS @StageGroup [NVARCHAR](10), @RunId [NVARCHAR](100), @RequestedBy [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Today DATE;
    DECLARE @Now   DATETIME2(0);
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
    SELECT k.REQUEST_ID, j.JOB_ID, j.JOB_NAME, j.STAGE_GROUP,
           REPLACE(REPLACE(REPLACE(REPLACE(j.SRC_QUERY,
                   N'{FromDate}', ISNULL(CONVERT(NVARCHAR(10), k.FROM_DATE, 23), N'')),
                   N'{ToDate}',   ISNULL(CONVERT(NVARCHAR(10), k.TO_DATE, 23), N'')),
                   N'{Cycle}',    ISNULL(k.CYCLE, N'')),
                   N'{RunId}',    ISNULL(@RunId, N'')) AS SRC_QUERY,
           j.SRC_TABLE, j.TGT_TABLE,
           k.FROM_DATE, k.TO_DATE, k.CYCLE
    FROM   #Pick AS k, ADF.PA_JOB AS j, ADF.PA_RUN_REQUEST AS r
    WHERE  k.JOB_ID = j.JOB_ID
      AND  r.REQUEST_ID = k.REQUEST_ID
      AND  r.RUN_ID = @RunId
      AND  r.STATUS = N'RUNNING'
    ORDER BY j.JOB_ORDER;
    DROP TABLE #Pick;
END
GO
