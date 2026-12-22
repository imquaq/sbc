/* =====================================================================
   ADF.PA_WRITE_LOG : ghi 1 dòng vào ADF.PA_LOG
   Tham số        : @LogSource  = N'PIPELINE' / N'JOB' / N'MERGE'; @SourceName = tên pipeline / job / proc merge;
                    @LogType    = N'SUCCESS' / N'DUPLICATE' / N'ERROR'; tham số không dùng thì truyền NULL.
   Gọi            : ADF.MERGE_PA_*
                      có trùng khóa -> DUPLICATE, @DupKeyCnt, @DupRowCnt (gọi trước BEGIN TRAN: merge lỗi vẫn còn log);
                      lỗi           -> ERROR, @StepName = bước đang chạy, @ErrorCode = ERROR_NUMBER() (gọi sau ROLLBACK).
                    ADF.PA_SET_PIPELINE_RUN: kết quả hoặc lỗi của lần chạy pipeline.
   JOB_ID         : nguồn MERGE tự tìm theo RUN_ID; chạy proc merge bằng tay (không qua pipeline) hoặc nguồn PIPELINE thì NULL.
   Ghi log lỗi    : bỏ qua, không làm hỏng proc đang gọi. Riêng bảng ADF.PA_LOG phải có sẵn, thiếu bảng thì proc gọi lỗi.
   ===================================================================== */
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
        /* Proc merge không biết mình chạy cho job nào (job thường và job chốt tháng trước dùng chung proc):
           tìm job SIL đang RUNNING trong @RunId có SRC_QUERY gọi proc này */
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
        -- không ghi được log thì thôi, proc gọi vẫn chạy tiếp
        SET @Message = NULL;
    END CATCH
END
GO
