/* Đồng bộ STG.PA_SALES_VOLUME_FS -> DWH.PA_SALES_VOLUME_F (theo cấu trúc bảng trong sabeco/table/dwh/11_PA_SalesVolume.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_SALES_VOLUME', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_SALES_VOLUME;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp theo kỳ: xóa mềm giới hạn theo [OrderDate] có trong staging.
   Khóa: [OrderNumber], [TCCode], [PACode], [ProductCode], [SOUnit], [Price]
   Trùng khóa trong staging: không báo lỗi, mỗi khóa giữ 1 dòng (bảng tạm #Src). Dòng giữ lại chọn cố định theo thứ tự
   các cột không phải khóa (bỏ cột NVARCHAR(MAX)), để chạy lại cùng dữ liệu luôn chọn cùng 1 dòng.
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_SALES_VOLUME] @PipelineRunId [NVARCHAR](100) AS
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
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_SALES_VOLUME_FS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_SALES_VOLUME_FS
                         WHERE [OrderNumber] IS NULL
                            OR [TCCode] IS NULL
                            OR [PACode] IS NULL
                            OR [ProductCode] IS NULL
                            OR [SOUnit] IS NULL
                            OR [Price] IS NULL
                            OR LTRIM(RTRIM([OrderNumber])) = N''
                            OR LTRIM(RTRIM([TCCode])) = N''
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([ProductCode])) = N''
                            OR LTRIM(RTRIM([SOUnit])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([OrderNumber], [TCCode], [PACode], [ProductCode], [SOUnit], [Price]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_SALES_VOLUME_FS AS s
        GROUP BY s.[OrderNumber], s.[TCCode], s.[PACode], s.[ProductCode], s.[SOUnit], s.[Price]
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SALES_VOLUME', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        SET @Step = N'Lọc trùng khóa';

        /* Lọc trùng khóa: mỗi khóa giữ 1 dòng */
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[OrderDate], x.[OrderNumber], x.[TCCode], x.[TCName], x.[SalesRegionCode], x.[SalesRegion],
               x.[SalesAreaCode], x.[SalesArea], x.[ProvinceCode], x.[Province], x.[WardCode], x.[Ward],
               x.[PACode], x.[PAName], x.[PAType], x.[PALCode], x.[PALName], x.[PASCode],
               x.[PASName], x.[DMSCode], x.[OutletCode], x.[OutletName], x.[Address], x.[ChannelName],
               x.[Segment], x.[SubSegment], x.[ShiftName], x.[ProductCode], x.[ProductName], x.[SubCatCode],
               x.[SubCatName], x.[BrandCode], x.[BrandName], x.[SKUCode], x.[SKUName], x.[SalesVolume],
               x.[SOUnit], x.[CoefficientCnv], x.[ReportActual], x.[ReportUnit], x.[Price], x.[IsEvent],
               x.[EventType], x.[OrderRemark]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[OrderNumber], s.[TCCode], s.[PACode], s.[ProductCode], s.[SOUnit], s.[Price]
                                      ORDER BY s.[OrderDate], s.[TCName], s.[SalesRegionCode], s.[SalesRegion], s.[SalesAreaCode],
                                               s.[SalesArea], s.[ProvinceCode], s.[Province], s.[WardCode], s.[Ward],
                                               s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode],
                                               s.[PASName], s.[DMSCode], s.[OutletCode], s.[OutletName], s.[ChannelName],
                                               s.[Segment], s.[SubSegment], s.[ShiftName], s.[ProductName], s.[SubCatCode],
                                               s.[SubCatName], s.[BrandCode], s.[BrandName], s.[SKUCode], s.[SKUName],
                                               s.[SalesVolume], s.[CoefficientCnv], s.[ReportActual], s.[ReportUnit], s.[IsEvent],
                                               s.[EventType]) AS RowNo
            FROM STG.PA_SALES_VOLUME_FS AS s
        ) AS x
        WHERE x.RowNo = 1;

        /* Phạm vi nạp của lần chạy này: chỉ xóa mềm trong khoảng [OrderDate] có trong staging */
        SET @ScopeFrom = (SELECT MIN([OrderDate]) FROM STG.PA_SALES_VOLUME_FS);
        SET @ScopeTo   = (SELECT MAX([OrderDate]) FROM STG.PA_SALES_VOLUME_FS);

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* 4.2 UPDATE dòng có thay đổi (hoặc từng bị xóa mềm nay xuất hiện lại)
               So sánh an toàn với NULL cho mọi kiểu dữ liệu */

        -- Synapse: UPDATE ... FROM chỉ dùng join ngầm, không alias bảng đích
        UPDATE DWH.PA_SALES_VOLUME_F
        SET    [OrderDate] = s.[OrderDate],
               [TCName] = s.[TCName],
               [SalesRegionCode] = s.[SalesRegionCode],
               [SalesRegion] = s.[SalesRegion],
               [SalesAreaCode] = s.[SalesAreaCode],
               [SalesArea] = s.[SalesArea],
               [ProvinceCode] = s.[ProvinceCode],
               [Province] = s.[Province],
               [WardCode] = s.[WardCode],
               [Ward] = s.[Ward],
               [PAName] = s.[PAName],
               [PAType] = s.[PAType],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [DMSCode] = s.[DMSCode],
               [OutletCode] = s.[OutletCode],
               [OutletName] = s.[OutletName],
               [Address] = s.[Address],
               [ChannelName] = s.[ChannelName],
               [Segment] = s.[Segment],
               [SubSegment] = s.[SubSegment],
               [ShiftName] = s.[ShiftName],
               [ProductName] = s.[ProductName],
               [SubCatCode] = s.[SubCatCode],
               [SubCatName] = s.[SubCatName],
               [BrandCode] = s.[BrandCode],
               [BrandName] = s.[BrandName],
               [SKUCode] = s.[SKUCode],
               [SKUName] = s.[SKUName],
               [SalesVolume] = s.[SalesVolume],
               [CoefficientCnv] = s.[CoefficientCnv],
               [ReportActual] = s.[ReportActual],
               [ReportUnit] = s.[ReportUnit],
               [IsEvent] = s.[IsEvent],
               [EventType] = s.[EventType],
               [OrderRemark] = s.[OrderRemark],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_SALES_VOLUME_F.[OrderNumber] = s.[OrderNumber]
          AND DWH.PA_SALES_VOLUME_F.[TCCode] = s.[TCCode]
          AND DWH.PA_SALES_VOLUME_F.[PACode] = s.[PACode]
          AND DWH.PA_SALES_VOLUME_F.[ProductCode] = s.[ProductCode]
          AND DWH.PA_SALES_VOLUME_F.[SOUnit] = s.[SOUnit]
          AND DWH.PA_SALES_VOLUME_F.[Price] = s.[Price]
          AND (   DWH.PA_SALES_VOLUME_F.IsDeleted = 1
               OR  (   DWH.PA_SALES_VOLUME_F.[OrderDate] <> s.[OrderDate]
               OR (DWH.PA_SALES_VOLUME_F.[OrderDate] IS NULL AND s.[OrderDate] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[OrderDate] IS NOT NULL AND s.[OrderDate] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[TCName] <> s.[TCName]
               OR (DWH.PA_SALES_VOLUME_F.[TCName] IS NULL AND s.[TCName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[TCName] IS NOT NULL AND s.[TCName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SalesRegionCode] <> s.[SalesRegionCode]
               OR (DWH.PA_SALES_VOLUME_F.[SalesRegionCode] IS NULL AND s.[SalesRegionCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SalesRegionCode] IS NOT NULL AND s.[SalesRegionCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SalesRegion] <> s.[SalesRegion]
               OR (DWH.PA_SALES_VOLUME_F.[SalesRegion] IS NULL AND s.[SalesRegion] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SalesRegion] IS NOT NULL AND s.[SalesRegion] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SalesAreaCode] <> s.[SalesAreaCode]
               OR (DWH.PA_SALES_VOLUME_F.[SalesAreaCode] IS NULL AND s.[SalesAreaCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SalesAreaCode] IS NOT NULL AND s.[SalesAreaCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SalesArea] <> s.[SalesArea]
               OR (DWH.PA_SALES_VOLUME_F.[SalesArea] IS NULL AND s.[SalesArea] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SalesArea] IS NOT NULL AND s.[SalesArea] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_SALES_VOLUME_F.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[Province] <> s.[Province]
               OR (DWH.PA_SALES_VOLUME_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[WardCode] <> s.[WardCode]
               OR (DWH.PA_SALES_VOLUME_F.[WardCode] IS NULL AND s.[WardCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[WardCode] IS NOT NULL AND s.[WardCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[Ward] <> s.[Ward]
               OR (DWH.PA_SALES_VOLUME_F.[Ward] IS NULL AND s.[Ward] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[Ward] IS NOT NULL AND s.[Ward] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PAName] <> s.[PAName]
               OR (DWH.PA_SALES_VOLUME_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PAType] <> s.[PAType]
               OR (DWH.PA_SALES_VOLUME_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_SALES_VOLUME_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PALName] <> s.[PALName]
               OR (DWH.PA_SALES_VOLUME_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_SALES_VOLUME_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[PASName] <> s.[PASName]
               OR (DWH.PA_SALES_VOLUME_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[DMSCode] <> s.[DMSCode]
               OR (DWH.PA_SALES_VOLUME_F.[DMSCode] IS NULL AND s.[DMSCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[DMSCode] IS NOT NULL AND s.[DMSCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[OutletCode] <> s.[OutletCode]
               OR (DWH.PA_SALES_VOLUME_F.[OutletCode] IS NULL AND s.[OutletCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[OutletCode] IS NOT NULL AND s.[OutletCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[OutletName] <> s.[OutletName]
               OR (DWH.PA_SALES_VOLUME_F.[OutletName] IS NULL AND s.[OutletName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[OutletName] IS NOT NULL AND s.[OutletName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[Address] <> s.[Address]
               OR (DWH.PA_SALES_VOLUME_F.[Address] IS NULL AND s.[Address] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[Address] IS NOT NULL AND s.[Address] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ChannelName] <> s.[ChannelName]
               OR (DWH.PA_SALES_VOLUME_F.[ChannelName] IS NULL AND s.[ChannelName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ChannelName] IS NOT NULL AND s.[ChannelName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[Segment] <> s.[Segment]
               OR (DWH.PA_SALES_VOLUME_F.[Segment] IS NULL AND s.[Segment] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[Segment] IS NOT NULL AND s.[Segment] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SubSegment] <> s.[SubSegment]
               OR (DWH.PA_SALES_VOLUME_F.[SubSegment] IS NULL AND s.[SubSegment] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SubSegment] IS NOT NULL AND s.[SubSegment] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ShiftName] <> s.[ShiftName]
               OR (DWH.PA_SALES_VOLUME_F.[ShiftName] IS NULL AND s.[ShiftName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ShiftName] IS NOT NULL AND s.[ShiftName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ProductName] <> s.[ProductName]
               OR (DWH.PA_SALES_VOLUME_F.[ProductName] IS NULL AND s.[ProductName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ProductName] IS NOT NULL AND s.[ProductName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SubCatCode] <> s.[SubCatCode]
               OR (DWH.PA_SALES_VOLUME_F.[SubCatCode] IS NULL AND s.[SubCatCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SubCatCode] IS NOT NULL AND s.[SubCatCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SubCatName] <> s.[SubCatName]
               OR (DWH.PA_SALES_VOLUME_F.[SubCatName] IS NULL AND s.[SubCatName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SubCatName] IS NOT NULL AND s.[SubCatName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[BrandCode] <> s.[BrandCode]
               OR (DWH.PA_SALES_VOLUME_F.[BrandCode] IS NULL AND s.[BrandCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[BrandCode] IS NOT NULL AND s.[BrandCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[BrandName] <> s.[BrandName]
               OR (DWH.PA_SALES_VOLUME_F.[BrandName] IS NULL AND s.[BrandName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[BrandName] IS NOT NULL AND s.[BrandName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SKUCode] <> s.[SKUCode]
               OR (DWH.PA_SALES_VOLUME_F.[SKUCode] IS NULL AND s.[SKUCode] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SKUCode] IS NOT NULL AND s.[SKUCode] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SKUName] <> s.[SKUName]
               OR (DWH.PA_SALES_VOLUME_F.[SKUName] IS NULL AND s.[SKUName] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SKUName] IS NOT NULL AND s.[SKUName] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[SalesVolume] <> s.[SalesVolume]
               OR (DWH.PA_SALES_VOLUME_F.[SalesVolume] IS NULL AND s.[SalesVolume] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[SalesVolume] IS NOT NULL AND s.[SalesVolume] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[CoefficientCnv] <> s.[CoefficientCnv]
               OR (DWH.PA_SALES_VOLUME_F.[CoefficientCnv] IS NULL AND s.[CoefficientCnv] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[CoefficientCnv] IS NOT NULL AND s.[CoefficientCnv] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ReportActual] <> s.[ReportActual]
               OR (DWH.PA_SALES_VOLUME_F.[ReportActual] IS NULL AND s.[ReportActual] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ReportActual] IS NOT NULL AND s.[ReportActual] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[ReportUnit] <> s.[ReportUnit]
               OR (DWH.PA_SALES_VOLUME_F.[ReportUnit] IS NULL AND s.[ReportUnit] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[ReportUnit] IS NOT NULL AND s.[ReportUnit] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[IsEvent] <> s.[IsEvent]
               OR (DWH.PA_SALES_VOLUME_F.[IsEvent] IS NULL AND s.[IsEvent] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[IsEvent] IS NOT NULL AND s.[IsEvent] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[EventType] <> s.[EventType]
               OR (DWH.PA_SALES_VOLUME_F.[EventType] IS NULL AND s.[EventType] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[EventType] IS NOT NULL AND s.[EventType] IS NULL) )
               OR  (   DWH.PA_SALES_VOLUME_F.[OrderRemark] <> s.[OrderRemark]
               OR (DWH.PA_SALES_VOLUME_F.[OrderRemark] IS NULL AND s.[OrderRemark] IS NOT NULL)
               OR (DWH.PA_SALES_VOLUME_F.[OrderRemark] IS NOT NULL AND s.[OrderRemark] IS NULL) ) );

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.3 Xóa mềm: có ở đích nhưng không còn ở nguồn */

        UPDATE DWH.PA_SALES_VOLUME_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_SALES_VOLUME_F.[OrderDate] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[OrderNumber] = DWH.PA_SALES_VOLUME_F.[OrderNumber]
                             AND s.[TCCode] = DWH.PA_SALES_VOLUME_F.[TCCode]
                             AND s.[PACode] = DWH.PA_SALES_VOLUME_F.[PACode]
                             AND s.[ProductCode] = DWH.PA_SALES_VOLUME_F.[ProductCode]
                             AND s.[SOUnit] = DWH.PA_SALES_VOLUME_F.[SOUnit]
                             AND s.[Price] = DWH.PA_SALES_VOLUME_F.[Price]);

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT dòng mới */

        INSERT INTO DWH.PA_SALES_VOLUME_F
              ([OrderDate], [OrderNumber], [TCCode], [TCName], [SalesRegionCode], [SalesRegion], [SalesAreaCode], [SalesArea], [ProvinceCode], [Province], [WardCode], [Ward], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [DMSCode], [OutletCode], [OutletName], [Address], [ChannelName], [Segment], [SubSegment], [ShiftName], [ProductCode], [ProductName], [SubCatCode], [SubCatName], [BrandCode], [BrandName], [SKUCode], [SKUName], [SalesVolume], [SOUnit], [CoefficientCnv], [ReportActual], [ReportUnit], [Price], [IsEvent], [EventType], [OrderRemark], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[OrderDate], s.[OrderNumber], s.[TCCode], s.[TCName], s.[SalesRegionCode], s.[SalesRegion], s.[SalesAreaCode], s.[SalesArea], s.[ProvinceCode], s.[Province], s.[WardCode], s.[Ward], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[DMSCode], s.[OutletCode], s.[OutletName], s.[Address], s.[ChannelName], s.[Segment], s.[SubSegment], s.[ShiftName], s.[ProductCode], s.[ProductName], s.[SubCatCode], s.[SubCatName], s.[BrandCode], s.[BrandName], s.[SKUCode], s.[SKUName], s.[SalesVolume], s.[SOUnit], s.[CoefficientCnv], s.[ReportActual], s.[ReportUnit], s.[Price], s.[IsEvent], s.[EventType], s.[OrderRemark], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_SALES_VOLUME_F AS t
                           WHERE t.[OrderNumber] = s.[OrderNumber]
                             AND t.[TCCode] = s.[TCCode]
                             AND t.[PACode] = s.[PACode]
                             AND t.[ProductCode] = s.[ProductCode]
                             AND t.[SOUnit] = s.[SOUnit]
                             AND t.[Price] = s.[Price]);

        COMMIT TRAN;

        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SALES_VOLUME', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO
