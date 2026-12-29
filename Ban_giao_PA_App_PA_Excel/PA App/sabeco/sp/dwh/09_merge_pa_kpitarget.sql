/* Đồng bộ STG.PA_KPI_TARGET_FS -> DWH.PA_KPI_TARGET_F (theo cấu trúc bảng trong sabeco/table/dwh/09_PA_KPITarget.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_KPI_TARGET', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_KPI_TARGET;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp theo kỳ: xóa mềm giới hạn theo [Cycle] có trong staging.
   Khóa: [Cycle], [PACode], [PALCode], [PASCode], [TCCode], [OutletCode], [SKUCode], [PAType]
   [PAType] có thể NULL (ngày PA không có lịch sử trong vs_Users_His_ByTime): cùng PA có thể có 2 dòng,
   1 dòng PAType NULL và 1 dòng có PAType, mỗi dòng giữ 1 phần chỉ tiêu chia theo số ngày -> phải giữ cả 2.
   Vì vậy [PAType] không nằm trong kiểm tra NULL, so khớp bằng ISNULL([PAType], N''), INSERT giữ nguyên giá trị.
   [OutletCode] được phép rỗng: vẫn thuộc khóa nhưng không kiểm tra NULL/rỗng.
   Trùng khóa trong staging: không báo lỗi, mỗi khóa giữ 1 dòng (bảng tạm #Src). Dòng giữ lại chọn cố định theo thứ tự
   các cột không phải khóa (bỏ cột NVARCHAR(MAX)), để chạy lại cùng dữ liệu luôn chọn cùng 1 dòng.
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_KPI_TARGET] @PipelineRunId [NVARCHAR](100) AS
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
    DECLARE @ScopeFrom CHAR(6);
    DECLARE @ScopeTo   CHAR(6);

    SET @Now = SYSDATETIME();

    BEGIN TRY
        SET @Step = N'Kiểm tra STG';

        /* 4.1 Kiểm tra dữ liệu staging trước khi đụng vào bảng đích */
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_KPI_TARGET_FS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_KPI_TARGET_FS
                         WHERE [Cycle] IS NULL
                            OR [PACode] IS NULL
                            OR [PALCode] IS NULL
                            OR [PASCode] IS NULL
                            OR [TCCode] IS NULL
                            OR [SKUCode] IS NULL
                            OR LTRIM(RTRIM([Cycle])) = N''
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([PASCode])) = N''
                            OR LTRIM(RTRIM([TCCode])) = N''
                            OR LTRIM(RTRIM([SKUCode])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([Cycle], [PACode], [PALCode], [PASCode], [TCCode], [SKUCode]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_KPI_TARGET_FS AS s
        GROUP BY s.[Cycle], s.[PACode], s.[PALCode], s.[PASCode], s.[TCCode], s.[OutletCode], s.[SKUCode], ISNULL(s.[PAType], N'')
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_KPI_TARGET', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        SET @Step = N'Lọc trùng khóa';

        /* Lọc trùng khóa: mỗi khóa giữ 1 dòng */
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[Cycle], x.[CycleNbr], x.[ReportMonth], x.[TCCode], x.[TCName], x.[SalesRegionCode],
               x.[SalesRegion], x.[SalesAreaCode], x.[SalesArea], x.[ProvinceCode], x.[Province], x.[DistrictCode],
               x.[District], x.[PACode], x.[PAName], x.[PAType], x.[PALCode], x.[PALName],
               x.[PASCode], x.[PASName], x.[OutletCode], x.[OutletName], x.[DMSCode], x.[SubCatCode],
               x.[SubCatName], x.[BrandCode], x.[BrandName], x.[SKUCode], x.[SKUName], x.[Unit],
               x.[Target], x.[ConversionFactor], x.[ReportTarget]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[Cycle], s.[PACode], s.[PALCode], s.[PASCode], s.[TCCode], s.[OutletCode], s.[SKUCode], ISNULL(s.[PAType], N'')
                                      ORDER BY s.[CycleNbr], s.[ReportMonth], s.[TCName], s.[SalesRegionCode], s.[SalesRegion],
                                               s.[SalesAreaCode], s.[SalesArea], s.[ProvinceCode], s.[Province], s.[DistrictCode],
                                               s.[District], s.[PAName], s.[PALName], s.[PASName],
                                               s.[OutletName], s.[DMSCode], s.[SubCatCode], s.[SubCatName], s.[BrandCode],
                                               s.[BrandName], s.[SKUName], s.[Unit], s.[Target], s.[ConversionFactor],
                                               s.[ReportTarget]) AS RowNo
            FROM STG.PA_KPI_TARGET_FS AS s
        ) AS x
        WHERE x.RowNo = 1;

        /* Phạm vi nạp của lần chạy này: chỉ xóa mềm trong khoảng [Cycle] có trong staging */
        SET @ScopeFrom = (SELECT MIN([Cycle]) FROM STG.PA_KPI_TARGET_FS);
        SET @ScopeTo   = (SELECT MAX([Cycle]) FROM STG.PA_KPI_TARGET_FS);

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* 4.2 UPDATE dòng có thay đổi (hoặc từng bị xóa mềm nay xuất hiện lại)
               So sánh an toàn với NULL cho mọi kiểu dữ liệu */

        -- Synapse: UPDATE ... FROM chỉ dùng join ngầm, không alias bảng đích
        UPDATE DWH.PA_KPI_TARGET_F
        SET    [CycleNbr] = s.[CycleNbr],
               [ReportMonth] = s.[ReportMonth],
               [TCName] = s.[TCName],
               [SalesRegionCode] = s.[SalesRegionCode],
               [SalesRegion] = s.[SalesRegion],
               [SalesAreaCode] = s.[SalesAreaCode],
               [SalesArea] = s.[SalesArea],
               [ProvinceCode] = s.[ProvinceCode],
               [Province] = s.[Province],
               [DistrictCode] = s.[DistrictCode],
               [District] = s.[District],
               [PAName] = s.[PAName],
               [PALName] = s.[PALName],
               [PASName] = s.[PASName],
               [OutletName] = s.[OutletName],
               [DMSCode] = s.[DMSCode],
               [SubCatCode] = s.[SubCatCode],
               [SubCatName] = s.[SubCatName],
               [BrandCode] = s.[BrandCode],
               [BrandName] = s.[BrandName],
               [SKUName] = s.[SKUName],
               [Unit] = s.[Unit],
               [Target] = s.[Target],
               [ConversionFactor] = s.[ConversionFactor],
               [ReportTarget] = s.[ReportTarget],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_KPI_TARGET_F.[Cycle] = s.[Cycle]
          AND DWH.PA_KPI_TARGET_F.[PACode] = s.[PACode]
          AND DWH.PA_KPI_TARGET_F.[PALCode] = s.[PALCode]
          AND DWH.PA_KPI_TARGET_F.[PASCode] = s.[PASCode]
          AND DWH.PA_KPI_TARGET_F.[TCCode] = s.[TCCode]
          AND DWH.PA_KPI_TARGET_F.[OutletCode] = s.[OutletCode]
          AND DWH.PA_KPI_TARGET_F.[SKUCode] = s.[SKUCode]
          AND ISNULL(DWH.PA_KPI_TARGET_F.[PAType], N'') = ISNULL(s.[PAType], N'')
          AND (   DWH.PA_KPI_TARGET_F.IsDeleted = 1
               OR  (   DWH.PA_KPI_TARGET_F.[CycleNbr] <> s.[CycleNbr]
               OR (DWH.PA_KPI_TARGET_F.[CycleNbr] IS NULL AND s.[CycleNbr] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[CycleNbr] IS NOT NULL AND s.[CycleNbr] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[ReportMonth] <> s.[ReportMonth]
               OR (DWH.PA_KPI_TARGET_F.[ReportMonth] IS NULL AND s.[ReportMonth] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[ReportMonth] IS NOT NULL AND s.[ReportMonth] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[TCName] <> s.[TCName]
               OR (DWH.PA_KPI_TARGET_F.[TCName] IS NULL AND s.[TCName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[TCName] IS NOT NULL AND s.[TCName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SalesRegionCode] <> s.[SalesRegionCode]
               OR (DWH.PA_KPI_TARGET_F.[SalesRegionCode] IS NULL AND s.[SalesRegionCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SalesRegionCode] IS NOT NULL AND s.[SalesRegionCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SalesRegion] <> s.[SalesRegion]
               OR (DWH.PA_KPI_TARGET_F.[SalesRegion] IS NULL AND s.[SalesRegion] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SalesRegion] IS NOT NULL AND s.[SalesRegion] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SalesAreaCode] <> s.[SalesAreaCode]
               OR (DWH.PA_KPI_TARGET_F.[SalesAreaCode] IS NULL AND s.[SalesAreaCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SalesAreaCode] IS NOT NULL AND s.[SalesAreaCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SalesArea] <> s.[SalesArea]
               OR (DWH.PA_KPI_TARGET_F.[SalesArea] IS NULL AND s.[SalesArea] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SalesArea] IS NOT NULL AND s.[SalesArea] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_KPI_TARGET_F.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[Province] <> s.[Province]
               OR (DWH.PA_KPI_TARGET_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_KPI_TARGET_F.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[District] <> s.[District]
               OR (DWH.PA_KPI_TARGET_F.[District] IS NULL AND s.[District] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[District] IS NOT NULL AND s.[District] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[PAName] <> s.[PAName]
               OR (DWH.PA_KPI_TARGET_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[PALName] <> s.[PALName]
               OR (DWH.PA_KPI_TARGET_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[PASName] <> s.[PASName]
               OR (DWH.PA_KPI_TARGET_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[OutletName] <> s.[OutletName]
               OR (DWH.PA_KPI_TARGET_F.[OutletName] IS NULL AND s.[OutletName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[OutletName] IS NOT NULL AND s.[OutletName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[DMSCode] <> s.[DMSCode]
               OR (DWH.PA_KPI_TARGET_F.[DMSCode] IS NULL AND s.[DMSCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[DMSCode] IS NOT NULL AND s.[DMSCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SubCatCode] <> s.[SubCatCode]
               OR (DWH.PA_KPI_TARGET_F.[SubCatCode] IS NULL AND s.[SubCatCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SubCatCode] IS NOT NULL AND s.[SubCatCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SubCatName] <> s.[SubCatName]
               OR (DWH.PA_KPI_TARGET_F.[SubCatName] IS NULL AND s.[SubCatName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SubCatName] IS NOT NULL AND s.[SubCatName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[BrandCode] <> s.[BrandCode]
               OR (DWH.PA_KPI_TARGET_F.[BrandCode] IS NULL AND s.[BrandCode] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[BrandCode] IS NOT NULL AND s.[BrandCode] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[BrandName] <> s.[BrandName]
               OR (DWH.PA_KPI_TARGET_F.[BrandName] IS NULL AND s.[BrandName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[BrandName] IS NOT NULL AND s.[BrandName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[SKUName] <> s.[SKUName]
               OR (DWH.PA_KPI_TARGET_F.[SKUName] IS NULL AND s.[SKUName] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[SKUName] IS NOT NULL AND s.[SKUName] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[Unit] <> s.[Unit]
               OR (DWH.PA_KPI_TARGET_F.[Unit] IS NULL AND s.[Unit] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[Unit] IS NOT NULL AND s.[Unit] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[Target] <> s.[Target]
               OR (DWH.PA_KPI_TARGET_F.[Target] IS NULL AND s.[Target] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[Target] IS NOT NULL AND s.[Target] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[ConversionFactor] <> s.[ConversionFactor]
               OR (DWH.PA_KPI_TARGET_F.[ConversionFactor] IS NULL AND s.[ConversionFactor] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[ConversionFactor] IS NOT NULL AND s.[ConversionFactor] IS NULL) )
               OR  (   DWH.PA_KPI_TARGET_F.[ReportTarget] <> s.[ReportTarget]
               OR (DWH.PA_KPI_TARGET_F.[ReportTarget] IS NULL AND s.[ReportTarget] IS NOT NULL)
               OR (DWH.PA_KPI_TARGET_F.[ReportTarget] IS NOT NULL AND s.[ReportTarget] IS NULL) ) );

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.3 Xóa mềm: có ở đích nhưng không còn ở nguồn */

        UPDATE DWH.PA_KPI_TARGET_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_KPI_TARGET_F.[Cycle] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[Cycle] = DWH.PA_KPI_TARGET_F.[Cycle]
                             AND s.[PACode] = DWH.PA_KPI_TARGET_F.[PACode]
                             AND s.[PALCode] = DWH.PA_KPI_TARGET_F.[PALCode]
                             AND s.[PASCode] = DWH.PA_KPI_TARGET_F.[PASCode]
                             AND s.[TCCode] = DWH.PA_KPI_TARGET_F.[TCCode]
                             AND s.[OutletCode] = DWH.PA_KPI_TARGET_F.[OutletCode]
                             AND s.[SKUCode] = DWH.PA_KPI_TARGET_F.[SKUCode]
                             AND ISNULL(s.[PAType], N'') = ISNULL(DWH.PA_KPI_TARGET_F.[PAType], N''));

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT dòng mới */

        INSERT INTO DWH.PA_KPI_TARGET_F
              ([Cycle], [CycleNbr], [ReportMonth], [TCCode], [TCName], [SalesRegionCode], [SalesRegion], [SalesAreaCode], [SalesArea], [ProvinceCode], [Province], [DistrictCode], [District], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [OutletCode], [OutletName], [DMSCode], [SubCatCode], [SubCatName], [BrandCode], [BrandName], [SKUCode], [SKUName], [Unit], [Target], [ConversionFactor], [ReportTarget], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[Cycle], s.[CycleNbr], s.[ReportMonth], s.[TCCode], s.[TCName], s.[SalesRegionCode], s.[SalesRegion], s.[SalesAreaCode], s.[SalesArea], s.[ProvinceCode], s.[Province], s.[DistrictCode], s.[District], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[OutletCode], s.[OutletName], s.[DMSCode], s.[SubCatCode], s.[SubCatName], s.[BrandCode], s.[BrandName], s.[SKUCode], s.[SKUName], s.[Unit], s.[Target], s.[ConversionFactor], s.[ReportTarget], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_KPI_TARGET_F AS t
                           WHERE t.[Cycle] = s.[Cycle]
                             AND t.[PACode] = s.[PACode]
                             AND t.[PALCode] = s.[PALCode]
                             AND t.[PASCode] = s.[PASCode]
                             AND t.[TCCode] = s.[TCCode]
                             AND t.[OutletCode] = s.[OutletCode]
                             AND t.[SKUCode] = s.[SKUCode]
                             AND ISNULL(t.[PAType], N'') = ISNULL(s.[PAType], N''));

        COMMIT TRAN;

        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_KPI_TARGET', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO
