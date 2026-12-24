/* =====================================================================
   Đồng bộ STG.PA_EXC_TRACKING_CALL_PAL_FS -> DWH.PA_EXC_TRACKING_CALL_PAL_F
   Nguồn STG       : ADF copy file Excel "02. RAW DATA\Tracking Call (T1-T10-2026).xlsx", sheet "Tracking Call PAL"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : ReportYear, ReportMonth, PALCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_TRACKING_CALL_PAL', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_TRACKING_CALL_PAL;
GO
CREATE PROC ADF.MERGE_PA_EXC_TRACKING_CALL_PAL @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_TRACKING_CALL_PAL_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.ReportYear, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 3) = N'Năm' AND s.ReportYear IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.ReportMonth, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 5) = N'Tháng' AND s.ReportMonth IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.PALCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 7) = N'PALCode' AND s.PALCode IS NOT NULL);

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
               CASE WHEN s.ReportYear LIKE N'#N/A%' OR s.ReportYear IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ReportYear, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ReportYear,
               CASE WHEN s.ReportMonth LIKE N'#N/A%' OR s.ReportMonth IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ReportMonth, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ReportMonth,
               CASE WHEN s.SalesAreaName LIKE N'#N/A%' OR s.SalesAreaName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SalesAreaName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SalesAreaName,
               CASE WHEN s.PASCode LIKE N'#N/A%' OR s.PASCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASCode,
               CASE WHEN s.PASName LIKE N'#N/A%' OR s.PASName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASName,
               CASE WHEN s.PALCode LIKE N'#N/A%' OR s.PALCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALCode,
               CASE WHEN s.PALName LIKE N'#N/A%' OR s.PALName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALName,
               CASE WHEN s.Status LIKE N'#N/A%' OR s.Status IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Status, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Status,
               CASE WHEN s.RequiredVisitRate LIKE N'#N/A%' OR s.RequiredVisitRate IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.RequiredVisitRate, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS RequiredVisitRate,
               CASE WHEN s.TargetCall LIKE N'#N/A%' OR s.TargetCall IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TargetCall, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TargetCall,
               CASE WHEN s.ActualCall LIKE N'#N/A%' OR s.ActualCall IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ActualCall, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ActualCall,
               CASE WHEN s.CallAchievementRate LIKE N'#N/A%' OR s.CallAchievementRate IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CallAchievementRate, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CallAchievementRate,
               CASE WHEN s.AvgCallPerDay LIKE N'#N/A%' OR s.AvgCallPerDay IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.AvgCallPerDay, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS AvgCallPerDay,
               CASE WHEN s.LowCallDays LIKE N'#N/A%' OR s.LowCallDays IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.LowCallDays, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS LowCallDays,
               CASE WHEN s.LowCallDaysRate LIKE N'#N/A%' OR s.LowCallDaysRate IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.LowCallDaysRate, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS LowCallDaysRate,
               CASE WHEN s.TotalMarketHours LIKE N'#N/A%' OR s.TotalMarketHours IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TotalMarketHours, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TotalMarketHours,
               CASE WHEN s.CallDays LIKE N'#N/A%' OR s.CallDays IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CallDays, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CallDays,
               CASE WHEN s.AvgHoursPerDay LIKE N'#N/A%' OR s.AvgHoursPerDay IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.AvgHoursPerDay, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS AvgHoursPerDay,
               CASE WHEN s.LowHourDays LIKE N'#N/A%' OR s.LowHourDays IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.LowHourDays, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS LowHourDays,
               CASE WHEN s.LowHourDaysRate LIKE N'#N/A%' OR s.LowHourDaysRate IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.LowHourDaysRate, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS LowHourDaysRate,
               CASE WHEN s.TotalInstoreHours LIKE N'#N/A%' OR s.TotalInstoreHours IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TotalInstoreHours, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TotalInstoreHours,
               CASE WHEN s.ShortCallCount LIKE N'#N/A%' OR s.ShortCallCount IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ShortCallCount, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ShortCallCount,
               CASE WHEN s.ShortCallRate LIKE N'#N/A%' OR s.ShortCallRate IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ShortCallRate, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ShortCallRate,
               CASE WHEN s.AvgInstoreMinutesPerCall LIKE N'#N/A%' OR s.AvgInstoreMinutesPerCall IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.AvgInstoreMinutesPerCall, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS AvgInstoreMinutesPerCall,
               CASE WHEN s.TravelHours LIKE N'#N/A%' OR s.TravelHours IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TravelHours, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TravelHours,
               CASE WHEN s.AvgMinutesPerCall LIKE N'#N/A%' OR s.AvgMinutesPerCall IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.AvgMinutesPerCall, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS AvgMinutesPerCall,
               CASE WHEN s.VisitedRate LIKE N'#N/A%' OR s.VisitedRate IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.VisitedRate, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS VisitedRate,
               CASE WHEN s.ManagedCount LIKE N'#N/A%' OR s.ManagedCount IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ManagedCount, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ManagedCount,
               CASE WHEN s.VisitedCount LIKE N'#N/A%' OR s.VisitedCount IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.VisitedCount, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS VisitedCount,
               CASE WHEN s.Criteria1Passed LIKE N'#N/A%' OR s.Criteria1Passed IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Criteria1Passed, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Criteria1Passed,
               CASE WHEN s.Criteria2Passed LIKE N'#N/A%' OR s.Criteria2Passed IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Criteria2Passed, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Criteria2Passed,
               CASE WHEN s.Criteria3Passed LIKE N'#N/A%' OR s.Criteria3Passed IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Criteria3Passed, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Criteria3Passed,
               CASE WHEN s.Criteria4Passed LIKE N'#N/A%' OR s.Criteria4Passed IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Criteria4Passed, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Criteria4Passed,
               CASE WHEN s.Criteria5Passed LIKE N'#N/A%' OR s.Criteria5Passed IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Criteria5Passed, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Criteria5Passed,
               CASE WHEN s.Criteria6Passed LIKE N'#N/A%' OR s.Criteria6Passed IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Criteria6Passed, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Criteria6Passed,
               CASE WHEN s.MonthlyResultRate LIKE N'#N/A%' OR s.MonthlyResultRate IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.MonthlyResultRate, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS MonthlyResultRate,
               CASE WHEN s.TotalCriteria LIKE N'#N/A%' OR s.TotalCriteria IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TotalCriteria, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TotalCriteria
        FROM   STG.PA_EXC_TRACKING_CALL_PAL_FS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.ReportYear)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ReportMonth)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SalesAreaName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Status)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.RequiredVisitRate)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TargetCall)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ActualCall)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CallAchievementRate)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.AvgCallPerDay)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.LowCallDays)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.LowCallDaysRate)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TotalMarketHours)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CallDays)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.AvgHoursPerDay)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.LowHourDays)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.LowHourDaysRate)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TotalInstoreHours)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ShortCallCount)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ShortCallRate)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.AvgInstoreMinutesPerCall)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TravelHours)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.AvgMinutesPerCall)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.VisitedRate)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ManagedCount)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.VisitedCount)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Criteria1Passed)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Criteria2Passed)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Criteria3Passed)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Criteria4Passed)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Criteria5Passed)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Criteria6Passed)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.MonthlyResultRate)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TotalCriteria)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE ReportYear IS NULL OR ReportMonth IS NULL OR PALCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (ReportYear, ReportMonth, PALCode).', 1;
        END

        SET @Step = N'Kiểm tra kiểu dữ liệu';

        SET @Bad = (SELECT CONCAT(N'',
                               CASE WHEN MAX(CASE WHEN s.ReportYear IS NOT NULL AND (CASE WHEN TRY_CAST(s.ReportYear AS FLOAT) = FLOOR(TRY_CAST(s.ReportYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportYear AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ReportYear (vd "' + MAX(CASE WHEN s.ReportYear IS NOT NULL AND (CASE WHEN TRY_CAST(s.ReportYear AS FLOAT) = FLOOR(TRY_CAST(s.ReportYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportYear AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.ReportYear, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ReportMonth IS NOT NULL AND ((CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END) IS NULL OR (CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END) NOT BETWEEN 1 AND 12) THEN 1 ELSE 0 END) = 1 THEN N'ReportMonth (vd "' + MAX(CASE WHEN s.ReportMonth IS NOT NULL AND ((CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END) IS NULL OR (CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END) NOT BETWEEN 1 AND 12) THEN LEFT(s.ReportMonth, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.RequiredVisitRate IS NOT NULL AND (COALESCE(TRY_CAST(s.RequiredVisitRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.RequiredVisitRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'RequiredVisitRate (vd "' + MAX(CASE WHEN s.RequiredVisitRate IS NOT NULL AND (COALESCE(TRY_CAST(s.RequiredVisitRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.RequiredVisitRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.RequiredVisitRate, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TargetCall IS NOT NULL AND (CASE WHEN TRY_CAST(s.TargetCall AS FLOAT) = FLOOR(TRY_CAST(s.TargetCall AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetCall AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TargetCall (vd "' + MAX(CASE WHEN s.TargetCall IS NOT NULL AND (CASE WHEN TRY_CAST(s.TargetCall AS FLOAT) = FLOOR(TRY_CAST(s.TargetCall AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetCall AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.TargetCall, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ActualCall IS NOT NULL AND (CASE WHEN TRY_CAST(s.ActualCall AS FLOAT) = FLOOR(TRY_CAST(s.ActualCall AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ActualCall AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ActualCall (vd "' + MAX(CASE WHEN s.ActualCall IS NOT NULL AND (CASE WHEN TRY_CAST(s.ActualCall AS FLOAT) = FLOOR(TRY_CAST(s.ActualCall AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ActualCall AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.ActualCall, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.CallAchievementRate IS NOT NULL AND (COALESCE(TRY_CAST(s.CallAchievementRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.CallAchievementRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'CallAchievementRate (vd "' + MAX(CASE WHEN s.CallAchievementRate IS NOT NULL AND (COALESCE(TRY_CAST(s.CallAchievementRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.CallAchievementRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.CallAchievementRate, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.AvgCallPerDay IS NOT NULL AND (COALESCE(TRY_CAST(s.AvgCallPerDay AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgCallPerDay AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'AvgCallPerDay (vd "' + MAX(CASE WHEN s.AvgCallPerDay IS NOT NULL AND (COALESCE(TRY_CAST(s.AvgCallPerDay AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgCallPerDay AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.AvgCallPerDay, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.LowCallDays IS NOT NULL AND (CASE WHEN TRY_CAST(s.LowCallDays AS FLOAT) = FLOOR(TRY_CAST(s.LowCallDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.LowCallDays AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'LowCallDays (vd "' + MAX(CASE WHEN s.LowCallDays IS NOT NULL AND (CASE WHEN TRY_CAST(s.LowCallDays AS FLOAT) = FLOOR(TRY_CAST(s.LowCallDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.LowCallDays AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.LowCallDays, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.LowCallDaysRate IS NOT NULL AND (COALESCE(TRY_CAST(s.LowCallDaysRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.LowCallDaysRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'LowCallDaysRate (vd "' + MAX(CASE WHEN s.LowCallDaysRate IS NOT NULL AND (COALESCE(TRY_CAST(s.LowCallDaysRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.LowCallDaysRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.LowCallDaysRate, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TotalMarketHours IS NOT NULL AND (COALESCE(TRY_CAST(s.TotalMarketHours AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.TotalMarketHours AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TotalMarketHours (vd "' + MAX(CASE WHEN s.TotalMarketHours IS NOT NULL AND (COALESCE(TRY_CAST(s.TotalMarketHours AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.TotalMarketHours AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.TotalMarketHours, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.CallDays IS NOT NULL AND (CASE WHEN TRY_CAST(s.CallDays AS FLOAT) = FLOOR(TRY_CAST(s.CallDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.CallDays AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'CallDays (vd "' + MAX(CASE WHEN s.CallDays IS NOT NULL AND (CASE WHEN TRY_CAST(s.CallDays AS FLOAT) = FLOOR(TRY_CAST(s.CallDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.CallDays AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.CallDays, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.AvgHoursPerDay IS NOT NULL AND (COALESCE(TRY_CAST(s.AvgHoursPerDay AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgHoursPerDay AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'AvgHoursPerDay (vd "' + MAX(CASE WHEN s.AvgHoursPerDay IS NOT NULL AND (COALESCE(TRY_CAST(s.AvgHoursPerDay AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgHoursPerDay AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.AvgHoursPerDay, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.LowHourDays IS NOT NULL AND (CASE WHEN TRY_CAST(s.LowHourDays AS FLOAT) = FLOOR(TRY_CAST(s.LowHourDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.LowHourDays AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'LowHourDays (vd "' + MAX(CASE WHEN s.LowHourDays IS NOT NULL AND (CASE WHEN TRY_CAST(s.LowHourDays AS FLOAT) = FLOOR(TRY_CAST(s.LowHourDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.LowHourDays AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.LowHourDays, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.LowHourDaysRate IS NOT NULL AND (COALESCE(TRY_CAST(s.LowHourDaysRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.LowHourDaysRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'LowHourDaysRate (vd "' + MAX(CASE WHEN s.LowHourDaysRate IS NOT NULL AND (COALESCE(TRY_CAST(s.LowHourDaysRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.LowHourDaysRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.LowHourDaysRate, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TotalInstoreHours IS NOT NULL AND (COALESCE(TRY_CAST(s.TotalInstoreHours AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.TotalInstoreHours AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TotalInstoreHours (vd "' + MAX(CASE WHEN s.TotalInstoreHours IS NOT NULL AND (COALESCE(TRY_CAST(s.TotalInstoreHours AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.TotalInstoreHours AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.TotalInstoreHours, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ShortCallCount IS NOT NULL AND (CASE WHEN TRY_CAST(s.ShortCallCount AS FLOAT) = FLOOR(TRY_CAST(s.ShortCallCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ShortCallCount AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ShortCallCount (vd "' + MAX(CASE WHEN s.ShortCallCount IS NOT NULL AND (CASE WHEN TRY_CAST(s.ShortCallCount AS FLOAT) = FLOOR(TRY_CAST(s.ShortCallCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ShortCallCount AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.ShortCallCount, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ShortCallRate IS NOT NULL AND (COALESCE(TRY_CAST(s.ShortCallRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.ShortCallRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ShortCallRate (vd "' + MAX(CASE WHEN s.ShortCallRate IS NOT NULL AND (COALESCE(TRY_CAST(s.ShortCallRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.ShortCallRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.ShortCallRate, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.AvgInstoreMinutesPerCall IS NOT NULL AND (COALESCE(TRY_CAST(s.AvgInstoreMinutesPerCall AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgInstoreMinutesPerCall AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'AvgInstoreMinutesPerCall (vd "' + MAX(CASE WHEN s.AvgInstoreMinutesPerCall IS NOT NULL AND (COALESCE(TRY_CAST(s.AvgInstoreMinutesPerCall AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgInstoreMinutesPerCall AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.AvgInstoreMinutesPerCall, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TravelHours IS NOT NULL AND (COALESCE(TRY_CAST(s.TravelHours AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.TravelHours AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TravelHours (vd "' + MAX(CASE WHEN s.TravelHours IS NOT NULL AND (COALESCE(TRY_CAST(s.TravelHours AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.TravelHours AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.TravelHours, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.AvgMinutesPerCall IS NOT NULL AND (COALESCE(TRY_CAST(s.AvgMinutesPerCall AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgMinutesPerCall AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'AvgMinutesPerCall (vd "' + MAX(CASE WHEN s.AvgMinutesPerCall IS NOT NULL AND (COALESCE(TRY_CAST(s.AvgMinutesPerCall AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgMinutesPerCall AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.AvgMinutesPerCall, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.VisitedRate IS NOT NULL AND (COALESCE(TRY_CAST(s.VisitedRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.VisitedRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'VisitedRate (vd "' + MAX(CASE WHEN s.VisitedRate IS NOT NULL AND (COALESCE(TRY_CAST(s.VisitedRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.VisitedRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.VisitedRate, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ManagedCount IS NOT NULL AND (CASE WHEN TRY_CAST(s.ManagedCount AS FLOAT) = FLOOR(TRY_CAST(s.ManagedCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ManagedCount AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ManagedCount (vd "' + MAX(CASE WHEN s.ManagedCount IS NOT NULL AND (CASE WHEN TRY_CAST(s.ManagedCount AS FLOAT) = FLOOR(TRY_CAST(s.ManagedCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ManagedCount AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.ManagedCount, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.VisitedCount IS NOT NULL AND (CASE WHEN TRY_CAST(s.VisitedCount AS FLOAT) = FLOOR(TRY_CAST(s.VisitedCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.VisitedCount AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'VisitedCount (vd "' + MAX(CASE WHEN s.VisitedCount IS NOT NULL AND (CASE WHEN TRY_CAST(s.VisitedCount AS FLOAT) = FLOOR(TRY_CAST(s.VisitedCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.VisitedCount AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.VisitedCount, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.Criteria1Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria1Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria1Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria1Passed AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'Criteria1Passed (vd "' + MAX(CASE WHEN s.Criteria1Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria1Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria1Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria1Passed AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.Criteria1Passed, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.Criteria2Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria2Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria2Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria2Passed AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'Criteria2Passed (vd "' + MAX(CASE WHEN s.Criteria2Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria2Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria2Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria2Passed AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.Criteria2Passed, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.Criteria3Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria3Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria3Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria3Passed AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'Criteria3Passed (vd "' + MAX(CASE WHEN s.Criteria3Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria3Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria3Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria3Passed AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.Criteria3Passed, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.Criteria4Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria4Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria4Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria4Passed AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'Criteria4Passed (vd "' + MAX(CASE WHEN s.Criteria4Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria4Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria4Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria4Passed AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.Criteria4Passed, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.Criteria5Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria5Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria5Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria5Passed AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'Criteria5Passed (vd "' + MAX(CASE WHEN s.Criteria5Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria5Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria5Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria5Passed AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.Criteria5Passed, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.Criteria6Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria6Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria6Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria6Passed AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'Criteria6Passed (vd "' + MAX(CASE WHEN s.Criteria6Passed IS NOT NULL AND (CASE WHEN TRY_CAST(s.Criteria6Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria6Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria6Passed AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.Criteria6Passed, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.MonthlyResultRate IS NOT NULL AND (COALESCE(TRY_CAST(s.MonthlyResultRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.MonthlyResultRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'MonthlyResultRate (vd "' + MAX(CASE WHEN s.MonthlyResultRate IS NOT NULL AND (COALESCE(TRY_CAST(s.MonthlyResultRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.MonthlyResultRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.MonthlyResultRate, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TotalCriteria IS NOT NULL AND (CASE WHEN TRY_CAST(s.TotalCriteria AS FLOAT) = FLOOR(TRY_CAST(s.TotalCriteria AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TotalCriteria AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TotalCriteria (vd "' + MAX(CASE WHEN s.TotalCriteria IS NOT NULL AND (CASE WHEN TRY_CAST(s.TotalCriteria AS FLOAT) = FLOOR(TRY_CAST(s.TotalCriteria AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TotalCriteria AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.TotalCriteria, 50) END) + N'"); ' ELSE N'' END)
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
        SELECT y.ReportYear, y.ReportMonth, y.SalesAreaName, y.PASCode, y.PASName, y.PALCode, y.PALName, y.Status, y.RequiredVisitRate, y.TargetCall, y.ActualCall, y.CallAchievementRate, y.AvgCallPerDay, y.LowCallDays, y.LowCallDaysRate, y.TotalMarketHours, y.CallDays, y.AvgHoursPerDay, y.LowHourDays, y.LowHourDaysRate, y.TotalInstoreHours, y.ShortCallCount, y.ShortCallRate, y.AvgInstoreMinutesPerCall, y.TravelHours, y.AvgMinutesPerCall, y.VisitedRate, y.ManagedCount, y.VisitedCount, y.Criteria1Passed, y.Criteria2Passed, y.Criteria3Passed, y.Criteria4Passed, y.Criteria5Passed, y.Criteria6Passed, y.MonthlyResultRate, y.TotalCriteria
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.ReportYear, x.ReportMonth, x.PALCode ORDER BY x.SalesAreaName, x.PASCode, x.PASName, x.PALName, x.Status, x.RequiredVisitRate, x.TargetCall, x.ActualCall, x.CallAchievementRate, x.AvgCallPerDay, x.LowCallDays, x.LowCallDaysRate, x.TotalMarketHours, x.CallDays, x.AvgHoursPerDay, x.LowHourDays, x.LowHourDaysRate, x.TotalInstoreHours, x.ShortCallCount, x.ShortCallRate, x.AvgInstoreMinutesPerCall, x.TravelHours, x.AvgMinutesPerCall, x.VisitedRate, x.ManagedCount, x.VisitedCount, x.Criteria1Passed, x.Criteria2Passed, x.Criteria3Passed, x.Criteria4Passed, x.Criteria5Passed, x.Criteria6Passed, x.MonthlyResultRate, x.TotalCriteria) AS RN
              FROM (SELECT
               CASE WHEN TRY_CAST(s.ReportYear AS FLOAT) = FLOOR(TRY_CAST(s.ReportYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportYear AS FLOAT) AS INT) END AS ReportYear,
               CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END AS ReportMonth,
               s.SalesAreaName AS SalesAreaName,
               s.PASCode AS PASCode,
               s.PASName AS PASName,
               s.PALCode AS PALCode,
               s.PALName AS PALName,
               s.Status AS Status,
               COALESCE(TRY_CAST(s.RequiredVisitRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.RequiredVisitRate AS FLOAT) AS DECIMAL(18, 6))) AS RequiredVisitRate,
               CASE WHEN TRY_CAST(s.TargetCall AS FLOAT) = FLOOR(TRY_CAST(s.TargetCall AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetCall AS FLOAT) AS INT) END AS TargetCall,
               CASE WHEN TRY_CAST(s.ActualCall AS FLOAT) = FLOOR(TRY_CAST(s.ActualCall AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ActualCall AS FLOAT) AS INT) END AS ActualCall,
               COALESCE(TRY_CAST(s.CallAchievementRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.CallAchievementRate AS FLOAT) AS DECIMAL(18, 6))) AS CallAchievementRate,
               COALESCE(TRY_CAST(s.AvgCallPerDay AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgCallPerDay AS FLOAT) AS DECIMAL(18, 6))) AS AvgCallPerDay,
               CASE WHEN TRY_CAST(s.LowCallDays AS FLOAT) = FLOOR(TRY_CAST(s.LowCallDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.LowCallDays AS FLOAT) AS INT) END AS LowCallDays,
               COALESCE(TRY_CAST(s.LowCallDaysRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.LowCallDaysRate AS FLOAT) AS DECIMAL(18, 6))) AS LowCallDaysRate,
               COALESCE(TRY_CAST(s.TotalMarketHours AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.TotalMarketHours AS FLOAT) AS DECIMAL(18, 6))) AS TotalMarketHours,
               CASE WHEN TRY_CAST(s.CallDays AS FLOAT) = FLOOR(TRY_CAST(s.CallDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.CallDays AS FLOAT) AS INT) END AS CallDays,
               COALESCE(TRY_CAST(s.AvgHoursPerDay AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgHoursPerDay AS FLOAT) AS DECIMAL(18, 6))) AS AvgHoursPerDay,
               CASE WHEN TRY_CAST(s.LowHourDays AS FLOAT) = FLOOR(TRY_CAST(s.LowHourDays AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.LowHourDays AS FLOAT) AS INT) END AS LowHourDays,
               COALESCE(TRY_CAST(s.LowHourDaysRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.LowHourDaysRate AS FLOAT) AS DECIMAL(18, 6))) AS LowHourDaysRate,
               COALESCE(TRY_CAST(s.TotalInstoreHours AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.TotalInstoreHours AS FLOAT) AS DECIMAL(18, 6))) AS TotalInstoreHours,
               CASE WHEN TRY_CAST(s.ShortCallCount AS FLOAT) = FLOOR(TRY_CAST(s.ShortCallCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ShortCallCount AS FLOAT) AS INT) END AS ShortCallCount,
               COALESCE(TRY_CAST(s.ShortCallRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.ShortCallRate AS FLOAT) AS DECIMAL(18, 6))) AS ShortCallRate,
               COALESCE(TRY_CAST(s.AvgInstoreMinutesPerCall AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgInstoreMinutesPerCall AS FLOAT) AS DECIMAL(18, 6))) AS AvgInstoreMinutesPerCall,
               COALESCE(TRY_CAST(s.TravelHours AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.TravelHours AS FLOAT) AS DECIMAL(18, 6))) AS TravelHours,
               COALESCE(TRY_CAST(s.AvgMinutesPerCall AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgMinutesPerCall AS FLOAT) AS DECIMAL(18, 6))) AS AvgMinutesPerCall,
               COALESCE(TRY_CAST(s.VisitedRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.VisitedRate AS FLOAT) AS DECIMAL(18, 6))) AS VisitedRate,
               CASE WHEN TRY_CAST(s.ManagedCount AS FLOAT) = FLOOR(TRY_CAST(s.ManagedCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ManagedCount AS FLOAT) AS INT) END AS ManagedCount,
               CASE WHEN TRY_CAST(s.VisitedCount AS FLOAT) = FLOOR(TRY_CAST(s.VisitedCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.VisitedCount AS FLOAT) AS INT) END AS VisitedCount,
               CASE WHEN TRY_CAST(s.Criteria1Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria1Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria1Passed AS FLOAT) AS INT) END AS Criteria1Passed,
               CASE WHEN TRY_CAST(s.Criteria2Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria2Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria2Passed AS FLOAT) AS INT) END AS Criteria2Passed,
               CASE WHEN TRY_CAST(s.Criteria3Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria3Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria3Passed AS FLOAT) AS INT) END AS Criteria3Passed,
               CASE WHEN TRY_CAST(s.Criteria4Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria4Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria4Passed AS FLOAT) AS INT) END AS Criteria4Passed,
               CASE WHEN TRY_CAST(s.Criteria5Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria5Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria5Passed AS FLOAT) AS INT) END AS Criteria5Passed,
               CASE WHEN TRY_CAST(s.Criteria6Passed AS FLOAT) = FLOOR(TRY_CAST(s.Criteria6Passed AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.Criteria6Passed AS FLOAT) AS INT) END AS Criteria6Passed,
               COALESCE(TRY_CAST(s.MonthlyResultRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.MonthlyResultRate AS FLOAT) AS DECIMAL(18, 6))) AS MonthlyResultRate,
               CASE WHEN TRY_CAST(s.TotalCriteria AS FLOAT) = FLOOR(TRY_CAST(s.TotalCriteria AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TotalCriteria AS FLOAT) AS INT) END AS TotalCriteria
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_TRACKING_CALL_PAL_F AS t WHERE t.ReportYear = s.ReportYear AND t.ReportMonth = s.ReportMonth AND t.PALCode = s.PALCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_TRACKING_CALL_PAL', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_TRACKING_CALL_PAL_F
        SET    SalesAreaName = s.SalesAreaName,
               PASCode = s.PASCode,
               PASName = s.PASName,
               PALName = s.PALName,
               Status = s.Status,
               RequiredVisitRate = s.RequiredVisitRate,
               TargetCall = s.TargetCall,
               ActualCall = s.ActualCall,
               CallAchievementRate = s.CallAchievementRate,
               AvgCallPerDay = s.AvgCallPerDay,
               LowCallDays = s.LowCallDays,
               LowCallDaysRate = s.LowCallDaysRate,
               TotalMarketHours = s.TotalMarketHours,
               CallDays = s.CallDays,
               AvgHoursPerDay = s.AvgHoursPerDay,
               LowHourDays = s.LowHourDays,
               LowHourDaysRate = s.LowHourDaysRate,
               TotalInstoreHours = s.TotalInstoreHours,
               ShortCallCount = s.ShortCallCount,
               ShortCallRate = s.ShortCallRate,
               AvgInstoreMinutesPerCall = s.AvgInstoreMinutesPerCall,
               TravelHours = s.TravelHours,
               AvgMinutesPerCall = s.AvgMinutesPerCall,
               VisitedRate = s.VisitedRate,
               ManagedCount = s.ManagedCount,
               VisitedCount = s.VisitedCount,
               Criteria1Passed = s.Criteria1Passed,
               Criteria2Passed = s.Criteria2Passed,
               Criteria3Passed = s.Criteria3Passed,
               Criteria4Passed = s.Criteria4Passed,
               Criteria5Passed = s.Criteria5Passed,
               Criteria6Passed = s.Criteria6Passed,
               MonthlyResultRate = s.MonthlyResultRate,
               TotalCriteria = s.TotalCriteria,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_TRACKING_CALL_PAL_F.ReportYear = s.ReportYear AND DWH.PA_EXC_TRACKING_CALL_PAL_F.ReportMonth = s.ReportMonth AND DWH.PA_EXC_TRACKING_CALL_PAL_F.PALCode = s.PALCode
          AND (   DWH.PA_EXC_TRACKING_CALL_PAL_F.IsDeleted = 1
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.SalesAreaName <> s.SalesAreaName OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.SalesAreaName IS NULL AND s.SalesAreaName IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.SalesAreaName IS NOT NULL AND s.SalesAreaName IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.PASCode <> s.PASCode OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.PASCode IS NULL AND s.PASCode IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.PASCode IS NOT NULL AND s.PASCode IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.PASName <> s.PASName OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.PASName IS NULL AND s.PASName IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.PASName IS NOT NULL AND s.PASName IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.PALName <> s.PALName OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.PALName IS NULL AND s.PALName IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.PALName IS NOT NULL AND s.PALName IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.Status <> s.Status OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Status IS NULL AND s.Status IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Status IS NOT NULL AND s.Status IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.RequiredVisitRate <> s.RequiredVisitRate OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.RequiredVisitRate IS NULL AND s.RequiredVisitRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.RequiredVisitRate IS NOT NULL AND s.RequiredVisitRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.TargetCall <> s.TargetCall OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.TargetCall IS NULL AND s.TargetCall IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.TargetCall IS NOT NULL AND s.TargetCall IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.ActualCall <> s.ActualCall OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.ActualCall IS NULL AND s.ActualCall IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.ActualCall IS NOT NULL AND s.ActualCall IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.CallAchievementRate <> s.CallAchievementRate OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.CallAchievementRate IS NULL AND s.CallAchievementRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.CallAchievementRate IS NOT NULL AND s.CallAchievementRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgCallPerDay <> s.AvgCallPerDay OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgCallPerDay IS NULL AND s.AvgCallPerDay IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgCallPerDay IS NOT NULL AND s.AvgCallPerDay IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.LowCallDays <> s.LowCallDays OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.LowCallDays IS NULL AND s.LowCallDays IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.LowCallDays IS NOT NULL AND s.LowCallDays IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.LowCallDaysRate <> s.LowCallDaysRate OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.LowCallDaysRate IS NULL AND s.LowCallDaysRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.LowCallDaysRate IS NOT NULL AND s.LowCallDaysRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.TotalMarketHours <> s.TotalMarketHours OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.TotalMarketHours IS NULL AND s.TotalMarketHours IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.TotalMarketHours IS NOT NULL AND s.TotalMarketHours IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.CallDays <> s.CallDays OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.CallDays IS NULL AND s.CallDays IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.CallDays IS NOT NULL AND s.CallDays IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgHoursPerDay <> s.AvgHoursPerDay OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgHoursPerDay IS NULL AND s.AvgHoursPerDay IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgHoursPerDay IS NOT NULL AND s.AvgHoursPerDay IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.LowHourDays <> s.LowHourDays OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.LowHourDays IS NULL AND s.LowHourDays IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.LowHourDays IS NOT NULL AND s.LowHourDays IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.LowHourDaysRate <> s.LowHourDaysRate OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.LowHourDaysRate IS NULL AND s.LowHourDaysRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.LowHourDaysRate IS NOT NULL AND s.LowHourDaysRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.TotalInstoreHours <> s.TotalInstoreHours OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.TotalInstoreHours IS NULL AND s.TotalInstoreHours IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.TotalInstoreHours IS NOT NULL AND s.TotalInstoreHours IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.ShortCallCount <> s.ShortCallCount OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.ShortCallCount IS NULL AND s.ShortCallCount IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.ShortCallCount IS NOT NULL AND s.ShortCallCount IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.ShortCallRate <> s.ShortCallRate OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.ShortCallRate IS NULL AND s.ShortCallRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.ShortCallRate IS NOT NULL AND s.ShortCallRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgInstoreMinutesPerCall <> s.AvgInstoreMinutesPerCall OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgInstoreMinutesPerCall IS NULL AND s.AvgInstoreMinutesPerCall IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgInstoreMinutesPerCall IS NOT NULL AND s.AvgInstoreMinutesPerCall IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.TravelHours <> s.TravelHours OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.TravelHours IS NULL AND s.TravelHours IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.TravelHours IS NOT NULL AND s.TravelHours IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgMinutesPerCall <> s.AvgMinutesPerCall OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgMinutesPerCall IS NULL AND s.AvgMinutesPerCall IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.AvgMinutesPerCall IS NOT NULL AND s.AvgMinutesPerCall IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.VisitedRate <> s.VisitedRate OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.VisitedRate IS NULL AND s.VisitedRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.VisitedRate IS NOT NULL AND s.VisitedRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.ManagedCount <> s.ManagedCount OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.ManagedCount IS NULL AND s.ManagedCount IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.ManagedCount IS NOT NULL AND s.ManagedCount IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.VisitedCount <> s.VisitedCount OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.VisitedCount IS NULL AND s.VisitedCount IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.VisitedCount IS NOT NULL AND s.VisitedCount IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria1Passed <> s.Criteria1Passed OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria1Passed IS NULL AND s.Criteria1Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria1Passed IS NOT NULL AND s.Criteria1Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria2Passed <> s.Criteria2Passed OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria2Passed IS NULL AND s.Criteria2Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria2Passed IS NOT NULL AND s.Criteria2Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria3Passed <> s.Criteria3Passed OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria3Passed IS NULL AND s.Criteria3Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria3Passed IS NOT NULL AND s.Criteria3Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria4Passed <> s.Criteria4Passed OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria4Passed IS NULL AND s.Criteria4Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria4Passed IS NOT NULL AND s.Criteria4Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria5Passed <> s.Criteria5Passed OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria5Passed IS NULL AND s.Criteria5Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria5Passed IS NOT NULL AND s.Criteria5Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria6Passed <> s.Criteria6Passed OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria6Passed IS NULL AND s.Criteria6Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.Criteria6Passed IS NOT NULL AND s.Criteria6Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.MonthlyResultRate <> s.MonthlyResultRate OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.MonthlyResultRate IS NULL AND s.MonthlyResultRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.MonthlyResultRate IS NOT NULL AND s.MonthlyResultRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAL_F.TotalCriteria <> s.TotalCriteria OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.TotalCriteria IS NULL AND s.TotalCriteria IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAL_F.TotalCriteria IS NOT NULL AND s.TotalCriteria IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_TRACKING_CALL_PAL_F
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.ReportYear = DWH.PA_EXC_TRACKING_CALL_PAL_F.ReportYear AND s.ReportMonth = DWH.PA_EXC_TRACKING_CALL_PAL_F.ReportMonth AND s.PALCode = DWH.PA_EXC_TRACKING_CALL_PAL_F.PALCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_TRACKING_CALL_PAL_F
              (ReportYear, ReportMonth, SalesAreaName, PASCode, PASName, PALCode, PALName, Status, RequiredVisitRate, TargetCall, ActualCall, CallAchievementRate, AvgCallPerDay, LowCallDays, LowCallDaysRate, TotalMarketHours, CallDays, AvgHoursPerDay, LowHourDays, LowHourDaysRate, TotalInstoreHours, ShortCallCount, ShortCallRate, AvgInstoreMinutesPerCall, TravelHours, AvgMinutesPerCall, VisitedRate, ManagedCount, VisitedCount, Criteria1Passed, Criteria2Passed, Criteria3Passed, Criteria4Passed, Criteria5Passed, Criteria6Passed, MonthlyResultRate, TotalCriteria, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.ReportYear, s.ReportMonth, s.SalesAreaName, s.PASCode, s.PASName, s.PALCode, s.PALName, s.Status, s.RequiredVisitRate, s.TargetCall, s.ActualCall, s.CallAchievementRate, s.AvgCallPerDay, s.LowCallDays, s.LowCallDaysRate, s.TotalMarketHours, s.CallDays, s.AvgHoursPerDay, s.LowHourDays, s.LowHourDaysRate, s.TotalInstoreHours, s.ShortCallCount, s.ShortCallRate, s.AvgInstoreMinutesPerCall, s.TravelHours, s.AvgMinutesPerCall, s.VisitedRate, s.ManagedCount, s.VisitedCount, s.Criteria1Passed, s.Criteria2Passed, s.Criteria3Passed, s.Criteria4Passed, s.Criteria5Passed, s.Criteria6Passed, s.MonthlyResultRate, s.TotalCriteria, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_TRACKING_CALL_PAL_F AS t WHERE t.ReportYear = s.ReportYear AND t.ReportMonth = s.ReportMonth AND t.PALCode = s.PALCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_TRACKING_CALL_PAL_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_TRACKING_CALL_PAL - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_TRACKING_CALL_PAL', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
