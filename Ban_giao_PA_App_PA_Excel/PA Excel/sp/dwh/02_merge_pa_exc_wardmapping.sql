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
