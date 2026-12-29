/* =====================================================================
   Đồng bộ STG.PA_EXC_CALL_VISIT_TARGET_FS -> DWH.PA_EXC_CALL_VISIT_TARGET_F
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\Chỉ tiêu - Giải trình - Thêm giờ CICO.xlsx", sheet "Chi tiêu Call Visit"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : MonthDate, EmployeeCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_CALL_VISIT_TARGET', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_CALL_VISIT_TARGET;
GO
CREATE PROC ADF.MERGE_PA_EXC_CALL_VISIT_TARGET @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_CALL_VISIT_TARGET_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.MonthDate, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 9) = N'Tháng-Năm' AND s.MonthDate IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.EmployeeCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 10) = N'MãNhânViên' AND s.EmployeeCode IS NOT NULL);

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
               CASE WHEN s.EmployeeCode LIKE N'#N/A%' OR s.EmployeeCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.EmployeeCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS EmployeeCode,
               CASE WHEN s.EmployeeName LIKE N'#N/A%' OR s.EmployeeName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.EmployeeName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS EmployeeName,
               CASE WHEN s.Position LIKE N'#N/A%' OR s.Position IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Position, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Position,
               CASE WHEN s.TargetCallPerDay LIKE N'#N/A%' OR s.TargetCallPerDay IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TargetCallPerDay, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TargetCallPerDay,
               CASE WHEN s.TargetCallDaysPerMonth LIKE N'#N/A%' OR s.TargetCallDaysPerMonth IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TargetCallDaysPerMonth, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TargetCallDaysPerMonth,
               CASE WHEN s.TargetHoursPerDay LIKE N'#N/A%' OR s.TargetHoursPerDay IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TargetHoursPerDay, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TargetHoursPerDay,
               CASE WHEN s.ExtraExcludedDays LIKE N'#N/A%' OR s.ExtraExcludedDays IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ExtraExcludedDays, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ExtraExcludedDays,
               CASE WHEN s.ExcludedDaysUnderHours LIKE N'#N/A%' OR s.ExcludedDaysUnderHours IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ExcludedDaysUnderHours, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ExcludedDaysUnderHours,
               CASE WHEN s.ExcludedWorkDays LIKE N'#N/A%' OR s.ExcludedWorkDays IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ExcludedWorkDays, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ExcludedWorkDays
        FROM   STG.PA_EXC_CALL_VISIT_TARGET_FS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.MonthDate)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.EmployeeCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.EmployeeName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Position)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TargetCallPerDay)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TargetCallDaysPerMonth)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TargetHoursPerDay)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ExtraExcludedDays)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ExcludedDaysUnderHours)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ExcludedWorkDays)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE MonthDate IS NULL OR EmployeeCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (MonthDate, EmployeeCode).', 1;
        END

        SET @Step = N'Kiểm tra kiểu dữ liệu';

        SET @Bad = (SELECT CONCAT(N'',
                               CASE WHEN MAX(CASE WHEN s.MonthDate IS NOT NULL AND ((CASE WHEN s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.MonthDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.MonthDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, 10), 23) WHEN s.MonthDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, CHARINDEX(N' ', s.MonthDate + N' ') - 1), 101) END) IS NULL OR DAY(CASE WHEN s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.MonthDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.MonthDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, 10), 23) WHEN s.MonthDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, CHARINDEX(N' ', s.MonthDate + N' ') - 1), 101) END) <> 1) THEN 1 ELSE 0 END) = 1 THEN N'MonthDate (vd "' + MAX(CASE WHEN s.MonthDate IS NOT NULL AND ((CASE WHEN s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.MonthDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.MonthDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, 10), 23) WHEN s.MonthDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, CHARINDEX(N' ', s.MonthDate + N' ') - 1), 101) END) IS NULL OR DAY(CASE WHEN s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.MonthDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.MonthDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, 10), 23) WHEN s.MonthDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, CHARINDEX(N' ', s.MonthDate + N' ') - 1), 101) END) <> 1) THEN LEFT(s.MonthDate, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TargetCallPerDay IS NOT NULL AND (CASE WHEN TRY_CAST(s.TargetCallPerDay AS FLOAT) = FLOOR(TRY_CAST(s.TargetCallPerDay AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetCallPerDay AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TargetCallPerDay (vd "' + MAX(CASE WHEN s.TargetCallPerDay IS NOT NULL AND (CASE WHEN TRY_CAST(s.TargetCallPerDay AS FLOAT) = FLOOR(TRY_CAST(s.TargetCallPerDay AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetCallPerDay AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.TargetCallPerDay, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TargetCallDaysPerMonth IS NOT NULL AND (CASE WHEN TRY_CAST(s.TargetCallDaysPerMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetCallDaysPerMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetCallDaysPerMonth AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TargetCallDaysPerMonth (vd "' + MAX(CASE WHEN s.TargetCallDaysPerMonth IS NOT NULL AND (CASE WHEN TRY_CAST(s.TargetCallDaysPerMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetCallDaysPerMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetCallDaysPerMonth AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.TargetCallDaysPerMonth, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TargetHoursPerDay IS NOT NULL AND (COALESCE(TRY_CAST(s.TargetHoursPerDay AS DECIMAL(9, 2)), TRY_CAST(TRY_CAST(s.TargetHoursPerDay AS FLOAT) AS DECIMAL(9, 2)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TargetHoursPerDay (vd "' + MAX(CASE WHEN s.TargetHoursPerDay IS NOT NULL AND (COALESCE(TRY_CAST(s.TargetHoursPerDay AS DECIMAL(9, 2)), TRY_CAST(TRY_CAST(s.TargetHoursPerDay AS FLOAT) AS DECIMAL(9, 2)))) IS NULL THEN LEFT(s.TargetHoursPerDay, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ExtraExcludedDays IS NOT NULL AND (CASE WHEN TRY_CAST(s.ExtraExcludedDays AS FLOAT) = FLOOR(TRY_CAST(s.ExtraExcludedDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ExtraExcludedDays AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ExtraExcludedDays (vd "' + MAX(CASE WHEN s.ExtraExcludedDays IS NOT NULL AND (CASE WHEN TRY_CAST(s.ExtraExcludedDays AS FLOAT) = FLOOR(TRY_CAST(s.ExtraExcludedDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ExtraExcludedDays AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.ExtraExcludedDays, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ExcludedDaysUnderHours IS NOT NULL AND (CASE WHEN TRY_CAST(s.ExcludedDaysUnderHours AS FLOAT) = FLOOR(TRY_CAST(s.ExcludedDaysUnderHours AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ExcludedDaysUnderHours AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ExcludedDaysUnderHours (vd "' + MAX(CASE WHEN s.ExcludedDaysUnderHours IS NOT NULL AND (CASE WHEN TRY_CAST(s.ExcludedDaysUnderHours AS FLOAT) = FLOOR(TRY_CAST(s.ExcludedDaysUnderHours AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ExcludedDaysUnderHours AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.ExcludedDaysUnderHours, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ExcludedWorkDays IS NOT NULL AND (CASE WHEN TRY_CAST(s.ExcludedWorkDays AS FLOAT) = FLOOR(TRY_CAST(s.ExcludedWorkDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ExcludedWorkDays AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ExcludedWorkDays (vd "' + MAX(CASE WHEN s.ExcludedWorkDays IS NOT NULL AND (CASE WHEN TRY_CAST(s.ExcludedWorkDays AS FLOAT) = FLOOR(TRY_CAST(s.ExcludedWorkDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ExcludedWorkDays AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.ExcludedWorkDays, 50) END) + N'"); ' ELSE N'' END)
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
        SELECT y.MonthDate, y.EmployeeCode, y.EmployeeName, y.Position, y.TargetCallPerDay, y.TargetCallDaysPerMonth, y.TargetHoursPerDay, y.ExtraExcludedDays, y.ExcludedDaysUnderHours, y.ExcludedWorkDays
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.MonthDate, x.EmployeeCode ORDER BY x.EmployeeName, x.Position, x.TargetCallPerDay, x.TargetCallDaysPerMonth, x.TargetHoursPerDay, x.ExtraExcludedDays, x.ExcludedDaysUnderHours, x.ExcludedWorkDays) AS RN
              FROM (SELECT
               CASE WHEN s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.MonthDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.MonthDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.MonthDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, 10), 23) WHEN s.MonthDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.MonthDate, CHARINDEX(N' ', s.MonthDate + N' ') - 1), 101) END AS MonthDate,
               s.EmployeeCode AS EmployeeCode,
               s.EmployeeName AS EmployeeName,
               s.Position AS Position,
               CASE WHEN TRY_CAST(s.TargetCallPerDay AS FLOAT) = FLOOR(TRY_CAST(s.TargetCallPerDay AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetCallPerDay AS FLOAT) AS INT) END AS TargetCallPerDay,
               CASE WHEN TRY_CAST(s.TargetCallDaysPerMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetCallDaysPerMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetCallDaysPerMonth AS FLOAT) AS INT) END AS TargetCallDaysPerMonth,
               COALESCE(TRY_CAST(s.TargetHoursPerDay AS DECIMAL(9, 2)), TRY_CAST(TRY_CAST(s.TargetHoursPerDay AS FLOAT) AS DECIMAL(9, 2))) AS TargetHoursPerDay,
               CASE WHEN TRY_CAST(s.ExtraExcludedDays AS FLOAT) = FLOOR(TRY_CAST(s.ExtraExcludedDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ExtraExcludedDays AS FLOAT) AS INT) END AS ExtraExcludedDays,
               CASE WHEN TRY_CAST(s.ExcludedDaysUnderHours AS FLOAT) = FLOOR(TRY_CAST(s.ExcludedDaysUnderHours AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ExcludedDaysUnderHours AS FLOAT) AS INT) END AS ExcludedDaysUnderHours,
               CASE WHEN TRY_CAST(s.ExcludedWorkDays AS FLOAT) = FLOOR(TRY_CAST(s.ExcludedWorkDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ExcludedWorkDays AS FLOAT) AS INT) END AS ExcludedWorkDays
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_CALL_VISIT_TARGET_F AS t WHERE t.MonthDate = s.MonthDate AND t.EmployeeCode = s.EmployeeCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_CALL_VISIT_TARGET', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_CALL_VISIT_TARGET_F
        SET    EmployeeName = s.EmployeeName,
               Position = s.Position,
               TargetCallPerDay = s.TargetCallPerDay,
               TargetCallDaysPerMonth = s.TargetCallDaysPerMonth,
               TargetHoursPerDay = s.TargetHoursPerDay,
               ExtraExcludedDays = s.ExtraExcludedDays,
               ExcludedDaysUnderHours = s.ExcludedDaysUnderHours,
               ExcludedWorkDays = s.ExcludedWorkDays,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_CALL_VISIT_TARGET_F.MonthDate = s.MonthDate AND DWH.PA_EXC_CALL_VISIT_TARGET_F.EmployeeCode = s.EmployeeCode
          AND (   DWH.PA_EXC_CALL_VISIT_TARGET_F.IsDeleted = 1
               OR DWH.PA_EXC_CALL_VISIT_TARGET_F.EmployeeName <> s.EmployeeName OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.EmployeeName IS NULL AND s.EmployeeName IS NOT NULL) OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.EmployeeName IS NOT NULL AND s.EmployeeName IS NULL)
               OR DWH.PA_EXC_CALL_VISIT_TARGET_F.Position <> s.Position OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.Position IS NULL AND s.Position IS NOT NULL) OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.Position IS NOT NULL AND s.Position IS NULL)
               OR DWH.PA_EXC_CALL_VISIT_TARGET_F.TargetCallPerDay <> s.TargetCallPerDay OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.TargetCallPerDay IS NULL AND s.TargetCallPerDay IS NOT NULL) OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.TargetCallPerDay IS NOT NULL AND s.TargetCallPerDay IS NULL)
               OR DWH.PA_EXC_CALL_VISIT_TARGET_F.TargetCallDaysPerMonth <> s.TargetCallDaysPerMonth OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.TargetCallDaysPerMonth IS NULL AND s.TargetCallDaysPerMonth IS NOT NULL) OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.TargetCallDaysPerMonth IS NOT NULL AND s.TargetCallDaysPerMonth IS NULL)
               OR DWH.PA_EXC_CALL_VISIT_TARGET_F.TargetHoursPerDay <> s.TargetHoursPerDay OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.TargetHoursPerDay IS NULL AND s.TargetHoursPerDay IS NOT NULL) OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.TargetHoursPerDay IS NOT NULL AND s.TargetHoursPerDay IS NULL)
               OR DWH.PA_EXC_CALL_VISIT_TARGET_F.ExtraExcludedDays <> s.ExtraExcludedDays OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.ExtraExcludedDays IS NULL AND s.ExtraExcludedDays IS NOT NULL) OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.ExtraExcludedDays IS NOT NULL AND s.ExtraExcludedDays IS NULL)
               OR DWH.PA_EXC_CALL_VISIT_TARGET_F.ExcludedDaysUnderHours <> s.ExcludedDaysUnderHours OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.ExcludedDaysUnderHours IS NULL AND s.ExcludedDaysUnderHours IS NOT NULL) OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.ExcludedDaysUnderHours IS NOT NULL AND s.ExcludedDaysUnderHours IS NULL)
               OR DWH.PA_EXC_CALL_VISIT_TARGET_F.ExcludedWorkDays <> s.ExcludedWorkDays OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.ExcludedWorkDays IS NULL AND s.ExcludedWorkDays IS NOT NULL) OR (DWH.PA_EXC_CALL_VISIT_TARGET_F.ExcludedWorkDays IS NOT NULL AND s.ExcludedWorkDays IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_CALL_VISIT_TARGET_F
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.MonthDate = DWH.PA_EXC_CALL_VISIT_TARGET_F.MonthDate AND s.EmployeeCode = DWH.PA_EXC_CALL_VISIT_TARGET_F.EmployeeCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_CALL_VISIT_TARGET_F
              (MonthDate, EmployeeCode, EmployeeName, Position, TargetCallPerDay, TargetCallDaysPerMonth, TargetHoursPerDay, ExtraExcludedDays, ExcludedDaysUnderHours, ExcludedWorkDays, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.MonthDate, s.EmployeeCode, s.EmployeeName, s.Position, s.TargetCallPerDay, s.TargetCallDaysPerMonth, s.TargetHoursPerDay, s.ExtraExcludedDays, s.ExcludedDaysUnderHours, s.ExcludedWorkDays, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_CALL_VISIT_TARGET_F AS t WHERE t.MonthDate = s.MonthDate AND t.EmployeeCode = s.EmployeeCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_CALL_VISIT_TARGET_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_CALL_VISIT_TARGET - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_CALL_VISIT_TARGET', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
