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
