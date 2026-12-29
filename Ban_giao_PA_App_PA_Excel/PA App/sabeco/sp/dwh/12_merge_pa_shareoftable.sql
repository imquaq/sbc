/* Đồng bộ STG.PA_SHARE_OF_TABLE_FS -> DWH.PA_SHARE_OF_TABLE_F (theo cấu trúc bảng trong sabeco/table/dwh/12_PA_ShareOfTable.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_SHARE_OF_TABLE', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_SHARE_OF_TABLE;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp theo kỳ: xóa mềm dòng không còn ở nguồn, giới hạn theo [CreateDate] có trong staging.
   Dòng có khóa trong staging: xóa hẳn ở DWH rồi INSERT lại toàn bộ staging (không UPDATE từng cột; CreatedAt lấy lại theo lần nạp này).
   Khóa: [CreateDate], [PACode], [OutletCode], [WorkingShiftCode], [BranchCode], [CreateTime]
   Không lọc trùng khóa: staging có bao nhiêu dòng thì INSERT bấy nhiêu dòng, kể cả dòng trùng khóa.
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_SHARE_OF_TABLE] @PipelineRunId [NVARCHAR](100) AS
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
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_SHARE_OF_TABLE_FS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_SHARE_OF_TABLE_FS
                         WHERE [CreateDate] IS NULL
                            OR [PACode] IS NULL
                            OR [OutletCode] IS NULL
                            OR [WorkingShiftCode] IS NULL
                            OR [BranchCode] IS NULL
                            OR [CreateTime] IS NULL
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([OutletCode])) = N''
                            OR LTRIM(RTRIM([WorkingShiftCode])) = N''
                            OR LTRIM(RTRIM([BranchCode])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([CreateDate], [PACode], [OutletCode], [WorkingShiftCode], [BranchCode], [CreateTime]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_SHARE_OF_TABLE_FS AS s
        GROUP BY s.[CreateDate], s.[PACode], s.[OutletCode], s.[WorkingShiftCode], s.[BranchCode], s.[CreateTime]
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - vẫn nạp đủ mọi dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SHARE_OF_TABLE', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        /* Phạm vi nạp của lần chạy này: chỉ xóa mềm trong khoảng [CreateDate] có trong staging */
        SET @ScopeFrom = (SELECT MIN([CreateDate]) FROM STG.PA_SHARE_OF_TABLE_FS);
        SET @ScopeTo   = (SELECT MAX([CreateDate]) FROM STG.PA_SHARE_OF_TABLE_FS);

        BEGIN TRAN;

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.2 Xóa mềm: có ở đích (trong phạm vi [CreateDate] của staging) nhưng không còn ở nguồn */

        UPDATE DWH.PA_SHARE_OF_TABLE_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_SHARE_OF_TABLE_F.[CreateDate] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM STG.PA_SHARE_OF_TABLE_FS AS s
                           WHERE s.[CreateDate] = DWH.PA_SHARE_OF_TABLE_F.[CreateDate]
                             AND s.[PACode] = DWH.PA_SHARE_OF_TABLE_F.[PACode]
                             AND s.[OutletCode] = DWH.PA_SHARE_OF_TABLE_F.[OutletCode]
                             AND s.[WorkingShiftCode] = DWH.PA_SHARE_OF_TABLE_F.[WorkingShiftCode]
                             AND s.[BranchCode] = DWH.PA_SHARE_OF_TABLE_F.[BranchCode]
                             AND s.[CreateTime] = DWH.PA_SHARE_OF_TABLE_F.[CreateTime]);

        SET @Step = N'Xóa dòng trùng khóa ở DWH';

        /* 4.3 Xóa hẳn ở DWH các dòng có khóa nằm trong staging (kể cả dòng đã xóa mềm), để nạp lại ở bước sau */

        DELETE FROM DWH.PA_SHARE_OF_TABLE_F
        WHERE  EXISTS (SELECT 1 FROM STG.PA_SHARE_OF_TABLE_FS AS s
                       WHERE s.[CreateDate] = DWH.PA_SHARE_OF_TABLE_F.[CreateDate]
                         AND s.[PACode] = DWH.PA_SHARE_OF_TABLE_F.[PACode]
                         AND s.[OutletCode] = DWH.PA_SHARE_OF_TABLE_F.[OutletCode]
                         AND s.[WorkingShiftCode] = DWH.PA_SHARE_OF_TABLE_F.[WorkingShiftCode]
                         AND s.[BranchCode] = DWH.PA_SHARE_OF_TABLE_F.[BranchCode]
                         AND s.[CreateTime] = DWH.PA_SHARE_OF_TABLE_F.[CreateTime]);

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT lại toàn bộ dòng từ staging */

        INSERT INTO DWH.PA_SHARE_OF_TABLE_F
              ([SalesRegionCode], [SalesRegionName], [SalesAreaCode], [SalesAreaName], [BranchCode], [BranchName], [ProvinceCode], [ProvinceName], [DistrictCode], [DistrictName], [PASCode], [PASName], [PALCode], [PALName], [PACode], [PAName], [PAType], [OutletCode], [OutletName], [ChannelCode], [ChannelName], [SubSegmentCode], [SubSegmentName], [TableConvert], [SaigonBeer], [Competitors], [SoftDrink], [SharedTable], [Others], [TotalOfTable], [ShareOfTable], [PctConversion], [TotalBeerTable], [PctBSGShareOfBeerTable], [CreateDate], [WorkingShiftCode], [StartTime], [EndTime], [CreateTime], [CheckinTime], [CheckinNote], [CheckoutTime], [CheckoutNote], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[SalesRegionCode], s.[SalesRegionName], s.[SalesAreaCode], s.[SalesAreaName], s.[BranchCode], s.[BranchName], s.[ProvinceCode], s.[ProvinceName], s.[DistrictCode], s.[DistrictName], s.[PASCode], s.[PASName], s.[PALCode], s.[PALName], s.[PACode], s.[PAName], s.[PAType], s.[OutletCode], s.[OutletName], s.[ChannelCode], s.[ChannelName], s.[SubSegmentCode], s.[SubSegmentName], s.[TableConvert], s.[SaigonBeer], s.[Competitors], s.[SoftDrink], s.[SharedTable], s.[Others], s.[TotalOfTable], s.[ShareOfTable], s.[PctConversion], s.[TotalBeerTable], s.[PctBSGShareOfBeerTable], s.[CreateDate], s.[WorkingShiftCode], s.[StartTime], s.[EndTime], s.[CreateTime], s.[CheckinTime], s.[CheckinNote], s.[CheckoutTime], s.[CheckoutNote], 0, @Now, @Now, NULL
        FROM   STG.PA_SHARE_OF_TABLE_FS AS s;

        COMMIT TRAN;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SHARE_OF_TABLE', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO
