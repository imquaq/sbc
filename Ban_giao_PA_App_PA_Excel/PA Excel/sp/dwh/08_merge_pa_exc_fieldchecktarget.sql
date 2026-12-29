/* =====================================================================
   Đồng bộ STG.PA_EXC_FIELD_CHECK_TARGET_FS -> DWH.PA_EXC_FIELD_CHECK_TARGET_F
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\Target FC - Productivity.xlsx", sheet "Target Field Check"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : MonthDate, PALCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_FIELD_CHECK_TARGET', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_FIELD_CHECK_TARGET;
GO
CREATE PROC ADF.MERGE_PA_EXC_FIELD_CHECK_TARGET @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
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

        /* PA SDE EXCEL JOB đã so tiêu đề và xóa dòng tiêu đề (ADF.PA_CHECK_EXCEL_HEADER); còn dòng tiêu đề = chưa qua bước đó */
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_FIELD_CHECK_TARGET_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.MonthDate, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 5) = N'Tháng' AND s.MonthDate IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.PALCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 12) = N'PALeaderCode' AND s.PALCode IS NOT NULL);

        IF @HdrRows > 0
        BEGIN
            THROW 50001, N'STG còn dòng tiêu đề: file chưa qua bước kiểm tra tiêu đề. Chạy job qua PA MASTER PIPELINE hoặc PA MANUAL PIPELINE.', 1;
        END

        SET @Step = N'Làm sạch STG';

        /* Bỏ dòng trống; chuỗi rỗng, #N/A, lỗi công thức -> NULL */
        IF OBJECT_ID(N'tempdb..#Cln') IS NOT NULL DROP TABLE #Cln;
        CREATE TABLE #Cln
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT
               CASE WHEN s.MonthDate LIKE N'#N/A%' OR s.MonthDate IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.MonthDate, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS MonthDate,
               CASE WHEN s.AreaName LIKE N'#N/A%' OR s.AreaName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.AreaName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS AreaName,
               CASE WHEN s.PASCode LIKE N'#N/A%' OR s.PASCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASCode,
               CASE WHEN s.PASName LIKE N'#N/A%' OR s.PASName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASName,
               CASE WHEN s.PASFieldCheckTarget LIKE N'#N/A%' OR s.PASFieldCheckTarget IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASFieldCheckTarget, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASFieldCheckTarget,
               CASE WHEN s.PASCoachingTarget LIKE N'#N/A%' OR s.PASCoachingTarget IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASCoachingTarget, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASCoachingTarget,
               CASE WHEN s.PASNote LIKE N'#N/A%' OR s.PASNote IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASNote, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASNote,
               CASE WHEN s.PALCode LIKE N'#N/A%' OR s.PALCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALCode,
               CASE WHEN s.PALName LIKE N'#N/A%' OR s.PALName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALName,
               CASE WHEN s.PALFieldCheckTarget LIKE N'#N/A%' OR s.PALFieldCheckTarget IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALFieldCheckTarget, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALFieldCheckTarget,
               CASE WHEN s.PALCoachingTarget LIKE N'#N/A%' OR s.PALCoachingTarget IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALCoachingTarget, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALCoachingTarget,
               CASE WHEN s.PALNote LIKE N'#N/A%' OR s.PALNote IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALNote, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALNote,
               CASE WHEN s.PALStatus LIKE N'#N/A%' OR s.PALStatus IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALStatus, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALStatus,
               CASE WHEN s.PALProvince LIKE N'#N/A%' OR s.PALProvince IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALProvince, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALProvince
        FROM   STG.PA_EXC_FIELD_CHECK_TARGET_FS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.MonthDate)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.AreaName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASFieldCheckTarget)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASCoachingTarget)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASNote)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALFieldCheckTarget)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALCoachingTarget)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALNote)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALStatus)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALProvince)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE MonthDate IS NULL OR PALCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (MonthDate, PALCode).', 1;
        END

        SET @Step = N'Kiểm tra kiểu dữ liệu';

        SET @Bad = (SELECT CONCAT(N'',
                               CASE WHEN MAX(CASE WHEN s.MonthDate IS NOT NULL AND ((CASE WHEN s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.MonthDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.MonthDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, 10), 23) WHEN s.MonthDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, CHARINDEX(N' ', s.MonthDate + N' ') - 1), 101) END) IS NULL OR DAY(CASE WHEN s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.MonthDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.MonthDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, 10), 23) WHEN s.MonthDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, CHARINDEX(N' ', s.MonthDate + N' ') - 1), 101) END) <> 1) THEN 1 ELSE 0 END) = 1 THEN N'MonthDate (vd "' + MAX(CASE WHEN s.MonthDate IS NOT NULL AND ((CASE WHEN s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.MonthDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.MonthDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, 10), 23) WHEN s.MonthDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, CHARINDEX(N' ', s.MonthDate + N' ') - 1), 101) END) IS NULL OR DAY(CASE WHEN s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.MonthDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.MonthDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, 10), 23) WHEN s.MonthDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, CHARINDEX(N' ', s.MonthDate + N' ') - 1), 101) END) <> 1) THEN LEFT(s.MonthDate, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.PASFieldCheckTarget IS NOT NULL AND (COALESCE(TRY_CAST(s.PASFieldCheckTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PASFieldCheckTarget AS FLOAT) AS DECIMAL(9, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'PASFieldCheckTarget (vd "' + MAX(CASE WHEN s.PASFieldCheckTarget IS NOT NULL AND (COALESCE(TRY_CAST(s.PASFieldCheckTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PASFieldCheckTarget AS FLOAT) AS DECIMAL(9, 4)))) IS NULL THEN LEFT(s.PASFieldCheckTarget, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.PASCoachingTarget IS NOT NULL AND (COALESCE(TRY_CAST(s.PASCoachingTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PASCoachingTarget AS FLOAT) AS DECIMAL(9, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'PASCoachingTarget (vd "' + MAX(CASE WHEN s.PASCoachingTarget IS NOT NULL AND (COALESCE(TRY_CAST(s.PASCoachingTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PASCoachingTarget AS FLOAT) AS DECIMAL(9, 4)))) IS NULL THEN LEFT(s.PASCoachingTarget, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.PALFieldCheckTarget IS NOT NULL AND (COALESCE(TRY_CAST(s.PALFieldCheckTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PALFieldCheckTarget AS FLOAT) AS DECIMAL(9, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'PALFieldCheckTarget (vd "' + MAX(CASE WHEN s.PALFieldCheckTarget IS NOT NULL AND (COALESCE(TRY_CAST(s.PALFieldCheckTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PALFieldCheckTarget AS FLOAT) AS DECIMAL(9, 4)))) IS NULL THEN LEFT(s.PALFieldCheckTarget, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.PALCoachingTarget IS NOT NULL AND (COALESCE(TRY_CAST(s.PALCoachingTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PALCoachingTarget AS FLOAT) AS DECIMAL(9, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'PALCoachingTarget (vd "' + MAX(CASE WHEN s.PALCoachingTarget IS NOT NULL AND (COALESCE(TRY_CAST(s.PALCoachingTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PALCoachingTarget AS FLOAT) AS DECIMAL(9, 4)))) IS NULL THEN LEFT(s.PALCoachingTarget, 50) END) + N'"); ' ELSE N'' END)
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
        SELECT y.MonthDate, y.AreaName, y.PASCode, y.PASName, y.PASFieldCheckTarget, y.PASCoachingTarget, y.PASNote, y.PALCode, y.PALName, y.PALFieldCheckTarget, y.PALCoachingTarget, y.PALNote, y.PALStatus, y.PALProvince
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.MonthDate, x.PALCode ORDER BY x.AreaName, x.PASCode, x.PASName, x.PASFieldCheckTarget, x.PASCoachingTarget, x.PASNote, x.PALName, x.PALFieldCheckTarget, x.PALCoachingTarget, x.PALNote, x.PALStatus, x.PALProvince) AS RN
              FROM (SELECT
               CASE WHEN s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.MonthDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.MonthDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, 10), 23) WHEN s.MonthDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, CHARINDEX(N' ', s.MonthDate + N' ') - 1), 101) END AS MonthDate,
               s.AreaName AS AreaName,
               s.PASCode AS PASCode,
               s.PASName AS PASName,
               COALESCE(TRY_CAST(s.PASFieldCheckTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PASFieldCheckTarget AS FLOAT) AS DECIMAL(9, 4))) AS PASFieldCheckTarget,
               COALESCE(TRY_CAST(s.PASCoachingTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PASCoachingTarget AS FLOAT) AS DECIMAL(9, 4))) AS PASCoachingTarget,
               s.PASNote AS PASNote,
               s.PALCode AS PALCode,
               s.PALName AS PALName,
               COALESCE(TRY_CAST(s.PALFieldCheckTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PALFieldCheckTarget AS FLOAT) AS DECIMAL(9, 4))) AS PALFieldCheckTarget,
               COALESCE(TRY_CAST(s.PALCoachingTarget AS DECIMAL(9, 4)), TRY_CAST(TRY_CAST(s.PALCoachingTarget AS FLOAT) AS DECIMAL(9, 4))) AS PALCoachingTarget,
               s.PALNote AS PALNote,
               s.PALStatus AS PALStatus,
               s.PALProvince AS PALProvince
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_FIELD_CHECK_TARGET_F AS t WHERE t.MonthDate = s.MonthDate AND t.PALCode = s.PALCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_FIELD_CHECK_TARGET', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_FIELD_CHECK_TARGET_F
        SET    AreaName = s.AreaName,
               PASCode = s.PASCode,
               PASName = s.PASName,
               PASFieldCheckTarget = s.PASFieldCheckTarget,
               PASCoachingTarget = s.PASCoachingTarget,
               PASNote = s.PASNote,
               PALName = s.PALName,
               PALFieldCheckTarget = s.PALFieldCheckTarget,
               PALCoachingTarget = s.PALCoachingTarget,
               PALNote = s.PALNote,
               PALStatus = s.PALStatus,
               PALProvince = s.PALProvince,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_FIELD_CHECK_TARGET_F.MonthDate = s.MonthDate AND DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALCode = s.PALCode
          AND (   DWH.PA_EXC_FIELD_CHECK_TARGET_F.IsDeleted = 1
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.AreaName <> s.AreaName OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.AreaName IS NULL AND s.AreaName IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.AreaName IS NOT NULL AND s.AreaName IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASCode <> s.PASCode OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASCode IS NULL AND s.PASCode IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASCode IS NOT NULL AND s.PASCode IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASName <> s.PASName OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASName IS NULL AND s.PASName IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASName IS NOT NULL AND s.PASName IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASFieldCheckTarget <> s.PASFieldCheckTarget OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASFieldCheckTarget IS NULL AND s.PASFieldCheckTarget IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASFieldCheckTarget IS NOT NULL AND s.PASFieldCheckTarget IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASCoachingTarget <> s.PASCoachingTarget OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASCoachingTarget IS NULL AND s.PASCoachingTarget IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASCoachingTarget IS NOT NULL AND s.PASCoachingTarget IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASNote <> s.PASNote OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASNote IS NULL AND s.PASNote IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PASNote IS NOT NULL AND s.PASNote IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALName <> s.PALName OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALName IS NULL AND s.PALName IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALName IS NOT NULL AND s.PALName IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALFieldCheckTarget <> s.PALFieldCheckTarget OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALFieldCheckTarget IS NULL AND s.PALFieldCheckTarget IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALFieldCheckTarget IS NOT NULL AND s.PALFieldCheckTarget IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALCoachingTarget <> s.PALCoachingTarget OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALCoachingTarget IS NULL AND s.PALCoachingTarget IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALCoachingTarget IS NOT NULL AND s.PALCoachingTarget IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALNote <> s.PALNote OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALNote IS NULL AND s.PALNote IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALNote IS NOT NULL AND s.PALNote IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALStatus <> s.PALStatus OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALStatus IS NULL AND s.PALStatus IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALStatus IS NOT NULL AND s.PALStatus IS NULL)
               OR DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALProvince <> s.PALProvince OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALProvince IS NULL AND s.PALProvince IS NOT NULL) OR (DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALProvince IS NOT NULL AND s.PALProvince IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_FIELD_CHECK_TARGET_F
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.MonthDate = DWH.PA_EXC_FIELD_CHECK_TARGET_F.MonthDate AND s.PALCode = DWH.PA_EXC_FIELD_CHECK_TARGET_F.PALCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_FIELD_CHECK_TARGET_F
              (MonthDate, AreaName, PASCode, PASName, PASFieldCheckTarget, PASCoachingTarget, PASNote, PALCode, PALName, PALFieldCheckTarget, PALCoachingTarget, PALNote, PALStatus, PALProvince, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.MonthDate, s.AreaName, s.PASCode, s.PASName, s.PASFieldCheckTarget, s.PASCoachingTarget, s.PASNote, s.PALCode, s.PALName, s.PALFieldCheckTarget, s.PALCoachingTarget, s.PALNote, s.PALStatus, s.PALProvince, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_FIELD_CHECK_TARGET_F AS t WHERE t.MonthDate = s.MonthDate AND t.PALCode = s.PALCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_FIELD_CHECK_TARGET_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_FIELD_CHECK_TARGET - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_FIELD_CHECK_TARGET', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
