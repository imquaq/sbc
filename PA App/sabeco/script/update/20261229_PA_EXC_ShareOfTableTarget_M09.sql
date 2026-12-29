IF OBJECT_ID(N'DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_F;
GO

IF OBJECT_ID(N'ADF.MERGE_PA_EXC_SHARE_OF_TABLE_TARGET', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_SHARE_OF_TABLE_TARGET;
GO

IF OBJECT_ID(N'STG.PA_EXC_SHARE_OF_TABLE_TARGET_FS', N'U') IS NOT NULL
    DROP TABLE STG.PA_EXC_SHARE_OF_TABLE_TARGET_FS;
GO

IF OBJECT_ID(N'DWH.PA_EXC_SHARE_OF_TABLE_TARGET_F', N'U') IS NOT NULL
    DROP TABLE DWH.PA_EXC_SHARE_OF_TABLE_TARGET_F;
GO

DELETE FROM ADF.PA_JOB
WHERE  JOB_ID IN (28, 128)
  AND  JOB_NAME IN (N'SDE_PA_EXC_ShareOfTableTarget', N'SIL_PA_EXC_ShareOfTableTarget');
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS') IS NOT NULL
    DROP TABLE STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS;
GO
CREATE TABLE STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS
(
    SalesArea               NVARCHAR(100)   NULL,
    PASCode                 NVARCHAR(50)    NULL,
    PASName                 NVARCHAR(200)   NULL,
    PALCode                 NVARCHAR(50)    NULL,
    PALName                 NVARCHAR(200)   NULL,
    OutletCode              NVARCHAR(50)    NULL,
    OutletName              NVARCHAR(500)   NULL,
    Target                  NVARCHAR(100)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F') IS NOT NULL
    DROP TABLE DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F;
GO
CREATE TABLE DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
(
    SalesArea               NVARCHAR(100)   NULL,
    PASCode                 NVARCHAR(50)    NULL,
    PASName                 NVARCHAR(200)   NULL,
    PALCode                 NVARCHAR(50)    NULL,
    PALName                 NVARCHAR(200)   NULL,
    OutletCode              NVARCHAR(50)    NOT NULL,
    OutletName              NVARCHAR(500)   NULL,
    Target                  DECIMAL(18, 6)  NULL,
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (OutletCode) );
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_SHARE_OF_TABLE_TARGET_M09', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_SHARE_OF_TABLE_TARGET_M09;
GO
CREATE PROC ADF.MERGE_PA_EXC_SHARE_OF_TABLE_TARGET_M09 @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @Now      DATETIME2(0);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Bad      NVARCHAR(4000);
    DECLARE @ErrCode  INT;
    DECLARE @HdrRows  BIGINT;
    DECLARE @StgRows  BIGINT;
    DECLARE @SrcRows  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @NewRows  BIGINT;
    DECLARE @NullKeys BIGINT;
    SET @Now = SYSDATETIME();
    BEGIN TRY
        SET @Step = N'Kiểm tra dòng tiêu đề';
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.PASCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 7) = N'PASCode' AND s.PASCode IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.OutletCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 10) = N'OutletCode' AND s.OutletCode IS NOT NULL);
        IF @HdrRows > 0
        BEGIN
            THROW 50001, N'STG còn dòng tiêu đề: file chưa qua bước kiểm tra tiêu đề. Chạy job qua PA MASTER PIPELINE hoặc PA MANUAL PIPELINE.', 1;
        END
        SET @Step = N'Làm sạch STG';
        IF OBJECT_ID(N'tempdb..#Cln') IS NOT NULL DROP TABLE #Cln;
        CREATE TABLE #Cln
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT
               CASE WHEN s.SalesArea LIKE N'#N/A%' OR s.SalesArea IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SalesArea, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SalesArea,
               CASE WHEN s.PASCode LIKE N'#N/A%' OR s.PASCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASCode,
               CASE WHEN s.PASName LIKE N'#N/A%' OR s.PASName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASName,
               CASE WHEN s.PALCode LIKE N'#N/A%' OR s.PALCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALCode,
               CASE WHEN s.PALName LIKE N'#N/A%' OR s.PALName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALName,
               CASE WHEN s.OutletCode LIKE N'#N/A%' OR s.OutletCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.OutletCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS OutletCode,
               CASE WHEN s.OutletName LIKE N'#N/A%' OR s.OutletName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.OutletName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS OutletName,
               CASE WHEN s.Target LIKE N'#N/A%' OR s.Target IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Target, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Target
        FROM   STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.SalesArea)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.OutletCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.OutletName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Target)), N'') <> N'');
        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);
        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END
        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE OutletCode IS NULL);
        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (OutletCode).', 1;
        END
        SET @Step = N'Kiểm tra kiểu dữ liệu';
        SET @Bad = (SELECT CONCAT(N'',
                               CASE WHEN MAX(CASE WHEN s.Target IS NOT NULL AND (COALESCE(TRY_CAST(s.Target AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.Target AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'Target (vd "' + MAX(CASE WHEN s.Target IS NOT NULL AND (COALESCE(TRY_CAST(s.Target AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.Target AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.Target, 50) END) + N'"); ' ELSE N'' END)
                    FROM #Cln AS s);
        IF @Bad <> N''
        BEGIN
            SET @Msg = N'Giá trị không đổi được sang kiểu của DWH ở cột: ' + @Bad;
            THROW 50004, @Msg, 1;
        END
        SET @Step = N'Đổi kiểu, lọc trùng khóa';
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT y.SalesArea, y.PASCode, y.PASName, y.PALCode, y.PALName, y.OutletCode, y.OutletName, y.Target
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.OutletCode ORDER BY x.SalesArea, x.PASCode, x.PASName, x.PALCode, x.PALName, x.OutletName, x.Target) AS RN
              FROM (SELECT
               s.SalesArea AS SalesArea,
               s.PASCode AS PASCode,
               s.PASName AS PASName,
               s.PALCode AS PALCode,
               s.PALName AS PALName,
               s.OutletCode AS OutletCode,
               s.OutletName AS OutletName,
               COALESCE(TRY_CAST(s.Target AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.Target AS FLOAT) AS DECIMAL(18, 6))) AS Target
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;
        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F AS t WHERE t.OutletCode = s.OutletCode));
        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_SHARE_OF_TABLE_TARGET_M09', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END
        BEGIN TRAN;
        SET @Step = N'UPDATE DWH';
        UPDATE DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
        SET    SalesArea = s.SalesArea,
               PASCode = s.PASCode,
               PASName = s.PASName,
               PALCode = s.PALCode,
               PALName = s.PALName,
               OutletName = s.OutletName,
               Target = s.Target,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.OutletCode = s.OutletCode
          AND (   DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.IsDeleted = 1
               OR DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.SalesArea <> s.SalesArea OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.SalesArea IS NULL AND s.SalesArea IS NOT NULL) OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.SalesArea IS NOT NULL AND s.SalesArea IS NULL)
               OR DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PASCode <> s.PASCode OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PASCode IS NULL AND s.PASCode IS NOT NULL) OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PASCode IS NOT NULL AND s.PASCode IS NULL)
               OR DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PASName <> s.PASName OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PASName IS NULL AND s.PASName IS NOT NULL) OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PASName IS NOT NULL AND s.PASName IS NULL)
               OR DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PALCode <> s.PALCode OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PALCode IS NULL AND s.PALCode IS NOT NULL) OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PALCode IS NOT NULL AND s.PALCode IS NULL)
               OR DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PALName <> s.PALName OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PALName IS NULL AND s.PALName IS NOT NULL) OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.PALName IS NOT NULL AND s.PALName IS NULL)
               OR DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.OutletName <> s.OutletName OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.OutletName IS NULL AND s.OutletName IS NOT NULL) OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.OutletName IS NOT NULL AND s.OutletName IS NULL)
               OR DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.Target <> s.Target OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.Target IS NULL AND s.Target IS NOT NULL) OR (DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.Target IS NOT NULL AND s.Target IS NULL) );
        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';
            UPDATE DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.OutletCode = DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F.OutletCode);
        END
        SET @Step = N'INSERT vào DWH';
        INSERT INTO DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
              (SalesArea, PASCode, PASName, PALCode, PALName, OutletCode, OutletName, Target, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.SalesArea, s.PASCode, s.PASName, s.PALCode, s.PALName, s.OutletCode, s.OutletName, s.Target, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F AS t WHERE t.OutletCode = s.OutletCode);
        COMMIT TRAN;
        DROP TABLE #Cln;
        DROP TABLE #Src;
        SELECT N'DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;
        SET @Msg     = LEFT(N'MERGE_PA_EXC_SHARE_OF_TABLE_TARGET_M09 - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();
        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_SHARE_OF_TABLE_TARGET_M09', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;
        THROW 50000, @Msg, 1;
    END CATCH
END
GO

IF OBJECT_ID(N'DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F;
GO
CREATE VIEW DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
AS
SELECT
    SalesArea,
    PASCode,
    PASName,
    PALCode,
    PALName,
    OutletCode,
    OutletName,
    Target,
    UpdatedAt
FROM DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
WHERE IsDeleted = 0;
GO

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       SRC_PATH, SRC_FILE, SRC_SHEET, SRC_START_CELL,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 28, N'SDE_PA_EXC_ShareOfTableTarget_M09', N'Excel - Chỉ tiêu % SOT tháng 9 theo outlet', N'SDE', N'MASTERDATA', 28, NULL, NULL, N'EXCEL', N'STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS',
       N'pa-excel/02. RAW DATA', N'Chỉ tiêu SOT Tháng 9.xlsx', N'Chỉ tiêu SOT', N'A3',
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 28);
GO

INSERT INTO ADF.PA_JOB_COLUMN (JOB_ID, EXCEL_COL, SRC_COLUMN, STG_COLUMN, UPDATED_AT)
SELECT 28, x.EXCEL_COL, x.SRC_COLUMN, x.STG_COLUMN, SYSDATETIME()
FROM  (SELECT N'A' AS EXCEL_COL, N'Sales Area' AS SRC_COLUMN, N'SalesArea' AS STG_COLUMN
       UNION ALL SELECT N'B', N'PAS Code', N'PASCode'
       UNION ALL SELECT N'C', N'PAS Name', N'PASName'
       UNION ALL SELECT N'D', N'PAL Code', N'PALCode'
       UNION ALL SELECT N'E', N'PAL Name', N'PALName'
       UNION ALL SELECT N'F', N'Outlet Code', N'OutletCode'
       UNION ALL SELECT N'G', N'Outlet Name', N'OutletName'
       UNION ALL SELECT N'H', N'CHỈ TIÊU THÁNG 9', N'Target'
      ) AS x
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB_COLUMN WHERE JOB_ID = 28);
GO

INSERT INTO ADF.PA_JOB
      (JOB_ID, JOB_NAME, JOB_DESC, STAGE_GROUP, JOB_TYPE, JOB_ORDER, SRC_QUERY, SRC_TABLE, SRC_TYPE, TGT_TABLE,
       SRC_PATH, SRC_FILE, SRC_SHEET, SRC_START_CELL,
       DAYS_BACK, DAYS_FORWARD, MONTHS_BACK, RUN_DAYS_OF_MONTH, MAX_RUNS_PER_DAY,
       IS_ACTIVE_FLG, UPDATED_AT)
SELECT 128, N'SIL_PA_EXC_ShareOfTableTarget_M09', N'Excel - Chỉ tiêu % SOT tháng 9 theo outlet', N'SIL', N'MASTERDATA', 28, N'EXEC [ADF].[MERGE_PA_EXC_SHARE_OF_TABLE_TARGET_M09] @PipelineRunId = ''{RunId}'', @DeleteMissing = 1;', N'STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS', N'SYNAPSE', N'DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F',
       NULL, NULL, NULL, NULL,
       NULL, NULL, NULL, NULL, NULL,
       1, SYSDATETIME()
WHERE  NOT EXISTS (SELECT 1 FROM ADF.PA_JOB WHERE JOB_ID = 128);
GO
