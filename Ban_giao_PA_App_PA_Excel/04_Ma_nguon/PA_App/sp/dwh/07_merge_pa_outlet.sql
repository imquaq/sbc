/* Đồng bộ STG.PA_OUTLET_DS -> DWH.PA_OUTLET_D (theo cấu trúc bảng trong sabeco/table/dwh/07_PA_Outlet.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_OUTLET', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_OUTLET;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp toàn bộ: xóa mềm mọi dòng không còn ở staging.
   Khóa: [BranchID], [CustID]. BranchID có thể NULL: không kiểm tra NULL, so khớp bằng ISNULL(BranchID, N'').
   Trùng khóa trong staging: không báo lỗi, mỗi khóa giữ 1 dòng (bảng tạm #Src). Dòng giữ lại chọn cố định theo thứ tự
   các cột không phải khóa (bỏ cột NVARCHAR(MAX)), để chạy lại cùng dữ liệu luôn chọn cùng 1 dòng.
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_OUTLET] @PipelineRunId [NVARCHAR](100) AS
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
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_OUTLET_DS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_OUTLET_DS
                         WHERE [CustID] IS NULL
                            OR LTRIM(RTRIM([CustID])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không đánh dấu xóa toàn bộ bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([CustID]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_OUTLET_DS AS s
        GROUP BY ISNULL(s.[BranchID], N''), s.[CustID]
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_OUTLET', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        SET @Step = N'Lọc trùng khóa';

        /* Lọc trùng khóa: mỗi khóa giữ 1 dòng */
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[SalesRegionCode], x.[SalesRegionName], x.[SalesAreaCode], x.[SalesAreaName], x.[ProvinceCode], x.[ProvinceName],
               x.[WardCode], x.[WardName], x.[BranchID], x.[BranchName], x.[CustID], x.[CustName],
               x.[ContactPerson], x.[MultiplePA], x.[RefCustID], x.[Address], x.[Phone], x.[Channel],
               x.[ShopType], x.[Segment], x.[SubSegment], x.[OutletClassification], x.[OutletSegment], x.[TaxRegNbr],
               x.[CrtdUser], x.[CrtdDatetime], x.[LUpdUser], x.[LUpdDatetime], x.[Status], x.[Image],
               x.[Latitude], x.[Longitude], x.[IsEvent], x.[EventCode], x.[EventType], x.[StatusCode]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY ISNULL(s.[BranchID], N''), s.[CustID]
                                      ORDER BY s.[SalesRegionCode], s.[SalesRegionName], s.[SalesAreaCode], s.[SalesAreaName], s.[ProvinceCode],
                                               s.[ProvinceName], s.[WardCode], s.[WardName], s.[BranchName], s.[CustName],
                                               s.[ContactPerson], s.[MultiplePA], s.[RefCustID], s.[Address], s.[Phone],
                                               s.[Channel], s.[ShopType], s.[Segment], s.[SubSegment], s.[OutletClassification],
                                               s.[OutletSegment], s.[TaxRegNbr], s.[CrtdUser], s.[CrtdDatetime], s.[LUpdUser],
                                               s.[LUpdDatetime], s.[Status], s.[Image], s.[Latitude], s.[Longitude],
                                               s.[IsEvent], s.[EventCode], s.[EventType], s.[StatusCode]) AS RowNo
            FROM STG.PA_OUTLET_DS AS s
        ) AS x
        WHERE x.RowNo = 1;

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* 4.2 UPDATE dòng có thay đổi (hoặc từng bị xóa mềm nay xuất hiện lại)
               So sánh an toàn với NULL cho mọi kiểu dữ liệu */

        -- Synapse: UPDATE ... FROM chỉ dùng join ngầm, không alias bảng đích
        UPDATE DWH.PA_OUTLET_D
        SET    [SalesRegionCode] = s.[SalesRegionCode],
               [SalesRegionName] = s.[SalesRegionName],
               [SalesAreaCode] = s.[SalesAreaCode],
               [SalesAreaName] = s.[SalesAreaName],
               [ProvinceCode] = s.[ProvinceCode],
               [ProvinceName] = s.[ProvinceName],
               [WardCode] = s.[WardCode],
               [WardName] = s.[WardName],
               [BranchName] = s.[BranchName],
               [CustName] = s.[CustName],
               [ContactPerson] = s.[ContactPerson],
               [MultiplePA] = s.[MultiplePA],
               [RefCustID] = s.[RefCustID],
               [Address] = s.[Address],
               [Phone] = s.[Phone],
               [Channel] = s.[Channel],
               [ShopType] = s.[ShopType],
               [Segment] = s.[Segment],
               [SubSegment] = s.[SubSegment],
               [OutletClassification] = s.[OutletClassification],
               [OutletSegment] = s.[OutletSegment],
               [TaxRegNbr] = s.[TaxRegNbr],
               [CrtdUser] = s.[CrtdUser],
               [CrtdDatetime] = s.[CrtdDatetime],
               [LUpdUser] = s.[LUpdUser],
               [LUpdDatetime] = s.[LUpdDatetime],
               [Status] = s.[Status],
               [Image] = s.[Image],
               [Latitude] = s.[Latitude],
               [Longitude] = s.[Longitude],
               [IsEvent] = s.[IsEvent],
               [EventCode] = s.[EventCode],
               [EventType] = s.[EventType],
               [StatusCode] = s.[StatusCode],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  ISNULL(DWH.PA_OUTLET_D.[BranchID], N'') = ISNULL(s.[BranchID], N'')
          AND DWH.PA_OUTLET_D.[CustID] = s.[CustID]
          AND (   DWH.PA_OUTLET_D.IsDeleted = 1
               OR  (   DWH.PA_OUTLET_D.[SalesRegionCode] <> s.[SalesRegionCode]
               OR (DWH.PA_OUTLET_D.[SalesRegionCode] IS NULL AND s.[SalesRegionCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[SalesRegionCode] IS NOT NULL AND s.[SalesRegionCode] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[SalesRegionName] <> s.[SalesRegionName]
               OR (DWH.PA_OUTLET_D.[SalesRegionName] IS NULL AND s.[SalesRegionName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[SalesRegionName] IS NOT NULL AND s.[SalesRegionName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[SalesAreaCode] <> s.[SalesAreaCode]
               OR (DWH.PA_OUTLET_D.[SalesAreaCode] IS NULL AND s.[SalesAreaCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[SalesAreaCode] IS NOT NULL AND s.[SalesAreaCode] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[SalesAreaName] <> s.[SalesAreaName]
               OR (DWH.PA_OUTLET_D.[SalesAreaName] IS NULL AND s.[SalesAreaName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[SalesAreaName] IS NOT NULL AND s.[SalesAreaName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_OUTLET_D.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[ProvinceName] <> s.[ProvinceName]
               OR (DWH.PA_OUTLET_D.[ProvinceName] IS NULL AND s.[ProvinceName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[ProvinceName] IS NOT NULL AND s.[ProvinceName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[WardCode] <> s.[WardCode]
               OR (DWH.PA_OUTLET_D.[WardCode] IS NULL AND s.[WardCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[WardCode] IS NOT NULL AND s.[WardCode] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[WardName] <> s.[WardName]
               OR (DWH.PA_OUTLET_D.[WardName] IS NULL AND s.[WardName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[WardName] IS NOT NULL AND s.[WardName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[BranchName] <> s.[BranchName]
               OR (DWH.PA_OUTLET_D.[BranchName] IS NULL AND s.[BranchName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[BranchName] IS NOT NULL AND s.[BranchName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[CustName] <> s.[CustName]
               OR (DWH.PA_OUTLET_D.[CustName] IS NULL AND s.[CustName] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[CustName] IS NOT NULL AND s.[CustName] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[ContactPerson] <> s.[ContactPerson]
               OR (DWH.PA_OUTLET_D.[ContactPerson] IS NULL AND s.[ContactPerson] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[ContactPerson] IS NOT NULL AND s.[ContactPerson] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[MultiplePA] <> s.[MultiplePA]
               OR (DWH.PA_OUTLET_D.[MultiplePA] IS NULL AND s.[MultiplePA] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[MultiplePA] IS NOT NULL AND s.[MultiplePA] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[RefCustID] <> s.[RefCustID]
               OR (DWH.PA_OUTLET_D.[RefCustID] IS NULL AND s.[RefCustID] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[RefCustID] IS NOT NULL AND s.[RefCustID] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Address] <> s.[Address]
               OR (DWH.PA_OUTLET_D.[Address] IS NULL AND s.[Address] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Address] IS NOT NULL AND s.[Address] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Phone] <> s.[Phone]
               OR (DWH.PA_OUTLET_D.[Phone] IS NULL AND s.[Phone] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Phone] IS NOT NULL AND s.[Phone] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Channel] <> s.[Channel]
               OR (DWH.PA_OUTLET_D.[Channel] IS NULL AND s.[Channel] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Channel] IS NOT NULL AND s.[Channel] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[ShopType] <> s.[ShopType]
               OR (DWH.PA_OUTLET_D.[ShopType] IS NULL AND s.[ShopType] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[ShopType] IS NOT NULL AND s.[ShopType] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Segment] <> s.[Segment]
               OR (DWH.PA_OUTLET_D.[Segment] IS NULL AND s.[Segment] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Segment] IS NOT NULL AND s.[Segment] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[SubSegment] <> s.[SubSegment]
               OR (DWH.PA_OUTLET_D.[SubSegment] IS NULL AND s.[SubSegment] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[SubSegment] IS NOT NULL AND s.[SubSegment] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[OutletClassification] <> s.[OutletClassification]
               OR (DWH.PA_OUTLET_D.[OutletClassification] IS NULL AND s.[OutletClassification] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[OutletClassification] IS NOT NULL AND s.[OutletClassification] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[OutletSegment] <> s.[OutletSegment]
               OR (DWH.PA_OUTLET_D.[OutletSegment] IS NULL AND s.[OutletSegment] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[OutletSegment] IS NOT NULL AND s.[OutletSegment] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[TaxRegNbr] <> s.[TaxRegNbr]
               OR (DWH.PA_OUTLET_D.[TaxRegNbr] IS NULL AND s.[TaxRegNbr] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[TaxRegNbr] IS NOT NULL AND s.[TaxRegNbr] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[CrtdUser] <> s.[CrtdUser]
               OR (DWH.PA_OUTLET_D.[CrtdUser] IS NULL AND s.[CrtdUser] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[CrtdUser] IS NOT NULL AND s.[CrtdUser] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[CrtdDatetime] <> s.[CrtdDatetime]
               OR (DWH.PA_OUTLET_D.[CrtdDatetime] IS NULL AND s.[CrtdDatetime] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[CrtdDatetime] IS NOT NULL AND s.[CrtdDatetime] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[LUpdUser] <> s.[LUpdUser]
               OR (DWH.PA_OUTLET_D.[LUpdUser] IS NULL AND s.[LUpdUser] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[LUpdUser] IS NOT NULL AND s.[LUpdUser] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[LUpdDatetime] <> s.[LUpdDatetime]
               OR (DWH.PA_OUTLET_D.[LUpdDatetime] IS NULL AND s.[LUpdDatetime] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[LUpdDatetime] IS NOT NULL AND s.[LUpdDatetime] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Status] <> s.[Status]
               OR (DWH.PA_OUTLET_D.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Image] <> s.[Image]
               OR (DWH.PA_OUTLET_D.[Image] IS NULL AND s.[Image] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Image] IS NOT NULL AND s.[Image] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Latitude] <> s.[Latitude]
               OR (DWH.PA_OUTLET_D.[Latitude] IS NULL AND s.[Latitude] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Latitude] IS NOT NULL AND s.[Latitude] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[Longitude] <> s.[Longitude]
               OR (DWH.PA_OUTLET_D.[Longitude] IS NULL AND s.[Longitude] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[Longitude] IS NOT NULL AND s.[Longitude] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[IsEvent] <> s.[IsEvent]
               OR (DWH.PA_OUTLET_D.[IsEvent] IS NULL AND s.[IsEvent] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[IsEvent] IS NOT NULL AND s.[IsEvent] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[EventCode] <> s.[EventCode]
               OR (DWH.PA_OUTLET_D.[EventCode] IS NULL AND s.[EventCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[EventCode] IS NOT NULL AND s.[EventCode] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[EventType] <> s.[EventType]
               OR (DWH.PA_OUTLET_D.[EventType] IS NULL AND s.[EventType] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[EventType] IS NOT NULL AND s.[EventType] IS NULL) )
               OR  (   DWH.PA_OUTLET_D.[StatusCode] <> s.[StatusCode]
               OR (DWH.PA_OUTLET_D.[StatusCode] IS NULL AND s.[StatusCode] IS NOT NULL)
               OR (DWH.PA_OUTLET_D.[StatusCode] IS NOT NULL AND s.[StatusCode] IS NULL) ) );

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.3 Xóa mềm: có ở đích nhưng không còn ở nguồn */

        UPDATE DWH.PA_OUTLET_D
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE ISNULL(s.[BranchID], N'') = ISNULL(DWH.PA_OUTLET_D.[BranchID], N'')
                             AND s.[CustID] = DWH.PA_OUTLET_D.[CustID]);

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT dòng mới */

        INSERT INTO DWH.PA_OUTLET_D
              ([SalesRegionCode], [SalesRegionName], [SalesAreaCode], [SalesAreaName], [ProvinceCode], [ProvinceName], [WardCode], [WardName], [BranchID], [BranchName], [CustID], [CustName], [ContactPerson], [MultiplePA], [RefCustID], [Address], [Phone], [Channel], [ShopType], [Segment], [SubSegment], [OutletClassification], [OutletSegment], [TaxRegNbr], [CrtdUser], [CrtdDatetime], [LUpdUser], [LUpdDatetime], [Status], [Image], [Latitude], [Longitude], [IsEvent], [EventCode], [EventType], [StatusCode], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[SalesRegionCode], s.[SalesRegionName], s.[SalesAreaCode], s.[SalesAreaName], s.[ProvinceCode], s.[ProvinceName], s.[WardCode], s.[WardName], s.[BranchID], s.[BranchName], s.[CustID], s.[CustName], s.[ContactPerson], s.[MultiplePA], s.[RefCustID], s.[Address], s.[Phone], s.[Channel], s.[ShopType], s.[Segment], s.[SubSegment], s.[OutletClassification], s.[OutletSegment], s.[TaxRegNbr], s.[CrtdUser], s.[CrtdDatetime], s.[LUpdUser], s.[LUpdDatetime], s.[Status], s.[Image], s.[Latitude], s.[Longitude], s.[IsEvent], s.[EventCode], s.[EventType], s.[StatusCode], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_OUTLET_D AS t
                           WHERE ISNULL(t.[BranchID], N'') = ISNULL(s.[BranchID], N'')
                             AND t.[CustID] = s.[CustID]);

        COMMIT TRAN;

        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_OUTLET', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO