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
