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
