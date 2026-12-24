/* =====================================================================
   ADF.PA_CHECK_EXCEL_HEADER : so dòng tiêu đề của file Excel (đã copy vào STG) với ADF.PA_JOB_COLUMN, rồi xóa dòng tiêu đề khỏi STG
   Gọi            : PA SDE EXCEL JOB, ngay sau bước Copy (retry = 0: chạy lần 2 thì STG không còn dòng tiêu đề).
   Tham số        : @JobId = JOB_ID của job SDE Excel (401, 402, ...).
   So tiêu đề     : bỏ khoảng trắng, xuống dòng, không phân biệt hoa thường (theo collation của database).
                    SRC_COLUMN kết thúc bằng dấu * -> chỉ cần tiêu đề bắt đầu bằng phần đứng trước dấu *.
   Kết quả        : khớp đủ cột -> xóa dòng tiêu đề và các dòng trống khỏi STG, còn lại dữ liệu để proc merge xử lý;
                                   không còn dòng nào -> PA SIL JOB bỏ qua merge;
                    lệch        -> THROW, nêu từng cột: chữ cái cột, tiêu đề cần có, tiêu đề đang có. STG giữ nguyên để tra.
   Tìm dòng tiêu đề: STG không có thứ tự dòng, nên lấy dòng khớp đúng vị trí nhiều nhất, sau đó là dòng chứa nhiều tiêu đề
                    mong đợi nhất (kể cả nằm sai cột).
   ===================================================================== */
IF OBJECT_ID(N'ADF.PA_CHECK_EXCEL_HEADER', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_CHECK_EXCEL_HEADER;
GO

CREATE PROC ADF.PA_CHECK_EXCEL_HEADER @JobId [INT] AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Tgt      NVARCHAR(128);
    DECLARE @ColCnt   INT;
    DECLARE @i        INT;
    DECLARE @n        NVARCHAR(10);
    DECLARE @ExcelCol NVARCHAR(3);
    DECLARE @SrcCol   NVARCHAR(500);
    DECLARE @StgCol   NVARCHAR(300);
    DECLARE @Exp      NVARCHAR(1000);
    DECLARE @Norm     NVARCHAR(1000);
    DECLARE @Cmp      NVARCHAR(1500);
    DECLARE @List     NVARCHAR(4000);
    DECLARE @SelCols  NVARCHAR(MAX);
    DECLARE @SumMatch NVARCHAR(MAX);
    DECLARE @SumAny   NVARCHAR(MAX);
    DECLARE @MsgExpr  NVARCHAR(MAX);
    DECLARE @DelCond  NVARCHAR(MAX);
    DECLARE @Blank    NVARCHAR(MAX);
    DECLARE @Sql      NVARCHAR(MAX);
    DECLARE @MatchCnt INT;
    DECLARE @AnyCnt   INT;
    DECLARE @Bad      NVARCHAR(4000);
    DECLARE @Msg      NVARCHAR(2048);

    SET @Tgt    = (SELECT MAX(TGT_TABLE) FROM ADF.PA_JOB WHERE JOB_ID = @JobId AND STAGE_GROUP = N'SDE' AND SRC_TYPE = N'EXCEL');
    SET @ColCnt = (SELECT COUNT(*) FROM ADF.PA_JOB_COLUMN WHERE JOB_ID = @JobId);

    IF @Tgt IS NULL OR @Tgt NOT LIKE N'STG.%' OR OBJECT_ID(@Tgt) IS NULL
        THROW 50040, N'Không tìm thấy job SDE Excel, hoặc TGT_TABLE không phải bảng STG có thật.', 1;

    IF @ColCnt = 0
        THROW 50041, N'Job Excel chưa khai mapping trong ADF.PA_JOB_COLUMN.', 1;

    /* 1. Cột cần kiểm tra, đánh số theo thứ tự cột Excel */
    IF OBJECT_ID(N'tempdb..#Col') IS NOT NULL DROP TABLE #Col;
    CREATE TABLE #Col
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT UPPER(LTRIM(RTRIM(EXCEL_COL))) AS EXCEL_COL,
           LTRIM(RTRIM(SRC_COLUMN))       AS SRC_COLUMN,
           LTRIM(RTRIM(STG_COLUMN))       AS STG_COLUMN,
           CAST(ROW_NUMBER() OVER (ORDER BY LEN(LTRIM(RTRIM(EXCEL_COL))), UPPER(LTRIM(RTRIM(EXCEL_COL))), STG_COLUMN) AS INT) AS RN
    FROM   ADF.PA_JOB_COLUMN
    WHERE  JOB_ID = @JobId;

    /* 2. Ghép câu lệnh: C<n> = ô đã bỏ khoảng trắng, R<n> = ô gốc */
    SET @i        = 1;
    SET @List     = N'|';
    SET @SelCols  = N'';
    SET @SumMatch = N'0';
    SET @SumAny   = N'0';
    SET @MsgExpr  = N'CAST(N'''' AS NVARCHAR(MAX))';
    SET @DelCond  = N'1 = 1';
    SET @Blank    = N'1 = 1';

    WHILE @i <= @ColCnt
    BEGIN
        SET @n        = CAST(@i AS NVARCHAR(10));
        SET @ExcelCol = (SELECT MAX(EXCEL_COL)  FROM #Col WHERE RN = @i);
        SET @SrcCol   = (SELECT MAX(SRC_COLUMN) FROM #Col WHERE RN = @i);
        SET @StgCol   = (SELECT MAX(STG_COLUMN) FROM #Col WHERE RN = @i);
        SET @StgCol   = N'[' + REPLACE(@StgCol, N']', N']]') + N']';

        SET @Exp  = REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(@SrcCol, NCHAR(13), N''), NCHAR(10), N''), NCHAR(160), N''), NCHAR(9), N''), N' ', N'');
        SET @Norm = N'REPLACE(REPLACE(REPLACE(REPLACE(REPLACE(ISNULL(' + @StgCol + N', N''''), NCHAR(13), N''''), NCHAR(10), N''''), NCHAR(160), N''''), NCHAR(9), N''''), N'' '', N'''')';

        /* @@ được thay bằng C<n> hoặc biểu thức đầy đủ */
        IF RIGHT(@Exp, 1) = N'*'
        BEGIN
            SET @Exp = LEFT(@Exp, LEN(@Exp) - 1);
            SET @Cmp = N'LEFT(@@, ' + CAST(LEN(@Exp) AS NVARCHAR(10)) + N') = N''' + REPLACE(@Exp, N'''', N'''''') + N'''';
        END
        ELSE
            SET @Cmp = N'@@ = N''' + REPLACE(@Exp, N'''', N'''''') + N'''';

        SET @List     = LEFT(@List + @Exp + N'|', 4000);
        SET @SelCols  = @SelCols + @Norm + N' AS C' + @n + N', ' + @StgCol + N' AS R' + @n + N', ';
        SET @SumMatch = @SumMatch + N' + CASE WHEN ' + REPLACE(@Cmp, N'@@', N'C' + @n) + N' THEN 1 ELSE 0 END';
        SET @SumAny   = @SumAny + N' + CASE WHEN C' + @n + N' <> N'''' AND CHARINDEX(N''|'' + C' + @n + N' + N''|'', L) > 0 THEN 1 ELSE 0 END';
        SET @MsgExpr  = @MsgExpr + N' + CASE WHEN ' + REPLACE(@Cmp, N'@@', N'C' + @n) + N' THEN N'''' ELSE N''Cột ' + @ExcelCol
                      + N': cần "' + REPLACE(LEFT(@SrcCol, 80), N'''', N'''''') + N'", đang là "'' + '
                      + N'LEFT(REPLACE(REPLACE(ISNULL(R' + @n + N', N''(trống)''), NCHAR(13), N''''), NCHAR(10), N'' ''), 60) + N''"; '' END';
        SET @DelCond  = @DelCond + N' AND ' + REPLACE(@Cmp, N'@@', @Norm);
        SET @Blank    = @Blank + N' AND ' + @Norm + N' = N''''';
        SET @i        = @i + 1;
    END

    /* 3. Chọn dòng giống tiêu đề nhất */
    IF OBJECT_ID(N'tempdb..#Res') IS NOT NULL DROP TABLE #Res;
    CREATE TABLE #Res
    (
        MATCH_CNT INT            NULL,
        ANY_CNT   INT            NULL,
        MSG       NVARCHAR(4000) NULL
    )
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );

    SET @Sql = N'INSERT INTO #Res (MATCH_CNT, ANY_CNT, MSG)
SELECT z.MATCH_CNT, z.ANY_CNT, z.MSG
FROM  (SELECT TOP 1 y.MATCH_CNT, y.ANY_CNT, y.MSG
       FROM  (SELECT ' + @SumMatch + N' AS MATCH_CNT, ' + @SumAny + N' AS ANY_CNT, LEFT(' + @MsgExpr + N', 4000) AS MSG
              FROM  (SELECT ' + @SelCols + N'N''' + REPLACE(@List, N'''', N'''''') + N''' AS L FROM ' + @Tgt + N') AS x) AS y
       ORDER BY y.MATCH_CNT DESC, y.ANY_CNT DESC) AS z;';
    EXEC (@Sql);

    SET @MatchCnt = (SELECT MAX(MATCH_CNT) FROM #Res);
    SET @AnyCnt   = (SELECT MAX(ANY_CNT) FROM #Res);
    SET @Bad      = (SELECT MAX(MSG) FROM #Res);

    DROP TABLE #Res;
    DROP TABLE #Col;

    IF @MatchCnt IS NULL
        THROW 50042, N'Sheet không có dữ liệu: kiểm tra SRC_SHEET, SRC_START_CELL trong ADF.PA_JOB.', 1;

    IF @MatchCnt < @ColCnt AND @MatchCnt = 0 AND @AnyCnt = 0
        THROW 50043, N'Không tìm thấy dòng tiêu đề: kiểm tra SRC_SHEET, SRC_START_CELL trong ADF.PA_JOB (ô bắt đầu phải nằm ở dòng tiêu đề).', 1;

    IF @MatchCnt < @ColCnt
    BEGIN
        SET @Msg = LEFT(N'Tiêu đề Excel lệch ' + CAST(@ColCnt - @MatchCnt AS NVARCHAR(10)) + N'/' + CAST(@ColCnt AS NVARCHAR(10))
                        + N' cột so với ADF.PA_JOB_COLUMN. ' + ISNULL(@Bad, N''), 2000);
        THROW 50044, @Msg, 1;
    END

    /* 4. Khớp đủ: xóa dòng tiêu đề và dòng trống mọi cột, STG chỉ còn dữ liệu */
    SET @Sql = N'DELETE FROM ' + @Tgt + N' WHERE (' + @DelCond + N') OR (' + @Blank + N');';
    EXEC (@Sql);
END
GO
