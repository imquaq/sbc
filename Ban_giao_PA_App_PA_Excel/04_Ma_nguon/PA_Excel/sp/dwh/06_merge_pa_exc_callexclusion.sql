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
