/* =====================================================================
   Tạo yêu cầu chạy tay cho 1 khoảng thời gian, tự tách theo tháng (mặc định: 01/01/2026 đến hôm nay).
   Chạy trên  : database dedicated SQL pool (Azure Synapse), sau khi đã cài 5 script trong thư mục script.
   Cách dùng  : sửa 3 tham số ở mục 1 rồi chạy cả file.
   Yêu cầu    : mỗi tháng trong khoảng, mỗi job được 1 cặp yêu cầu SDE + SIL (SIL = JOB_ID + 100), RUN_DATE = hôm nay (giờ VN).
                  DAY        : FROM_DATE, TO_DATE = ngày đầu, ngày cuối của tháng, cắt theo @FromDate, @ToDate
                  MONTH      : CYCLE = tháng (yyyyMM), nạp trọn tháng
                  MASTERDATA : chỉ 1 cặp, không có khoảng thời gian (nạp toàn bộ)
   Cách chạy  : REQUESTED_BY = N'SCRIPT' nên lần chạy theo lịch của PA MASTER PIPELINE tự lấy.
                Mỗi lần chạy lấy 1 tháng cho mỗi bảng, từ tháng cũ đến tháng mới: 12 tháng = 12 lần chạy.
                Muốn nhanh hơn trigger mỗi giờ thì bấm Trigger now trên PA MASTER PIPELINE nhiều lần, các lần chạy tự xếp hàng.
   Lưu ý      : - Phải chạy hết trước 0h (giờ VN): yêu cầu còn PENDING khi sang ngày mới thành EXPIRED.
                  Khi đó sửa @FromDate về tháng còn thiếu rồi chạy lại file.
                - Trong lúc job còn yêu cầu PENDING, lịch không tạo yêu cầu thường ngày cho job đó.
                - Bỏ qua: job SDE hoặc SIL đang tắt, job đã có yêu cầu PENDING / RUNNING hôm nay (chạy lại file không tạo
                  trùng), job ngoài 1-13. Mục 6 liệt kê kết quả từng job (JOB_ID không có trong ADF.PA_JOB thì không hiện).
   Theo dõi   : chạy lại riêng câu SELECT ở mục 7; lỗi chi tiết trong ADF.PA_LOG.
   ===================================================================== */

/* 1. Tham số */
DECLARE @JobIds   NVARCHAR(4000);
DECLARE @FromDate DATE;
DECLARE @ToDate   DATE;
SET @JobIds   = N'3,4,6,8,9,10,11,12,13';   -- JOB_ID của job SDE, cách nhau dấu phẩy; thêm 1,2,5,7 nếu muốn nạp lại danh mục
SET @FromDate = '2026-01-01';               -- từ ngày
SET @ToDate   = NULL;                       -- đến ngày; NULL = hôm nay (giờ VN)

/* 2. Kiểm tra tham số */
DECLARE @Today    DATE;
DECLARE @Now      DATETIME2(0);
DECLARE @Ids      NVARCHAR(4000);
DECLARE @Month1   DATE;
DECLARE @MonthCnt INT;
SET @Today    = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);
SET @Now      = SYSDATETIME();
SET @Ids      = N',' + REPLACE(ISNULL(@JobIds, N''), N' ', N'') + N',';
SET @ToDate   = ISNULL(@ToDate, @Today);
SET @Month1   = DATEADD(DAY, 1, EOMONTH(@FromDate, -1));
SET @MonthCnt = DATEDIFF(MONTH, @FromDate, @ToDate) + 1;

IF @FromDate IS NULL OR @FromDate > @ToDate
    THROW 50031, N'@FromDate phải có giá trị và không lớn hơn @ToDate.', 1;
IF @MonthCnt > 12
    THROW 50031, N'Mỗi lần tạo tối đa 12 tháng.', 1;

/* 3. Job đã có yêu cầu PENDING / RUNNING hôm nay (SDE hoặc SIL) */
IF OBJECT_ID(N'tempdb..#Busy') IS NOT NULL DROP TABLE #Busy;
CREATE TABLE #Busy
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
AS
SELECT DISTINCT CASE WHEN r.JOB_ID > 100 THEN r.JOB_ID - 100 ELSE r.JOB_ID END AS JOB_ID
FROM   ADF.PA_RUN_REQUEST AS r
WHERE  r.RUN_DATE = @Today
  AND  r.STATUS IN (N'PENDING', N'RUNNING')
  AND  r.REQUESTED_BY NOT LIKE N'PIPELINE:%'
  AND  (r.JOB_ID BETWEEN 1 AND 13 OR r.JOB_ID BETWEEN 101 AND 113);

/* 4. Chọn job; SKIP_REASON NULL = hợp lệ */
IF OBJECT_ID(N'tempdb..#Job') IS NOT NULL DROP TABLE #Job;
CREATE TABLE #Job
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
AS
SELECT d.JOB_ID,
       d.JOB_NAME,
       d.JOB_TYPE,
       CASE WHEN d.JOB_TYPE = N'MASTERDATA' THEN 1 ELSE @MonthCnt END AS PAIR_CNT,
       CASE WHEN d.STAGE_GROUP <> N'SDE' OR d.JOB_ID > 13            THEN N'Không phải job SDE thường (1-13)'
            WHEN d.JOB_TYPE NOT IN (N'MASTERDATA', N'DAY', N'MONTH') THEN N'JOB_TYPE không hợp lệ'
            WHEN s.JOB_ID IS NULL                                    THEN N'Chưa có job SIL ' + CAST(d.JOB_ID + 100 AS NVARCHAR(10))
            WHEN d.IS_ACTIVE_FLG = 0 AND s.IS_ACTIVE_FLG = 0         THEN N'Job SDE và SIL đang tắt'
            WHEN d.IS_ACTIVE_FLG = 0                                 THEN N'Job SDE đang tắt'
            WHEN s.IS_ACTIVE_FLG = 0                                 THEN N'Job SIL ' + CAST(s.JOB_ID AS NVARCHAR(10)) + N' đang tắt'
            WHEN b.JOB_ID IS NOT NULL                                THEN N'Đã có yêu cầu PENDING / RUNNING hôm nay'
       END AS SKIP_REASON
FROM   ADF.PA_JOB AS d
LEFT JOIN ADF.PA_JOB AS s
       ON s.JOB_ID = d.JOB_ID + 100
LEFT JOIN #Busy AS b
       ON b.JOB_ID = d.JOB_ID
WHERE  @Ids LIKE N'%,' + CAST(d.JOB_ID AS NVARCHAR(10)) + N',%';

/* 5. Tạo yêu cầu; REQUESTED_AT lệch nhau 1 giây mỗi tháng để chạy từ tháng cũ đến tháng mới */
INSERT INTO ADF.PA_RUN_REQUEST
      (RUN_DATE, JOB_ID, JOB_NAME, STAGE_GROUP, JOB_TYPE, REQUEST_TYPE, FROM_DATE, TO_DATE, CYCLE, STATUS, IS_ACTIVE_FLG,
       RUN_ID, STARTED_AT, FINISHED_AT, MESSAGE, REQUESTED_BY, REQUESTED_AT, UPDATED_AT)
SELECT @Today,
       p.JOB_ID, p.JOB_NAME, p.STAGE_GROUP, p.JOB_TYPE,
       N'MANUAL',
       CASE WHEN j.JOB_TYPE = N'DAY'
            THEN CASE WHEN n.N = 0 THEN @FromDate ELSE DATEADD(MONTH, n.N, @Month1) END END,
       CASE WHEN j.JOB_TYPE = N'DAY'
            THEN CASE WHEN n.N = @MonthCnt - 1 THEN @ToDate ELSE EOMONTH(@Month1, n.N) END END,
       CASE WHEN j.JOB_TYPE = N'MONTH' THEN CONVERT(CHAR(6), DATEADD(MONTH, n.N, @Month1), 112) END,
       N'PENDING', 1, NULL, NULL, NULL,
       N'Tạo từ script/manual/ADF_PA_Insert_Run_Request.sql',
       N'SCRIPT', DATEADD(SECOND, n.N, @Now), @Now
FROM   #Job AS j,
      (SELECT 0 AS ADD_ID UNION ALL SELECT 100) AS a,
      (SELECT 0 AS N UNION ALL SELECT 1 UNION ALL SELECT 2  UNION ALL SELECT 3 UNION ALL
       SELECT 4      UNION ALL SELECT 5 UNION ALL SELECT 6  UNION ALL SELECT 7 UNION ALL
       SELECT 8      UNION ALL SELECT 9 UNION ALL SELECT 10 UNION ALL SELECT 11) AS n,
       ADF.PA_JOB AS p
WHERE  p.JOB_ID = j.JOB_ID + a.ADD_ID
  AND  j.SKIP_REASON IS NULL
  AND  n.N < j.PAIR_CNT;

/* 6. Kết quả từng job */
SELECT j.JOB_ID,
       j.JOB_NAME,
       j.JOB_TYPE,
       CASE WHEN j.SKIP_REASON IS NULL THEN N'Đã tạo ' + CAST(j.PAIR_CNT AS NVARCHAR(10)) + N' cặp yêu cầu SDE + SIL'
            ELSE N'Bỏ qua: ' + j.SKIP_REASON END AS KET_QUA
FROM   #Job AS j
ORDER BY j.JOB_ID;

DROP TABLE #Job;
DROP TABLE #Busy;
GO

/* 7. Theo dõi: các yêu cầu tạo bằng script này hôm nay */
SELECT r.REQUEST_ID, r.JOB_ID, j.JOB_NAME, r.FROM_DATE, r.TO_DATE, r.CYCLE, r.STATUS,
       r.RUN_ID, r.STARTED_AT, r.FINISHED_AT, r.MESSAGE
FROM   ADF.PA_RUN_REQUEST AS r
JOIN   ADF.PA_JOB AS j
       ON j.JOB_ID = r.JOB_ID
WHERE  r.REQUESTED_BY = N'SCRIPT'
  AND  r.RUN_DATE = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE)
ORDER BY r.REQUESTED_AT, r.JOB_ID;
