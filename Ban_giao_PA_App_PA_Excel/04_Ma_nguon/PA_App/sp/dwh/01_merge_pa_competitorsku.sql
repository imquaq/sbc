/* Đồng bộ STG.PA_COMPETITOR_SKU_DS -> DWH.PA_COMPETITOR_SKU_D (theo cấu trúc bảng trong sabeco/table/dwh/01_PA_CompetitorSKU.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_COMPETITOR_SKU', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_COMPETITOR_SKU;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp toàn bộ: xóa mềm mọi dòng không còn ở staging.
   Khóa: [CompInvtID]
   Trùng khóa trong staging: không báo lỗi, mỗi khóa giữ 1 dòng (bảng tạm #Src). Dòng giữ lại chọn cố định theo thứ tự
   các cột không phải khóa (bỏ cột NVARCHAR(MAX)), để chạy lại cùng dữ liệu luôn chọn cùng 1 dòng.
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_COMPETITOR_SKU] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;

    SET @Now = SYSDATETIME();

    BEGIN TRY
        SET @Step = N'Kiểm tra STG';

        /* 4.1 Kiểm tra dữ liệu staging trước khi đụng vào bảng đích */
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_COMPETITOR_SKU_DS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_COMPETITOR_SKU_DS
                         WHERE [CompInvtID] IS NULL
                            OR LTRIM(RTRIM([CompInvtID])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không đánh dấu xóa toàn bộ bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([CompInvtID]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_COMPETITOR_SKU_DS AS s
        GROUP BY s.[CompInvtID]
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_COMPETITOR_SKU', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        SET @Step = N'Lọc trùng khóa';

        /* Lọc trùng khóa: mỗi khóa giữ 1 dòng */
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[CompInvtID], x.[CompInvtName], x.[CompID], x.[CompName], x.[Unit], x.[Status],
               x.[StatusCode]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[CompInvtID]
                                      ORDER BY s.[CompInvtName], s.[CompID], s.[CompName], s.[Unit], s.[Status],
                                               s.[StatusCode]) AS RowNo
            FROM STG.PA_COMPETITOR_SKU_DS AS s
        ) AS x
        WHERE x.RowNo = 1;

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* 4.2 UPDATE dòng có thay đổi (hoặc từng bị xóa mềm nay xuất hiện lại)
               So sánh an toàn với NULL cho mọi kiểu dữ liệu */

        -- Synapse: UPDATE ... FROM chỉ dùng join ngầm, không alias bảng đích
        UPDATE DWH.PA_COMPETITOR_SKU_D
        SET    [CompInvtName] = s.[CompInvtName],
               [CompID] = s.[CompID],
               [CompName] = s.[CompName],
               [Unit] = s.[Unit],
               [Status] = s.[Status],
               [StatusCode] = s.[StatusCode],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_COMPETITOR_SKU_D.[CompInvtID] = s.[CompInvtID]
          AND (   DWH.PA_COMPETITOR_SKU_D.IsDeleted = 1
               OR  (   DWH.PA_COMPETITOR_SKU_D.[CompInvtName] <> s.[CompInvtName]
               OR (DWH.PA_COMPETITOR_SKU_D.[CompInvtName] IS NULL AND s.[CompInvtName] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[CompInvtName] IS NOT NULL AND s.[CompInvtName] IS NULL) )
               OR  (   DWH.PA_COMPETITOR_SKU_D.[CompID] <> s.[CompID]
               OR (DWH.PA_COMPETITOR_SKU_D.[CompID] IS NULL AND s.[CompID] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[CompID] IS NOT NULL AND s.[CompID] IS NULL) )
               OR  (   DWH.PA_COMPETITOR_SKU_D.[CompName] <> s.[CompName]
               OR (DWH.PA_COMPETITOR_SKU_D.[CompName] IS NULL AND s.[CompName] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[CompName] IS NOT NULL AND s.[CompName] IS NULL) )
               OR  (   DWH.PA_COMPETITOR_SKU_D.[Unit] <> s.[Unit]
               OR (DWH.PA_COMPETITOR_SKU_D.[Unit] IS NULL AND s.[Unit] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[Unit] IS NOT NULL AND s.[Unit] IS NULL) )
               OR  (   DWH.PA_COMPETITOR_SKU_D.[Status] <> s.[Status]
               OR (DWH.PA_COMPETITOR_SKU_D.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_COMPETITOR_SKU_D.[StatusCode] <> s.[StatusCode]
               OR (DWH.PA_COMPETITOR_SKU_D.[StatusCode] IS NULL AND s.[StatusCode] IS NOT NULL)
               OR (DWH.PA_COMPETITOR_SKU_D.[StatusCode] IS NOT NULL AND s.[StatusCode] IS NULL) ) );

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.3 Xóa mềm: có ở đích nhưng không còn ở nguồn */

        UPDATE DWH.PA_COMPETITOR_SKU_D
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[CompInvtID] = DWH.PA_COMPETITOR_SKU_D.[CompInvtID]);

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT dòng mới */

        INSERT INTO DWH.PA_COMPETITOR_SKU_D
              ([CompInvtID], [CompInvtName], [CompID], [CompName], [Unit], [Status], [StatusCode], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[CompInvtID], s.[CompInvtName], s.[CompID], s.[CompName], s.[Unit], s.[Status], s.[StatusCode], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_COMPETITOR_SKU_D AS t
                           WHERE t.[CompInvtID] = s.[CompInvtID]);

        COMMIT TRAN;

        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_COMPETITOR_SKU', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO
