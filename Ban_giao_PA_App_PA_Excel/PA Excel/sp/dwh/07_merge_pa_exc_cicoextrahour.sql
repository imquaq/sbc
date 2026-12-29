/* =====================================================================
   Đồng bộ STG.PA_EXC_CICO_EXTRA_HOUR_FS -> DWH.PA_EXC_CICO_EXTRA_HOUR_F
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\Chỉ tiêu - Giải trình - Thêm giờ CICO.xlsx", sheet "Cộng thêm giờ CICO"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : PACode, OutletCode, WorkingDay, CheckinTime
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_CICO_EXTRA_HOUR', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_CICO_EXTRA_HOUR;
GO
CREATE PROC ADF.MERGE_PA_EXC_CICO_EXTRA_HOUR @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_CICO_EXTRA_HOUR_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.PACode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 6) = N'PACode' AND s.PACode IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.OutletCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 6) = N'Outlet' AND s.OutletCode IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.WorkingDay, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 10) = N'WorkingDay' AND s.WorkingDay IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.CheckinTime, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 11) = N'CheckinTime' AND s.CheckinTime IS NOT NULL);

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
               CASE WHEN s.BranchCode LIKE N'#N/A%' OR s.BranchCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.BranchCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS BranchCode,
               CASE WHEN s.BranchName LIKE N'#N/A%' OR s.BranchName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.BranchName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS BranchName,
               CASE WHEN s.SalesRegion LIKE N'#N/A%' OR s.SalesRegion IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SalesRegion, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SalesRegion,
               CASE WHEN s.SalesArea LIKE N'#N/A%' OR s.SalesArea IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SalesArea, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SalesArea,
               CASE WHEN s.ProvinceName LIKE N'#N/A%' OR s.ProvinceName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ProvinceName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ProvinceName,
               CASE WHEN s.WardName LIKE N'#N/A%' OR s.WardName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.WardName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS WardName,
               CASE WHEN s.OutletCode LIKE N'#N/A%' OR s.OutletCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.OutletCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS OutletCode,
               CASE WHEN s.OutletName LIKE N'#N/A%' OR s.OutletName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.OutletName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS OutletName,
               CASE WHEN s.PACode LIKE N'#N/A%' OR s.PACode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PACode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PACode,
               CASE WHEN s.PAName LIKE N'#N/A%' OR s.PAName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PAName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PAName,
               CASE WHEN s.PAType LIKE N'#N/A%' OR s.PAType IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PAType, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PAType,
               CASE WHEN s.PALCode LIKE N'#N/A%' OR s.PALCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALCode,
               CASE WHEN s.PALName LIKE N'#N/A%' OR s.PALName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALName,
               CASE WHEN s.PASCode LIKE N'#N/A%' OR s.PASCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASCode,
               CASE WHEN s.PASName LIKE N'#N/A%' OR s.PASName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASName,
               CASE WHEN s.WorkingDay LIKE N'#N/A%' OR s.WorkingDay IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.WorkingDay, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS WorkingDay,
               CASE WHEN s.WorkingShiftCode LIKE N'#N/A%' OR s.WorkingShiftCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.WorkingShiftCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS WorkingShiftCode,
               CASE WHEN s.StartTime LIKE N'#N/A%' OR s.StartTime IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.StartTime, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS StartTime,
               CASE WHEN s.EndTime LIKE N'#N/A%' OR s.EndTime IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.EndTime, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS EndTime,
               CASE WHEN s.PAAbsent LIKE N'#N/A%' OR s.PAAbsent IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PAAbsent, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PAAbsent,
               CASE WHEN s.OutletOperation LIKE N'#N/A%' OR s.OutletOperation IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.OutletOperation, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS OutletOperation,
               CASE WHEN s.CheckinTime LIKE N'#N/A%' OR s.CheckinTime IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CheckinTime, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CheckinTime,
               CASE WHEN s.CheckoutTime LIKE N'#N/A%' OR s.CheckoutTime IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CheckoutTime, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CheckoutTime,
               CASE WHEN s.TotalWorkingHour LIKE N'#N/A%' OR s.TotalWorkingHour IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TotalWorkingHour, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TotalWorkingHour,
               CASE WHEN s.CheckinLatitude LIKE N'#N/A%' OR s.CheckinLatitude IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CheckinLatitude, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CheckinLatitude,
               CASE WHEN s.CheckinLongitude LIKE N'#N/A%' OR s.CheckinLongitude IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CheckinLongitude, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CheckinLongitude,
               CASE WHEN s.CheckoutLatitude LIKE N'#N/A%' OR s.CheckoutLatitude IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CheckoutLatitude, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CheckoutLatitude,
               CASE WHEN s.CheckoutLongitude LIKE N'#N/A%' OR s.CheckoutLongitude IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CheckoutLongitude, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CheckoutLongitude,
               CASE WHEN s.CheckinNote LIKE N'#N/A%' OR s.CheckinNote IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CheckinNote, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CheckinNote,
               CASE WHEN s.CheckoutNote LIKE N'#N/A%' OR s.CheckoutNote IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CheckoutNote, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CheckoutNote,
               CASE WHEN s.IsEvent LIKE N'#N/A%' OR s.IsEvent IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.IsEvent, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS IsEvent,
               CASE WHEN s.EventCode LIKE N'#N/A%' OR s.EventCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.EventCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS EventCode,
               CASE WHEN s.EventType LIKE N'#N/A%' OR s.EventType IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.EventType, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS EventType,
               CASE WHEN s.CombinedNote LIKE N'#N/A%' OR s.CombinedNote IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CombinedNote, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CombinedNote,
               CASE WHEN s.ExtraHour LIKE N'#N/A%' OR s.ExtraHour IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ExtraHour, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ExtraHour
        FROM   STG.PA_EXC_CICO_EXTRA_HOUR_FS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.BranchCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.BranchName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SalesRegion)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SalesArea)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ProvinceName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.WardName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.OutletCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.OutletName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PACode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PAName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PAType)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.WorkingDay)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.WorkingShiftCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.StartTime)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.EndTime)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PAAbsent)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.OutletOperation)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CheckinTime)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CheckoutTime)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TotalWorkingHour)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CheckinLatitude)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CheckinLongitude)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CheckoutLatitude)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CheckoutLongitude)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CheckinNote)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CheckoutNote)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.IsEvent)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.EventCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.EventType)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CombinedNote)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ExtraHour)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE PACode IS NULL OR OutletCode IS NULL OR WorkingDay IS NULL OR CheckinTime IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (PACode, OutletCode, WorkingDay, CheckinTime).', 1;
        END

        SET @Step = N'Kiểm tra kiểu dữ liệu';

        SET @Bad = (SELECT CONCAT(N'',
                               CASE WHEN MAX(CASE WHEN s.WorkingDay IS NOT NULL AND (CASE WHEN s.WorkingDay LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.WorkingDay LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.WorkingDay, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.WorkingDay LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.WorkingDay, 10), 23) WHEN s.WorkingDay LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.WorkingDay, CHARINDEX(N' ', s.WorkingDay + N' ') - 1), 101) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'WorkingDay (vd "' + MAX(CASE WHEN s.WorkingDay IS NOT NULL AND (CASE WHEN s.WorkingDay LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.WorkingDay LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.WorkingDay, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.WorkingDay LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.WorkingDay, 10), 23) WHEN s.WorkingDay LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.WorkingDay, CHARINDEX(N' ', s.WorkingDay + N' ') - 1), 101) END) IS NULL THEN LEFT(s.WorkingDay, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.StartTime IS NOT NULL AND (CASE WHEN s.StartTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.StartTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.StartTime AS TIME(0)) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'StartTime (vd "' + MAX(CASE WHEN s.StartTime IS NOT NULL AND (CASE WHEN s.StartTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.StartTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.StartTime AS TIME(0)) END) IS NULL THEN LEFT(s.StartTime, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.EndTime IS NOT NULL AND (CASE WHEN s.EndTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.EndTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.EndTime AS TIME(0)) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'EndTime (vd "' + MAX(CASE WHEN s.EndTime IS NOT NULL AND (CASE WHEN s.EndTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.EndTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.EndTime AS TIME(0)) END) IS NULL THEN LEFT(s.EndTime, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.CheckinTime IS NOT NULL AND (CASE WHEN s.CheckinTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.CheckinTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.CheckinTime AS TIME(0)) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'CheckinTime (vd "' + MAX(CASE WHEN s.CheckinTime IS NOT NULL AND (CASE WHEN s.CheckinTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.CheckinTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.CheckinTime AS TIME(0)) END) IS NULL THEN LEFT(s.CheckinTime, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.CheckoutTime IS NOT NULL AND (CASE WHEN s.CheckoutTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.CheckoutTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.CheckoutTime AS TIME(0)) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'CheckoutTime (vd "' + MAX(CASE WHEN s.CheckoutTime IS NOT NULL AND (CASE WHEN s.CheckoutTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.CheckoutTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.CheckoutTime AS TIME(0)) END) IS NULL THEN LEFT(s.CheckoutTime, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TotalWorkingHour IS NOT NULL AND (COALESCE(TRY_CAST(s.TotalWorkingHour AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.TotalWorkingHour AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TotalWorkingHour (vd "' + MAX(CASE WHEN s.TotalWorkingHour IS NOT NULL AND (COALESCE(TRY_CAST(s.TotalWorkingHour AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.TotalWorkingHour AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN LEFT(s.TotalWorkingHour, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.CheckinLatitude IS NOT NULL AND (COALESCE(TRY_CAST(s.CheckinLatitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckinLatitude AS FLOAT) AS DECIMAL(11, 7)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'CheckinLatitude (vd "' + MAX(CASE WHEN s.CheckinLatitude IS NOT NULL AND (COALESCE(TRY_CAST(s.CheckinLatitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckinLatitude AS FLOAT) AS DECIMAL(11, 7)))) IS NULL THEN LEFT(s.CheckinLatitude, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.CheckinLongitude IS NOT NULL AND (COALESCE(TRY_CAST(s.CheckinLongitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckinLongitude AS FLOAT) AS DECIMAL(11, 7)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'CheckinLongitude (vd "' + MAX(CASE WHEN s.CheckinLongitude IS NOT NULL AND (COALESCE(TRY_CAST(s.CheckinLongitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckinLongitude AS FLOAT) AS DECIMAL(11, 7)))) IS NULL THEN LEFT(s.CheckinLongitude, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.CheckoutLatitude IS NOT NULL AND (COALESCE(TRY_CAST(s.CheckoutLatitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckoutLatitude AS FLOAT) AS DECIMAL(11, 7)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'CheckoutLatitude (vd "' + MAX(CASE WHEN s.CheckoutLatitude IS NOT NULL AND (COALESCE(TRY_CAST(s.CheckoutLatitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckoutLatitude AS FLOAT) AS DECIMAL(11, 7)))) IS NULL THEN LEFT(s.CheckoutLatitude, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.CheckoutLongitude IS NOT NULL AND (COALESCE(TRY_CAST(s.CheckoutLongitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckoutLongitude AS FLOAT) AS DECIMAL(11, 7)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'CheckoutLongitude (vd "' + MAX(CASE WHEN s.CheckoutLongitude IS NOT NULL AND (COALESCE(TRY_CAST(s.CheckoutLongitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckoutLongitude AS FLOAT) AS DECIMAL(11, 7)))) IS NULL THEN LEFT(s.CheckoutLongitude, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ExtraHour IS NOT NULL AND (COALESCE(TRY_CAST(s.ExtraHour AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.ExtraHour AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ExtraHour (vd "' + MAX(CASE WHEN s.ExtraHour IS NOT NULL AND (COALESCE(TRY_CAST(s.ExtraHour AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.ExtraHour AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN LEFT(s.ExtraHour, 50) END) + N'"); ' ELSE N'' END)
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
        SELECT y.BranchCode, y.BranchName, y.SalesRegion, y.SalesArea, y.ProvinceName, y.WardName, y.OutletCode, y.OutletName, y.PACode, y.PAName, y.PAType, y.PALCode, y.PALName, y.PASCode, y.PASName, y.WorkingDay, y.WorkingShiftCode, y.StartTime, y.EndTime, y.PAAbsent, y.OutletOperation, y.CheckinTime, y.CheckoutTime, y.TotalWorkingHour, y.CheckinLatitude, y.CheckinLongitude, y.CheckoutLatitude, y.CheckoutLongitude, y.CheckinNote, y.CheckoutNote, y.IsEvent, y.EventCode, y.EventType, y.CombinedNote, y.ExtraHour
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.PACode, x.OutletCode, x.WorkingDay, x.CheckinTime ORDER BY x.BranchCode, x.BranchName, x.SalesRegion, x.SalesArea, x.ProvinceName, x.WardName, x.OutletName, x.PAName, x.PAType, x.PALCode, x.PALName, x.PASCode, x.PASName, x.WorkingShiftCode, x.StartTime, x.EndTime, x.PAAbsent, x.OutletOperation, x.CheckoutTime, x.TotalWorkingHour, x.CheckinLatitude, x.CheckinLongitude, x.CheckoutLatitude, x.CheckoutLongitude, x.CheckinNote, x.CheckoutNote, x.IsEvent, x.EventCode, x.EventType, x.CombinedNote, x.ExtraHour) AS RN
              FROM (SELECT
               s.BranchCode AS BranchCode,
               s.BranchName AS BranchName,
               s.SalesRegion AS SalesRegion,
               s.SalesArea AS SalesArea,
               s.ProvinceName AS ProvinceName,
               s.WardName AS WardName,
               s.OutletCode AS OutletCode,
               s.OutletName AS OutletName,
               s.PACode AS PACode,
               s.PAName AS PAName,
               s.PAType AS PAType,
               s.PALCode AS PALCode,
               s.PALName AS PALName,
               s.PASCode AS PASCode,
               s.PASName AS PASName,
               CASE WHEN s.WorkingDay LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.WorkingDay LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.WorkingDay, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.WorkingDay LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.WorkingDay, 10), 23) WHEN s.WorkingDay LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.WorkingDay, CHARINDEX(N' ', s.WorkingDay + N' ') - 1), 101) END AS WorkingDay,
               s.WorkingShiftCode AS WorkingShiftCode,
               CASE WHEN s.StartTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.StartTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.StartTime AS TIME(0)) END AS StartTime,
               CASE WHEN s.EndTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.EndTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.EndTime AS TIME(0)) END AS EndTime,
               s.PAAbsent AS PAAbsent,
               s.OutletOperation AS OutletOperation,
               CASE WHEN s.CheckinTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.CheckinTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.CheckinTime AS TIME(0)) END AS CheckinTime,
               CASE WHEN s.CheckoutTime LIKE N'0.%' THEN TRY_CAST(DATEADD(SECOND, TRY_CAST(ROUND(TRY_CAST(s.CheckoutTime AS FLOAT) * 86400, 0) AS INT), CAST('1900-01-01' AS DATETIME2(0))) AS TIME(0)) ELSE TRY_CAST(s.CheckoutTime AS TIME(0)) END AS CheckoutTime,
               COALESCE(TRY_CAST(s.TotalWorkingHour AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.TotalWorkingHour AS FLOAT) AS DECIMAL(18, 4))) AS TotalWorkingHour,
               COALESCE(TRY_CAST(s.CheckinLatitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckinLatitude AS FLOAT) AS DECIMAL(11, 7))) AS CheckinLatitude,
               COALESCE(TRY_CAST(s.CheckinLongitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckinLongitude AS FLOAT) AS DECIMAL(11, 7))) AS CheckinLongitude,
               COALESCE(TRY_CAST(s.CheckoutLatitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckoutLatitude AS FLOAT) AS DECIMAL(11, 7))) AS CheckoutLatitude,
               COALESCE(TRY_CAST(s.CheckoutLongitude AS DECIMAL(11, 7)), TRY_CAST(TRY_CAST(s.CheckoutLongitude AS FLOAT) AS DECIMAL(11, 7))) AS CheckoutLongitude,
               s.CheckinNote AS CheckinNote,
               s.CheckoutNote AS CheckoutNote,
               s.IsEvent AS IsEvent,
               s.EventCode AS EventCode,
               s.EventType AS EventType,
               s.CombinedNote AS CombinedNote,
               COALESCE(TRY_CAST(s.ExtraHour AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.ExtraHour AS FLOAT) AS DECIMAL(18, 4))) AS ExtraHour
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_CICO_EXTRA_HOUR_F AS t WHERE t.PACode = s.PACode AND t.OutletCode = s.OutletCode AND t.WorkingDay = s.WorkingDay AND t.CheckinTime = s.CheckinTime));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_CICO_EXTRA_HOUR', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_CICO_EXTRA_HOUR_F
        SET    BranchCode = s.BranchCode,
               BranchName = s.BranchName,
               SalesRegion = s.SalesRegion,
               SalesArea = s.SalesArea,
               ProvinceName = s.ProvinceName,
               WardName = s.WardName,
               OutletName = s.OutletName,
               PAName = s.PAName,
               PAType = s.PAType,
               PALCode = s.PALCode,
               PALName = s.PALName,
               PASCode = s.PASCode,
               PASName = s.PASName,
               WorkingShiftCode = s.WorkingShiftCode,
               StartTime = s.StartTime,
               EndTime = s.EndTime,
               PAAbsent = s.PAAbsent,
               OutletOperation = s.OutletOperation,
               CheckoutTime = s.CheckoutTime,
               TotalWorkingHour = s.TotalWorkingHour,
               CheckinLatitude = s.CheckinLatitude,
               CheckinLongitude = s.CheckinLongitude,
               CheckoutLatitude = s.CheckoutLatitude,
               CheckoutLongitude = s.CheckoutLongitude,
               CheckinNote = s.CheckinNote,
               CheckoutNote = s.CheckoutNote,
               IsEvent = s.IsEvent,
               EventCode = s.EventCode,
               EventType = s.EventType,
               CombinedNote = s.CombinedNote,
               ExtraHour = s.ExtraHour,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_CICO_EXTRA_HOUR_F.PACode = s.PACode AND DWH.PA_EXC_CICO_EXTRA_HOUR_F.OutletCode = s.OutletCode AND DWH.PA_EXC_CICO_EXTRA_HOUR_F.WorkingDay = s.WorkingDay AND DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinTime = s.CheckinTime
          AND (   DWH.PA_EXC_CICO_EXTRA_HOUR_F.IsDeleted = 1
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.BranchCode <> s.BranchCode OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.BranchCode IS NULL AND s.BranchCode IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.BranchCode IS NOT NULL AND s.BranchCode IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.BranchName <> s.BranchName OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.BranchName IS NULL AND s.BranchName IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.BranchName IS NOT NULL AND s.BranchName IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.SalesRegion <> s.SalesRegion OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.SalesRegion IS NULL AND s.SalesRegion IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.SalesRegion IS NOT NULL AND s.SalesRegion IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.SalesArea <> s.SalesArea OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.SalesArea IS NULL AND s.SalesArea IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.SalesArea IS NOT NULL AND s.SalesArea IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.ProvinceName <> s.ProvinceName OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.ProvinceName IS NULL AND s.ProvinceName IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.ProvinceName IS NOT NULL AND s.ProvinceName IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.WardName <> s.WardName OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.WardName IS NULL AND s.WardName IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.WardName IS NOT NULL AND s.WardName IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.OutletName <> s.OutletName OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.OutletName IS NULL AND s.OutletName IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.OutletName IS NOT NULL AND s.OutletName IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.PAName <> s.PAName OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PAName IS NULL AND s.PAName IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PAName IS NOT NULL AND s.PAName IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.PAType <> s.PAType OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PAType IS NULL AND s.PAType IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PAType IS NOT NULL AND s.PAType IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.PALCode <> s.PALCode OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PALCode IS NULL AND s.PALCode IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PALCode IS NOT NULL AND s.PALCode IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.PALName <> s.PALName OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PALName IS NULL AND s.PALName IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PALName IS NOT NULL AND s.PALName IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.PASCode <> s.PASCode OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PASCode IS NULL AND s.PASCode IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PASCode IS NOT NULL AND s.PASCode IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.PASName <> s.PASName OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PASName IS NULL AND s.PASName IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PASName IS NOT NULL AND s.PASName IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.WorkingShiftCode <> s.WorkingShiftCode OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.WorkingShiftCode IS NULL AND s.WorkingShiftCode IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.WorkingShiftCode IS NOT NULL AND s.WorkingShiftCode IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.StartTime <> s.StartTime OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.StartTime IS NULL AND s.StartTime IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.StartTime IS NOT NULL AND s.StartTime IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.EndTime <> s.EndTime OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.EndTime IS NULL AND s.EndTime IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.EndTime IS NOT NULL AND s.EndTime IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.PAAbsent <> s.PAAbsent OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PAAbsent IS NULL AND s.PAAbsent IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.PAAbsent IS NOT NULL AND s.PAAbsent IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.OutletOperation <> s.OutletOperation OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.OutletOperation IS NULL AND s.OutletOperation IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.OutletOperation IS NOT NULL AND s.OutletOperation IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutTime <> s.CheckoutTime OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutTime IS NULL AND s.CheckoutTime IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutTime IS NOT NULL AND s.CheckoutTime IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.TotalWorkingHour <> s.TotalWorkingHour OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.TotalWorkingHour IS NULL AND s.TotalWorkingHour IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.TotalWorkingHour IS NOT NULL AND s.TotalWorkingHour IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinLatitude <> s.CheckinLatitude OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinLatitude IS NULL AND s.CheckinLatitude IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinLatitude IS NOT NULL AND s.CheckinLatitude IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinLongitude <> s.CheckinLongitude OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinLongitude IS NULL AND s.CheckinLongitude IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinLongitude IS NOT NULL AND s.CheckinLongitude IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutLatitude <> s.CheckoutLatitude OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutLatitude IS NULL AND s.CheckoutLatitude IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutLatitude IS NOT NULL AND s.CheckoutLatitude IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutLongitude <> s.CheckoutLongitude OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutLongitude IS NULL AND s.CheckoutLongitude IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutLongitude IS NOT NULL AND s.CheckoutLongitude IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinNote <> s.CheckinNote OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinNote IS NULL AND s.CheckinNote IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinNote IS NOT NULL AND s.CheckinNote IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutNote <> s.CheckoutNote OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutNote IS NULL AND s.CheckoutNote IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckoutNote IS NOT NULL AND s.CheckoutNote IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.IsEvent <> s.IsEvent OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.IsEvent IS NULL AND s.IsEvent IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.IsEvent IS NOT NULL AND s.IsEvent IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.EventCode <> s.EventCode OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.EventCode IS NULL AND s.EventCode IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.EventCode IS NOT NULL AND s.EventCode IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.EventType <> s.EventType OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.EventType IS NULL AND s.EventType IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.EventType IS NOT NULL AND s.EventType IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.CombinedNote <> s.CombinedNote OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CombinedNote IS NULL AND s.CombinedNote IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.CombinedNote IS NOT NULL AND s.CombinedNote IS NULL)
               OR DWH.PA_EXC_CICO_EXTRA_HOUR_F.ExtraHour <> s.ExtraHour OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.ExtraHour IS NULL AND s.ExtraHour IS NOT NULL) OR (DWH.PA_EXC_CICO_EXTRA_HOUR_F.ExtraHour IS NOT NULL AND s.ExtraHour IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_CICO_EXTRA_HOUR_F
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.PACode = DWH.PA_EXC_CICO_EXTRA_HOUR_F.PACode AND s.OutletCode = DWH.PA_EXC_CICO_EXTRA_HOUR_F.OutletCode AND s.WorkingDay = DWH.PA_EXC_CICO_EXTRA_HOUR_F.WorkingDay AND s.CheckinTime = DWH.PA_EXC_CICO_EXTRA_HOUR_F.CheckinTime);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_CICO_EXTRA_HOUR_F
              (BranchCode, BranchName, SalesRegion, SalesArea, ProvinceName, WardName, OutletCode, OutletName, PACode, PAName, PAType, PALCode, PALName, PASCode, PASName, WorkingDay, WorkingShiftCode, StartTime, EndTime, PAAbsent, OutletOperation, CheckinTime, CheckoutTime, TotalWorkingHour, CheckinLatitude, CheckinLongitude, CheckoutLatitude, CheckoutLongitude, CheckinNote, CheckoutNote, IsEvent, EventCode, EventType, CombinedNote, ExtraHour, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.BranchCode, s.BranchName, s.SalesRegion, s.SalesArea, s.ProvinceName, s.WardName, s.OutletCode, s.OutletName, s.PACode, s.PAName, s.PAType, s.PALCode, s.PALName, s.PASCode, s.PASName, s.WorkingDay, s.WorkingShiftCode, s.StartTime, s.EndTime, s.PAAbsent, s.OutletOperation, s.CheckinTime, s.CheckoutTime, s.TotalWorkingHour, s.CheckinLatitude, s.CheckinLongitude, s.CheckoutLatitude, s.CheckoutLongitude, s.CheckinNote, s.CheckoutNote, s.IsEvent, s.EventCode, s.EventType, s.CombinedNote, s.ExtraHour, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_CICO_EXTRA_HOUR_F AS t WHERE t.PACode = s.PACode AND t.OutletCode = s.OutletCode AND t.WorkingDay = s.WorkingDay AND t.CheckinTime = s.CheckinTime);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_CICO_EXTRA_HOUR_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_CICO_EXTRA_HOUR - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_CICO_EXTRA_HOUR', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
