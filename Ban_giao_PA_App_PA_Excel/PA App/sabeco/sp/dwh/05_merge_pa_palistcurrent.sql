/* Đồng bộ STG.PA_PA_LIST_CURRENT_DS -> DWH.PA_PA_LIST_CURRENT_D (theo cấu trúc bảng trong sabeco/table/dwh/05_PA_PAListCurrent.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_PA_LIST_CURRENT', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_PA_LIST_CURRENT;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp toàn bộ: xóa mềm mọi dòng không còn ở staging.
   Khóa: [UserName]
   Trùng khóa trong staging: không báo lỗi, mỗi khóa giữ 1 dòng (bảng tạm #Src). Dòng giữ lại chọn cố định theo thứ tự
   các cột không phải khóa (bỏ cột NVARCHAR(MAX)), để chạy lại cùng dữ liệu luôn chọn cùng 1 dòng.
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_PA_LIST_CURRENT] @PipelineRunId [NVARCHAR](100) AS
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
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_PA_LIST_CURRENT_DS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_PA_LIST_CURRENT_DS
                         WHERE [UserName] IS NULL
                            OR LTRIM(RTRIM([UserName])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không đánh dấu xóa toàn bộ bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([UserName]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_PA_LIST_CURRENT_DS AS s
        GROUP BY s.[UserName]
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_PA_LIST_CURRENT', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        SET @Step = N'Lọc trùng khóa';

        /* Lọc trùng khóa: mỗi khóa giữ 1 dòng */
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[SnapshotDate], x.[SalesRegion], x.[SalesArea], x.[Province], x.[District], x.[PASupCode],
               x.[PASupName], x.[PALeaderCode], x.[PALeaderName], x.[PAType], x.[UserName], x.[FirstName],
               x.[Status], x.[PAAddress], x.[Tel], x.[Email], x.[CpnyName], x.[CpnyAddress],
               x.[StartWork], x.[EndWork], x.[LastUpdate], x.[Education], x.[Gender], x.[WorkExperience],
               x.[ContractType], x.[Grading], x.[JoinDate], x.[BirthDay], x.[Age], x.[Image],
               x.[NbrPAin], x.[NbrPAout], x.[InactiveReason], x.[RegionCode], x.[Territory], x.[State],
               x.[DistrictCode], x.[CpnyID]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[UserName]
                                      ORDER BY s.[SnapshotDate], s.[StartWork], s.[EndWork], s.[LastUpdate], s.[JoinDate],
                                               s.[BirthDay], s.[Age], s.[NbrPAin], s.[NbrPAout]) AS RowNo
            FROM STG.PA_PA_LIST_CURRENT_DS AS s
        ) AS x
        WHERE x.RowNo = 1;

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* 4.2 UPDATE dòng có thay đổi (hoặc từng bị xóa mềm nay xuất hiện lại)
               So sánh an toàn với NULL cho mọi kiểu dữ liệu */

        -- Synapse: UPDATE ... FROM chỉ dùng join ngầm, không alias bảng đích
        UPDATE DWH.PA_PA_LIST_CURRENT_D
        SET    [SnapshotDate] = s.[SnapshotDate],
               [SalesRegion] = s.[SalesRegion],
               [SalesArea] = s.[SalesArea],
               [Province] = s.[Province],
               [District] = s.[District],
               [PASupCode] = s.[PASupCode],
               [PASupName] = s.[PASupName],
               [PALeaderCode] = s.[PALeaderCode],
               [PALeaderName] = s.[PALeaderName],
               [PAType] = s.[PAType],
               [FirstName] = s.[FirstName],
               [Status] = s.[Status],
               [PAAddress] = s.[PAAddress],
               [Tel] = s.[Tel],
               [Email] = s.[Email],
               [CpnyName] = s.[CpnyName],
               [CpnyAddress] = s.[CpnyAddress],
               [StartWork] = s.[StartWork],
               [EndWork] = s.[EndWork],
               [LastUpdate] = s.[LastUpdate],
               [Education] = s.[Education],
               [Gender] = s.[Gender],
               [WorkExperience] = s.[WorkExperience],
               [ContractType] = s.[ContractType],
               [Grading] = s.[Grading],
               [JoinDate] = s.[JoinDate],
               [BirthDay] = s.[BirthDay],
               [Age] = s.[Age],
               [Image] = s.[Image],
               [NbrPAin] = s.[NbrPAin],
               [NbrPAout] = s.[NbrPAout],
               [InactiveReason] = s.[InactiveReason],
               [RegionCode] = s.[RegionCode],
               [Territory] = s.[Territory],
               [State] = s.[State],
               [DistrictCode] = s.[DistrictCode],
               [CpnyID] = s.[CpnyID],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_PA_LIST_CURRENT_D.[UserName] = s.[UserName]
          AND (   DWH.PA_PA_LIST_CURRENT_D.IsDeleted = 1
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[SnapshotDate] <> s.[SnapshotDate]
               OR (DWH.PA_PA_LIST_CURRENT_D.[SnapshotDate] IS NULL AND s.[SnapshotDate] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[SnapshotDate] IS NOT NULL AND s.[SnapshotDate] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[SalesRegion] <> s.[SalesRegion]
               OR (DWH.PA_PA_LIST_CURRENT_D.[SalesRegion] IS NULL AND s.[SalesRegion] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[SalesRegion] IS NOT NULL AND s.[SalesRegion] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[SalesArea] <> s.[SalesArea]
               OR (DWH.PA_PA_LIST_CURRENT_D.[SalesArea] IS NULL AND s.[SalesArea] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[SalesArea] IS NOT NULL AND s.[SalesArea] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Province] <> s.[Province]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[District] <> s.[District]
               OR (DWH.PA_PA_LIST_CURRENT_D.[District] IS NULL AND s.[District] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[District] IS NOT NULL AND s.[District] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PASupCode] <> s.[PASupCode]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PASupCode] IS NULL AND s.[PASupCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PASupCode] IS NOT NULL AND s.[PASupCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PASupName] <> s.[PASupName]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PASupName] IS NULL AND s.[PASupName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PASupName] IS NOT NULL AND s.[PASupName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PALeaderCode] <> s.[PALeaderCode]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PALeaderCode] IS NULL AND s.[PALeaderCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PALeaderCode] IS NOT NULL AND s.[PALeaderCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PALeaderName] <> s.[PALeaderName]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PALeaderName] IS NULL AND s.[PALeaderName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PALeaderName] IS NOT NULL AND s.[PALeaderName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PAType] <> s.[PAType]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[FirstName] <> s.[FirstName]
               OR (DWH.PA_PA_LIST_CURRENT_D.[FirstName] IS NULL AND s.[FirstName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[FirstName] IS NOT NULL AND s.[FirstName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Status] <> s.[Status]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[PAAddress] <> s.[PAAddress]
               OR (DWH.PA_PA_LIST_CURRENT_D.[PAAddress] IS NULL AND s.[PAAddress] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[PAAddress] IS NOT NULL AND s.[PAAddress] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Tel] <> s.[Tel]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Tel] IS NULL AND s.[Tel] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Tel] IS NOT NULL AND s.[Tel] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Email] <> s.[Email]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Email] IS NULL AND s.[Email] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Email] IS NOT NULL AND s.[Email] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[CpnyName] <> s.[CpnyName]
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyName] IS NULL AND s.[CpnyName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyName] IS NOT NULL AND s.[CpnyName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[CpnyAddress] <> s.[CpnyAddress]
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyAddress] IS NULL AND s.[CpnyAddress] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyAddress] IS NOT NULL AND s.[CpnyAddress] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[StartWork] <> s.[StartWork]
               OR (DWH.PA_PA_LIST_CURRENT_D.[StartWork] IS NULL AND s.[StartWork] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[StartWork] IS NOT NULL AND s.[StartWork] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[EndWork] <> s.[EndWork]
               OR (DWH.PA_PA_LIST_CURRENT_D.[EndWork] IS NULL AND s.[EndWork] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[EndWork] IS NOT NULL AND s.[EndWork] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[LastUpdate] <> s.[LastUpdate]
               OR (DWH.PA_PA_LIST_CURRENT_D.[LastUpdate] IS NULL AND s.[LastUpdate] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[LastUpdate] IS NOT NULL AND s.[LastUpdate] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Education] <> s.[Education]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Education] IS NULL AND s.[Education] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Education] IS NOT NULL AND s.[Education] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Gender] <> s.[Gender]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Gender] IS NULL AND s.[Gender] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Gender] IS NOT NULL AND s.[Gender] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[WorkExperience] <> s.[WorkExperience]
               OR (DWH.PA_PA_LIST_CURRENT_D.[WorkExperience] IS NULL AND s.[WorkExperience] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[WorkExperience] IS NOT NULL AND s.[WorkExperience] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[ContractType] <> s.[ContractType]
               OR (DWH.PA_PA_LIST_CURRENT_D.[ContractType] IS NULL AND s.[ContractType] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[ContractType] IS NOT NULL AND s.[ContractType] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Grading] <> s.[Grading]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Grading] IS NULL AND s.[Grading] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Grading] IS NOT NULL AND s.[Grading] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[JoinDate] <> s.[JoinDate]
               OR (DWH.PA_PA_LIST_CURRENT_D.[JoinDate] IS NULL AND s.[JoinDate] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[JoinDate] IS NOT NULL AND s.[JoinDate] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[BirthDay] <> s.[BirthDay]
               OR (DWH.PA_PA_LIST_CURRENT_D.[BirthDay] IS NULL AND s.[BirthDay] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[BirthDay] IS NOT NULL AND s.[BirthDay] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Age] <> s.[Age]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Age] IS NULL AND s.[Age] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Age] IS NOT NULL AND s.[Age] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Image] <> s.[Image]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Image] IS NULL AND s.[Image] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Image] IS NOT NULL AND s.[Image] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[NbrPAin] <> s.[NbrPAin]
               OR (DWH.PA_PA_LIST_CURRENT_D.[NbrPAin] IS NULL AND s.[NbrPAin] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[NbrPAin] IS NOT NULL AND s.[NbrPAin] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[NbrPAout] <> s.[NbrPAout]
               OR (DWH.PA_PA_LIST_CURRENT_D.[NbrPAout] IS NULL AND s.[NbrPAout] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[NbrPAout] IS NOT NULL AND s.[NbrPAout] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[InactiveReason] <> s.[InactiveReason]
               OR (DWH.PA_PA_LIST_CURRENT_D.[InactiveReason] IS NULL AND s.[InactiveReason] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[InactiveReason] IS NOT NULL AND s.[InactiveReason] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[RegionCode] <> s.[RegionCode]
               OR (DWH.PA_PA_LIST_CURRENT_D.[RegionCode] IS NULL AND s.[RegionCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[RegionCode] IS NOT NULL AND s.[RegionCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[Territory] <> s.[Territory]
               OR (DWH.PA_PA_LIST_CURRENT_D.[Territory] IS NULL AND s.[Territory] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[Territory] IS NOT NULL AND s.[Territory] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[State] <> s.[State]
               OR (DWH.PA_PA_LIST_CURRENT_D.[State] IS NULL AND s.[State] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[State] IS NOT NULL AND s.[State] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_PA_LIST_CURRENT_D.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_CURRENT_D.[CpnyID] <> s.[CpnyID]
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyID] IS NULL AND s.[CpnyID] IS NOT NULL)
               OR (DWH.PA_PA_LIST_CURRENT_D.[CpnyID] IS NOT NULL AND s.[CpnyID] IS NULL) ) );

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.3 Xóa mềm: có ở đích nhưng không còn ở nguồn */

        UPDATE DWH.PA_PA_LIST_CURRENT_D
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[UserName] = DWH.PA_PA_LIST_CURRENT_D.[UserName]);

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT dòng mới */

        INSERT INTO DWH.PA_PA_LIST_CURRENT_D
              ([SnapshotDate], [SalesRegion], [SalesArea], [Province], [District], [PASupCode], [PASupName], [PALeaderCode], [PALeaderName], [PAType], [UserName], [FirstName], [Status], [PAAddress], [Tel], [Email], [CpnyName], [CpnyAddress], [StartWork], [EndWork], [LastUpdate], [Education], [Gender], [WorkExperience], [ContractType], [Grading], [JoinDate], [BirthDay], [Age], [Image], [NbrPAin], [NbrPAout], [InactiveReason], [RegionCode], [Territory], [State], [DistrictCode], [CpnyID], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[SnapshotDate], s.[SalesRegion], s.[SalesArea], s.[Province], s.[District], s.[PASupCode], s.[PASupName], s.[PALeaderCode], s.[PALeaderName], s.[PAType], s.[UserName], s.[FirstName], s.[Status], s.[PAAddress], s.[Tel], s.[Email], s.[CpnyName], s.[CpnyAddress], s.[StartWork], s.[EndWork], s.[LastUpdate], s.[Education], s.[Gender], s.[WorkExperience], s.[ContractType], s.[Grading], s.[JoinDate], s.[BirthDay], s.[Age], s.[Image], s.[NbrPAin], s.[NbrPAout], s.[InactiveReason], s.[RegionCode], s.[Territory], s.[State], s.[DistrictCode], s.[CpnyID], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_PA_LIST_CURRENT_D AS t
                           WHERE t.[UserName] = s.[UserName]);

        COMMIT TRAN;

        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_PA_LIST_CURRENT', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO
