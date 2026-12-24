/* =====================================================================
   ADF.PA_SET_RUN_STATUS : cập nhật kết quả 1 yêu cầu chạy, ghi ADF.PA_LOG
   Gọi            : cuối PA SDE JOB / PA SDE EXCEL JOB / PA SIL JOB
                    thành công -> @Status = N'DONE',   @Message = kết quả (vd 'Copy xong: 1234 dòng'), @RowCnt = số dòng copy / số dòng STG
                    lỗi        -> @Status = N'FAILED', @Message = nội dung lỗi của activity, @RowCnt = NULL
   Log            : LOG_SOURCE = JOB, SOURCE_NAME = JOB_NAME; DONE -> SUCCESS, FAILED -> ERROR.
                    Job đã có dòng cùng loại trong RUN_ID này (activity gọi lại proc) thì không ghi thêm.
                    Ghi log lỗi thì bỏ qua, trạng thái yêu cầu vẫn được cập nhật.
   ===================================================================== */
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
        -- không ghi được log thì thôi, trạng thái yêu cầu đã cập nhật
        SET @LogType = NULL;
    END CATCH
END
GO
