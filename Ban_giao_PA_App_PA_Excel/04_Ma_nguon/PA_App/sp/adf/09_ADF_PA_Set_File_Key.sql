/* =====================================================================
   ADF.PA_SET_FILE_KEY : lưu dấu nhận biết file Excel vừa nạp vào STG lên yêu cầu SDE
   Gọi            : PA SDE EXCEL JOB, sau khi tiêu đề đúng, trước khi ghi DONE.
   Tham số        : @FileKey = "SRC_PATH/SRC_FILE|giờ sửa file gốc" (PA SDE MASTER lấy trước khi copy vào BACKUP);
                    rỗng = không lấy được giờ -> để NULL, lần sau vẫn nạp lại.
   Sau khi merge xong, ADF.PA_SET_RUN_STATUS chép sang ADF.PA_JOB.LOADED_FILE_KEY.
   ===================================================================== */
IF OBJECT_ID(N'ADF.PA_SET_FILE_KEY', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_SET_FILE_KEY;
GO

CREATE PROC ADF.PA_SET_FILE_KEY @RequestId [BIGINT], @FileKey [NVARCHAR](1000) AS
BEGIN
    SET NOCOUNT ON;

    UPDATE ADF.PA_RUN_REQUEST
    SET    SRC_FILE_KEY = NULLIF(@FileKey, N''),
           UPDATED_AT   = SYSDATETIME()
    WHERE  REQUEST_ID = @RequestId;
END
GO
