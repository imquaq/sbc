/* =====================================================================
   ADF.PA_SET_RUN_STATUS : cập nhật kết quả 1 yêu cầu chạy, ghi ADF.PA_LOG
   Gọi            : cuối PA SDE JOB / PA SDE EXCEL JOB / PA SIL JOB
                    thành công -> @Status = N'DONE',   @Message = kết quả (vd 'Copy xong: 1234 dòng'), @RowCnt = số dòng copy / số dòng STG
                    lỗi        -> @Status = N'FAILED', @Message = nội dung lỗi của activity, @RowCnt = NULL
   Log            : LOG_SOURCE = JOB, SOURCE_NAME = JOB_NAME; DONE -> SUCCESS, FAILED -> ERROR.
                    Job đã có dòng cùng loại trong RUN_ID này (activity gọi lại proc) thì không ghi thêm.
                    Ghi log lỗi thì bỏ qua, trạng thái yêu cầu vẫn được cập nhật.
   File Excel     : job SIL DONE -> chép SRC_FILE_KEY của yêu cầu SDE đi cặp (JOB_ID - 100, DONE, cùng RUN_ID) vào
                    ADF.PA_JOB.LOADED_FILE_KEY của job SDE; LOADED_AT = STARTED_AT của yêu cầu SDE (lúc đọc cấu hình).
                    Không đụng UPDATED_AT. Chỉ lưu khi đã merge xong: SDE hoặc SIL lỗi thì lần sau vẫn nạp lại.
   ===================================================================== */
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
            -- không lưu được thì lần sau nạp lại file, không ảnh hưởng dữ liệu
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
        -- không ghi được log thì thôi, trạng thái yêu cầu đã cập nhật
        SET @LogType = NULL;
    END CATCH
END
GO
