/* Đồng bộ STG.PA_FIELD_CHECK_FS -> DWH.PA_FIELD_CHECK_F (theo cấu trúc bảng trong sabeco/table/dwh/08_PA_FieldCheck.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_FIELD_CHECK', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_FIELD_CHECK;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp theo kỳ: xóa mềm giới hạn theo [Cycle] có trong staging.
   Khóa: [FieldCheckID], [CheckID], [PACode], [CustID], [GeneralID], [CriteriaID]
   Trùng khóa trong staging: không báo lỗi, mỗi khóa giữ 1 dòng (bảng tạm #Src). Dòng giữ lại chọn cố định theo thứ tự
   các cột không phải khóa (bỏ cột NVARCHAR(MAX)), để chạy lại cùng dữ liệu luôn chọn cùng 1 dòng.
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_FIELD_CHECK] @PipelineRunId [NVARCHAR](100) AS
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
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_FIELD_CHECK_FS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_FIELD_CHECK_FS
                         WHERE [FieldCheckID] IS NULL
                            OR [CheckID] IS NULL
                            OR [PACode] IS NULL
                            OR [CustID] IS NULL
                            OR [GeneralID] IS NULL
                            OR [CriteriaID] IS NULL
                            OR LTRIM(RTRIM([FieldCheckID])) = N''
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([CustID])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([FieldCheckID], [CheckID], [PACode], [CustID], [GeneralID], [CriteriaID]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_FIELD_CHECK_FS AS s
        GROUP BY s.[FieldCheckID], s.[CheckID], s.[PACode], s.[CustID], s.[GeneralID], s.[CriteriaID]
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_FIELD_CHECK', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        SET @Step = N'Lọc trùng khóa';

        /* Lọc trùng khóa: mỗi khóa giữ 1 dòng */
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[Cycle], x.[CycleNbr], x.[RegionCode], x.[RegionName], x.[AreaCode], x.[AreaName],
               x.[ProvinceCode], x.[Province], x.[DistrictCode], x.[District], x.[PACode], x.[PAName],
               x.[PAType], x.[PALCode], x.[PALName], x.[PASCode], x.[PASName], x.[VisitDate],
               x.[CheckinTime], x.[CheckoutTime], x.[CustID], x.[CustName], x.[Address], x.[ExecutorCode],
               x.[Executor], x.[ScoringResults], x.[ActAch1], x.[Status], x.[FieldCheckID], x.[CheckID],
               x.[GeneralID], x.[General], x.[CriteriaID], x.[Criteria], x.[Response]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[FieldCheckID], s.[CheckID], s.[PACode], s.[CustID], s.[GeneralID], s.[CriteriaID]
                                      ORDER BY s.[Cycle], s.[CycleNbr], s.[RegionCode], s.[RegionName], s.[AreaCode],
                                               s.[AreaName], s.[PAName], s.[PAType], s.[PALCode], s.[PALName],
                                               s.[PASCode], s.[PASName], s.[VisitDate], s.[CheckinTime], s.[CheckoutTime],
                                               s.[CustName], s.[ExecutorCode], s.[Executor], s.[ScoringResults], s.[ActAch1],
                                               s.[Status]) AS RowNo
            FROM STG.PA_FIELD_CHECK_FS AS s
        ) AS x
        WHERE x.RowNo = 1;

        /* Phạm vi nạp của lần chạy này: chỉ xóa mềm trong khoảng [Cycle] có trong staging */
        SET @ScopeFrom = (SELECT MIN([Cycle]) FROM STG.PA_FIELD_CHECK_FS);
        SET @ScopeTo   = (SELECT MAX([Cycle]) FROM STG.PA_FIELD_CHECK_FS);

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* 4.2 UPDATE dòng có thay đổi (hoặc từng bị xóa mềm nay xuất hiện lại)
               So sánh an toàn với NULL cho mọi kiểu dữ liệu */

        -- Synapse: UPDATE ... FROM chỉ dùng join ngầm, không alias bảng đích
        UPDATE DWH.PA_FIELD_CHECK_F
        SET    [Cycle] = s.[Cycle],
               [CycleNbr] = s.[CycleNbr],
               [RegionCode] = s.[RegionCode],
               [RegionName] = s.[RegionName],
               [AreaCode] = s.[AreaCode],
               [AreaName] = s.[AreaName],
               [ProvinceCode] = s.[ProvinceCode],
               [Province] = s.[Province],
               [DistrictCode] = s.[DistrictCode],
               [District] = s.[District],
               [PAName] = s.[PAName],
               [PAType] = s.[PAType],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [VisitDate] = s.[VisitDate],
               [CheckinTime] = s.[CheckinTime],
               [CheckoutTime] = s.[CheckoutTime],
               [CustName] = s.[CustName],
               [Address] = s.[Address],
               [ExecutorCode] = s.[ExecutorCode],
               [Executor] = s.[Executor],
               [ScoringResults] = s.[ScoringResults],
               [ActAch1] = s.[ActAch1],
               [Status] = s.[Status],
               [General] = s.[General],
               [Criteria] = s.[Criteria],
               [Response] = s.[Response],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_FIELD_CHECK_F.[FieldCheckID] = s.[FieldCheckID]
          AND DWH.PA_FIELD_CHECK_F.[CheckID] = s.[CheckID]
          AND DWH.PA_FIELD_CHECK_F.[PACode] = s.[PACode]
          AND DWH.PA_FIELD_CHECK_F.[CustID] = s.[CustID]
          AND DWH.PA_FIELD_CHECK_F.[GeneralID] = s.[GeneralID]
          AND DWH.PA_FIELD_CHECK_F.[CriteriaID] = s.[CriteriaID]
          AND (   DWH.PA_FIELD_CHECK_F.IsDeleted = 1
               OR  (   DWH.PA_FIELD_CHECK_F.[Cycle] <> s.[Cycle]
               OR (DWH.PA_FIELD_CHECK_F.[Cycle] IS NULL AND s.[Cycle] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Cycle] IS NOT NULL AND s.[Cycle] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[CycleNbr] <> s.[CycleNbr]
               OR (DWH.PA_FIELD_CHECK_F.[CycleNbr] IS NULL AND s.[CycleNbr] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[CycleNbr] IS NOT NULL AND s.[CycleNbr] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[RegionCode] <> s.[RegionCode]
               OR (DWH.PA_FIELD_CHECK_F.[RegionCode] IS NULL AND s.[RegionCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[RegionCode] IS NOT NULL AND s.[RegionCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[RegionName] <> s.[RegionName]
               OR (DWH.PA_FIELD_CHECK_F.[RegionName] IS NULL AND s.[RegionName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[RegionName] IS NOT NULL AND s.[RegionName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[AreaCode] <> s.[AreaCode]
               OR (DWH.PA_FIELD_CHECK_F.[AreaCode] IS NULL AND s.[AreaCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[AreaCode] IS NOT NULL AND s.[AreaCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[AreaName] <> s.[AreaName]
               OR (DWH.PA_FIELD_CHECK_F.[AreaName] IS NULL AND s.[AreaName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[AreaName] IS NOT NULL AND s.[AreaName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_FIELD_CHECK_F.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Province] <> s.[Province]
               OR (DWH.PA_FIELD_CHECK_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_FIELD_CHECK_F.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[District] <> s.[District]
               OR (DWH.PA_FIELD_CHECK_F.[District] IS NULL AND s.[District] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[District] IS NOT NULL AND s.[District] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PAName] <> s.[PAName]
               OR (DWH.PA_FIELD_CHECK_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PAType] <> s.[PAType]
               OR (DWH.PA_FIELD_CHECK_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_FIELD_CHECK_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PALName] <> s.[PALName]
               OR (DWH.PA_FIELD_CHECK_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_FIELD_CHECK_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[PASName] <> s.[PASName]
               OR (DWH.PA_FIELD_CHECK_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[VisitDate] <> s.[VisitDate]
               OR (DWH.PA_FIELD_CHECK_F.[VisitDate] IS NULL AND s.[VisitDate] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[VisitDate] IS NOT NULL AND s.[VisitDate] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[CheckinTime] <> s.[CheckinTime]
               OR (DWH.PA_FIELD_CHECK_F.[CheckinTime] IS NULL AND s.[CheckinTime] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[CheckinTime] IS NOT NULL AND s.[CheckinTime] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[CheckoutTime] <> s.[CheckoutTime]
               OR (DWH.PA_FIELD_CHECK_F.[CheckoutTime] IS NULL AND s.[CheckoutTime] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[CheckoutTime] IS NOT NULL AND s.[CheckoutTime] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[CustName] <> s.[CustName]
               OR (DWH.PA_FIELD_CHECK_F.[CustName] IS NULL AND s.[CustName] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[CustName] IS NOT NULL AND s.[CustName] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Address] <> s.[Address]
               OR (DWH.PA_FIELD_CHECK_F.[Address] IS NULL AND s.[Address] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Address] IS NOT NULL AND s.[Address] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[ExecutorCode] <> s.[ExecutorCode]
               OR (DWH.PA_FIELD_CHECK_F.[ExecutorCode] IS NULL AND s.[ExecutorCode] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[ExecutorCode] IS NOT NULL AND s.[ExecutorCode] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Executor] <> s.[Executor]
               OR (DWH.PA_FIELD_CHECK_F.[Executor] IS NULL AND s.[Executor] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Executor] IS NOT NULL AND s.[Executor] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[ScoringResults] <> s.[ScoringResults]
               OR (DWH.PA_FIELD_CHECK_F.[ScoringResults] IS NULL AND s.[ScoringResults] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[ScoringResults] IS NOT NULL AND s.[ScoringResults] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[ActAch1] <> s.[ActAch1]
               OR (DWH.PA_FIELD_CHECK_F.[ActAch1] IS NULL AND s.[ActAch1] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[ActAch1] IS NOT NULL AND s.[ActAch1] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Status] <> s.[Status]
               OR (DWH.PA_FIELD_CHECK_F.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[General] <> s.[General]
               OR (DWH.PA_FIELD_CHECK_F.[General] IS NULL AND s.[General] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[General] IS NOT NULL AND s.[General] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Criteria] <> s.[Criteria]
               OR (DWH.PA_FIELD_CHECK_F.[Criteria] IS NULL AND s.[Criteria] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Criteria] IS NOT NULL AND s.[Criteria] IS NULL) )
               OR  (   DWH.PA_FIELD_CHECK_F.[Response] <> s.[Response]
               OR (DWH.PA_FIELD_CHECK_F.[Response] IS NULL AND s.[Response] IS NOT NULL)
               OR (DWH.PA_FIELD_CHECK_F.[Response] IS NOT NULL AND s.[Response] IS NULL) ) );

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.3 Xóa mềm: có ở đích nhưng không còn ở nguồn */

        UPDATE DWH.PA_FIELD_CHECK_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_FIELD_CHECK_F.[Cycle] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[FieldCheckID] = DWH.PA_FIELD_CHECK_F.[FieldCheckID]
                             AND s.[CheckID] = DWH.PA_FIELD_CHECK_F.[CheckID]
                             AND s.[PACode] = DWH.PA_FIELD_CHECK_F.[PACode]
                             AND s.[CustID] = DWH.PA_FIELD_CHECK_F.[CustID]
                             AND s.[GeneralID] = DWH.PA_FIELD_CHECK_F.[GeneralID]
                             AND s.[CriteriaID] = DWH.PA_FIELD_CHECK_F.[CriteriaID]);

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT dòng mới */

        INSERT INTO DWH.PA_FIELD_CHECK_F
              ([Cycle], [CycleNbr], [RegionCode], [RegionName], [AreaCode], [AreaName], [ProvinceCode], [Province], [DistrictCode], [District], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [VisitDate], [CheckinTime], [CheckoutTime], [CustID], [CustName], [Address], [ExecutorCode], [Executor], [ScoringResults], [ActAch1], [Status], [FieldCheckID], [CheckID], [GeneralID], [General], [CriteriaID], [Criteria], [Response], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[Cycle], s.[CycleNbr], s.[RegionCode], s.[RegionName], s.[AreaCode], s.[AreaName], s.[ProvinceCode], s.[Province], s.[DistrictCode], s.[District], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[VisitDate], s.[CheckinTime], s.[CheckoutTime], s.[CustID], s.[CustName], s.[Address], s.[ExecutorCode], s.[Executor], s.[ScoringResults], s.[ActAch1], s.[Status], s.[FieldCheckID], s.[CheckID], s.[GeneralID], s.[General], s.[CriteriaID], s.[Criteria], s.[Response], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_FIELD_CHECK_F AS t
                           WHERE t.[FieldCheckID] = s.[FieldCheckID]
                             AND t.[CheckID] = s.[CheckID]
                             AND t.[PACode] = s.[PACode]
                             AND t.[CustID] = s.[CustID]
                             AND t.[GeneralID] = s.[GeneralID]
                             AND t.[CriteriaID] = s.[CriteriaID]);

        COMMIT TRAN;

        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_FIELD_CHECK', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO
