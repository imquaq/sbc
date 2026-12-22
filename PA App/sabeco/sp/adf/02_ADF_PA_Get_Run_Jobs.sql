/* =====================================================================
   ADF.PA_GET_RUN_JOBS : lấy các job cần chạy của 1 giai đoạn (SDE / SIL) trong lần chạy @RunId
   Gọi            : Lookup (firstRowOnly = false) trong PA SDE MASTER / PA SIL MASTER.
   Điều kiện lấy  : yêu cầu STATUS = PENDING, IS_ACTIVE_FLG = 1, job IS_ACTIVE_FLG = 1, job STAGE_GROUP = @StageGroup.
                    SDE: yêu cầu RUN_DATE = hôm nay; mỗi bảng đích (TGT_TABLE) lấy 1 yêu cầu cũ nhất - các job cùng ghi 1 bảng STG
                         (vd job thường và job chốt tháng trước) chạy lần lượt qua các lần chạy.
                    SIL: lấy theo @RunId, không lọc theo hôm nay: job SDE đi cặp (JOB_ID - 100) đã DONE với
                         RUN_ID = @RunId -> lấy 1 yêu cầu SIL PENDING của job, cùng RUN_DATE với yêu cầu SDE; ưu tiên yêu cầu cùng
                         FROM_DATE, TO_DATE, CYCLE, không có thì lấy cũ nhất và ghi lại 3 cột đó theo SDE.
                         Lần chạy vắt qua 0h vẫn ghép đúng cặp. SDE lỗi hoặc chưa chạy -> SIL chờ lần sau.
                    @RunId phải là RunId của PA MASTER PIPELINE, dùng chung cho cả SDE và SIL.
                    @RequestedBy: rỗng -> lấy mọi yêu cầu trừ yêu cầu của PA MANUAL PIPELINE (REQUESTED_BY bắt đầu bằng "PIPELINE:");
                         "PIPELINE:<RunId>" -> chỉ lấy yêu cầu của lần chạy tay đó, SIL ghép với SDE đúng cặp theo REQUESTED_AT.
                         Các bước kiểm tra lỗi (1, 1b, 1c) cũng chỉ xét những yêu cầu này.
   Việc làm       : FROM_DATE > TO_DATE -> FAILED, không trả về;
                    job không có SRC_QUERY -> FAILED, không trả về;
                    SDE có JOB_TYPE không đúng, hoặc JOB_TYPE = MONTH mà CYCLE trống / sai -> FAILED, không trả về;
                    yêu cầu lấy được -> STATUS = RUNNING, RUN_ID = @RunId (chỉ khi vẫn còn PENDING lúc cập nhật);
                    chỉ trả về yêu cầu RUNNING có RUN_ID = @RunId, để 2 lần chạy song song (vd Debug khi trigger
                    đang chạy) không cùng nhận 1 yêu cầu. Không chặn tuyệt đối: vẫn không nên Debug khi trigger bật.
                    trả về thông tin job + SRC_QUERY đã thay token:
                      {FromDate} <- FROM_DATE (yyyy-MM-dd), {ToDate} <- TO_DATE (yyyy-MM-dd);
                      {Cycle}    <- CYCLE (yyyyMM);
                      NULL -> chuỗi rỗng (câu truy vấn / proc tự lấy mặc định);
                      {RunId}    <- @RunId.
                    Pipeline: SDE -> activity Copy, sqlReaderQuery = SRC_QUERY (SELECT hoặc EXEC trên PA App);
                              SIL -> activity Script trên Synapse, text = SRC_QUERY (EXEC proc merge).
   ===================================================================== */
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

    /* 1. Yêu cầu có khoảng ngày sai -> FAILED */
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

    /* 1b. Job không có câu lệnh -> FAILED */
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

    /* 1c. SDE: loại job không đúng, hoặc job theo tháng thiếu tháng -> FAILED (không để câu truy vấn tự lấy tháng hiện tại) */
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

    /* 1d. Ghi ERROR vào ADF.PA_LOG cho các yêu cầu vừa FAILED ở bước 1, 1b, 1c
           (proc chạy đầu giai đoạn: yêu cầu FAILED của @RunId trong giai đoạn này chỉ có thể do các bước trên) */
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

    /* 2a. SIL: job SDE đã DONE trong lần chạy này (@RunId) -> job SIL đi cặp (JOB_ID + 100) và RUN_DATE của yêu cầu SDE */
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

    /* 2b. Chọn yêu cầu cũ nhất
           SDE: yêu cầu hôm nay, mỗi bảng đích (TGT_TABLE) 1 yêu cầu - nhiều job cùng ghi 1 bảng STG không chạy song song
           SIL: không lọc theo hôm nay; chỉ yêu cầu của job có SDE đi cặp trong #SdeDone, cùng RUN_DATE với yêu cầu SDE
                (lần chạy vắt qua 0h vẫn lấy đúng); mỗi job 1 yêu cầu.
                Ưu tiên yêu cầu cùng FROM_DATE, TO_DATE, CYCLE với SDE vừa DONE (MATCH_NO = 0);
                không có thì lấy yêu cầu cũ nhất để dữ liệu vừa nạp vào STG vẫn được merge.
                FROM_DATE, TO_DATE, CYCLE lấy theo SDE, ghi lại vào yêu cầu SIL ở bước 3: dòng SIL luôn đúng khoảng đã merge */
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

    /* 3. Nhận yêu cầu: chỉ nhận yêu cầu còn PENDING
          (lần chạy khác chạy song song, vd Debug, đã nhận trước thì bỏ qua) */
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

    /* 4. Trả về job cần chạy, câu lệnh nguồn đã thay tham số
          Chỉ trả yêu cầu đã nhận được ở bước 3 (RUNNING, RUN_ID = @RunId) */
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
