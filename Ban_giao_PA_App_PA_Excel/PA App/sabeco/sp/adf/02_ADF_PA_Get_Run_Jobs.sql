/* =====================================================================
   ADF.PA_GET_RUN_JOBS : lấy các job cần chạy của 1 giai đoạn (SDE / SIL) trong lần chạy @RunId
   Gọi            : Lookup (firstRowOnly = false) trong PA SDE MASTER / PA SIL MASTER.
   Điều kiện lấy  : yêu cầu STATUS = PENDING, IS_ACTIVE_FLG = 1, job IS_ACTIVE_FLG = 1, job STAGE_GROUP = @StageGroup.
                    SDE: yêu cầu RUN_DATE = hôm nay; mỗi bảng đích (TGT_TABLE) lấy 1 yêu cầu cũ nhất - các job cùng ghi 1 bảng STG
                         (vd job thường và job chốt tháng trước) chạy lần lượt qua các lần chạy.
                    SIL: lấy theo @RunId, không lọc theo hôm nay: job SDE đi cặp (JOB_ID - 100) đã DONE với
                         RUN_ID = @RunId -> lấy 1 yêu cầu SIL PENDING của job, cùng RUN_DATE với yêu cầu SDE; ưu tiên yêu cầu cùng
                         FROM_DATE, TO_DATE, CYCLE, không có thì lấy cũ nhất và ghi lại 3 cột đó theo SDE.
                         Lần chạy vắt qua 0h vẫn ghép đúng cặp. SDE lỗi hoặc chưa chạy -> SIL chờ lần sau.
                    @RunId phải là RunId của PA MASTER PIPELINE, dùng chung cho cả SDE và SIL.
                    @RequestedBy: rỗng -> lấy mọi yêu cầu trừ yêu cầu của PA MANUAL PIPELINE (REQUESTED_BY bắt đầu bằng "PIPELINE:");
                         "PIPELINE:<RunId>" -> chỉ lấy yêu cầu của lần chạy tay đó, SIL ghép với SDE đúng cặp theo REQUESTED_AT.
                         Các bước kiểm tra lỗi (1, 1b, 1c, 1e) cũng chỉ xét những yêu cầu này.
   Việc làm       : FROM_DATE > TO_DATE -> FAILED, không trả về;
                    job không có SRC_QUERY (trừ job SDE Excel) -> FAILED, không trả về;
                    SDE cấu hình nguồn sai (SRC_TYPE, SRC_PATH, SRC_FILE, SRC_SHEET, SRC_START_CELL, ADF.PA_JOB_COLUMN)
                      -> FAILED, nêu rõ thiếu / sai gì, không trả về;
                    SDE có JOB_TYPE không đúng, hoặc JOB_TYPE = MONTH mà CYCLE trống / sai -> FAILED, không trả về;
                    yêu cầu lấy được -> STATUS = RUNNING, RUN_ID = @RunId (chỉ khi vẫn còn PENDING lúc cập nhật);
                    chỉ trả về yêu cầu RUNNING có RUN_ID = @RunId, để 2 lần chạy song song (vd Debug khi trigger
                    đang chạy) không cùng nhận 1 yêu cầu. Không chặn tuyệt đối: vẫn không nên Debug khi trigger bật.
                    trả về thông tin job + SRC_QUERY đã thay token:
                      {FromDate} <- FROM_DATE (yyyy-MM-dd), {ToDate} <- TO_DATE (yyyy-MM-dd);
                      {Cycle}    <- CYCLE (yyyyMM);
                      NULL -> chuỗi rỗng (câu truy vấn / proc tự lấy mặc định);
                      {RunId}    <- @RunId.
                    và (chỉ dùng cho SDE) SRC_TYPE, SRC_PATH, SRC_FILE, SRC_SHEET, SRC_START_CELL,
                    FILE_NO = 1 ở job đầu tiên của mỗi file Excel (nhiều sheet chung 1 file): pipeline dựa vào đó để biết các SRC_PATH cần copy vào thư mục ngày;
                    LOADED_FILE_KEY (chỉ SDE Excel) = "SRC_PATH/SRC_FILE|giờ sửa file" của lần nạp thành công gần nhất: pipeline so với file gốc
                      hiện tại, trùng thì bỏ qua job (ADF.PA_SKIP_RUN_REQUEST). Trả về chuỗi rỗng = luôn nạp, khi: chưa nạp lần nào; yêu cầu tay
                      (REQUEST_TYPE khác SCHEDULE); cấu hình job SDE, SIL hoặc ADF.PA_JOB_COLUMN có UPDATED_AT từ LOADED_AT trở đi;
                    TRANSLATOR = JSON mapping cột cho activity Copy, dựng từ ADF.PA_JOB_COLUMN:
                      EXCEL : ghép theo vị trí cột (EXCEL_COL tính từ cột của SRC_START_CELL);
                      PA_APP: có khai mapping -> ghép SRC_COLUMN (tên cột trả về) với STG_COLUMN; không khai -> ghép theo tên.
                    Pipeline: SDE PA_APP -> PA SDE JOB: Copy, sqlReaderQuery = SRC_QUERY (SELECT hoặc EXEC trên PA App);
                              SDE EXCEL  -> PA SDE EXCEL JOB: Copy từ file Excel trên Blob;
                              SIL -> activity Script trên Synapse, text = SRC_QUERY (EXEC proc merge).
   ===================================================================== */
IF OBJECT_ID(N'ADF.PA_GET_RUN_JOBS', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_GET_RUN_JOBS;
GO

CREATE PROC ADF.PA_GET_RUN_JOBS @StageGroup [NVARCHAR](10), @RunId [NVARCHAR](100), @RequestedBy [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Today DATE;
    DECLARE @Now   DATETIME2(0);
    DECLARE @i      INT;
    DECLARE @MaxCol INT;
    SET @Today = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);
    SET @Now   = SYSDATETIME();
    SET @RequestedBy = ISNULL(@RequestedBy, N'');

    /* 1. Yêu cầu có khoảng ngày sai -> FAILED */
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'FAILED',
           RUN_ID        = @RunId,
           FINISHED_AT   = @Now,
           MESSAGE       = N'Lỗi: FROM_DATE lớn hơn TO_DATE',
           UPDATED_AT    = @Now
    FROM   ADF.PA_JOB AS j
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
      AND  j.STAGE_GROUP = @StageGroup
      AND  ADF.PA_RUN_REQUEST.RUN_DATE = @Today
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING'
      AND  ((@RequestedBy = N'' AND ADF.PA_RUN_REQUEST.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR ADF.PA_RUN_REQUEST.REQUESTED_BY = @RequestedBy)
      AND  ADF.PA_RUN_REQUEST.FROM_DATE > ADF.PA_RUN_REQUEST.TO_DATE;

    /* 1b. Job không có câu lệnh -> FAILED */
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'FAILED',
           RUN_ID        = @RunId,
           FINISHED_AT   = @Now,
           MESSAGE       = N'Lỗi: job chưa có SRC_QUERY (SDE: SELECT / EXEC trên PA App; SIL: EXEC proc merge)',
           UPDATED_AT    = @Now
    FROM   ADF.PA_JOB AS j
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
      AND  j.STAGE_GROUP = @StageGroup
      AND  ADF.PA_RUN_REQUEST.RUN_DATE = @Today
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING'
      AND  ((@RequestedBy = N'' AND ADF.PA_RUN_REQUEST.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR ADF.PA_RUN_REQUEST.REQUESTED_BY = @RequestedBy)
      AND  NOT (j.STAGE_GROUP = N'SDE' AND ISNULL(j.SRC_TYPE, N'') = N'EXCEL')
      AND  LTRIM(RTRIM(ISNULL(j.SRC_QUERY, N''))) = N'';

    /* 1c. SDE: loại job không đúng, hoặc job theo tháng thiếu tháng -> FAILED (không để câu truy vấn tự lấy tháng hiện tại) */
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'FAILED',
           RUN_ID        = @RunId,
           FINISHED_AT   = @Now,
           MESSAGE       = CASE WHEN j.JOB_TYPE = N'MONTH' THEN N'Lỗi: job theo tháng phải có CYCLE dạng yyyyMM, vd 202611'
                                ELSE N'Lỗi: JOB_TYPE phải là MASTERDATA, DAY hoặc MONTH' END,
           UPDATED_AT    = @Now
    FROM   ADF.PA_JOB AS j
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = j.JOB_ID
      AND  @StageGroup = N'SDE'
      AND  j.STAGE_GROUP = N'SDE'
      AND  ADF.PA_RUN_REQUEST.RUN_DATE = @Today
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING'
      AND  ((@RequestedBy = N'' AND ADF.PA_RUN_REQUEST.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR ADF.PA_RUN_REQUEST.REQUESTED_BY = @RequestedBy)
      AND  (   j.JOB_TYPE NOT IN (N'MASTERDATA', N'DAY', N'MONTH')
            OR (j.JOB_TYPE = N'MONTH'
                AND (   ISNULL(ADF.PA_RUN_REQUEST.CYCLE, '') NOT LIKE '[0-9][0-9][0-9][0-9][0-9][0-9]'
                     OR TRY_CONVERT(DATE, ADF.PA_RUN_REQUEST.CYCLE + '01', 112) IS NULL)));

    /* 1d. SDE: đọc mapping cột (ADF.PA_JOB_COLUMN) của các job đang bật, đánh dấu dòng sai
           COL_NO, START_NO = số thứ tự cột Excel (A = 1, Z = 26, AA = 27) */
    IF OBJECT_ID(N'tempdb..#Map') IS NOT NULL DROP TABLE #Map;
    CREATE TABLE #Map
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT y.JOB_ID, y.IS_EXCEL, y.SRC_COLUMN, y.STG_COLUMN, y.COL_NO - y.START_NO + 1 AS ORDINAL,
           ROW_NUMBER() OVER (PARTITION BY y.JOB_ID ORDER BY y.COL_NO, y.STG_COLUMN) AS RN,
           ROW_NUMBER() OVER (PARTITION BY y.JOB_ID, y.STG_COLUMN ORDER BY y.COL_NO) AS STG_RN,
           ROW_NUMBER() OVER (PARTITION BY y.JOB_ID, CASE WHEN y.IS_EXCEL = 1 THEN y.EXCEL_COL ELSE y.SRC_COLUMN END ORDER BY y.STG_COLUMN) AS SRC_RN
    FROM  (SELECT x.JOB_ID, x.IS_EXCEL, x.EXCEL_COL, x.SRC_COLUMN, x.STG_COLUMN,
           CASE WHEN x.EXCEL_COL LIKE N'[A-Z]' THEN ASCII(x.EXCEL_COL) - 64
                WHEN x.EXCEL_COL LIKE N'[A-Z][A-Z]' THEN (ASCII(LEFT(x.EXCEL_COL, 1)) - 64) * 26 + ASCII(RIGHT(x.EXCEL_COL, 1)) - 64 END AS COL_NO,
           CASE WHEN x.START_COL LIKE N'[A-Z]' THEN ASCII(x.START_COL) - 64
                WHEN x.START_COL LIKE N'[A-Z][A-Z]' THEN (ASCII(LEFT(x.START_COL, 1)) - 64) * 26 + ASCII(RIGHT(x.START_COL, 1)) - 64 END AS START_NO
           FROM  (SELECT c.JOB_ID,
                         CASE WHEN j.SRC_TYPE = N'EXCEL' THEN 1 ELSE 0 END AS IS_EXCEL,
                         UPPER(LTRIM(RTRIM(ISNULL(c.EXCEL_COL, N'')))) AS EXCEL_COL,
                         LTRIM(RTRIM(c.SRC_COLUMN)) AS SRC_COLUMN,
                         LTRIM(RTRIM(c.STG_COLUMN)) AS STG_COLUMN,
                         UPPER(LEFT(LTRIM(j.SRC_START_CELL), PATINDEX(N'%[0-9]%', LTRIM(j.SRC_START_CELL) + N'0') - 1)) AS START_COL
                  FROM   ADF.PA_JOB_COLUMN AS c, ADF.PA_JOB AS j
                  WHERE  c.JOB_ID = j.JOB_ID
                    AND  j.STAGE_GROUP = N'SDE'
                    AND  j.IS_ACTIVE_FLG = 1
                    AND  @StageGroup = N'SDE') AS x) AS y;

    /* 1e. SDE: cấu hình nguồn thiếu hoặc sai -> FAILED (ERR NULL = đúng) */
    IF OBJECT_ID(N'tempdb..#Cfg') IS NOT NULL DROP TABLE #Cfg;
    CREATE TABLE #Cfg
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT j.JOB_ID,
           CASE WHEN ISNULL(j.SRC_TYPE, N'PA_APP') NOT IN (N'PA_APP', N'EXCEL')
                THEN N'Lỗi: SRC_TYPE của job SDE phải là PA_APP hoặc EXCEL'
                WHEN j.SRC_TYPE = N'EXCEL'
                 AND (   LTRIM(ISNULL(j.SRC_PATH, N'')) = N'' OR LTRIM(ISNULL(j.SRC_FILE, N'')) = N''
                      OR LTRIM(ISNULL(j.SRC_SHEET, N'')) = N'' OR LTRIM(ISNULL(j.SRC_START_CELL, N'')) = N'')
                THEN N'Lỗi: job Excel chưa khai trong ADF.PA_JOB:'
                     + CASE WHEN LTRIM(ISNULL(j.SRC_PATH, N''))       = N'' THEN N' SRC_PATH'       ELSE N'' END
                     + CASE WHEN LTRIM(ISNULL(j.SRC_FILE, N''))       = N'' THEN N' SRC_FILE'       ELSE N'' END
                     + CASE WHEN LTRIM(ISNULL(j.SRC_SHEET, N''))      = N'' THEN N' SRC_SHEET'      ELSE N'' END
                     + CASE WHEN LTRIM(ISNULL(j.SRC_START_CELL, N'')) = N'' THEN N' SRC_START_CELL' ELSE N'' END
                WHEN j.SRC_TYPE = N'EXCEL' AND (LTRIM(j.SRC_PATH) LIKE N'/%' OR CHARINDEX(N'\', j.SRC_PATH) > 0)
                THEN N'Lỗi: SRC_PATH phải có dạng container hoặc container/thư mục, vd pa-excel/RAW'
                WHEN j.SRC_TYPE = N'EXCEL'
                 AND SUBSTRING(UPPER(LTRIM(RTRIM(j.SRC_PATH))) + N'/', CHARINDEX(N'/', LTRIM(RTRIM(j.SRC_PATH)) + N'/') + 1, 7) = N'BACKUP/'
                THEN N'Lỗi: SRC_PATH không được nằm trong thư mục BACKUP (nơi pipeline lưu bản sao theo ngày), hãy khai thư mục chứa file gốc'
                WHEN j.SRC_TYPE = N'EXCEL'
                 AND (   NOT (UPPER(LTRIM(RTRIM(j.SRC_START_CELL))) LIKE N'[A-Z][1-9]%' OR UPPER(LTRIM(RTRIM(j.SRC_START_CELL))) LIKE N'[A-Z][A-Z][1-9]%')
                      OR SUBSTRING(LTRIM(RTRIM(j.SRC_START_CELL)), 3, 10) LIKE N'%[^0-9]%')
                THEN N'Lỗi: SRC_START_CELL phải là 1 ô, vd A1 hoặc A5'
                WHEN j.SRC_TYPE = N'EXCEL' AND ISNULL(m.COL_CNT, 0) = 0
                THEN N'Lỗi: job Excel chưa khai mapping cột trong ADF.PA_JOB_COLUMN'
                WHEN m.BLANK_CNT > 0
                THEN N'Lỗi: ADF.PA_JOB_COLUMN có dòng để trống SRC_COLUMN hoặc STG_COLUMN'
                WHEN j.SRC_TYPE = N'EXCEL' AND m.BAD_COL_CNT > 0
                THEN N'Lỗi: EXCEL_COL trong ADF.PA_JOB_COLUMN phải là chữ cái cột từ A đến ZZ, không nằm bên trái SRC_START_CELL'
                WHEN m.DUP_CNT > 0
                THEN N'Lỗi: ADF.PA_JOB_COLUMN khai trùng cột nguồn hoặc trùng STG_COLUMN' END AS ERR
    FROM   ADF.PA_JOB AS j
    LEFT JOIN (SELECT JOB_ID, COUNT(*) AS COL_CNT,
                      SUM(CASE WHEN SRC_COLUMN = N'' OR STG_COLUMN = N'' THEN 1 ELSE 0 END) AS BLANK_CNT,
                      SUM(CASE WHEN ORDINAL IS NULL OR ORDINAL < 1 THEN 1 ELSE 0 END)       AS BAD_COL_CNT,
                      SUM(CASE WHEN STG_RN > 1 OR SRC_RN > 1 THEN 1 ELSE 0 END)             AS DUP_CNT
               FROM   #Map
               GROUP BY JOB_ID) AS m
           ON m.JOB_ID = j.JOB_ID
    WHERE  j.STAGE_GROUP = N'SDE'
      AND  j.IS_ACTIVE_FLG = 1
      AND  @StageGroup = N'SDE';

    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'FAILED',
           RUN_ID        = @RunId,
           FINISHED_AT   = @Now,
           MESSAGE       = f.ERR,
           UPDATED_AT    = @Now
    FROM   #Cfg AS f
    WHERE  ADF.PA_RUN_REQUEST.JOB_ID = f.JOB_ID
      AND  f.ERR IS NOT NULL
      AND  ADF.PA_RUN_REQUEST.RUN_DATE = @Today
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING'
      AND  ((@RequestedBy = N'' AND ADF.PA_RUN_REQUEST.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR ADF.PA_RUN_REQUEST.REQUESTED_BY = @RequestedBy);

    DROP TABLE #Cfg;

    /* 1f. Ghi ERROR vào ADF.PA_LOG cho các yêu cầu vừa FAILED ở bước 1, 1b, 1c, 1e
           (proc chạy đầu giai đoạn: yêu cầu FAILED của @RunId trong giai đoạn này chỉ có thể do các bước trên) */
    INSERT INTO ADF.PA_LOG
          (RUN_ID, LOG_SOURCE, SOURCE_NAME, JOB_ID, LOG_TYPE, STEP_NAME,
           ROW_CNT, DUP_KEY_CNT, DUP_ROW_CNT, ERROR_CODE, MESSAGE, LOGGED_AT)
    SELECT r.RUN_ID, N'JOB', j.JOB_NAME, r.JOB_ID, N'ERROR', N'Kiểm tra yêu cầu',
           NULL, NULL, NULL, NULL, r.MESSAGE, @Now
    FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
    WHERE  r.JOB_ID = j.JOB_ID
      AND  j.STAGE_GROUP = @StageGroup
      AND  r.RUN_ID = @RunId
      AND  r.STATUS = N'FAILED'
      AND  r.FINISHED_AT = @Now;

    /* 2a. SIL: job SDE đã DONE trong lần chạy này (@RunId) -> job SIL đi cặp (JOB_ID + 100) và RUN_DATE của yêu cầu SDE */
    IF OBJECT_ID(N'tempdb..#SdeDone') IS NOT NULL DROP TABLE #SdeDone;
    CREATE TABLE #SdeDone
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT DISTINCT d.JOB_ID + 100 AS SIL_JOB_ID, d.RUN_DATE, d.REQUESTED_AT, d.FROM_DATE, d.TO_DATE, d.CYCLE
    FROM   ADF.PA_RUN_REQUEST AS d, ADF.PA_JOB AS sj
    WHERE  d.JOB_ID = sj.JOB_ID
      AND  sj.STAGE_GROUP = N'SDE'
      AND  d.RUN_ID = @RunId
      AND  d.STATUS = N'DONE'
      AND  @StageGroup = N'SIL';

    /* 2b. Chọn yêu cầu cũ nhất
           SDE: yêu cầu hôm nay, mỗi bảng đích (TGT_TABLE) 1 yêu cầu - nhiều job cùng ghi 1 bảng STG không chạy song song
           SIL: không lọc theo hôm nay; chỉ yêu cầu của job có SDE đi cặp trong #SdeDone, cùng RUN_DATE với yêu cầu SDE
                (lần chạy vắt qua 0h vẫn lấy đúng); mỗi job 1 yêu cầu.
                Ưu tiên yêu cầu cùng FROM_DATE, TO_DATE, CYCLE với SDE vừa DONE (MATCH_NO = 0);
                không có thì lấy yêu cầu cũ nhất để dữ liệu vừa nạp vào STG vẫn được merge.
                FROM_DATE, TO_DATE, CYCLE lấy theo SDE, ghi lại vào yêu cầu SIL ở bước 3: dòng SIL luôn đúng khoảng đã merge */
    IF OBJECT_ID(N'tempdb..#Pick') IS NOT NULL DROP TABLE #Pick;
    CREATE TABLE #Pick
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT REQUEST_ID, JOB_ID, FROM_DATE, TO_DATE, CYCLE
    FROM  (SELECT u.REQUEST_ID, u.JOB_ID, u.FROM_DATE, u.TO_DATE, u.CYCLE,
                  ROW_NUMBER() OVER (PARTITION BY u.PICK_KEY ORDER BY u.MATCH_NO, u.REQUESTED_AT, u.REQUEST_ID) AS RN
           FROM  (SELECT r.REQUEST_ID, r.JOB_ID, r.FROM_DATE, r.TO_DATE, r.CYCLE, r.REQUESTED_AT,
                         j.TGT_TABLE AS PICK_KEY, 0 AS MATCH_NO
                  FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j
                  WHERE  r.JOB_ID = j.JOB_ID
                    AND  @StageGroup = N'SDE'
                    AND  j.STAGE_GROUP = N'SDE'
                    AND  r.RUN_DATE = @Today
                    AND  r.STATUS = N'PENDING'
                    AND  ((@RequestedBy = N'' AND r.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR r.REQUESTED_BY = @RequestedBy)
                    AND  r.IS_ACTIVE_FLG = 1
                    AND  j.IS_ACTIVE_FLG = 1
                  UNION ALL
                  SELECT r.REQUEST_ID, r.JOB_ID, s.FROM_DATE, s.TO_DATE, s.CYCLE, r.REQUESTED_AT,
                         CAST(j.JOB_ID AS NVARCHAR(128)) AS PICK_KEY,
                         CASE WHEN ISNULL(r.FROM_DATE, '19000101') = ISNULL(s.FROM_DATE, '19000101')
                               AND ISNULL(r.TO_DATE,   '19000101') = ISNULL(s.TO_DATE,   '19000101')
                               AND ISNULL(r.CYCLE, '')             = ISNULL(s.CYCLE, '')
                              THEN 0 ELSE 1 END AS MATCH_NO
                  FROM   ADF.PA_RUN_REQUEST AS r, ADF.PA_JOB AS j, #SdeDone AS s
                  WHERE  r.JOB_ID = j.JOB_ID
                    AND  s.SIL_JOB_ID = j.JOB_ID
                    AND  s.RUN_DATE = r.RUN_DATE
                    AND  (@RequestedBy = N'' OR s.REQUESTED_AT = r.REQUESTED_AT)
                    AND  @StageGroup = N'SIL'
                    AND  j.STAGE_GROUP = N'SIL'
                    AND  r.STATUS = N'PENDING'
                    AND  ((@RequestedBy = N'' AND r.REQUESTED_BY NOT LIKE N'PIPELINE:%') OR r.REQUESTED_BY = @RequestedBy)
                    AND  r.IS_ACTIVE_FLG = 1
                    AND  j.IS_ACTIVE_FLG = 1) AS u) AS x
    WHERE  RN = 1;

    DROP TABLE #SdeDone;

    /* 3. Nhận yêu cầu: chỉ nhận yêu cầu còn PENDING
          (lần chạy khác chạy song song, vd Debug, đã nhận trước thì bỏ qua) */
    UPDATE ADF.PA_RUN_REQUEST
    SET    STATUS        = N'RUNNING',
           RUN_ID        = @RunId,
           FROM_DATE     = k.FROM_DATE,
           TO_DATE       = k.TO_DATE,
           CYCLE         = k.CYCLE,
           STARTED_AT    = @Now,
           FINISHED_AT   = NULL,
           MESSAGE       = N'Đang chạy',
           UPDATED_AT    = @Now
    FROM   #Pick AS k
    WHERE  ADF.PA_RUN_REQUEST.REQUEST_ID = k.REQUEST_ID
      AND  ADF.PA_RUN_REQUEST.STATUS = N'PENDING';

    /* 3b. SDE: ghép mapping cột của các job được chọn thành JSON, mỗi vòng nối thêm 1 cột cho mọi job */
    IF OBJECT_ID(N'tempdb..#Trans') IS NOT NULL DROP TABLE #Trans;
    CREATE TABLE #Trans
    (
        JOB_ID INT           NOT NULL,
        TXT    NVARCHAR(MAX) NULL
    )
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );

    INSERT INTO #Trans (JOB_ID, TXT)
    SELECT DISTINCT m.JOB_ID, CAST(N'' AS NVARCHAR(MAX))
    FROM   #Map AS m, #Pick AS k
    WHERE  m.JOB_ID = k.JOB_ID;

    SET @i      = 1;
    SET @MaxCol = (SELECT ISNULL(MAX(m.RN), 0) FROM #Map AS m, #Pick AS k WHERE m.JOB_ID = k.JOB_ID);

    WHILE @i <= @MaxCol
    BEGIN
        UPDATE #Trans
        SET    TXT = #Trans.TXT + N',{"source":{'
                   + CASE WHEN m.IS_EXCEL = 1 THEN N'"ordinal":' + CAST(m.ORDINAL AS NVARCHAR(10))
                          ELSE N'"name":"' + REPLACE(REPLACE(m.SRC_COLUMN, N'\', N'\\'), N'"', N'\"') + N'"' END
                   + N'},"sink":{"name":"' + REPLACE(REPLACE(m.STG_COLUMN, N'\', N'\\'), N'"', N'\"') + N'"}}'
        FROM   #Map AS m
        WHERE  #Trans.JOB_ID = m.JOB_ID
          AND  m.RN = @i;

        SET @i = @i + 1;
    END

    DROP TABLE #Map;

    /* 4. Trả về job cần chạy, câu lệnh nguồn đã thay tham số
          Chỉ trả yêu cầu đã nhận được ở bước 3 (RUNNING, RUN_ID = @RunId) */
    SELECT k.REQUEST_ID, j.JOB_ID, j.JOB_NAME, j.STAGE_GROUP,
           REPLACE(REPLACE(REPLACE(REPLACE(j.SRC_QUERY,
                   N'{FromDate}', ISNULL(CONVERT(NVARCHAR(10), k.FROM_DATE, 23), N'')),
                   N'{ToDate}',   ISNULL(CONVERT(NVARCHAR(10), k.TO_DATE, 23), N'')),
                   N'{Cycle}',    ISNULL(k.CYCLE, N'')),
                   N'{RunId}',    ISNULL(@RunId, N'')) AS SRC_QUERY,
           j.SRC_TABLE, j.TGT_TABLE,
           k.FROM_DATE, k.TO_DATE, k.CYCLE,
           ISNULL(j.SRC_TYPE, N'PA_APP') AS SRC_TYPE,
           CASE WHEN RIGHT(LTRIM(RTRIM(j.SRC_PATH)), 1) = N'/' THEN LEFT(LTRIM(RTRIM(j.SRC_PATH)), LEN(LTRIM(RTRIM(j.SRC_PATH))) - 1)
                ELSE LTRIM(RTRIM(j.SRC_PATH)) END AS SRC_PATH,
           LTRIM(RTRIM(j.SRC_FILE)) AS SRC_FILE, j.SRC_SHEET,
           CASE WHEN j.SRC_TYPE = N'EXCEL'
                THEN ROW_NUMBER() OVER (PARTITION BY j.SRC_TYPE, REPLACE(LTRIM(RTRIM(j.SRC_PATH)) + N'|', N'/|', N'|'), LTRIM(RTRIM(j.SRC_FILE)) ORDER BY j.JOB_ID)
                ELSE 0 END AS FILE_NO,
           UPPER(LTRIM(RTRIM(j.SRC_START_CELL))) AS SRC_START_CELL,
           CASE WHEN j.SRC_TYPE = N'EXCEL' AND r.REQUEST_TYPE = N'SCHEDULE' AND c.CFG_AT < j.LOADED_AT
                THEN ISNULL(j.LOADED_FILE_KEY, N'') ELSE N'' END AS LOADED_FILE_KEY,
           CASE WHEN t.TXT IS NULL THEN N'{"type":"TabularTranslator"}'
                ELSE N'{"type":"TabularTranslator","mappings":[' + SUBSTRING(t.TXT, 2, LEN(t.TXT)) + N']'
                     + CASE WHEN j.SRC_TYPE = N'EXCEL'
                            THEN N',"typeConversion":true,"typeConversionSettings":{"dateTimeFormat":"yyyy-MM-dd HH:mm:ss","culture":"en-US"}'
                            ELSE N'' END + N'}' END AS TRANSLATOR
    FROM   #Pick AS k
    INNER JOIN ADF.PA_JOB AS j
            ON j.JOB_ID = k.JOB_ID
    INNER JOIN ADF.PA_RUN_REQUEST AS r
            ON r.REQUEST_ID = k.REQUEST_ID
    LEFT JOIN #Trans AS t
           ON t.JOB_ID = k.JOB_ID
    LEFT JOIN (SELECT x.JOB_ID, MAX(x.UPDATED_AT) AS CFG_AT
               FROM  (SELECT JOB_ID, UPDATED_AT FROM ADF.PA_JOB WHERE STAGE_GROUP = N'SDE'
                      UNION ALL
                      SELECT JOB_ID - 100, UPDATED_AT FROM ADF.PA_JOB WHERE STAGE_GROUP = N'SIL'
                      UNION ALL
                      SELECT JOB_ID, UPDATED_AT FROM ADF.PA_JOB_COLUMN) AS x
               GROUP BY x.JOB_ID) AS c
           ON c.JOB_ID = k.JOB_ID
    WHERE  r.RUN_ID = @RunId
      AND  r.STATUS = N'RUNNING'
    ORDER BY j.JOB_ORDER;

    DROP TABLE #Trans;
    DROP TABLE #Pick;
END
GO
