/* =====================================================================
   ADF.PA_CLOSE_MANUAL_REQUEST : kết thúc các yêu cầu do 1 lần chạy PA MANUAL PIPELINE tạo ra
   Gọi            : Lookup (firstRowOnly = true) cuối PA MANUAL PIPELINE, chạy cả khi PA MASTER PIPELINE lỗi.
   Tham số        : @RequestedBy = 'PIPELINE:' + RunId của PA MANUAL PIPELINE.
   Việc làm       : yêu cầu còn PENDING -> FAILED (vd SIL không chạy vì SDE đi cặp lỗi); không để yêu cầu treo; ghi ERROR vào ADF.PA_LOG
                    (RUN_ID = RunId của PA MANUAL PIPELINE, vì yêu cầu chưa từng được PA MASTER PIPELINE chạy).
   Trả về         : TOTAL_CNT, NOT_DONE_CNT (số yêu cầu không DONE), MESSAGE (tên job và nội dung của 1 lỗi, nếu có).
                    Pipeline báo Failed khi NOT_DONE_CNT > 0.
   ===================================================================== */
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

    /* Lấy lỗi thật trước khi đóng các yêu cầu chưa chạy */
    SET @Err = (SELECT MAX(LEFT(j.JOB_NAME + N': ' + r.MESSAGE, 4000))
                FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
                WHERE  r.JOB_ID = j.JOB_ID
                  AND  r.REQUESTED_BY = @RequestedBy
                  AND  r.STATUS IN (N'FAILED', N'EXPIRED', N'CANCELLED')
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
