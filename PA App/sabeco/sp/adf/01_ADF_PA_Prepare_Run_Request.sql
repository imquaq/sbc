/* =====================================================================
   ADF.PA_PREPARE_RUN_REQUEST : tạo yêu cầu chạy cho các job đến lịch
   Gọi            : đầu mỗi lần chạy PA MASTER PIPELINE (Stored Procedure activity).
                    Trigger ADF chạy đều đặn (hiện tại 8 lần / ngày); proc này quyết định job nào chạy lần này.
   Ngày, giờ      : giờ Việt Nam (UTC+7).
   Tham số        : @RunId = @pipeline().RunId, @PipelineName = @pipeline().Pipeline,
                    @TriggerName = @pipeline().TriggerName, @TriggerType = @pipeline().TriggerType.
                    @RequestedBy = tham số requested_by của PA MASTER PIPELINE: rỗng = chạy theo lịch; "PIPELINE:<RunId>" = chạy tay
                    từ PA MANUAL PIPELINE -> không tạo yêu cầu SCHEDULE, các bước dọn và mở log vẫn làm.
   Việc làm       :
     Log. Mở dòng ADF.PA_PIPELINE_RUN cho @RunId (STATUS = RUNNING; đã có thì giữ nguyên, vd activity chạy lại);
          dòng log RUNNING khác quá 30 phút (lần chạy cũ bị chết) -> FAILED, ghi ERROR vào ADF.PA_LOG.
          Cuối proc ghi số yêu cầu đã tạo (REQ_CREATED_CNT), EXPIRED (REQ_EXPIRED_CNT), FAILED do treo (REQ_STUCK_CNT);
          cộng dồn nếu proc chạy lại trong cùng lần chạy. Đóng log bằng ADF.PA_SET_PIPELINE_RUN.
     0a. Yêu cầu PENDING có RUN_DATE trước hôm nay -> STATUS = EXPIRED (không chạy nữa; cần thì tạo yêu cầu tay).
     0b. Yêu cầu RUNNING có STARTED_AT quá 30 phút (lần chạy cũ bị chết) -> STATUS = FAILED, ghi ERROR vào ADF.PA_LOG.
         Pipeline concurrency = 1 nên lúc proc chạy không còn lần chạy nào khác đang chạy; ngưỡng 30 phút để
         an toàn với lần chạy Debug trên ADF (không bị giới hạn concurrency).
         Ngưỡng phải nhỏ hơn khoảng cách giữa 2 lần trigger (ngắn nhất 1 giờ 20 phút) để lần chạy ngay sau dọn được yêu cầu kẹt.
     0. Chọn job active, đến ngày chạy (RUN_DAYS_OF_MONTH: NULL = mọi ngày; '1,15,L', L = cuối tháng).
     1. Tạo yêu cầu SCHEDULE, STATUS = PENDING, IS_ACTIVE_FLG = 1 khi
          - job không còn yêu cầu PENDING/RUNNING hôm nay (kể cả yêu cầu tay; trừ yêu cầu của PA MANUAL PIPELINE),
          - số yêu cầu SCHEDULE hôm nay < MAX_RUNS_PER_DAY (NULL hoặc 0 = không giới hạn, chạy mỗi lần trigger).
        Tham số theo JOB_TYPE:
          ngày gốc  = hôm nay lùi MONTHS_BACK tháng (NULL = 0; cùng ngày, 31/03 lùi 1 tháng = 28 hoặc 29/02)
          MASTERDATA: FROM_DATE, TO_DATE, CYCLE = NULL (nạp toàn bộ);
          DAY       : FROM_DATE = ngày gốc - DAYS_BACK, TO_DATE = ngày gốc + DAYS_FORWARD (NULL = 0), CYCLE = NULL;
          MONTH     : CYCLE = tháng của ngày gốc (yyyyMM), FROM_DATE, TO_DATE = NULL.
     2. Yêu cầu PENDING của hôm nay -> IS_ACTIVE_FLG lấy theo ADF.PA_JOB
        (job bị tắt thì yêu cầu thành inactive; bật lại thì active lại).
     3. Điền JOB_NAME, STAGE_GROUP, JOB_TYPE cho yêu cầu đang để trống (yêu cầu tự INSERT).
   ===================================================================== */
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

    /* Log. Lần chạy cũ còn RUNNING quá 30 phút -> FAILED; mở log cho lần chạy này */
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

    /* 0a. Yêu cầu PENDING của ngày trước không còn được chạy -> EXPIRED
           (proc chạy đầu lần chạy mới, lần chạy trước đã xong hẳn vì pipeline concurrency = 1) */
    SET @ExpiredCnt = (SELECT COUNT(*) FROM ADF.PA_RUN_REQUEST
                       WHERE STATUS = N'PENDING' AND RUN_DATE < @Today);

    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'EXPIRED',
           FINISHED_AT   = @Now,
           MESSAGE       = N'Hết hạn: hết ngày run, chưa được chạy',
           UPDATED_AT    = @Now
    WHERE  STATUS = N'PENDING'
      AND  RUN_DATE < @Today;

    /* 0b. Yêu cầu RUNNING quá 30 phút: lần chạy cũ đã chết, không ghi được DONE/FAILED -> FAILED */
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

    /* 0. Job active, đến ngày chạy hôm nay */
    IF OBJECT_ID(N'tempdb..#Job') IS NOT NULL DROP TABLE #Job;
    CREATE TABLE #Job
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT j.JOB_ID, j.MAX_RUNS_PER_DAY,
           -- ngày gốc = hôm nay lùi MONTHS_BACK tháng; NULL = 0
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

    /* Thống kê yêu cầu hôm nay theo job */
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

    /* 1. Job đến lượt -> tạo yêu cầu SCHEDULE */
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

    /* 2. Yêu cầu PENDING hôm nay: active theo job */
    UPDATE ADF.PA_RUN_REQUEST
    SET    IS_ACTIVE_FLG = j.IS_ACTIVE_FLG,
           UPDATED_AT    = @Now
    FROM   ADF.PA_JOB AS j
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
      AND  ADF.PA_RUN_REQUEST.RUN_DATE = @Today
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING'
      AND  ADF.PA_RUN_REQUEST.IS_ACTIVE_FLG <> j.IS_ACTIVE_FLG;

    /* 3. Yêu cầu tự INSERT mà để trống tên job, giai đoạn, loại job: điền theo ADF.PA_JOB (chỉ để theo dõi) */
    UPDATE ADF.PA_RUN_REQUEST
    SET    JOB_NAME    = j.JOB_NAME,
           STAGE_GROUP = j.STAGE_GROUP,
           JOB_TYPE    = j.JOB_TYPE
    FROM   ADF.PA_JOB AS j
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
      AND  ADF.PA_RUN_REQUEST.JOB_NAME IS NULL;

    /* Log. Ghi số yêu cầu đã xử lý (cộng dồn nếu proc chạy lại trong cùng lần chạy) */
    UPDATE ADF.PA_PIPELINE_RUN
    SET    REQ_CREATED_CNT = ISNULL(REQ_CREATED_CNT, 0) + @CreatedCnt,
           REQ_EXPIRED_CNT = ISNULL(REQ_EXPIRED_CNT, 0) + @ExpiredCnt,
           REQ_STUCK_CNT   = ISNULL(REQ_STUCK_CNT, 0)   + @StuckCnt,
           UPDATED_AT      = @Now
    WHERE  RUN_ID = @RunId;
END
GO
