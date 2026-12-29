/* =====================================================================
   ADF.PA_SKIP_RUN_REQUEST : bỏ qua 1 job SDE Excel vì file gốc không đổi từ lần nạp thành công trước
   Gọi            : PA SDE MASTER (ForEach_Unchanged), khi LOADED_FILE_KEY của job trùng file hiện tại.
   Tham số        : @RequestId = yêu cầu SDE đang RUNNING.
   Việc làm       : yêu cầu SDE -> SKIPPED; yêu cầu SIL đi cặp (JOB_ID + 100, SCHEDULE, cùng RUN_DATE, còn PENDING) -> SKIPPED,
                    cùng RUN_ID; ghi 1 dòng SUCCESS vào ADF.PA_LOG cho job SDE. STG và DWH giữ nguyên.
   ===================================================================== */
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
