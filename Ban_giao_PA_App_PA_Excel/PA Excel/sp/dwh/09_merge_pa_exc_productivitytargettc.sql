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
