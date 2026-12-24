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
