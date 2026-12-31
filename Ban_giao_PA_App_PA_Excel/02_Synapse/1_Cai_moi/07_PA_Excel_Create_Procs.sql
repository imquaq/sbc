/* =====================================================================
   Đồng bộ STG.PA_EXC_DASHBOARD_USER_DS -> DWH.PA_EXC_DASHBOARD_USER_D
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\Danh sách User xem báo cáo PA Dashboard.xlsx", sheet "Sheet1"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : EmployeeCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_DASHBOARD_USER', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_DASHBOARD_USER;
GO
CREATE PROC ADF.MERGE_PA_EXC_DASHBOARD_USER @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Now      DATETIME2(0);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @Msg      NVARCHAR(2048);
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_DASHBOARD_USER_DS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.EmployeeCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 10) = N'Mãnhânviên' AND s.EmployeeCode IS NOT NULL);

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
               CASE WHEN s.EmployeeCode LIKE N'#N/A%' OR s.EmployeeCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.EmployeeCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS EmployeeCode,
               CASE WHEN s.EmployeeName LIKE N'#N/A%' OR s.EmployeeName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.EmployeeName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS EmployeeName,
               CASE WHEN s.Email LIKE N'#N/A%' OR s.Email IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Email, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Email,
               CASE WHEN s.Role LIKE N'#N/A%' OR s.Role IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Role, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Role,
               CASE WHEN s.Status LIKE N'#N/A%' OR s.Status IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Status, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Status
        FROM   STG.PA_EXC_DASHBOARD_USER_DS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.EmployeeCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.EmployeeName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Email)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Role)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Status)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE EmployeeCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (EmployeeCode).', 1;
        END

        SET @Step = N'Đổi kiểu, lọc trùng khóa';

        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT y.EmployeeCode, y.EmployeeName, y.Email, y.Role, y.Status
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.EmployeeCode ORDER BY x.EmployeeName, x.Email, x.Role, x.Status) AS RN
              FROM (SELECT
               s.EmployeeCode AS EmployeeCode,
               s.EmployeeName AS EmployeeName,
               s.Email AS Email,
               s.Role AS Role,
               s.Status AS Status
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_DASHBOARD_USER_D AS t WHERE t.EmployeeCode = s.EmployeeCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_DASHBOARD_USER', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_DASHBOARD_USER_D
        SET    EmployeeName = s.EmployeeName,
               Email = s.Email,
               Role = s.Role,
               Status = s.Status,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_DASHBOARD_USER_D.EmployeeCode = s.EmployeeCode
          AND (   DWH.PA_EXC_DASHBOARD_USER_D.IsDeleted = 1
               OR DWH.PA_EXC_DASHBOARD_USER_D.EmployeeName <> s.EmployeeName OR (DWH.PA_EXC_DASHBOARD_USER_D.EmployeeName IS NULL AND s.EmployeeName IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_USER_D.EmployeeName IS NOT NULL AND s.EmployeeName IS NULL)
               OR DWH.PA_EXC_DASHBOARD_USER_D.Email <> s.Email OR (DWH.PA_EXC_DASHBOARD_USER_D.Email IS NULL AND s.Email IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_USER_D.Email IS NOT NULL AND s.Email IS NULL)
               OR DWH.PA_EXC_DASHBOARD_USER_D.Role <> s.Role OR (DWH.PA_EXC_DASHBOARD_USER_D.Role IS NULL AND s.Role IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_USER_D.Role IS NOT NULL AND s.Role IS NULL)
               OR DWH.PA_EXC_DASHBOARD_USER_D.Status <> s.Status OR (DWH.PA_EXC_DASHBOARD_USER_D.Status IS NULL AND s.Status IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_USER_D.Status IS NOT NULL AND s.Status IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_DASHBOARD_USER_D
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.EmployeeCode = DWH.PA_EXC_DASHBOARD_USER_D.EmployeeCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_DASHBOARD_USER_D
              (EmployeeCode, EmployeeName, Email, Role, Status, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.EmployeeCode, s.EmployeeName, s.Email, s.Role, s.Status, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_DASHBOARD_USER_D AS t WHERE t.EmployeeCode = s.EmployeeCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_DASHBOARD_USER_D' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_DASHBOARD_USER - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_DASHBOARD_USER', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
/* =====================================================================
   Đồng bộ STG.PA_EXC_WARD_MAPPING_DS -> DWH.PA_EXC_WARD_MAPPING_D
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\Mapping 2 cấp - QUẬN HUYỆN.xlsx", sheet "2 Cap > 3 Cap"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : WardCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_WARD_MAPPING', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_WARD_MAPPING;
GO
CREATE PROC ADF.MERGE_PA_EXC_WARD_MAPPING @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Now      DATETIME2(0);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @Msg      NVARCHAR(2048);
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_WARD_MAPPING_DS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.WardCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 8) = N'MãPhường' AND s.WardCode IS NOT NULL);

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
               CASE WHEN s.MappingKey LIKE N'#N/A%' OR s.MappingKey IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.MappingKey, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS MappingKey,
               CASE WHEN s.SalesAreaName LIKE N'#N/A%' OR s.SalesAreaName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SalesAreaName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SalesAreaName,
               CASE WHEN s.ProvinceCode LIKE N'#N/A%' OR s.ProvinceCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ProvinceCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ProvinceCode,
               CASE WHEN s.ProvinceName LIKE N'#N/A%' OR s.ProvinceName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ProvinceName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ProvinceName,
               CASE WHEN s.WardCode LIKE N'#N/A%' OR s.WardCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.WardCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS WardCode,
               CASE WHEN s.WardName LIKE N'#N/A%' OR s.WardName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.WardName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS WardName,
               CASE WHEN s.OldProvinceCode LIKE N'#N/A%' OR s.OldProvinceCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.OldProvinceCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS OldProvinceCode,
               CASE WHEN s.OldProvinceName LIKE N'#N/A%' OR s.OldProvinceName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.OldProvinceName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS OldProvinceName
        FROM   STG.PA_EXC_WARD_MAPPING_DS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.MappingKey)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SalesAreaName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ProvinceCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ProvinceName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.WardCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.WardName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.OldProvinceCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.OldProvinceName)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE WardCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (WardCode).', 1;
        END

        SET @Step = N'Đổi kiểu, lọc trùng khóa';

        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT y.MappingKey, y.SalesAreaName, y.ProvinceCode, y.ProvinceName, y.WardCode, y.WardName, y.OldProvinceCode, y.OldProvinceName
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.WardCode ORDER BY x.MappingKey, x.SalesAreaName, x.ProvinceCode, x.ProvinceName, x.WardName, x.OldProvinceCode, x.OldProvinceName) AS RN
              FROM (SELECT
               s.MappingKey AS MappingKey,
               s.SalesAreaName AS SalesAreaName,
               s.ProvinceCode AS ProvinceCode,
               s.ProvinceName AS ProvinceName,
               s.WardCode AS WardCode,
               s.WardName AS WardName,
               s.OldProvinceCode AS OldProvinceCode,
               s.OldProvinceName AS OldProvinceName
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_WARD_MAPPING_D AS t WHERE t.WardCode = s.WardCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_WARD_MAPPING', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_WARD_MAPPING_D
        SET    MappingKey = s.MappingKey,
               SalesAreaName = s.SalesAreaName,
               ProvinceCode = s.ProvinceCode,
               ProvinceName = s.ProvinceName,
               WardName = s.WardName,
               OldProvinceCode = s.OldProvinceCode,
               OldProvinceName = s.OldProvinceName,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_WARD_MAPPING_D.WardCode = s.WardCode
          AND (   DWH.PA_EXC_WARD_MAPPING_D.IsDeleted = 1
               OR DWH.PA_EXC_WARD_MAPPING_D.MappingKey <> s.MappingKey OR (DWH.PA_EXC_WARD_MAPPING_D.MappingKey IS NULL AND s.MappingKey IS NOT NULL) OR (DWH.PA_EXC_WARD_MAPPING_D.MappingKey IS NOT NULL AND s.MappingKey IS NULL)
               OR DWH.PA_EXC_WARD_MAPPING_D.SalesAreaName <> s.SalesAreaName OR (DWH.PA_EXC_WARD_MAPPING_D.SalesAreaName IS NULL AND s.SalesAreaName IS NOT NULL) OR (DWH.PA_EXC_WARD_MAPPING_D.SalesAreaName IS NOT NULL AND s.SalesAreaName IS NULL)
               OR DWH.PA_EXC_WARD_MAPPING_D.ProvinceCode <> s.ProvinceCode OR (DWH.PA_EXC_WARD_MAPPING_D.ProvinceCode IS NULL AND s.ProvinceCode IS NOT NULL) OR (DWH.PA_EXC_WARD_MAPPING_D.ProvinceCode IS NOT NULL AND s.ProvinceCode IS NULL)
               OR DWH.PA_EXC_WARD_MAPPING_D.ProvinceName <> s.ProvinceName OR (DWH.PA_EXC_WARD_MAPPING_D.ProvinceName IS NULL AND s.ProvinceName IS NOT NULL) OR (DWH.PA_EXC_WARD_MAPPING_D.ProvinceName IS NOT NULL AND s.ProvinceName IS NULL)
               OR DWH.PA_EXC_WARD_MAPPING_D.WardName <> s.WardName OR (DWH.PA_EXC_WARD_MAPPING_D.WardName IS NULL AND s.WardName IS NOT NULL) OR (DWH.PA_EXC_WARD_MAPPING_D.WardName IS NOT NULL AND s.WardName IS NULL)
               OR DWH.PA_EXC_WARD_MAPPING_D.OldProvinceCode <> s.OldProvinceCode OR (DWH.PA_EXC_WARD_MAPPING_D.OldProvinceCode IS NULL AND s.OldProvinceCode IS NOT NULL) OR (DWH.PA_EXC_WARD_MAPPING_D.OldProvinceCode IS NOT NULL AND s.OldProvinceCode IS NULL)
               OR DWH.PA_EXC_WARD_MAPPING_D.OldProvinceName <> s.OldProvinceName OR (DWH.PA_EXC_WARD_MAPPING_D.OldProvinceName IS NULL AND s.OldProvinceName IS NOT NULL) OR (DWH.PA_EXC_WARD_MAPPING_D.OldProvinceName IS NOT NULL AND s.OldProvinceName IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_WARD_MAPPING_D
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.WardCode = DWH.PA_EXC_WARD_MAPPING_D.WardCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_WARD_MAPPING_D
              (MappingKey, SalesAreaName, ProvinceCode, ProvinceName, WardCode, WardName, OldProvinceCode, OldProvinceName, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.MappingKey, s.SalesAreaName, s.ProvinceCode, s.ProvinceName, s.WardCode, s.WardName, s.OldProvinceCode, s.OldProvinceName, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_WARD_MAPPING_D AS t WHERE t.WardCode = s.WardCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_WARD_MAPPING_D' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_WARD_MAPPING - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_WARD_MAPPING', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
/* =====================================================================
   Đồng bộ STG.PA_EXC_BRAVO_BUDGET_CODE_DS -> DWH.PA_EXC_BRAVO_BUDGET_CODE_D
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\Mapping chi phí.xlsx", sheet "Budget Code"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : BudgetCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_BRAVO_BUDGET_CODE', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_BRAVO_BUDGET_CODE;
GO
CREATE PROC ADF.MERGE_PA_EXC_BRAVO_BUDGET_CODE @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Now      DATETIME2(0);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @Msg      NVARCHAR(2048);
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_BRAVO_BUDGET_CODE_DS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.BudgetCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 2) = N'Mã' AND s.BudgetCode IS NOT NULL);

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
               CASE WHEN s.BudgetCode LIKE N'#N/A%' OR s.BudgetCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.BudgetCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS BudgetCode,
               CASE WHEN s.BudgetName LIKE N'#N/A%' OR s.BudgetName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.BudgetName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS BudgetName,
               CASE WHEN s.CostCode LIKE N'#N/A%' OR s.CostCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CostCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CostCode,
               CASE WHEN s.StaffType LIKE N'#N/A%' OR s.StaffType IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.StaffType, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS StaffType,
               CASE WHEN s.CostGroup LIKE N'#N/A%' OR s.CostGroup IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CostGroup, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CostGroup
        FROM   STG.PA_EXC_BRAVO_BUDGET_CODE_DS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.BudgetCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.BudgetName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CostCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.StaffType)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CostGroup)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE BudgetCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (BudgetCode).', 1;
        END

        SET @Step = N'Đổi kiểu, lọc trùng khóa';

        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT y.BudgetCode, y.BudgetName, y.CostCode, y.StaffType, y.CostGroup
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.BudgetCode ORDER BY x.BudgetName, x.CostCode, x.StaffType, x.CostGroup) AS RN
              FROM (SELECT
               s.BudgetCode AS BudgetCode,
               s.BudgetName AS BudgetName,
               s.CostCode AS CostCode,
               s.StaffType AS StaffType,
               s.CostGroup AS CostGroup
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_BRAVO_BUDGET_CODE_D AS t WHERE t.BudgetCode = s.BudgetCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_BRAVO_BUDGET_CODE', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_BRAVO_BUDGET_CODE_D
        SET    BudgetName = s.BudgetName,
               CostCode = s.CostCode,
               StaffType = s.StaffType,
               CostGroup = s.CostGroup,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_BRAVO_BUDGET_CODE_D.BudgetCode = s.BudgetCode
          AND (   DWH.PA_EXC_BRAVO_BUDGET_CODE_D.IsDeleted = 1
               OR DWH.PA_EXC_BRAVO_BUDGET_CODE_D.BudgetName <> s.BudgetName OR (DWH.PA_EXC_BRAVO_BUDGET_CODE_D.BudgetName IS NULL AND s.BudgetName IS NOT NULL) OR (DWH.PA_EXC_BRAVO_BUDGET_CODE_D.BudgetName IS NOT NULL AND s.BudgetName IS NULL)
               OR DWH.PA_EXC_BRAVO_BUDGET_CODE_D.CostCode <> s.CostCode OR (DWH.PA_EXC_BRAVO_BUDGET_CODE_D.CostCode IS NULL AND s.CostCode IS NOT NULL) OR (DWH.PA_EXC_BRAVO_BUDGET_CODE_D.CostCode IS NOT NULL AND s.CostCode IS NULL)
               OR DWH.PA_EXC_BRAVO_BUDGET_CODE_D.StaffType <> s.StaffType OR (DWH.PA_EXC_BRAVO_BUDGET_CODE_D.StaffType IS NULL AND s.StaffType IS NOT NULL) OR (DWH.PA_EXC_BRAVO_BUDGET_CODE_D.StaffType IS NOT NULL AND s.StaffType IS NULL)
               OR DWH.PA_EXC_BRAVO_BUDGET_CODE_D.CostGroup <> s.CostGroup OR (DWH.PA_EXC_BRAVO_BUDGET_CODE_D.CostGroup IS NULL AND s.CostGroup IS NOT NULL) OR (DWH.PA_EXC_BRAVO_BUDGET_CODE_D.CostGroup IS NOT NULL AND s.CostGroup IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_BRAVO_BUDGET_CODE_D
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.BudgetCode = DWH.PA_EXC_BRAVO_BUDGET_CODE_D.BudgetCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_BRAVO_BUDGET_CODE_D
              (BudgetCode, BudgetName, CostCode, StaffType, CostGroup, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.BudgetCode, s.BudgetName, s.CostCode, s.StaffType, s.CostGroup, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_BRAVO_BUDGET_CODE_D AS t WHERE t.BudgetCode = s.BudgetCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_BRAVO_BUDGET_CODE_D' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_BRAVO_BUDGET_CODE - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_BRAVO_BUDGET_CODE', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
/* =====================================================================
   Đồng bộ STG.PA_EXC_PRODUCT_MAPPING_DS -> DWH.PA_EXC_PRODUCT_MAPPING_D
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\Product Mapping.xlsx", sheet "Product"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : ProductCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_PRODUCT_MAPPING', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_PRODUCT_MAPPING;
GO
CREATE PROC ADF.MERGE_PA_EXC_PRODUCT_MAPPING @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_PRODUCT_MAPPING_DS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.ProductCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 7) = N'SảnPhẩm' AND s.ProductCode IS NOT NULL);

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
               CASE WHEN s.ProductGroup LIKE N'#N/A%' OR s.ProductGroup IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ProductGroup, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ProductGroup,
               CASE WHEN s.ProductCode LIKE N'#N/A%' OR s.ProductCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ProductCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ProductCode,
               CASE WHEN s.ProductName LIKE N'#N/A%' OR s.ProductName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ProductName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ProductName,
               CASE WHEN s.SalesName LIKE N'#N/A%' OR s.SalesName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SalesName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SalesName,
               CASE WHEN s.StockUnit LIKE N'#N/A%' OR s.StockUnit IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.StockUnit, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS StockUnit,
               CASE WHEN s.SalesUnit LIKE N'#N/A%' OR s.SalesUnit IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SalesUnit, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SalesUnit,
               CASE WHEN s.ReportUnit LIKE N'#N/A%' OR s.ReportUnit IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ReportUnit, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ReportUnit,
               CASE WHEN s.Status LIKE N'#N/A%' OR s.Status IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Status, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Status,
               CASE WHEN s.SKUCode LIKE N'#N/A%' OR s.SKUCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SKUCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SKUCode,
               CASE WHEN s.SKUName LIKE N'#N/A%' OR s.SKUName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SKUName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SKUName,
               CASE WHEN s.BrandCode LIKE N'#N/A%' OR s.BrandCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.BrandCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS BrandCode,
               CASE WHEN s.BrandName LIKE N'#N/A%' OR s.BrandName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.BrandName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS BrandName,
               CASE WHEN s.SKUShortName LIKE N'#N/A%' OR s.SKUShortName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SKUShortName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SKUShortName,
               CASE WHEN s.SKUGroup LIKE N'#N/A%' OR s.SKUGroup IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SKUGroup, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SKUGroup,
               CASE WHEN s.SubBrand LIKE N'#N/A%' OR s.SubBrand IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SubBrand, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SubBrand,
               CASE WHEN s.SalesFactor LIKE N'#N/A%' OR s.SalesFactor IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SalesFactor, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SalesFactor,
               CASE WHEN s.VolumePerSalesUnit LIKE N'#N/A%' OR s.VolumePerSalesUnit IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.VolumePerSalesUnit, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS VolumePerSalesUnit,
               CASE WHEN s.ReportFactor LIKE N'#N/A%' OR s.ReportFactor IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ReportFactor, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ReportFactor,
               CASE WHEN s.LiterFactor LIKE N'#N/A%' OR s.LiterFactor IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.LiterFactor, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS LiterFactor
        FROM   STG.PA_EXC_PRODUCT_MAPPING_DS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.ProductGroup)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ProductCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ProductName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SalesName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.StockUnit)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SalesUnit)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ReportUnit)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Status)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SKUCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SKUName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.BrandCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.BrandName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SKUShortName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SKUGroup)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SubBrand)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SalesFactor)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.VolumePerSalesUnit)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ReportFactor)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.LiterFactor)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE ProductCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (ProductCode).', 1;
        END

        SET @Step = N'Kiểm tra kiểu dữ liệu';

        SET @Bad = (SELECT CONCAT(N'',
                               CASE WHEN MAX(CASE WHEN s.SalesFactor IS NOT NULL AND (COALESCE(TRY_CAST(s.SalesFactor AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.SalesFactor AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'SalesFactor (vd "' + MAX(CASE WHEN s.SalesFactor IS NOT NULL AND (COALESCE(TRY_CAST(s.SalesFactor AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.SalesFactor AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN LEFT(s.SalesFactor, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.VolumePerSalesUnit IS NOT NULL AND (COALESCE(TRY_CAST(s.VolumePerSalesUnit AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.VolumePerSalesUnit AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'VolumePerSalesUnit (vd "' + MAX(CASE WHEN s.VolumePerSalesUnit IS NOT NULL AND (COALESCE(TRY_CAST(s.VolumePerSalesUnit AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.VolumePerSalesUnit AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN LEFT(s.VolumePerSalesUnit, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ReportFactor IS NOT NULL AND (COALESCE(TRY_CAST(s.ReportFactor AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.ReportFactor AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ReportFactor (vd "' + MAX(CASE WHEN s.ReportFactor IS NOT NULL AND (COALESCE(TRY_CAST(s.ReportFactor AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.ReportFactor AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN LEFT(s.ReportFactor, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.LiterFactor IS NOT NULL AND (COALESCE(TRY_CAST(s.LiterFactor AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.LiterFactor AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'LiterFactor (vd "' + MAX(CASE WHEN s.LiterFactor IS NOT NULL AND (COALESCE(TRY_CAST(s.LiterFactor AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.LiterFactor AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN LEFT(s.LiterFactor, 50) END) + N'"); ' ELSE N'' END)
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
        SELECT y.ProductGroup, y.ProductCode, y.ProductName, y.SalesName, y.StockUnit, y.SalesUnit, y.ReportUnit, y.Status, y.SKUCode, y.SKUName, y.BrandCode, y.BrandName, y.SKUShortName, y.SKUGroup, y.SubBrand, y.SalesFactor, y.VolumePerSalesUnit, y.ReportFactor, y.LiterFactor
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.ProductCode ORDER BY x.ProductGroup, x.ProductName, x.SalesName, x.StockUnit, x.SalesUnit, x.ReportUnit, x.Status, x.SKUCode, x.SKUName, x.BrandCode, x.BrandName, x.SKUShortName, x.SKUGroup, x.SubBrand, x.SalesFactor, x.VolumePerSalesUnit, x.ReportFactor, x.LiterFactor) AS RN
              FROM (SELECT
               s.ProductGroup AS ProductGroup,
               s.ProductCode AS ProductCode,
               s.ProductName AS ProductName,
               s.SalesName AS SalesName,
               s.StockUnit AS StockUnit,
               s.SalesUnit AS SalesUnit,
               s.ReportUnit AS ReportUnit,
               s.Status AS Status,
               s.SKUCode AS SKUCode,
               s.SKUName AS SKUName,
               s.BrandCode AS BrandCode,
               s.BrandName AS BrandName,
               s.SKUShortName AS SKUShortName,
               s.SKUGroup AS SKUGroup,
               s.SubBrand AS SubBrand,
               COALESCE(TRY_CAST(s.SalesFactor AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.SalesFactor AS FLOAT) AS DECIMAL(18, 4))) AS SalesFactor,
               COALESCE(TRY_CAST(s.VolumePerSalesUnit AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.VolumePerSalesUnit AS FLOAT) AS DECIMAL(18, 4))) AS VolumePerSalesUnit,
               COALESCE(TRY_CAST(s.ReportFactor AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.ReportFactor AS FLOAT) AS DECIMAL(18, 4))) AS ReportFactor,
               COALESCE(TRY_CAST(s.LiterFactor AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.LiterFactor AS FLOAT) AS DECIMAL(18, 4))) AS LiterFactor
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_PRODUCT_MAPPING_D AS t WHERE t.ProductCode = s.ProductCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_PRODUCT_MAPPING', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_PRODUCT_MAPPING_D
        SET    ProductGroup = s.ProductGroup,
               ProductName = s.ProductName,
               SalesName = s.SalesName,
               StockUnit = s.StockUnit,
               SalesUnit = s.SalesUnit,
               ReportUnit = s.ReportUnit,
               Status = s.Status,
               SKUCode = s.SKUCode,
               SKUName = s.SKUName,
               BrandCode = s.BrandCode,
               BrandName = s.BrandName,
               SKUShortName = s.SKUShortName,
               SKUGroup = s.SKUGroup,
               SubBrand = s.SubBrand,
               SalesFactor = s.SalesFactor,
               VolumePerSalesUnit = s.VolumePerSalesUnit,
               ReportFactor = s.ReportFactor,
               LiterFactor = s.LiterFactor,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_PRODUCT_MAPPING_D.ProductCode = s.ProductCode
          AND (   DWH.PA_EXC_PRODUCT_MAPPING_D.IsDeleted = 1
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.ProductGroup <> s.ProductGroup OR (DWH.PA_EXC_PRODUCT_MAPPING_D.ProductGroup IS NULL AND s.ProductGroup IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.ProductGroup IS NOT NULL AND s.ProductGroup IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.ProductName <> s.ProductName OR (DWH.PA_EXC_PRODUCT_MAPPING_D.ProductName IS NULL AND s.ProductName IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.ProductName IS NOT NULL AND s.ProductName IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.SalesName <> s.SalesName OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SalesName IS NULL AND s.SalesName IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SalesName IS NOT NULL AND s.SalesName IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.StockUnit <> s.StockUnit OR (DWH.PA_EXC_PRODUCT_MAPPING_D.StockUnit IS NULL AND s.StockUnit IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.StockUnit IS NOT NULL AND s.StockUnit IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.SalesUnit <> s.SalesUnit OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SalesUnit IS NULL AND s.SalesUnit IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SalesUnit IS NOT NULL AND s.SalesUnit IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.ReportUnit <> s.ReportUnit OR (DWH.PA_EXC_PRODUCT_MAPPING_D.ReportUnit IS NULL AND s.ReportUnit IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.ReportUnit IS NOT NULL AND s.ReportUnit IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.Status <> s.Status OR (DWH.PA_EXC_PRODUCT_MAPPING_D.Status IS NULL AND s.Status IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.Status IS NOT NULL AND s.Status IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.SKUCode <> s.SKUCode OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SKUCode IS NULL AND s.SKUCode IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SKUCode IS NOT NULL AND s.SKUCode IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.SKUName <> s.SKUName OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SKUName IS NULL AND s.SKUName IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SKUName IS NOT NULL AND s.SKUName IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.BrandCode <> s.BrandCode OR (DWH.PA_EXC_PRODUCT_MAPPING_D.BrandCode IS NULL AND s.BrandCode IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.BrandCode IS NOT NULL AND s.BrandCode IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.BrandName <> s.BrandName OR (DWH.PA_EXC_PRODUCT_MAPPING_D.BrandName IS NULL AND s.BrandName IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.BrandName IS NOT NULL AND s.BrandName IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.SKUShortName <> s.SKUShortName OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SKUShortName IS NULL AND s.SKUShortName IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SKUShortName IS NOT NULL AND s.SKUShortName IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.SKUGroup <> s.SKUGroup OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SKUGroup IS NULL AND s.SKUGroup IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SKUGroup IS NOT NULL AND s.SKUGroup IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.SubBrand <> s.SubBrand OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SubBrand IS NULL AND s.SubBrand IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SubBrand IS NOT NULL AND s.SubBrand IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.SalesFactor <> s.SalesFactor OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SalesFactor IS NULL AND s.SalesFactor IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.SalesFactor IS NOT NULL AND s.SalesFactor IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.VolumePerSalesUnit <> s.VolumePerSalesUnit OR (DWH.PA_EXC_PRODUCT_MAPPING_D.VolumePerSalesUnit IS NULL AND s.VolumePerSalesUnit IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.VolumePerSalesUnit IS NOT NULL AND s.VolumePerSalesUnit IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.ReportFactor <> s.ReportFactor OR (DWH.PA_EXC_PRODUCT_MAPPING_D.ReportFactor IS NULL AND s.ReportFactor IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.ReportFactor IS NOT NULL AND s.ReportFactor IS NULL)
               OR DWH.PA_EXC_PRODUCT_MAPPING_D.LiterFactor <> s.LiterFactor OR (DWH.PA_EXC_PRODUCT_MAPPING_D.LiterFactor IS NULL AND s.LiterFactor IS NOT NULL) OR (DWH.PA_EXC_PRODUCT_MAPPING_D.LiterFactor IS NOT NULL AND s.LiterFactor IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_PRODUCT_MAPPING_D
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.ProductCode = DWH.PA_EXC_PRODUCT_MAPPING_D.ProductCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_PRODUCT_MAPPING_D
              (ProductGroup, ProductCode, ProductName, SalesName, StockUnit, SalesUnit, ReportUnit, Status, SKUCode, SKUName, BrandCode, BrandName, SKUShortName, SKUGroup, SubBrand, SalesFactor, VolumePerSalesUnit, ReportFactor, LiterFactor, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.ProductGroup, s.ProductCode, s.ProductName, s.SalesName, s.StockUnit, s.SalesUnit, s.ReportUnit, s.Status, s.SKUCode, s.SKUName, s.BrandCode, s.BrandName, s.SKUShortName, s.SKUGroup, s.SubBrand, s.SalesFactor, s.VolumePerSalesUnit, s.ReportFactor, s.LiterFactor, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_PRODUCT_MAPPING_D AS t WHERE t.ProductCode = s.ProductCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_PRODUCT_MAPPING_D' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_PRODUCT_MAPPING - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_PRODUCT_MAPPING', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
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
/* =====================================================================
   Đồng bộ STG.PA_EXC_CALL_EXCLUSION_FS -> DWH.PA_EXC_CALL_EXCLUSION_F
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\Chỉ tiêu - Giải trình - Thêm giờ CICO.xlsx", sheet "Giải trình loại trừ call"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : EmployeeCode, ExplanationDate, ExclusionType
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_CALL_EXCLUSION', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_CALL_EXCLUSION;
GO
CREATE PROC ADF.MERGE_PA_EXC_CALL_EXCLUSION @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_CALL_EXCLUSION_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.EmployeeCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 10) = N'MãNhânViên' AND s.EmployeeCode IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.ExplanationDate, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 13) = N'Ngàygiảitrình' AND s.ExplanationDate IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.ExclusionType, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 13) = N'Loạigiảitrình' AND s.ExclusionType IS NOT NULL);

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
               CASE WHEN s.EmployeeCode LIKE N'#N/A%' OR s.EmployeeCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.EmployeeCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS EmployeeCode,
               CASE WHEN s.EmployeeName LIKE N'#N/A%' OR s.EmployeeName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.EmployeeName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS EmployeeName,
               CASE WHEN s.Position LIKE N'#N/A%' OR s.Position IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Position, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Position,
               CASE WHEN s.ExclusionType LIKE N'#N/A%' OR s.ExclusionType IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ExclusionType, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ExclusionType,
               CASE WHEN s.ExclusionReason LIKE N'#N/A%' OR s.ExclusionReason IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ExclusionReason, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ExclusionReason,
               CASE WHEN s.Note LIKE N'#N/A%' OR s.Note IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Note, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Note,
               CASE WHEN s.ExplanationDate LIKE N'#N/A%' OR s.ExplanationDate IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ExplanationDate, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ExplanationDate,
               CASE WHEN s.AttachmentImage LIKE N'#N/A%' OR s.AttachmentImage IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.AttachmentImage, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS AttachmentImage
        FROM   STG.PA_EXC_CALL_EXCLUSION_FS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.EmployeeCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.EmployeeName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Position)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ExclusionType)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ExclusionReason)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Note)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ExplanationDate)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.AttachmentImage)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE EmployeeCode IS NULL OR ExplanationDate IS NULL OR ExclusionType IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (EmployeeCode, ExplanationDate, ExclusionType).', 1;
        END

        SET @Step = N'Kiểm tra kiểu dữ liệu';

        SET @Bad = (SELECT CONCAT(N'',
                               CASE WHEN MAX(CASE WHEN s.ExplanationDate IS NOT NULL AND (CASE WHEN s.ExplanationDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.ExplanationDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.ExplanationDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.ExplanationDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.ExplanationDate, 10), 23) WHEN s.ExplanationDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.ExplanationDate, CHARINDEX(N' ', s.ExplanationDate + N' ') - 1), 101) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ExplanationDate (vd "' + MAX(CASE WHEN s.ExplanationDate IS NOT NULL AND (CASE WHEN s.ExplanationDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.ExplanationDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.ExplanationDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.ExplanationDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.ExplanationDate, 10), 23) WHEN s.ExplanationDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.ExplanationDate, CHARINDEX(N' ', s.ExplanationDate + N' ') - 1), 101) END) IS NULL THEN LEFT(s.ExplanationDate, 50) END) + N'"); ' ELSE N'' END)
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
        SELECT y.EmployeeCode, y.EmployeeName, y.Position, y.ExclusionType, y.ExclusionReason, y.Note, y.ExplanationDate, y.AttachmentImage
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.EmployeeCode, x.ExplanationDate, x.ExclusionType ORDER BY x.EmployeeName, x.Position, x.ExclusionReason, x.Note, x.AttachmentImage) AS RN
              FROM (SELECT
               s.EmployeeCode AS EmployeeCode,
               s.EmployeeName AS EmployeeName,
               s.Position AS Position,
               s.ExclusionType AS ExclusionType,
               s.ExclusionReason AS ExclusionReason,
               s.Note AS Note,
               CASE WHEN s.ExplanationDate LIKE N'[1-9][0-9][0-9][0-9][0-9]' OR s.ExplanationDate LIKE N'[1-9][0-9][0-9][0-9][0-9].%' THEN DATEADD(DAY, TRY_CAST(LEFT(s.ExplanationDate, 5) AS INT), CAST('1899-12-30' AS DATE)) WHEN s.ExplanationDate LIKE N'[12][0-9][0-9][0-9]-%' THEN TRY_CONVERT(DATE, LEFT(s.ExplanationDate, 10), 23) WHEN s.ExplanationDate LIKE N'%/%/%' THEN TRY_CONVERT(DATE, LEFT(s.ExplanationDate, CHARINDEX(N' ', s.ExplanationDate + N' ') - 1), 101) END AS ExplanationDate,
               s.AttachmentImage AS AttachmentImage
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_CALL_EXCLUSION_F AS t WHERE t.EmployeeCode = s.EmployeeCode AND t.ExplanationDate = s.ExplanationDate AND t.ExclusionType = s.ExclusionType));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_CALL_EXCLUSION', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_CALL_EXCLUSION_F
        SET    EmployeeName = s.EmployeeName,
               Position = s.Position,
               ExclusionReason = s.ExclusionReason,
               Note = s.Note,
               AttachmentImage = s.AttachmentImage,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_CALL_EXCLUSION_F.EmployeeCode = s.EmployeeCode AND DWH.PA_EXC_CALL_EXCLUSION_F.ExplanationDate = s.ExplanationDate AND DWH.PA_EXC_CALL_EXCLUSION_F.ExclusionType = s.ExclusionType
          AND (   DWH.PA_EXC_CALL_EXCLUSION_F.IsDeleted = 1
               OR DWH.PA_EXC_CALL_EXCLUSION_F.EmployeeName <> s.EmployeeName OR (DWH.PA_EXC_CALL_EXCLUSION_F.EmployeeName IS NULL AND s.EmployeeName IS NOT NULL) OR (DWH.PA_EXC_CALL_EXCLUSION_F.EmployeeName IS NOT NULL AND s.EmployeeName IS NULL)
               OR DWH.PA_EXC_CALL_EXCLUSION_F.Position <> s.Position OR (DWH.PA_EXC_CALL_EXCLUSION_F.Position IS NULL AND s.Position IS NOT NULL) OR (DWH.PA_EXC_CALL_EXCLUSION_F.Position IS NOT NULL AND s.Position IS NULL)
               OR DWH.PA_EXC_CALL_EXCLUSION_F.ExclusionReason <> s.ExclusionReason OR (DWH.PA_EXC_CALL_EXCLUSION_F.ExclusionReason IS NULL AND s.ExclusionReason IS NOT NULL) OR (DWH.PA_EXC_CALL_EXCLUSION_F.ExclusionReason IS NOT NULL AND s.ExclusionReason IS NULL)
               OR DWH.PA_EXC_CALL_EXCLUSION_F.Note <> s.Note OR (DWH.PA_EXC_CALL_EXCLUSION_F.Note IS NULL AND s.Note IS NOT NULL) OR (DWH.PA_EXC_CALL_EXCLUSION_F.Note IS NOT NULL AND s.Note IS NULL)
               OR DWH.PA_EXC_CALL_EXCLUSION_F.AttachmentImage <> s.AttachmentImage OR (DWH.PA_EXC_CALL_EXCLUSION_F.AttachmentImage IS NULL AND s.AttachmentImage IS NOT NULL) OR (DWH.PA_EXC_CALL_EXCLUSION_F.AttachmentImage IS NOT NULL AND s.AttachmentImage IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_CALL_EXCLUSION_F
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.EmployeeCode = DWH.PA_EXC_CALL_EXCLUSION_F.EmployeeCode AND s.ExplanationDate = DWH.PA_EXC_CALL_EXCLUSION_F.ExplanationDate AND s.ExclusionType = DWH.PA_EXC_CALL_EXCLUSION_F.ExclusionType);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_CALL_EXCLUSION_F
              (EmployeeCode, EmployeeName, Position, ExclusionType, ExclusionReason, Note, ExplanationDate, AttachmentImage, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.EmployeeCode, s.EmployeeName, s.Position, s.ExclusionType, s.ExclusionReason, s.Note, s.ExplanationDate, s.AttachmentImage, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_CALL_EXCLUSION_F AS t WHERE t.EmployeeCode = s.EmployeeCode AND t.ExplanationDate = s.ExplanationDate AND t.ExclusionType = s.ExclusionType);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_CALL_EXCLUSION_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_CALL_EXCLUSION - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_CALL_EXCLUSION', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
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
/* =====================================================================
   Đồng bộ STG.PA_EXC_PRODUCTIVITY_TARGET_TC_FS -> DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\Target FC - Productivity.xlsx", sheet "Target Productivity (TC)"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : TargetYear, TargetMonth, TCCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_PRODUCTIVITY_TARGET_TC', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_PRODUCTIVITY_TARGET_TC;
GO
CREATE PROC ADF.MERGE_PA_EXC_PRODUCTIVITY_TARGET_TC @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_PRODUCTIVITY_TARGET_TC_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.TargetYear, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 3) = N'Năm' AND s.TargetYear IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.TargetMonth, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 5) = N'Tháng' AND s.TargetMonth IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.TCCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 2) = N'TC' AND s.TCCode IS NOT NULL);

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
               CASE WHEN s.TargetYear LIKE N'#N/A%' OR s.TargetYear IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TargetYear, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TargetYear,
               CASE WHEN s.TargetMonth LIKE N'#N/A%' OR s.TargetMonth IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TargetMonth, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TargetMonth,
               CASE WHEN s.TCCode LIKE N'#N/A%' OR s.TCCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TCCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TCCode,
               CASE WHEN s.Target LIKE N'#N/A%' OR s.Target IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Target, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Target
        FROM   STG.PA_EXC_PRODUCTIVITY_TARGET_TC_FS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.TargetYear)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TargetMonth)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TCCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Target)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE TargetYear IS NULL OR TargetMonth IS NULL OR TCCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (TargetYear, TargetMonth, TCCode).', 1;
        END

        SET @Step = N'Kiểm tra kiểu dữ liệu';

        SET @Bad = (SELECT CONCAT(N'',
                               CASE WHEN MAX(CASE WHEN s.TargetYear IS NOT NULL AND (CASE WHEN TRY_CAST(s.TargetYear AS FLOAT) = FLOOR(TRY_CAST(s.TargetYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetYear AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TargetYear (vd "' + MAX(CASE WHEN s.TargetYear IS NOT NULL AND (CASE WHEN TRY_CAST(s.TargetYear AS FLOAT) = FLOOR(TRY_CAST(s.TargetYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetYear AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.TargetYear, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TargetMonth IS NOT NULL AND ((CASE WHEN TRY_CAST(s.TargetMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetMonth AS FLOAT) AS INT) END) IS NULL OR (CASE WHEN TRY_CAST(s.TargetMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetMonth AS FLOAT) AS INT) END) NOT BETWEEN 1 AND 12) THEN 1 ELSE 0 END) = 1 THEN N'TargetMonth (vd "' + MAX(CASE WHEN s.TargetMonth IS NOT NULL AND ((CASE WHEN TRY_CAST(s.TargetMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetMonth AS FLOAT) AS INT) END) IS NULL OR (CASE WHEN TRY_CAST(s.TargetMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetMonth AS FLOAT) AS INT) END) NOT BETWEEN 1 AND 12) THEN LEFT(s.TargetMonth, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.Target IS NOT NULL AND (COALESCE(TRY_CAST(s.Target AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.Target AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'Target (vd "' + MAX(CASE WHEN s.Target IS NOT NULL AND (COALESCE(TRY_CAST(s.Target AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.Target AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN LEFT(s.Target, 50) END) + N'"); ' ELSE N'' END)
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
        SELECT y.TargetYear, y.TargetMonth, y.TCCode, y.Target
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.TargetYear, x.TargetMonth, x.TCCode ORDER BY x.Target) AS RN
              FROM (SELECT
               CASE WHEN TRY_CAST(s.TargetYear AS FLOAT) = FLOOR(TRY_CAST(s.TargetYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetYear AS FLOAT) AS INT) END AS TargetYear,
               CASE WHEN TRY_CAST(s.TargetMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetMonth AS FLOAT) AS INT) END AS TargetMonth,
               s.TCCode AS TCCode,
               COALESCE(TRY_CAST(s.Target AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.Target AS FLOAT) AS DECIMAL(18, 4))) AS Target
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F AS t WHERE t.TargetYear = s.TargetYear AND t.TargetMonth = s.TargetMonth AND t.TCCode = s.TCCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_PRODUCTIVITY_TARGET_TC', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F
        SET    Target = s.Target,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F.TargetYear = s.TargetYear AND DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F.TargetMonth = s.TargetMonth AND DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F.TCCode = s.TCCode
          AND (   DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F.IsDeleted = 1
               OR DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F.Target <> s.Target OR (DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F.Target IS NULL AND s.Target IS NOT NULL) OR (DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F.Target IS NOT NULL AND s.Target IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.TargetYear = DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F.TargetYear AND s.TargetMonth = DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F.TargetMonth AND s.TCCode = DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F.TCCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F
              (TargetYear, TargetMonth, TCCode, Target, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.TargetYear, s.TargetMonth, s.TCCode, s.Target, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F AS t WHERE t.TargetYear = s.TargetYear AND t.TargetMonth = s.TargetMonth AND t.TCCode = s.TCCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_PRODUCTIVITY_TARGET_TC - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_PRODUCTIVITY_TARGET_TC', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
/* =====================================================================
   Đồng bộ STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS -> DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\Target FC - Productivity.xlsx", sheet "Target Productivity (PAS)"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : TargetYear, TargetMonth, PASCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_PRODUCTIVITY_TARGET_PAS', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_PRODUCTIVITY_TARGET_PAS;
GO
CREATE PROC ADF.MERGE_PA_EXC_PRODUCTIVITY_TARGET_PAS @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.TargetYear, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 3) = N'Năm' AND s.TargetYear IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.TargetMonth, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 5) = N'Tháng' AND s.TargetMonth IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.PASCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 7) = N'PASCode' AND s.PASCode IS NOT NULL);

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
               CASE WHEN s.TargetYear LIKE N'#N/A%' OR s.TargetYear IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TargetYear, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TargetYear,
               CASE WHEN s.TargetMonth LIKE N'#N/A%' OR s.TargetMonth IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TargetMonth, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TargetMonth,
               CASE WHEN s.TCCode LIKE N'#N/A%' OR s.TCCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.TCCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS TCCode,
               CASE WHEN s.PASCode LIKE N'#N/A%' OR s.PASCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASCode,
               CASE WHEN s.PASName LIKE N'#N/A%' OR s.PASName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASName,
               CASE WHEN s.Target LIKE N'#N/A%' OR s.Target IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Target, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Target
        FROM   STG.PA_EXC_PRODUCTIVITY_TARGET_PAS_FS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.TargetYear)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TargetMonth)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.TCCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Target)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE TargetYear IS NULL OR TargetMonth IS NULL OR PASCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (TargetYear, TargetMonth, PASCode).', 1;
        END

        SET @Step = N'Kiểm tra kiểu dữ liệu';

        SET @Bad = (SELECT CONCAT(N'',
                               CASE WHEN MAX(CASE WHEN s.TargetYear IS NOT NULL AND (CASE WHEN TRY_CAST(s.TargetYear AS FLOAT) = FLOOR(TRY_CAST(s.TargetYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetYear AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'TargetYear (vd "' + MAX(CASE WHEN s.TargetYear IS NOT NULL AND (CASE WHEN TRY_CAST(s.TargetYear AS FLOAT) = FLOOR(TRY_CAST(s.TargetYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetYear AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.TargetYear, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.TargetMonth IS NOT NULL AND ((CASE WHEN TRY_CAST(s.TargetMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetMonth AS FLOAT) AS INT) END) IS NULL OR (CASE WHEN TRY_CAST(s.TargetMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetMonth AS FLOAT) AS INT) END) NOT BETWEEN 1 AND 12) THEN 1 ELSE 0 END) = 1 THEN N'TargetMonth (vd "' + MAX(CASE WHEN s.TargetMonth IS NOT NULL AND ((CASE WHEN TRY_CAST(s.TargetMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetMonth AS FLOAT) AS INT) END) IS NULL OR (CASE WHEN TRY_CAST(s.TargetMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetMonth AS FLOAT) AS INT) END) NOT BETWEEN 1 AND 12) THEN LEFT(s.TargetMonth, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.Target IS NOT NULL AND (COALESCE(TRY_CAST(s.Target AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.Target AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'Target (vd "' + MAX(CASE WHEN s.Target IS NOT NULL AND (COALESCE(TRY_CAST(s.Target AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.Target AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN LEFT(s.Target, 50) END) + N'"); ' ELSE N'' END)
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
        SELECT y.TargetYear, y.TargetMonth, y.TCCode, y.PASCode, y.PASName, y.Target
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.TargetYear, x.TargetMonth, x.PASCode ORDER BY x.TCCode, x.PASName, x.Target) AS RN
              FROM (SELECT
               CASE WHEN TRY_CAST(s.TargetYear AS FLOAT) = FLOOR(TRY_CAST(s.TargetYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetYear AS FLOAT) AS INT) END AS TargetYear,
               CASE WHEN TRY_CAST(s.TargetMonth AS FLOAT) = FLOOR(TRY_CAST(s.TargetMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.TargetMonth AS FLOAT) AS INT) END AS TargetMonth,
               s.TCCode AS TCCode,
               s.PASCode AS PASCode,
               s.PASName AS PASName,
               COALESCE(TRY_CAST(s.Target AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.Target AS FLOAT) AS DECIMAL(18, 4))) AS Target
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F AS t WHERE t.TargetYear = s.TargetYear AND t.TargetMonth = s.TargetMonth AND t.PASCode = s.PASCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_PRODUCTIVITY_TARGET_PAS', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F
        SET    TCCode = s.TCCode,
               PASName = s.PASName,
               Target = s.Target,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.TargetYear = s.TargetYear AND DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.TargetMonth = s.TargetMonth AND DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.PASCode = s.PASCode
          AND (   DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.IsDeleted = 1
               OR DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.TCCode <> s.TCCode OR (DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.TCCode IS NULL AND s.TCCode IS NOT NULL) OR (DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.TCCode IS NOT NULL AND s.TCCode IS NULL)
               OR DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.PASName <> s.PASName OR (DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.PASName IS NULL AND s.PASName IS NOT NULL) OR (DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.PASName IS NOT NULL AND s.PASName IS NULL)
               OR DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.Target <> s.Target OR (DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.Target IS NULL AND s.Target IS NOT NULL) OR (DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.Target IS NOT NULL AND s.Target IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.TargetYear = DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.TargetYear AND s.TargetMonth = DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.TargetMonth AND s.PASCode = DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F.PASCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F
              (TargetYear, TargetMonth, TCCode, PASCode, PASName, Target, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.TargetYear, s.TargetMonth, s.TCCode, s.PASCode, s.PASName, s.Target, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F AS t WHERE t.TargetYear = s.TargetYear AND t.TargetMonth = s.TargetMonth AND t.PASCode = s.PASCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_PRODUCTIVITY_TARGET_PAS - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_PRODUCTIVITY_TARGET_PAS', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
/* =====================================================================
   Đồng bộ STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS -> DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
   Nguồn STG       : ADF copy file Excel "02. RAW DATA\Tồn kho PA App - SFA.xlsx", sheet "Tồn kho SFA-PA App"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : ReportYear, ReportMonth, OutletCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY;
GO
CREATE PROC ADF.MERGE_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.ReportYear, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 3) = N'Năm' AND s.ReportYear IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.ReportMonth, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 5) = N'Tháng' AND s.ReportMonth IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.OutletCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 14) = N'MãđiểmbánPAApp' AND s.OutletCode IS NOT NULL);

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
               CASE WHEN s.ProvinceName LIKE N'#N/A%' OR s.ProvinceName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ProvinceName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ProvinceName,
               CASE WHEN s.OutletCode LIKE N'#N/A%' OR s.OutletCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.OutletCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS OutletCode,
               CASE WHEN s.RefOutletCode LIKE N'#N/A%' OR s.RefOutletCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.RefOutletCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS RefOutletCode,
               CASE WHEN s.OutletName LIKE N'#N/A%' OR s.OutletName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.OutletName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS OutletName,
               CASE WHEN s.PASCode LIKE N'#N/A%' OR s.PASCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASCode,
               CASE WHEN s.PASName LIKE N'#N/A%' OR s.PASName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PASName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PASName,
               CASE WHEN s.PALCode LIKE N'#N/A%' OR s.PALCode IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALCode, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALCode,
               CASE WHEN s.PALName LIKE N'#N/A%' OR s.PALName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PALName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PALName,
               CASE WHEN s.SBCStock LIKE N'#N/A%' OR s.SBCStock IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.SBCStock, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS SBCStock,
               CASE WHEN s.CompetitorStock LIKE N'#N/A%' OR s.CompetitorStock IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CompetitorStock, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CompetitorStock
        FROM   STG.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_FS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.ReportYear)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ReportMonth)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SalesAreaName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ProvinceName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.OutletCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.RefOutletCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.OutletName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PALName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SBCStock)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CompetitorStock)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE ReportYear IS NULL OR ReportMonth IS NULL OR OutletCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (ReportYear, ReportMonth, OutletCode).', 1;
        END

        SET @Step = N'Kiểm tra kiểu dữ liệu';

        SET @Bad = (SELECT CONCAT(N'',
                               CASE WHEN MAX(CASE WHEN s.ReportYear IS NOT NULL AND (CASE WHEN TRY_CAST(s.ReportYear AS FLOAT) = FLOOR(TRY_CAST(s.ReportYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportYear AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ReportYear (vd "' + MAX(CASE WHEN s.ReportYear IS NOT NULL AND (CASE WHEN TRY_CAST(s.ReportYear AS FLOAT) = FLOOR(TRY_CAST(s.ReportYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportYear AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.ReportYear, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ReportMonth IS NOT NULL AND ((CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END) IS NULL OR (CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END) NOT BETWEEN 1 AND 12) THEN 1 ELSE 0 END) = 1 THEN N'ReportMonth (vd "' + MAX(CASE WHEN s.ReportMonth IS NOT NULL AND ((CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END) IS NULL OR (CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END) NOT BETWEEN 1 AND 12) THEN LEFT(s.ReportMonth, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.SBCStock IS NOT NULL AND (COALESCE(TRY_CAST(s.SBCStock AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.SBCStock AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'SBCStock (vd "' + MAX(CASE WHEN s.SBCStock IS NOT NULL AND (COALESCE(TRY_CAST(s.SBCStock AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.SBCStock AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN LEFT(s.SBCStock, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.CompetitorStock IS NOT NULL AND (COALESCE(TRY_CAST(s.CompetitorStock AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.CompetitorStock AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'CompetitorStock (vd "' + MAX(CASE WHEN s.CompetitorStock IS NOT NULL AND (COALESCE(TRY_CAST(s.CompetitorStock AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.CompetitorStock AS FLOAT) AS DECIMAL(18, 4)))) IS NULL THEN LEFT(s.CompetitorStock, 50) END) + N'"); ' ELSE N'' END)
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
        SELECT y.ReportYear, y.ReportMonth, y.SalesAreaName, y.ProvinceName, y.OutletCode, y.RefOutletCode, y.OutletName, y.PASCode, y.PASName, y.PALCode, y.PALName, y.SBCStock, y.CompetitorStock
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.ReportYear, x.ReportMonth, x.OutletCode ORDER BY x.SalesAreaName, x.ProvinceName, x.RefOutletCode, x.OutletName, x.PASCode, x.PASName, x.PALCode, x.PALName, x.SBCStock, x.CompetitorStock) AS RN
              FROM (SELECT
               CASE WHEN TRY_CAST(s.ReportYear AS FLOAT) = FLOOR(TRY_CAST(s.ReportYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportYear AS FLOAT) AS INT) END AS ReportYear,
               CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END AS ReportMonth,
               s.SalesAreaName AS SalesAreaName,
               s.ProvinceName AS ProvinceName,
               s.OutletCode AS OutletCode,
               s.RefOutletCode AS RefOutletCode,
               s.OutletName AS OutletName,
               s.PASCode AS PASCode,
               s.PASName AS PASName,
               s.PALCode AS PALCode,
               s.PALName AS PALName,
               COALESCE(TRY_CAST(s.SBCStock AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.SBCStock AS FLOAT) AS DECIMAL(18, 4))) AS SBCStock,
               COALESCE(TRY_CAST(s.CompetitorStock AS DECIMAL(18, 4)), TRY_CAST(TRY_CAST(s.CompetitorStock AS FLOAT) AS DECIMAL(18, 4))) AS CompetitorStock
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F AS t WHERE t.ReportYear = s.ReportYear AND t.ReportMonth = s.ReportMonth AND t.OutletCode = s.OutletCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
        SET    SalesAreaName = s.SalesAreaName,
               ProvinceName = s.ProvinceName,
               RefOutletCode = s.RefOutletCode,
               OutletName = s.OutletName,
               PASCode = s.PASCode,
               PASName = s.PASName,
               PALCode = s.PALCode,
               PALName = s.PALName,
               SBCStock = s.SBCStock,
               CompetitorStock = s.CompetitorStock,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.ReportYear = s.ReportYear AND DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.ReportMonth = s.ReportMonth AND DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.OutletCode = s.OutletCode
          AND (   DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.IsDeleted = 1
               OR DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.SalesAreaName <> s.SalesAreaName OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.SalesAreaName IS NULL AND s.SalesAreaName IS NOT NULL) OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.SalesAreaName IS NOT NULL AND s.SalesAreaName IS NULL)
               OR DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.ProvinceName <> s.ProvinceName OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.ProvinceName IS NULL AND s.ProvinceName IS NOT NULL) OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.ProvinceName IS NOT NULL AND s.ProvinceName IS NULL)
               OR DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.RefOutletCode <> s.RefOutletCode OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.RefOutletCode IS NULL AND s.RefOutletCode IS NOT NULL) OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.RefOutletCode IS NOT NULL AND s.RefOutletCode IS NULL)
               OR DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.OutletName <> s.OutletName OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.OutletName IS NULL AND s.OutletName IS NOT NULL) OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.OutletName IS NOT NULL AND s.OutletName IS NULL)
               OR DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PASCode <> s.PASCode OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PASCode IS NULL AND s.PASCode IS NOT NULL) OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PASCode IS NOT NULL AND s.PASCode IS NULL)
               OR DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PASName <> s.PASName OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PASName IS NULL AND s.PASName IS NOT NULL) OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PASName IS NOT NULL AND s.PASName IS NULL)
               OR DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PALCode <> s.PALCode OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PALCode IS NULL AND s.PALCode IS NOT NULL) OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PALCode IS NOT NULL AND s.PALCode IS NULL)
               OR DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PALName <> s.PALName OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PALName IS NULL AND s.PALName IS NOT NULL) OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.PALName IS NOT NULL AND s.PALName IS NULL)
               OR DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.SBCStock <> s.SBCStock OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.SBCStock IS NULL AND s.SBCStock IS NOT NULL) OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.SBCStock IS NOT NULL AND s.SBCStock IS NULL)
               OR DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.CompetitorStock <> s.CompetitorStock OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.CompetitorStock IS NULL AND s.CompetitorStock IS NOT NULL) OR (DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.CompetitorStock IS NOT NULL AND s.CompetitorStock IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.ReportYear = DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.ReportYear AND s.ReportMonth = DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.ReportMonth AND s.OutletCode = DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F.OutletCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
              (ReportYear, ReportMonth, SalesAreaName, ProvinceName, OutletCode, RefOutletCode, OutletName, PASCode, PASName, PALCode, PALName, SBCStock, CompetitorStock, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.ReportYear, s.ReportMonth, s.SalesAreaName, s.ProvinceName, s.OutletCode, s.RefOutletCode, s.OutletName, s.PASCode, s.PASName, s.PALCode, s.PALName, s.SBCStock, s.CompetitorStock, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F AS t WHERE t.ReportYear = s.ReportYear AND t.ReportMonth = s.ReportMonth AND t.OutletCode = s.OutletCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
/* =====================================================================
   Đồng bộ STG.PA_EXC_TRACKING_CALL_PAL_FS -> DWH.PA_EXC_TRACKING_CALL_PAL_F
   Nguồn STG       : ADF copy file Excel "02. RAW DATA\Tracking Call.xlsx", sheet "Tracking Call PAL"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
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
/* =====================================================================
   Đồng bộ STG.PA_EXC_TRACKING_CALL_PAS_FS -> DWH.PA_EXC_TRACKING_CALL_PAS_F
   Nguồn STG       : ADF copy file Excel "02. RAW DATA\Tracking Call.xlsx", sheet "Tracking Call PAS"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : ReportYear, ReportMonth, PASCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_TRACKING_CALL_PAS', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_TRACKING_CALL_PAS;
GO
CREATE PROC ADF.MERGE_PA_EXC_TRACKING_CALL_PAS @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_TRACKING_CALL_PAS_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.ReportYear, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 3) = N'Năm' AND s.ReportYear IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.ReportMonth, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 5) = N'Tháng' AND s.ReportMonth IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.PASCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 7) = N'PASCode' AND s.PASCode IS NOT NULL);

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
               CASE WHEN s.AvgInstoreMinutesPerCall LIKE N'#N/A%' OR s.AvgInstoreMinutesPerCall IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.AvgInstoreMinutesPerCall, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS AvgInstoreMinutesPerCall,
               CASE WHEN s.ShortCallCount LIKE N'#N/A%' OR s.ShortCallCount IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ShortCallCount, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ShortCallCount,
               CASE WHEN s.ShortCallRate LIKE N'#N/A%' OR s.ShortCallRate IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ShortCallRate, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ShortCallRate,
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
        FROM   STG.PA_EXC_TRACKING_CALL_PAS_FS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.ReportYear)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ReportMonth)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.SalesAreaName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASCode)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PASName)), N'') <> N''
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
                OR COALESCE(LTRIM(RTRIM(s.AvgInstoreMinutesPerCall)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ShortCallCount)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ShortCallRate)), N'') <> N''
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

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE ReportYear IS NULL OR ReportMonth IS NULL OR PASCode IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (ReportYear, ReportMonth, PASCode).', 1;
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
                               CASE WHEN MAX(CASE WHEN s.AvgInstoreMinutesPerCall IS NOT NULL AND (COALESCE(TRY_CAST(s.AvgInstoreMinutesPerCall AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgInstoreMinutesPerCall AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'AvgInstoreMinutesPerCall (vd "' + MAX(CASE WHEN s.AvgInstoreMinutesPerCall IS NOT NULL AND (COALESCE(TRY_CAST(s.AvgInstoreMinutesPerCall AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgInstoreMinutesPerCall AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.AvgInstoreMinutesPerCall, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ShortCallCount IS NOT NULL AND (CASE WHEN TRY_CAST(s.ShortCallCount AS FLOAT) = FLOOR(TRY_CAST(s.ShortCallCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ShortCallCount AS FLOAT) AS INT) END) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ShortCallCount (vd "' + MAX(CASE WHEN s.ShortCallCount IS NOT NULL AND (CASE WHEN TRY_CAST(s.ShortCallCount AS FLOAT) = FLOOR(TRY_CAST(s.ShortCallCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ShortCallCount AS FLOAT) AS INT) END) IS NULL THEN LEFT(s.ShortCallCount, 50) END) + N'"); ' ELSE N'' END,
                               CASE WHEN MAX(CASE WHEN s.ShortCallRate IS NOT NULL AND (COALESCE(TRY_CAST(s.ShortCallRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.ShortCallRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN 1 ELSE 0 END) = 1 THEN N'ShortCallRate (vd "' + MAX(CASE WHEN s.ShortCallRate IS NOT NULL AND (COALESCE(TRY_CAST(s.ShortCallRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.ShortCallRate AS FLOAT) AS DECIMAL(18, 6)))) IS NULL THEN LEFT(s.ShortCallRate, 50) END) + N'"); ' ELSE N'' END,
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
        SELECT y.ReportYear, y.ReportMonth, y.SalesAreaName, y.PASCode, y.PASName, y.Status, y.RequiredVisitRate, y.TargetCall, y.ActualCall, y.CallAchievementRate, y.AvgCallPerDay, y.LowCallDays, y.LowCallDaysRate, y.TotalMarketHours, y.CallDays, y.AvgHoursPerDay, y.LowHourDays, y.LowHourDaysRate, y.TotalInstoreHours, y.AvgInstoreMinutesPerCall, y.ShortCallCount, y.ShortCallRate, y.TravelHours, y.AvgMinutesPerCall, y.VisitedRate, y.ManagedCount, y.VisitedCount, y.Criteria1Passed, y.Criteria2Passed, y.Criteria3Passed, y.Criteria4Passed, y.Criteria5Passed, y.Criteria6Passed, y.MonthlyResultRate, y.TotalCriteria
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.ReportYear, x.ReportMonth, x.PASCode ORDER BY x.SalesAreaName, x.PASName, x.Status, x.RequiredVisitRate, x.TargetCall, x.ActualCall, x.CallAchievementRate, x.AvgCallPerDay, x.LowCallDays, x.LowCallDaysRate, x.TotalMarketHours, x.CallDays, x.AvgHoursPerDay, x.LowHourDays, x.LowHourDaysRate, x.TotalInstoreHours, x.AvgInstoreMinutesPerCall, x.ShortCallCount, x.ShortCallRate, x.TravelHours, x.AvgMinutesPerCall, x.VisitedRate, x.ManagedCount, x.VisitedCount, x.Criteria1Passed, x.Criteria2Passed, x.Criteria3Passed, x.Criteria4Passed, x.Criteria5Passed, x.Criteria6Passed, x.MonthlyResultRate, x.TotalCriteria) AS RN
              FROM (SELECT
               CASE WHEN TRY_CAST(s.ReportYear AS FLOAT) = FLOOR(TRY_CAST(s.ReportYear AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportYear AS FLOAT) AS INT) END AS ReportYear,
               CASE WHEN TRY_CAST(s.ReportMonth AS FLOAT) = FLOOR(TRY_CAST(s.ReportMonth AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ReportMonth AS FLOAT) AS INT) END AS ReportMonth,
               s.SalesAreaName AS SalesAreaName,
               s.PASCode AS PASCode,
               s.PASName AS PASName,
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
               COALESCE(TRY_CAST(s.AvgInstoreMinutesPerCall AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.AvgInstoreMinutesPerCall AS FLOAT) AS DECIMAL(18, 6))) AS AvgInstoreMinutesPerCall,
               CASE WHEN TRY_CAST(s.ShortCallCount AS FLOAT) = FLOOR(TRY_CAST(s.ShortCallCount AS FLOAT)) THEN TRY_CAST(TRY_CAST(s.ShortCallCount AS FLOAT) AS INT) END AS ShortCallCount,
               COALESCE(TRY_CAST(s.ShortCallRate AS DECIMAL(18, 6)), TRY_CAST(TRY_CAST(s.ShortCallRate AS FLOAT) AS DECIMAL(18, 6))) AS ShortCallRate,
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
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_TRACKING_CALL_PAS_F AS t WHERE t.ReportYear = s.ReportYear AND t.ReportMonth = s.ReportMonth AND t.PASCode = s.PASCode));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_TRACKING_CALL_PAS', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
        UPDATE DWH.PA_EXC_TRACKING_CALL_PAS_F
        SET    SalesAreaName = s.SalesAreaName,
               PASName = s.PASName,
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
               AvgInstoreMinutesPerCall = s.AvgInstoreMinutesPerCall,
               ShortCallCount = s.ShortCallCount,
               ShortCallRate = s.ShortCallRate,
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
        WHERE  DWH.PA_EXC_TRACKING_CALL_PAS_F.ReportYear = s.ReportYear AND DWH.PA_EXC_TRACKING_CALL_PAS_F.ReportMonth = s.ReportMonth AND DWH.PA_EXC_TRACKING_CALL_PAS_F.PASCode = s.PASCode
          AND (   DWH.PA_EXC_TRACKING_CALL_PAS_F.IsDeleted = 1
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.SalesAreaName <> s.SalesAreaName OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.SalesAreaName IS NULL AND s.SalesAreaName IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.SalesAreaName IS NOT NULL AND s.SalesAreaName IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.PASName <> s.PASName OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.PASName IS NULL AND s.PASName IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.PASName IS NOT NULL AND s.PASName IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.Status <> s.Status OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Status IS NULL AND s.Status IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Status IS NOT NULL AND s.Status IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.RequiredVisitRate <> s.RequiredVisitRate OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.RequiredVisitRate IS NULL AND s.RequiredVisitRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.RequiredVisitRate IS NOT NULL AND s.RequiredVisitRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.TargetCall <> s.TargetCall OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.TargetCall IS NULL AND s.TargetCall IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.TargetCall IS NOT NULL AND s.TargetCall IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.ActualCall <> s.ActualCall OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.ActualCall IS NULL AND s.ActualCall IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.ActualCall IS NOT NULL AND s.ActualCall IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.CallAchievementRate <> s.CallAchievementRate OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.CallAchievementRate IS NULL AND s.CallAchievementRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.CallAchievementRate IS NOT NULL AND s.CallAchievementRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgCallPerDay <> s.AvgCallPerDay OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgCallPerDay IS NULL AND s.AvgCallPerDay IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgCallPerDay IS NOT NULL AND s.AvgCallPerDay IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.LowCallDays <> s.LowCallDays OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.LowCallDays IS NULL AND s.LowCallDays IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.LowCallDays IS NOT NULL AND s.LowCallDays IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.LowCallDaysRate <> s.LowCallDaysRate OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.LowCallDaysRate IS NULL AND s.LowCallDaysRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.LowCallDaysRate IS NOT NULL AND s.LowCallDaysRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.TotalMarketHours <> s.TotalMarketHours OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.TotalMarketHours IS NULL AND s.TotalMarketHours IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.TotalMarketHours IS NOT NULL AND s.TotalMarketHours IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.CallDays <> s.CallDays OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.CallDays IS NULL AND s.CallDays IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.CallDays IS NOT NULL AND s.CallDays IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgHoursPerDay <> s.AvgHoursPerDay OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgHoursPerDay IS NULL AND s.AvgHoursPerDay IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgHoursPerDay IS NOT NULL AND s.AvgHoursPerDay IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.LowHourDays <> s.LowHourDays OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.LowHourDays IS NULL AND s.LowHourDays IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.LowHourDays IS NOT NULL AND s.LowHourDays IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.LowHourDaysRate <> s.LowHourDaysRate OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.LowHourDaysRate IS NULL AND s.LowHourDaysRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.LowHourDaysRate IS NOT NULL AND s.LowHourDaysRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.TotalInstoreHours <> s.TotalInstoreHours OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.TotalInstoreHours IS NULL AND s.TotalInstoreHours IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.TotalInstoreHours IS NOT NULL AND s.TotalInstoreHours IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgInstoreMinutesPerCall <> s.AvgInstoreMinutesPerCall OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgInstoreMinutesPerCall IS NULL AND s.AvgInstoreMinutesPerCall IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgInstoreMinutesPerCall IS NOT NULL AND s.AvgInstoreMinutesPerCall IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.ShortCallCount <> s.ShortCallCount OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.ShortCallCount IS NULL AND s.ShortCallCount IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.ShortCallCount IS NOT NULL AND s.ShortCallCount IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.ShortCallRate <> s.ShortCallRate OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.ShortCallRate IS NULL AND s.ShortCallRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.ShortCallRate IS NOT NULL AND s.ShortCallRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.TravelHours <> s.TravelHours OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.TravelHours IS NULL AND s.TravelHours IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.TravelHours IS NOT NULL AND s.TravelHours IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgMinutesPerCall <> s.AvgMinutesPerCall OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgMinutesPerCall IS NULL AND s.AvgMinutesPerCall IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.AvgMinutesPerCall IS NOT NULL AND s.AvgMinutesPerCall IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.VisitedRate <> s.VisitedRate OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.VisitedRate IS NULL AND s.VisitedRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.VisitedRate IS NOT NULL AND s.VisitedRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.ManagedCount <> s.ManagedCount OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.ManagedCount IS NULL AND s.ManagedCount IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.ManagedCount IS NOT NULL AND s.ManagedCount IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.VisitedCount <> s.VisitedCount OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.VisitedCount IS NULL AND s.VisitedCount IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.VisitedCount IS NOT NULL AND s.VisitedCount IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria1Passed <> s.Criteria1Passed OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria1Passed IS NULL AND s.Criteria1Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria1Passed IS NOT NULL AND s.Criteria1Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria2Passed <> s.Criteria2Passed OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria2Passed IS NULL AND s.Criteria2Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria2Passed IS NOT NULL AND s.Criteria2Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria3Passed <> s.Criteria3Passed OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria3Passed IS NULL AND s.Criteria3Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria3Passed IS NOT NULL AND s.Criteria3Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria4Passed <> s.Criteria4Passed OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria4Passed IS NULL AND s.Criteria4Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria4Passed IS NOT NULL AND s.Criteria4Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria5Passed <> s.Criteria5Passed OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria5Passed IS NULL AND s.Criteria5Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria5Passed IS NOT NULL AND s.Criteria5Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria6Passed <> s.Criteria6Passed OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria6Passed IS NULL AND s.Criteria6Passed IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.Criteria6Passed IS NOT NULL AND s.Criteria6Passed IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.MonthlyResultRate <> s.MonthlyResultRate OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.MonthlyResultRate IS NULL AND s.MonthlyResultRate IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.MonthlyResultRate IS NOT NULL AND s.MonthlyResultRate IS NULL)
               OR DWH.PA_EXC_TRACKING_CALL_PAS_F.TotalCriteria <> s.TotalCriteria OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.TotalCriteria IS NULL AND s.TotalCriteria IS NOT NULL) OR (DWH.PA_EXC_TRACKING_CALL_PAS_F.TotalCriteria IS NOT NULL AND s.TotalCriteria IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_TRACKING_CALL_PAS_F
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.ReportYear = DWH.PA_EXC_TRACKING_CALL_PAS_F.ReportYear AND s.ReportMonth = DWH.PA_EXC_TRACKING_CALL_PAS_F.ReportMonth AND s.PASCode = DWH.PA_EXC_TRACKING_CALL_PAS_F.PASCode);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_TRACKING_CALL_PAS_F
              (ReportYear, ReportMonth, SalesAreaName, PASCode, PASName, Status, RequiredVisitRate, TargetCall, ActualCall, CallAchievementRate, AvgCallPerDay, LowCallDays, LowCallDaysRate, TotalMarketHours, CallDays, AvgHoursPerDay, LowHourDays, LowHourDaysRate, TotalInstoreHours, AvgInstoreMinutesPerCall, ShortCallCount, ShortCallRate, TravelHours, AvgMinutesPerCall, VisitedRate, ManagedCount, VisitedCount, Criteria1Passed, Criteria2Passed, Criteria3Passed, Criteria4Passed, Criteria5Passed, Criteria6Passed, MonthlyResultRate, TotalCriteria, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.ReportYear, s.ReportMonth, s.SalesAreaName, s.PASCode, s.PASName, s.Status, s.RequiredVisitRate, s.TargetCall, s.ActualCall, s.CallAchievementRate, s.AvgCallPerDay, s.LowCallDays, s.LowCallDaysRate, s.TotalMarketHours, s.CallDays, s.AvgHoursPerDay, s.LowHourDays, s.LowHourDaysRate, s.TotalInstoreHours, s.AvgInstoreMinutesPerCall, s.ShortCallCount, s.ShortCallRate, s.TravelHours, s.AvgMinutesPerCall, s.VisitedRate, s.ManagedCount, s.VisitedCount, s.Criteria1Passed, s.Criteria2Passed, s.Criteria3Passed, s.Criteria4Passed, s.Criteria5Passed, s.Criteria6Passed, s.MonthlyResultRate, s.TotalCriteria, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_TRACKING_CALL_PAS_F AS t WHERE t.ReportYear = s.ReportYear AND t.ReportMonth = s.ReportMonth AND t.PASCode = s.PASCode);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_TRACKING_CALL_PAS_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_TRACKING_CALL_PAS - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_TRACKING_CALL_PAS', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
/* =====================================================================
   Đồng bộ STG.PA_EXC_DASHBOARD_WORDING_DS -> DWH.PA_EXC_DASHBOARD_WORDING_D
   Nguồn STG       : ADF copy file Excel "01. MASTER DATA\PA_Dashboard_Wording.xlsx", sheet "WORDING_PBI"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : WordingID
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_EXC_DASHBOARD_WORDING', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_EXC_DASHBOARD_WORDING;
GO
CREATE PROC ADF.MERGE_PA_EXC_DASHBOARD_WORDING @PipelineRunId [NVARCHAR](100), @DeleteMissing [INT] AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Now      DATETIME2(0);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @Msg      NVARCHAR(2048);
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
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_DASHBOARD_WORDING_DS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.WordingID, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 10) = N'Wording_ID' AND s.WordingID IS NOT NULL);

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
               CASE WHEN s.WordingID LIKE N'#N/A%' OR s.WordingID IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.WordingID, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS WordingID,
               CASE WHEN s.Version LIKE N'#N/A%' OR s.Version IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.Version, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS Version,
               CASE WHEN s.KPI LIKE N'#N/A%' OR s.KPI IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.KPI, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS KPI,
               CASE WHEN s.PageName LIKE N'#N/A%' OR s.PageName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.PageName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS PageName,
               CASE WHEN s.ImageName LIKE N'#N/A%' OR s.ImageName IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ImageName, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ImageName,
               CASE WHEN s.CurrentText LIKE N'#N/A%' OR s.CurrentText IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.CurrentText, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS CurrentText,
               CASE WHEN s.FinalVI LIKE N'#N/A%' OR s.FinalVI IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.FinalVI, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS FinalVI,
               CASE WHEN s.FinalEN LIKE N'#N/A%' OR s.FinalEN IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.FinalEN, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS FinalEN,
               CASE WHEN s.ShortVI LIKE N'#N/A%' OR s.ShortVI IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ShortVI, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ShortVI,
               CASE WHEN s.ShortEN LIKE N'#N/A%' OR s.ShortEN IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.ShortEN, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS ShortEN,
               CASE WHEN s.DraftNote LIKE N'#N/A%' OR s.DraftNote IN (N'#REF!', N'#VALUE!', N'#NAME?', N'#DIV/0!') THEN NULL ELSE NULLIF(LTRIM(RTRIM(REPLACE(REPLACE(REPLACE(s.DraftNote, NCHAR(160), N' '), NCHAR(13) + NCHAR(10), NCHAR(10)), NCHAR(9), N' '))), N'') END AS DraftNote
        FROM   STG.PA_EXC_DASHBOARD_WORDING_DS AS s
        WHERE  (COALESCE(LTRIM(RTRIM(s.WordingID)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.Version)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.KPI)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.PageName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ImageName)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.CurrentText)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.FinalVI)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.FinalEN)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ShortVI)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.ShortEN)), N'') <> N''
                OR COALESCE(LTRIM(RTRIM(s.DraftNote)), N'') <> N'');

        SET @StgRows = (SELECT COUNT_BIG(*) FROM #Cln);

        IF @StgRows = 0
        BEGIN
            THROW 50002, N'STG không có dữ liệu.', 1;
        END

        SET @NullKeys = (SELECT COUNT_BIG(*) FROM #Cln WHERE WordingID IS NULL);

        IF @NullKeys > 0
        BEGIN
            THROW 50003, N'Có dòng trống cột khóa (WordingID).', 1;
        END

        SET @Step = N'Đổi kiểu, lọc trùng khóa';

        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT y.WordingID, y.Version, y.KPI, y.PageName, y.ImageName, y.CurrentText, y.FinalVI, y.FinalEN, y.ShortVI, y.ShortEN, y.DraftNote
        FROM (SELECT x.*, ROW_NUMBER() OVER (PARTITION BY x.WordingID ORDER BY x.Version, x.KPI, x.PageName, x.ImageName, x.CurrentText, x.FinalVI, x.FinalEN, x.ShortVI, x.ShortEN, x.DraftNote) AS RN
              FROM (SELECT
               s.WordingID AS WordingID,
               s.Version AS Version,
               s.KPI AS KPI,
               s.PageName AS PageName,
               s.ImageName AS ImageName,
               s.CurrentText AS CurrentText,
               s.FinalVI AS FinalVI,
               s.FinalEN AS FinalEN,
               s.ShortVI AS ShortVI,
               s.ShortEN AS ShortEN,
               s.DraftNote AS DraftNote
                    FROM #Cln AS s) AS x) AS y
        WHERE y.RN = 1;

        SET @SrcRows = (SELECT COUNT_BIG(*) FROM #Src);
        SET @DupRows = @StgRows - @SrcRows;
        SET @NewRows = (SELECT COUNT_BIG(*) FROM #Src AS s WHERE NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_DASHBOARD_WORDING_D AS t WHERE t.WordingID = s.WordingID));

        IF @DupRows > 0 AND OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
        BEGIN
            SET @Msg = N'Trùng khóa: dư ' + CAST(@DupRows AS NVARCHAR(20)) + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_DASHBOARD_WORDING', N'DUPLICATE', @Step, @StgRows, NULL, @DupRows, NULL, @Msg;
        END

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại. BIN2: đổi chữ hoa / thường cũng là thay đổi */
        UPDATE DWH.PA_EXC_DASHBOARD_WORDING_D
        SET    Version = s.Version,
               KPI = s.KPI,
               PageName = s.PageName,
               ImageName = s.ImageName,
               CurrentText = s.CurrentText,
               FinalVI = s.FinalVI,
               FinalEN = s.FinalEN,
               ShortVI = s.ShortVI,
               ShortEN = s.ShortEN,
               DraftNote = s.DraftNote,
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_EXC_DASHBOARD_WORDING_D.WordingID = s.WordingID
          AND (   DWH.PA_EXC_DASHBOARD_WORDING_D.IsDeleted = 1
               OR DWH.PA_EXC_DASHBOARD_WORDING_D.Version <> s.Version COLLATE Latin1_General_100_BIN2 OR (DWH.PA_EXC_DASHBOARD_WORDING_D.Version IS NULL AND s.Version IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_WORDING_D.Version IS NOT NULL AND s.Version IS NULL)
               OR DWH.PA_EXC_DASHBOARD_WORDING_D.KPI <> s.KPI COLLATE Latin1_General_100_BIN2 OR (DWH.PA_EXC_DASHBOARD_WORDING_D.KPI IS NULL AND s.KPI IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_WORDING_D.KPI IS NOT NULL AND s.KPI IS NULL)
               OR DWH.PA_EXC_DASHBOARD_WORDING_D.PageName <> s.PageName COLLATE Latin1_General_100_BIN2 OR (DWH.PA_EXC_DASHBOARD_WORDING_D.PageName IS NULL AND s.PageName IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_WORDING_D.PageName IS NOT NULL AND s.PageName IS NULL)
               OR DWH.PA_EXC_DASHBOARD_WORDING_D.ImageName <> s.ImageName COLLATE Latin1_General_100_BIN2 OR (DWH.PA_EXC_DASHBOARD_WORDING_D.ImageName IS NULL AND s.ImageName IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_WORDING_D.ImageName IS NOT NULL AND s.ImageName IS NULL)
               OR DWH.PA_EXC_DASHBOARD_WORDING_D.CurrentText <> s.CurrentText COLLATE Latin1_General_100_BIN2 OR (DWH.PA_EXC_DASHBOARD_WORDING_D.CurrentText IS NULL AND s.CurrentText IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_WORDING_D.CurrentText IS NOT NULL AND s.CurrentText IS NULL)
               OR DWH.PA_EXC_DASHBOARD_WORDING_D.FinalVI <> s.FinalVI COLLATE Latin1_General_100_BIN2 OR (DWH.PA_EXC_DASHBOARD_WORDING_D.FinalVI IS NULL AND s.FinalVI IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_WORDING_D.FinalVI IS NOT NULL AND s.FinalVI IS NULL)
               OR DWH.PA_EXC_DASHBOARD_WORDING_D.FinalEN <> s.FinalEN COLLATE Latin1_General_100_BIN2 OR (DWH.PA_EXC_DASHBOARD_WORDING_D.FinalEN IS NULL AND s.FinalEN IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_WORDING_D.FinalEN IS NOT NULL AND s.FinalEN IS NULL)
               OR DWH.PA_EXC_DASHBOARD_WORDING_D.ShortVI <> s.ShortVI COLLATE Latin1_General_100_BIN2 OR (DWH.PA_EXC_DASHBOARD_WORDING_D.ShortVI IS NULL AND s.ShortVI IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_WORDING_D.ShortVI IS NOT NULL AND s.ShortVI IS NULL)
               OR DWH.PA_EXC_DASHBOARD_WORDING_D.ShortEN <> s.ShortEN COLLATE Latin1_General_100_BIN2 OR (DWH.PA_EXC_DASHBOARD_WORDING_D.ShortEN IS NULL AND s.ShortEN IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_WORDING_D.ShortEN IS NOT NULL AND s.ShortEN IS NULL)
               OR DWH.PA_EXC_DASHBOARD_WORDING_D.DraftNote <> s.DraftNote COLLATE Latin1_General_100_BIN2 OR (DWH.PA_EXC_DASHBOARD_WORDING_D.DraftNote IS NULL AND s.DraftNote IS NOT NULL) OR (DWH.PA_EXC_DASHBOARD_WORDING_D.DraftNote IS NOT NULL AND s.DraftNote IS NULL) );

        IF @DeleteMissing = 1
        BEGIN
            SET @Step = N'Xóa mềm ở DWH';

            UPDATE DWH.PA_EXC_DASHBOARD_WORDING_D
            SET    IsDeleted = 1,
                   DeletedAt = @Now,
                   UpdatedAt = @Now
            WHERE  IsDeleted = 0
              AND  NOT EXISTS (SELECT 1 FROM #Src AS s WHERE s.WordingID = DWH.PA_EXC_DASHBOARD_WORDING_D.WordingID);
        END

        SET @Step = N'INSERT vào DWH';

        INSERT INTO DWH.PA_EXC_DASHBOARD_WORDING_D
              (WordingID, Version, KPI, PageName, ImageName, CurrentText, FinalVI, FinalEN, ShortVI, ShortEN, DraftNote, IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.WordingID, s.Version, s.KPI, s.PageName, s.ImageName, s.CurrentText, s.FinalVI, s.FinalEN, s.ShortVI, s.ShortEN, s.DraftNote, 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_EXC_DASHBOARD_WORDING_D AS t WHERE t.WordingID = s.WordingID);

        COMMIT TRAN;

        DROP TABLE #Cln;
        DROP TABLE #Src;

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_DASHBOARD_WORDING_D' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = LEFT(N'MERGE_PA_EXC_DASHBOARD_WORDING - ' + ISNULL(@Step, N'') + N': ' + ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định'), 2048);
        SET @ErrCode = ERROR_NUMBER();

        IF OBJECT_ID(N'ADF.PA_WRITE_LOG') IS NOT NULL
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_EXC_DASHBOARD_WORDING', N'ERROR', @Step, @StgRows, NULL, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;
    END CATCH
END
GO
/* =====================================================================
   Đồng bộ STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS -> DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
   Nguồn STG       : ADF copy file Excel "02. RAW DATA\Chỉ tiêu SOT Tháng 9.xlsx", sheet "Chỉ tiêu SOT"; cột ghép theo ADF.PA_JOB_COLUMN, dòng tiêu đề đã được ADF.PA_CHECK_EXCEL_HEADER kiểm tra và xóa.
   Khóa            : OutletCode
   Kiểm tra        : STG không còn dòng tiêu đề; khóa không trống; mọi giá trị đổi được kiểu.
                     Sai thì báo lỗi, không ghi gì vào DWH.
   @DeleteMissing  : 0 = chỉ thêm / cập nhật; 1 = xóa mềm thêm các dòng DWH không còn trong file, phạm vi: toàn bảng (DWH giống hệt file).
   Trùng khóa      : giữ 1 dòng, trả số dòng dư ở DupRows và ghi ADF.PA_LOG (nếu có proc ADF.PA_WRITE_LOG).
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */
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

        /* PA SDE EXCEL JOB đã so tiêu đề và xóa dòng tiêu đề (ADF.PA_CHECK_EXCEL_HEADER); còn dòng tiêu đề = chưa qua bước đó */
        SET @HdrRows = (SELECT COUNT_BIG(*) FROM STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS AS s WHERE LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.PASCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 7) = N'PASCode' AND s.PASCode IS NOT NULL AND LEFT(REPLACE(REPLACE(REPLACE(REPLACE(s.OutletCode, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), N' ', N''), 10) = N'OutletCode' AND s.OutletCode IS NOT NULL);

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

        /* Chỉ cập nhật dòng có thay đổi, hoặc từng bị xóa mềm nay xuất hiện lại */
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

        /* Kết quả, xem ở output của activity Run_Merge */
        SELECT N'DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F' AS TableName, @StgRows AS ExcelRows, @DupRows AS DupRows, @NewRows AS NewRows;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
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
