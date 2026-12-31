/* =====================================================================
   ADF.PA_SET_PIPELINE_RUN : ghi kết quả 1 lần chạy PA MASTER PIPELINE vào ADF.PA_PIPELINE_RUN
   Dòng log được tạo (STATUS = RUNNING) trong ADF.PA_PREPARE_RUN_REQUEST; chưa có (Rerun from failed activity
   bỏ qua Prepare) thì proc này tạo.
   Gọi            : PA MASTER PIPELINE
                    nhánh lỗi (Prepare / SDE / SIL) -> @Status = N'FAILED', @Message = nội dung lỗi của activity;
                       gọi nhiều lần thì MESSAGE nối thêm, ngăn cách ' | '; ghi FINISHED_AT (Prepare lỗi thì không có bước cuối).
                    cuối lần chạy (sau SIL)         -> @Status = N'DONE', @Message = '' (luôn gọi khi đã qua Prepare, kể cả SDE/SIL lỗi).
   Việc làm khi DONE:
     - đếm yêu cầu SDE / SIL theo RUN_ID trong ADF.PA_RUN_REQUEST (đã nhận, DONE, FAILED); yêu cầu SKIPPED (file Excel không đổi) không tính
       vào số đã nhận, chỉ nêu trong MESSAGE;
     - STATUS = FAILED nếu trước đó đã ghi lỗi pipeline hoặc có yêu cầu FAILED; ngược lại DONE;
     - MESSAGE: giữ lỗi pipeline đã ghi; chỉ có yêu cầu FAILED -> 'Lỗi: có N yêu cầu FAILED ...';
                không lỗi -> 'Xong: SDE a/b, SIL c/d', có job bỏ qua thì thêm ', bỏ qua N job Excel (file không đổi)'.
   Log chi tiết   : ghi ADF.PA_LOG, LOG_SOURCE = PIPELINE: mỗi lỗi pipeline 1 dòng ERROR; cuối lần chạy không lỗi -> 1 dòng SUCCESS.
   ===================================================================== */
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

    /* Chưa có dòng log (vd "Rerun from failed activity" trên ADF Monitor: RunId mới, bước Prepare bị bỏ qua) -> tạo.
       STARTED_AT = lúc tạo dòng; REQ_*_CNT để NULL vì Prepare không chạy trong RunId này. */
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

    /* Nhánh lỗi: ghi lỗi pipeline, chưa đóng log.
       Synapse không hỗ trợ RETURN trong proc -> tách 2 nhánh bằng IF ... ELSE. */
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
        /* Cuối lần chạy: đếm yêu cầu theo RUN_ID */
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

        /* Log kết quả lần chạy; nhánh lỗi đã ghi ERROR của pipeline thì không ghi thêm */
        SET @LogType = (SELECT MAX(CASE WHEN STATUS = N'DONE' THEN N'SUCCESS' ELSE N'ERROR' END) FROM ADF.PA_PIPELINE_RUN WHERE RUN_ID = @RunId);
        SET @LogMsg  = (SELECT MAX(MESSAGE) FROM ADF.PA_PIPELINE_RUN WHERE RUN_ID = @RunId);
        SET @LogCnt  = (SELECT COUNT(*) FROM ADF.PA_LOG
                        WHERE RUN_ID = @RunId AND LOG_SOURCE = N'PIPELINE' AND LOG_TYPE = @LogType);

        IF @LogCnt = 0
            EXEC ADF.PA_WRITE_LOG @RunId, N'PIPELINE', @Name, @LogType, NULL, NULL, NULL, NULL, NULL, @LogMsg;
    END
END
GO
