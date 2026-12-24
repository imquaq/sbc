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
