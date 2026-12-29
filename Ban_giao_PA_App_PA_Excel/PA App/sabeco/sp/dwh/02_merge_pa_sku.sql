/* Đồng bộ STG.PA_SKU_DS -> DWH.PA_SKU_D (theo cấu trúc bảng trong sabeco/table/dwh/02_PA_SKU.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_SKU', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_SKU;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp toàn bộ: xóa mềm mọi dòng không còn ở staging.
   Khóa: [InvtID]
   Trùng khóa trong staging: không báo lỗi, mỗi khóa giữ 1 dòng (bảng tạm #Src). Dòng giữ lại chọn cố định theo thứ tự
   các cột không phải khóa (bỏ cột NVARCHAR(MAX)), để chạy lại cùng dữ liệu luôn chọn cùng 1 dòng.
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_SKU] @PipelineRunId [NVARCHAR](100) AS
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
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_SKU_DS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_SKU_DS
                         WHERE [InvtID] IS NULL
                            OR LTRIM(RTRIM([InvtID])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không đánh dấu xóa toàn bộ bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([InvtID]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_SKU_DS AS s
        GROUP BY s.[InvtID]
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SKU', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        SET @Step = N'Lọc trùng khóa';

        /* Lọc trùng khóa: mỗi khóa giữ 1 dòng */
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[ClassID], x.[InvtID], x.[InvtName], x.[NameForSales], x.[StockingUnit], x.[SalesUnit],
               x.[ReportUnit], x.[CompanyName], x.[CategoryName], x.[SubCatName], x.[BrandName], x.[PackType],
               x.[PackSize], x.[Capacity], x.[SKUCode], x.[SKUName], x.[Status], x.[SubCatCode],
               x.[BrandCode], x.[StatusCode]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[InvtID]
                                      ORDER BY s.[ClassID], s.[InvtName], s.[NameForSales], s.[StockingUnit], s.[SalesUnit],
                                               s.[ReportUnit], s.[CompanyName], s.[CategoryName], s.[SubCatName], s.[BrandName],
                                               s.[PackType], s.[PackSize], s.[Capacity], s.[SKUCode], s.[SKUName],
                                               s.[Status], s.[SubCatCode], s.[BrandCode], s.[StatusCode]) AS RowNo
            FROM STG.PA_SKU_DS AS s
        ) AS x
        WHERE x.RowNo = 1;

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* 4.2 UPDATE dòng có thay đổi (hoặc từng bị xóa mềm nay xuất hiện lại)
               So sánh an toàn với NULL cho mọi kiểu dữ liệu */

        -- Synapse: UPDATE ... FROM chỉ dùng join ngầm, không alias bảng đích
        UPDATE DWH.PA_SKU_D
        SET    [ClassID] = s.[ClassID],
               [InvtName] = s.[InvtName],
               [NameForSales] = s.[NameForSales],
               [StockingUnit] = s.[StockingUnit],
               [SalesUnit] = s.[SalesUnit],
               [ReportUnit] = s.[ReportUnit],
               [CompanyName] = s.[CompanyName],
               [CategoryName] = s.[CategoryName],
               [SubCatName] = s.[SubCatName],
               [BrandName] = s.[BrandName],
               [PackType] = s.[PackType],
               [PackSize] = s.[PackSize],
               [Capacity] = s.[Capacity],
               [SKUCode] = s.[SKUCode],
               [SKUName] = s.[SKUName],
               [Status] = s.[Status],
               [SubCatCode] = s.[SubCatCode],
               [BrandCode] = s.[BrandCode],
               [StatusCode] = s.[StatusCode],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_SKU_D.[InvtID] = s.[InvtID]
          AND (   DWH.PA_SKU_D.IsDeleted = 1
               OR  (   DWH.PA_SKU_D.[ClassID] <> s.[ClassID]
               OR (DWH.PA_SKU_D.[ClassID] IS NULL AND s.[ClassID] IS NOT NULL)
               OR (DWH.PA_SKU_D.[ClassID] IS NOT NULL AND s.[ClassID] IS NULL) )
               OR  (   DWH.PA_SKU_D.[InvtName] <> s.[InvtName]
               OR (DWH.PA_SKU_D.[InvtName] IS NULL AND s.[InvtName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[InvtName] IS NOT NULL AND s.[InvtName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[NameForSales] <> s.[NameForSales]
               OR (DWH.PA_SKU_D.[NameForSales] IS NULL AND s.[NameForSales] IS NOT NULL)
               OR (DWH.PA_SKU_D.[NameForSales] IS NOT NULL AND s.[NameForSales] IS NULL) )
               OR  (   DWH.PA_SKU_D.[StockingUnit] <> s.[StockingUnit]
               OR (DWH.PA_SKU_D.[StockingUnit] IS NULL AND s.[StockingUnit] IS NOT NULL)
               OR (DWH.PA_SKU_D.[StockingUnit] IS NOT NULL AND s.[StockingUnit] IS NULL) )
               OR  (   DWH.PA_SKU_D.[SalesUnit] <> s.[SalesUnit]
               OR (DWH.PA_SKU_D.[SalesUnit] IS NULL AND s.[SalesUnit] IS NOT NULL)
               OR (DWH.PA_SKU_D.[SalesUnit] IS NOT NULL AND s.[SalesUnit] IS NULL) )
               OR  (   DWH.PA_SKU_D.[ReportUnit] <> s.[ReportUnit]
               OR (DWH.PA_SKU_D.[ReportUnit] IS NULL AND s.[ReportUnit] IS NOT NULL)
               OR (DWH.PA_SKU_D.[ReportUnit] IS NOT NULL AND s.[ReportUnit] IS NULL) )
               OR  (   DWH.PA_SKU_D.[CompanyName] <> s.[CompanyName]
               OR (DWH.PA_SKU_D.[CompanyName] IS NULL AND s.[CompanyName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[CompanyName] IS NOT NULL AND s.[CompanyName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[CategoryName] <> s.[CategoryName]
               OR (DWH.PA_SKU_D.[CategoryName] IS NULL AND s.[CategoryName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[CategoryName] IS NOT NULL AND s.[CategoryName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[SubCatName] <> s.[SubCatName]
               OR (DWH.PA_SKU_D.[SubCatName] IS NULL AND s.[SubCatName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[SubCatName] IS NOT NULL AND s.[SubCatName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[BrandName] <> s.[BrandName]
               OR (DWH.PA_SKU_D.[BrandName] IS NULL AND s.[BrandName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[BrandName] IS NOT NULL AND s.[BrandName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[PackType] <> s.[PackType]
               OR (DWH.PA_SKU_D.[PackType] IS NULL AND s.[PackType] IS NOT NULL)
               OR (DWH.PA_SKU_D.[PackType] IS NOT NULL AND s.[PackType] IS NULL) )
               OR  (   DWH.PA_SKU_D.[PackSize] <> s.[PackSize]
               OR (DWH.PA_SKU_D.[PackSize] IS NULL AND s.[PackSize] IS NOT NULL)
               OR (DWH.PA_SKU_D.[PackSize] IS NOT NULL AND s.[PackSize] IS NULL) )
               OR  (   DWH.PA_SKU_D.[Capacity] <> s.[Capacity]
               OR (DWH.PA_SKU_D.[Capacity] IS NULL AND s.[Capacity] IS NOT NULL)
               OR (DWH.PA_SKU_D.[Capacity] IS NOT NULL AND s.[Capacity] IS NULL) )
               OR  (   DWH.PA_SKU_D.[SKUCode] <> s.[SKUCode]
               OR (DWH.PA_SKU_D.[SKUCode] IS NULL AND s.[SKUCode] IS NOT NULL)
               OR (DWH.PA_SKU_D.[SKUCode] IS NOT NULL AND s.[SKUCode] IS NULL) )
               OR  (   DWH.PA_SKU_D.[SKUName] <> s.[SKUName]
               OR (DWH.PA_SKU_D.[SKUName] IS NULL AND s.[SKUName] IS NOT NULL)
               OR (DWH.PA_SKU_D.[SKUName] IS NOT NULL AND s.[SKUName] IS NULL) )
               OR  (   DWH.PA_SKU_D.[Status] <> s.[Status]
               OR (DWH.PA_SKU_D.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_SKU_D.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_SKU_D.[SubCatCode] <> s.[SubCatCode]
               OR (DWH.PA_SKU_D.[SubCatCode] IS NULL AND s.[SubCatCode] IS NOT NULL)
               OR (DWH.PA_SKU_D.[SubCatCode] IS NOT NULL AND s.[SubCatCode] IS NULL) )
               OR  (   DWH.PA_SKU_D.[BrandCode] <> s.[BrandCode]
               OR (DWH.PA_SKU_D.[BrandCode] IS NULL AND s.[BrandCode] IS NOT NULL)
               OR (DWH.PA_SKU_D.[BrandCode] IS NOT NULL AND s.[BrandCode] IS NULL) )
               OR  (   DWH.PA_SKU_D.[StatusCode] <> s.[StatusCode]
               OR (DWH.PA_SKU_D.[StatusCode] IS NULL AND s.[StatusCode] IS NOT NULL)
               OR (DWH.PA_SKU_D.[StatusCode] IS NOT NULL AND s.[StatusCode] IS NULL) ) );

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.3 Xóa mềm: có ở đích nhưng không còn ở nguồn */

        UPDATE DWH.PA_SKU_D
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[InvtID] = DWH.PA_SKU_D.[InvtID]);

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT dòng mới */

        INSERT INTO DWH.PA_SKU_D
              ([ClassID], [InvtID], [InvtName], [NameForSales], [StockingUnit], [SalesUnit], [ReportUnit], [CompanyName], [CategoryName], [SubCatName], [BrandName], [PackType], [PackSize], [Capacity], [SKUCode], [SKUName], [Status], [SubCatCode], [BrandCode], [StatusCode], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[ClassID], s.[InvtID], s.[InvtName], s.[NameForSales], s.[StockingUnit], s.[SalesUnit], s.[ReportUnit], s.[CompanyName], s.[CategoryName], s.[SubCatName], s.[BrandName], s.[PackType], s.[PackSize], s.[Capacity], s.[SKUCode], s.[SKUName], s.[Status], s.[SubCatCode], s.[BrandCode], s.[StatusCode], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_SKU_D AS t
                           WHERE t.[InvtID] = s.[InvtID]);

        COMMIT TRAN;

        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SKU', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO
