ALTER TABLE STG.PA_PA_LIST_MONTHLY_FS ALTER COLUMN CpnyID NVARCHAR(MAX) NULL;
GO
ALTER TABLE DWH.PA_PA_LIST_MONTHLY_F ALTER COLUMN CpnyID NVARCHAR(MAX) NULL;
GO
IF OBJECT_ID(N'ADF.MERGE_PA_PA_LIST_MONTHLY', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_PA_LIST_MONTHLY;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
CREATE PROC [ADF].[MERGE_PA_PA_LIST_MONTHLY] @PipelineRunId [NVARCHAR](100) AS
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
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_PA_LIST_MONTHLY_FS);
        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_PA_LIST_MONTHLY_FS
                         WHERE [Cycle] IS NULL
                            OR [UserName] IS NULL
                            OR LTRIM(RTRIM([Cycle])) = N''
                            OR LTRIM(RTRIM([UserName])) = N'');
        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END
        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([Cycle], [UserName]).', 1;
        END
        SET @Step = N'Đếm trùng khóa';
        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_PA_LIST_MONTHLY_FS AS s
        GROUP BY s.[Cycle], s.[UserName]
        HAVING COUNT_BIG(*) > 1;
        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);
        DROP TABLE #Dup;
        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_PA_LIST_MONTHLY', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END
        SET @Step = N'Lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[Cycle], x.[ReportYear], x.[ReportMonth], x.[SalesRegion], x.[SalesArea], x.[Province],
               x.[District], x.[PASupCode], x.[PASupName], x.[PALeaderCode], x.[PALeaderName], x.[PAType],
               x.[UserName], x.[FirstName], x.[Status], x.[PAAddress], x.[Tel], x.[Email],
               x.[CpnyName], x.[CpnyAddress], x.[StartWork], x.[EndWork], x.[LastUpdate], x.[Education],
               x.[Gender], x.[WorkExperience], x.[ContractType], x.[Grading], x.[JoinDate], x.[BirthDay],
               x.[Age], x.[Image], x.[NbrPAin], x.[NbrPAout], x.[InactiveReason], x.[DataSource],
               x.[RegionCode], x.[Territory], x.[State], x.[DistrictCode], x.[CpnyID]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[Cycle], s.[UserName]
                                      ORDER BY s.[ReportYear], s.[ReportMonth], s.[SalesRegion], s.[SalesArea], s.[PASupCode],
                                               s.[PASupName], s.[PALeaderCode], s.[PALeaderName], s.[PAType], s.[FirstName],
                                               s.[Status], s.[Tel], s.[Email], s.[CpnyName], s.[StartWork],
                                               s.[EndWork], s.[LastUpdate], s.[Education], s.[Gender], s.[WorkExperience],
                                               s.[ContractType], s.[Grading], s.[JoinDate], s.[BirthDay], s.[Age],
                                               s.[NbrPAin], s.[NbrPAout], s.[InactiveReason], s.[DataSource], s.[RegionCode],
                                               s.[Territory]) AS RowNo
            FROM STG.PA_PA_LIST_MONTHLY_FS AS s
        ) AS x
        WHERE x.RowNo = 1;
        SET @ScopeFrom = (SELECT MIN([Cycle]) FROM STG.PA_PA_LIST_MONTHLY_FS);
        SET @ScopeTo   = (SELECT MAX([Cycle]) FROM STG.PA_PA_LIST_MONTHLY_FS);
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_PA_LIST_MONTHLY_F
        SET    [ReportYear] = s.[ReportYear],
               [ReportMonth] = s.[ReportMonth],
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
               [DataSource] = s.[DataSource],
               [RegionCode] = s.[RegionCode],
               [Territory] = s.[Territory],
               [State] = s.[State],
               [DistrictCode] = s.[DistrictCode],
               [CpnyID] = s.[CpnyID],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_PA_LIST_MONTHLY_F.[Cycle] = s.[Cycle]
          AND DWH.PA_PA_LIST_MONTHLY_F.[UserName] = s.[UserName]
          AND (   DWH.PA_PA_LIST_MONTHLY_F.IsDeleted = 1
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[ReportYear] <> s.[ReportYear]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ReportYear] IS NULL AND s.[ReportYear] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ReportYear] IS NOT NULL AND s.[ReportYear] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[ReportMonth] <> s.[ReportMonth]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ReportMonth] IS NULL AND s.[ReportMonth] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ReportMonth] IS NOT NULL AND s.[ReportMonth] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[SalesRegion] <> s.[SalesRegion]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[SalesRegion] IS NULL AND s.[SalesRegion] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[SalesRegion] IS NOT NULL AND s.[SalesRegion] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[SalesArea] <> s.[SalesArea]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[SalesArea] IS NULL AND s.[SalesArea] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[SalesArea] IS NOT NULL AND s.[SalesArea] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Province] <> s.[Province]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[District] <> s.[District]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[District] IS NULL AND s.[District] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[District] IS NOT NULL AND s.[District] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PASupCode] <> s.[PASupCode]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PASupCode] IS NULL AND s.[PASupCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PASupCode] IS NOT NULL AND s.[PASupCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PASupName] <> s.[PASupName]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PASupName] IS NULL AND s.[PASupName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PASupName] IS NOT NULL AND s.[PASupName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PALeaderCode] <> s.[PALeaderCode]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PALeaderCode] IS NULL AND s.[PALeaderCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PALeaderCode] IS NOT NULL AND s.[PALeaderCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PALeaderName] <> s.[PALeaderName]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PALeaderName] IS NULL AND s.[PALeaderName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PALeaderName] IS NOT NULL AND s.[PALeaderName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PAType] <> s.[PAType]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[FirstName] <> s.[FirstName]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[FirstName] IS NULL AND s.[FirstName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[FirstName] IS NOT NULL AND s.[FirstName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Status] <> s.[Status]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Status] IS NULL AND s.[Status] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Status] IS NOT NULL AND s.[Status] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[PAAddress] <> s.[PAAddress]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PAAddress] IS NULL AND s.[PAAddress] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[PAAddress] IS NOT NULL AND s.[PAAddress] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Tel] <> s.[Tel]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Tel] IS NULL AND s.[Tel] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Tel] IS NOT NULL AND s.[Tel] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Email] <> s.[Email]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Email] IS NULL AND s.[Email] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Email] IS NOT NULL AND s.[Email] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[CpnyName] <> s.[CpnyName]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyName] IS NULL AND s.[CpnyName] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyName] IS NOT NULL AND s.[CpnyName] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[CpnyAddress] <> s.[CpnyAddress]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyAddress] IS NULL AND s.[CpnyAddress] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyAddress] IS NOT NULL AND s.[CpnyAddress] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[StartWork] <> s.[StartWork]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[StartWork] IS NULL AND s.[StartWork] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[StartWork] IS NOT NULL AND s.[StartWork] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[EndWork] <> s.[EndWork]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[EndWork] IS NULL AND s.[EndWork] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[EndWork] IS NOT NULL AND s.[EndWork] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[LastUpdate] <> s.[LastUpdate]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[LastUpdate] IS NULL AND s.[LastUpdate] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[LastUpdate] IS NOT NULL AND s.[LastUpdate] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Education] <> s.[Education]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Education] IS NULL AND s.[Education] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Education] IS NOT NULL AND s.[Education] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Gender] <> s.[Gender]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Gender] IS NULL AND s.[Gender] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Gender] IS NOT NULL AND s.[Gender] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[WorkExperience] <> s.[WorkExperience]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[WorkExperience] IS NULL AND s.[WorkExperience] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[WorkExperience] IS NOT NULL AND s.[WorkExperience] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[ContractType] <> s.[ContractType]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ContractType] IS NULL AND s.[ContractType] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[ContractType] IS NOT NULL AND s.[ContractType] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Grading] <> s.[Grading]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Grading] IS NULL AND s.[Grading] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Grading] IS NOT NULL AND s.[Grading] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[JoinDate] <> s.[JoinDate]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[JoinDate] IS NULL AND s.[JoinDate] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[JoinDate] IS NOT NULL AND s.[JoinDate] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[BirthDay] <> s.[BirthDay]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[BirthDay] IS NULL AND s.[BirthDay] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[BirthDay] IS NOT NULL AND s.[BirthDay] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Age] <> s.[Age]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Age] IS NULL AND s.[Age] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Age] IS NOT NULL AND s.[Age] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Image] <> s.[Image]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Image] IS NULL AND s.[Image] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Image] IS NOT NULL AND s.[Image] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[NbrPAin] <> s.[NbrPAin]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[NbrPAin] IS NULL AND s.[NbrPAin] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[NbrPAin] IS NOT NULL AND s.[NbrPAin] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[NbrPAout] <> s.[NbrPAout]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[NbrPAout] IS NULL AND s.[NbrPAout] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[NbrPAout] IS NOT NULL AND s.[NbrPAout] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[InactiveReason] <> s.[InactiveReason]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[InactiveReason] IS NULL AND s.[InactiveReason] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[InactiveReason] IS NOT NULL AND s.[InactiveReason] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[DataSource] <> s.[DataSource]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[DataSource] IS NULL AND s.[DataSource] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[DataSource] IS NOT NULL AND s.[DataSource] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[RegionCode] <> s.[RegionCode]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[RegionCode] IS NULL AND s.[RegionCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[RegionCode] IS NOT NULL AND s.[RegionCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[Territory] <> s.[Territory]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Territory] IS NULL AND s.[Territory] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[Territory] IS NOT NULL AND s.[Territory] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[State] <> s.[State]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[State] IS NULL AND s.[State] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[State] IS NOT NULL AND s.[State] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_PA_LIST_MONTHLY_F.[CpnyID] <> s.[CpnyID]
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyID] IS NULL AND s.[CpnyID] IS NOT NULL)
               OR (DWH.PA_PA_LIST_MONTHLY_F.[CpnyID] IS NOT NULL AND s.[CpnyID] IS NULL) ) );
        SET @Step = N'Xóa mềm ở DWH';
        UPDATE DWH.PA_PA_LIST_MONTHLY_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_PA_LIST_MONTHLY_F.[Cycle] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[Cycle] = DWH.PA_PA_LIST_MONTHLY_F.[Cycle]
                             AND s.[UserName] = DWH.PA_PA_LIST_MONTHLY_F.[UserName]);
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_PA_LIST_MONTHLY_F
              ([Cycle], [ReportYear], [ReportMonth], [SalesRegion], [SalesArea], [Province], [District], [PASupCode], [PASupName], [PALeaderCode], [PALeaderName], [PAType], [UserName], [FirstName], [Status], [PAAddress], [Tel], [Email], [CpnyName], [CpnyAddress], [StartWork], [EndWork], [LastUpdate], [Education], [Gender], [WorkExperience], [ContractType], [Grading], [JoinDate], [BirthDay], [Age], [Image], [NbrPAin], [NbrPAout], [InactiveReason], [DataSource], [RegionCode], [Territory], [State], [DistrictCode], [CpnyID], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[Cycle], s.[ReportYear], s.[ReportMonth], s.[SalesRegion], s.[SalesArea], s.[Province], s.[District], s.[PASupCode], s.[PASupName], s.[PALeaderCode], s.[PALeaderName], s.[PAType], s.[UserName], s.[FirstName], s.[Status], s.[PAAddress], s.[Tel], s.[Email], s.[CpnyName], s.[CpnyAddress], s.[StartWork], s.[EndWork], s.[LastUpdate], s.[Education], s.[Gender], s.[WorkExperience], s.[ContractType], s.[Grading], s.[JoinDate], s.[BirthDay], s.[Age], s.[Image], s.[NbrPAin], s.[NbrPAout], s.[InactiveReason], s.[DataSource], s.[RegionCode], s.[Territory], s.[State], s.[DistrictCode], s.[CpnyID], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_PA_LIST_MONTHLY_F AS t
                           WHERE t.[Cycle] = s.[Cycle]
                             AND t.[UserName] = s.[UserName]);
        COMMIT TRAN;
        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();
        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_PA_LIST_MONTHLY', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO
IF OBJECT_ID(N'DWH.VW_PA_PA_LIST_MONTHLY_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_PA_LIST_MONTHLY_F;
GO
CREATE VIEW DWH.VW_PA_PA_LIST_MONTHLY_F
AS
SELECT
    [Cycle],
    [ReportYear],
    [ReportMonth],
    [SalesRegion],
    [SalesArea],
    [Province],
    [District],
    [PASupCode],
    [PASupName],
    [PALeaderCode],
    [PALeaderName],
    [PAType],
    [UserName],
    [FirstName],
    [Status],
    [PAAddress],
    [Tel],
    [Email],
    [CpnyName],
    [CpnyAddress],
    [StartWork],
    [EndWork],
    [LastUpdate],
    [Education],
    [Gender],
    [WorkExperience],
    [ContractType],
    [Grading],
    [JoinDate],
    [BirthDay],
    [Age],
    [Image],
    [NbrPAin],
    [NbrPAout],
    [InactiveReason],
    [DataSource],
    [RegionCode],
    [Territory],
    [State],
    [DistrictCode],
    [CpnyID],
    [UpdatedAt]
FROM DWH.PA_PA_LIST_MONTHLY_F
WHERE [IsDeleted] = 0;
GO
UPDATE ADF.PA_JOB
SET    SRC_QUERY  = REPLACE(SRC_QUERY, N'CpnyID NVARCHAR(100)', N'CpnyID NVARCHAR(MAX)'),
       UPDATED_AT = SYSDATETIME()
WHERE  JOB_ID = 4
  AND  SRC_QUERY LIKE N'%CpnyID NVARCHAR(100)%';
GO
SELECT (SELECT max_length FROM sys.columns WHERE object_id = OBJECT_ID(N'STG.PA_PA_LIST_MONTHLY_FS') AND name = N'CpnyID') AS CpnyID_STG,
       (SELECT max_length FROM sys.columns WHERE object_id = OBJECT_ID(N'DWH.PA_PA_LIST_MONTHLY_F')  AND name = N'CpnyID') AS CpnyID_DWH,
       (SELECT max_length FROM sys.columns WHERE object_id = OBJECT_ID(N'DWH.VW_PA_PA_LIST_MONTHLY_F') AND name = N'CpnyID') AS CpnyID_VIEW,
       (SELECT CASE WHEN SRC_QUERY LIKE N'%CpnyID NVARCHAR(MAX)%' THEN N'OK' ELSE N'CHƯA SỬA' END FROM ADF.PA_JOB WHERE JOB_ID = 4) AS JOB_4;
GO
