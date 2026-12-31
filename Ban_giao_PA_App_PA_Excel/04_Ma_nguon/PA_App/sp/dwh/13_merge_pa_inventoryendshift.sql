/* Đồng bộ STG.PA_INVENTORY_END_SHIFT_FS -> DWH.PA_INVENTORY_END_SHIFT_F (theo cấu trúc bảng trong sabeco/table/dwh/13_PA_InventoryEndShift.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_INVENTORY_END_SHIFT', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_INVENTORY_END_SHIFT;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp theo kỳ: xóa mềm giới hạn theo [VisitDate] có trong staging.
   Khóa: [VisitDate], [BranchID], [PACode], [CustID], [InvtID], [ExpDate]
   Trùng khóa trong staging: không báo lỗi, mỗi khóa giữ 1 dòng (bảng tạm #Src). Dòng giữ lại chọn cố định theo
   CloseStock, OpenStock, AddStock, SellStock lớn nhất, rồi SalesAdd, EditSalesVolume, tên PA/PAS/PAL, SKU,
   để mỗi lần chạy lại cùng dữ liệu đều chọn cùng 1 dòng (không cập nhật qua lại).
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_INVENTORY_END_SHIFT] @PipelineRunId [NVARCHAR](100) AS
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
    DECLARE @ScopeFrom DATE;
    DECLARE @ScopeTo   DATE;

    SET @Now = SYSDATETIME();

    BEGIN TRY
        SET @Step = N'Kiểm tra STG';

        /* 4.1 Kiểm tra dữ liệu staging trước khi đụng vào bảng đích */
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_INVENTORY_END_SHIFT_FS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_INVENTORY_END_SHIFT_FS
                         WHERE [VisitDate] IS NULL
                            OR [BranchID] IS NULL
                            OR [PACode] IS NULL
                            OR [CustID] IS NULL
                            OR [InvtID] IS NULL
                            OR [ExpDate] IS NULL
                            OR LTRIM(RTRIM([BranchID])) = N''
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([CustID])) = N''
                            OR LTRIM(RTRIM([InvtID])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([VisitDate], [BranchID], [PACode], [CustID], [InvtID], [ExpDate]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_INVENTORY_END_SHIFT_FS AS s
        GROUP BY s.[VisitDate], s.[BranchID], s.[PACode], s.[CustID], s.[InvtID], s.[ExpDate]
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_INVENTORY_END_SHIFT', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        SET @Step = N'Lọc trùng khóa';

        /* Lọc trùng khóa: mỗi khóa giữ 1 dòng */
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[AreaCode], x.[AreaName], x.[BranchID], x.[CpnyName], x.[PASCode], x.[PASName], x.[PALCode], x.[PALName],
               x.[ProvinceName], x.[DistrictName], x.[PATypeName], x.[PACode], x.[PAName], x.[VisitDate], x.[CustID],
               x.[CustName], x.[SKU], x.[InvtID], x.[Descr], x.[ReportUnit], x.[OpenStock], x.[AddStock], x.[SellStock],
               x.[CloseStock], x.[ExpDate], x.[SalesAdd], x.[EditSalesVolume]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[VisitDate], s.[BranchID], s.[PACode], s.[CustID], s.[InvtID], s.[ExpDate]
                                      ORDER BY s.[CloseStock] DESC, s.[OpenStock] DESC, s.[AddStock] DESC, s.[SellStock] DESC,
                                               s.[SalesAdd] DESC, s.[EditSalesVolume] DESC,
                                               s.[PAName], s.[PASCode], s.[PALCode], s.[SKU]) AS RowNo
            FROM STG.PA_INVENTORY_END_SHIFT_FS AS s
        ) AS x
        WHERE x.RowNo = 1;

        /* Phạm vi nạp của lần chạy này: chỉ xóa mềm trong khoảng [VisitDate] có trong staging */
        SET @ScopeFrom = (SELECT MIN([VisitDate]) FROM STG.PA_INVENTORY_END_SHIFT_FS);
        SET @ScopeTo   = (SELECT MAX([VisitDate]) FROM STG.PA_INVENTORY_END_SHIFT_FS);

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* 4.2 UPDATE dòng có thay đổi (hoặc từng bị xóa mềm nay xuất hiện lại)
               So sánh an toàn với NULL cho mọi kiểu dữ liệu */

        -- Synapse: UPDATE ... FROM chỉ dùng join ngầm, không alias bảng đích
        UPDATE DWH.PA_INVENTORY_END_SHIFT_F
        SET    [AreaCode] = s.[AreaCode],
               [AreaName] = s.[AreaName],
               [CpnyName] = s.[CpnyName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [ProvinceName] = s.[ProvinceName],
               [DistrictName] = s.[DistrictName],
               [PATypeName] = s.[PATypeName],
               [PAName] = s.[PAName],
               [CustName] = s.[CustName],
               [SKU] = s.[SKU],
               [Descr] = s.[Descr],
               [ReportUnit] = s.[ReportUnit],
               [OpenStock] = s.[OpenStock],
               [AddStock] = s.[AddStock],
               [SellStock] = s.[SellStock],
               [CloseStock] = s.[CloseStock],
               [SalesAdd] = s.[SalesAdd],
               [EditSalesVolume] = s.[EditSalesVolume],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_INVENTORY_END_SHIFT_F.[VisitDate] = s.[VisitDate]
          AND DWH.PA_INVENTORY_END_SHIFT_F.[BranchID] = s.[BranchID]
          AND DWH.PA_INVENTORY_END_SHIFT_F.[PACode] = s.[PACode]
          AND DWH.PA_INVENTORY_END_SHIFT_F.[CustID] = s.[CustID]
          AND DWH.PA_INVENTORY_END_SHIFT_F.[InvtID] = s.[InvtID]
          AND DWH.PA_INVENTORY_END_SHIFT_F.[ExpDate] = s.[ExpDate]
          AND (   DWH.PA_INVENTORY_END_SHIFT_F.IsDeleted = 1
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[AreaCode] <> s.[AreaCode]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AreaCode] IS NULL AND s.[AreaCode] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AreaCode] IS NOT NULL AND s.[AreaCode] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[AreaName] <> s.[AreaName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AreaName] IS NULL AND s.[AreaName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AreaName] IS NOT NULL AND s.[AreaName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[CpnyName] <> s.[CpnyName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CpnyName] IS NULL AND s.[CpnyName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CpnyName] IS NOT NULL AND s.[CpnyName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PASName] <> s.[PASName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PALName] <> s.[PALName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[ProvinceName] <> s.[ProvinceName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[ProvinceName] IS NULL AND s.[ProvinceName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[ProvinceName] IS NOT NULL AND s.[ProvinceName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[DistrictName] <> s.[DistrictName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[DistrictName] IS NULL AND s.[DistrictName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[DistrictName] IS NOT NULL AND s.[DistrictName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PATypeName] <> s.[PATypeName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PATypeName] IS NULL AND s.[PATypeName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PATypeName] IS NOT NULL AND s.[PATypeName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[PAName] <> s.[PAName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[CustName] <> s.[CustName]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CustName] IS NULL AND s.[CustName] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CustName] IS NOT NULL AND s.[CustName] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[SKU] <> s.[SKU]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SKU] IS NULL AND s.[SKU] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SKU] IS NOT NULL AND s.[SKU] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[Descr] <> s.[Descr]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[Descr] IS NULL AND s.[Descr] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[Descr] IS NOT NULL AND s.[Descr] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[ReportUnit] <> s.[ReportUnit]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[ReportUnit] IS NULL AND s.[ReportUnit] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[ReportUnit] IS NOT NULL AND s.[ReportUnit] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[OpenStock] <> s.[OpenStock]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[OpenStock] IS NULL AND s.[OpenStock] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[OpenStock] IS NOT NULL AND s.[OpenStock] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[AddStock] <> s.[AddStock]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AddStock] IS NULL AND s.[AddStock] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[AddStock] IS NOT NULL AND s.[AddStock] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[SellStock] <> s.[SellStock]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SellStock] IS NULL AND s.[SellStock] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SellStock] IS NOT NULL AND s.[SellStock] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[CloseStock] <> s.[CloseStock]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CloseStock] IS NULL AND s.[CloseStock] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[CloseStock] IS NOT NULL AND s.[CloseStock] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[SalesAdd] <> s.[SalesAdd]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SalesAdd] IS NULL AND s.[SalesAdd] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[SalesAdd] IS NOT NULL AND s.[SalesAdd] IS NULL) )
               OR  (   DWH.PA_INVENTORY_END_SHIFT_F.[EditSalesVolume] <> s.[EditSalesVolume]
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[EditSalesVolume] IS NULL AND s.[EditSalesVolume] IS NOT NULL)
               OR (DWH.PA_INVENTORY_END_SHIFT_F.[EditSalesVolume] IS NOT NULL AND s.[EditSalesVolume] IS NULL) ) );

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.3 Xóa mềm: có ở đích nhưng không còn ở nguồn */

        UPDATE DWH.PA_INVENTORY_END_SHIFT_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_INVENTORY_END_SHIFT_F.[VisitDate] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[VisitDate] = DWH.PA_INVENTORY_END_SHIFT_F.[VisitDate]
                             AND s.[BranchID] = DWH.PA_INVENTORY_END_SHIFT_F.[BranchID]
                             AND s.[PACode] = DWH.PA_INVENTORY_END_SHIFT_F.[PACode]
                             AND s.[CustID] = DWH.PA_INVENTORY_END_SHIFT_F.[CustID]
                             AND s.[InvtID] = DWH.PA_INVENTORY_END_SHIFT_F.[InvtID]
                             AND s.[ExpDate] = DWH.PA_INVENTORY_END_SHIFT_F.[ExpDate]);

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT dòng mới */

        INSERT INTO DWH.PA_INVENTORY_END_SHIFT_F
              ([AreaCode], [AreaName], [BranchID], [CpnyName], [PASCode], [PASName], [PALCode], [PALName], [ProvinceName], [DistrictName], [PATypeName], [PACode], [PAName], [VisitDate], [CustID], [CustName], [SKU], [InvtID], [Descr], [ReportUnit], [OpenStock], [AddStock], [SellStock], [CloseStock], [ExpDate], [SalesAdd], [EditSalesVolume], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[AreaCode], s.[AreaName], s.[BranchID], s.[CpnyName], s.[PASCode], s.[PASName], s.[PALCode], s.[PALName], s.[ProvinceName], s.[DistrictName], s.[PATypeName], s.[PACode], s.[PAName], s.[VisitDate], s.[CustID], s.[CustName], s.[SKU], s.[InvtID], s.[Descr], s.[ReportUnit], s.[OpenStock], s.[AddStock], s.[SellStock], s.[CloseStock], s.[ExpDate], s.[SalesAdd], s.[EditSalesVolume], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_INVENTORY_END_SHIFT_F AS t
                           WHERE t.[VisitDate] = s.[VisitDate]
                             AND t.[BranchID] = s.[BranchID]
                             AND t.[PACode] = s.[PACode]
                             AND t.[CustID] = s.[CustID]
                             AND t.[InvtID] = s.[InvtID]
                             AND t.[ExpDate] = s.[ExpDate]);

        COMMIT TRAN;

        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_INVENTORY_END_SHIFT', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO
