/* =====================================================================
   ADF.PA_CREATE_RUN_REQUEST : chỉ tạo yêu cầu chạy, không chạy; PA MASTER PIPELINE theo lịch tự lấy và chạy dần
   Gọi            : Lookup (firstRowOnly = false, retry = 0) trong PA CREATE REQUEST.
   Tham số        : @JobIds      = JOB_ID của job SDE, nhiều job cách nhau dấu phẩy, nhập chung được mọi loại job.
                                   Job SIL đi cặp (JOB_ID + 100) tự tạo kèm.
                    @FromDate, @ToDate = yyyyMM hoặc yyyy-MM-dd, tối đa 12 tháng; @ToDate rỗng = @FromDate.
                      yyyyMM: @FromDate lấy từ ngày đầu tháng, @ToDate lấy đến ngày cuối tháng.
                      Không bắt buộc khi chỉ có job MASTERDATA.
                    @RequestedBy = 'REQUEST:' + RunId của PA CREATE REQUEST (không dùng 'PIPELINE:', lịch sẽ bỏ qua).
                    @RunDate     = ngày chạy (RUN_DATE) dạng yyyy-MM-dd, từ hôm nay trở đi; rỗng = hôm nay (giờ VN).
   Việc làm       : kiểm tra tham số, có 1 job sai -> THROW, không tạo yêu cầu nào;
                    DAY, MONTH: mỗi tháng 1 cặp yêu cầu SDE + SIL, REQUESTED_AT lệch nhau 1 giây để chạy từ tháng cũ đến mới;
                      DAY  : FROM_DATE, TO_DATE = phần của tháng nằm trong khoảng; MONTH: CYCLE = tháng, nạp trọn tháng;
                    MASTERDATA: 1 cặp, không có khoảng thời gian.
   RUN_DATE       : mọi yêu cầu của 1 lần tạo cùng 1 ngày chạy. Mỗi lần chạy theo lịch (8 lần / ngày) lấy 1 yêu cầu / bảng STG;
                    yêu cầu chưa kịp chạy khi hết ngày RUN_DATE thì EXPIRED, phải tạo lại.
   Trả về         : 1 dòng / job: số cặp yêu cầu, ngày chạy (xem ở Output của activity trên ADF Monitor).
   ===================================================================== */
IF OBJECT_ID(N'ADF.PA_CREATE_RUN_REQUEST', N'P') IS NOT NULL
    DROP PROCEDURE ADF.PA_CREATE_RUN_REQUEST;
GO

CREATE PROC ADF.PA_CREATE_RUN_REQUEST @JobIds [NVARCHAR](4000), @FromDate [NVARCHAR](30), @ToDate [NVARCHAR](30),
                                      @RequestedBy [NVARCHAR](100), @RunDate [NVARCHAR](30) AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Today     DATE;
    DECLARE @Now       DATETIME2(0);
    DECLARE @RunDay    DATE;
    DECLARE @From      DATE;
    DECLARE @To        DATE;
    DECLARE @Month1    DATE;
    DECLARE @MonthCnt  INT;
    DECLARE @Rest      NVARCHAR(4000);
    DECLARE @Tok       NVARCHAR(4000);
    DECLARE @Id        INT;
    DECLARE @Ids       NVARCHAR(4000);
    DECLARE @BadIds    NVARCHAR(4000);
    DECLARE @OffIds    NVARCHAR(4000);
    DECLARE @OffKeys   NVARCHAR(4000);
    DECLARE @SdeOn     INT;
    DECLARE @SilCnt    INT;
    DECLARE @SilOn     INT;
    DECLARE @Cnt       INT;
    DECLARE @RangeJobs INT;
    DECLARE @OtherJobs INT;
    DECLARE @Err       NVARCHAR(2048);
    SET @Today    = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);
    SET @Now      = SYSDATETIME();
    SET @FromDate = NULLIF(LTRIM(RTRIM(@FromDate)), N'');
    SET @ToDate   = NULLIF(LTRIM(RTRIM(@ToDate)), N'');
    SET @RunDate  = NULLIF(LTRIM(RTRIM(@RunDate)), N'');

    IF ISNULL(@RequestedBy, N'') NOT LIKE N'REQUEST:_%'
        THROW 50021, N'@RequestedBy phải có dạng REQUEST:<RunId của PA CREATE REQUEST>.', 1;

    /* Ngày chạy: rỗng = hôm nay; sai cú pháp hoặc ngày không có thật -> NULL -> báo lỗi */
    SET @RunDay = CASE WHEN @RunDate IS NULL THEN @Today
                       WHEN @RunDate LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN TRY_CONVERT(DATE, @RunDate, 23) END;

    IF @RunDay IS NULL
        THROW 50030, N'run_date phải là ngày có thật, đúng dạng yyyy-MM-dd, vd 2026-12-25. Để trống = hôm nay.', 1;

    IF @RunDay < @Today
        THROW 50031, N'run_date không được là ngày đã qua (tính theo giờ VN). Để trống = hôm nay.', 1;

    /* 1. Tách danh sách job: @Ids = ',10,11,' (số đã chuẩn hóa, không trùng) */
    SET @Rest   = ISNULL(@JobIds, N'') + N',';
    SET @Ids    = N',';
    SET @BadIds = N'';
    SET @OffIds = N'';
    SET @OffKeys = N'';

    WHILE CHARINDEX(N',', @Rest) > 0
    BEGIN
        SET @Tok  = LTRIM(RTRIM(LEFT(@Rest, CHARINDEX(N',', @Rest) - 1)));
        SET @Rest = SUBSTRING(@Rest, CHARINDEX(N',', @Rest) + 1, 4000);

        IF @Tok <> N''
        BEGIN
            SET @Id  = CASE WHEN @Tok NOT LIKE N'%[^0-9]%' THEN TRY_CONVERT(INT, @Tok) END;
            SET @Cnt = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id AND STAGE_GROUP = N'SDE');

            IF @Cnt <> 1
                SET @BadIds = @BadIds + N' ' + @Tok;
            ELSE
            BEGIN
                /* Ghi rõ job nào đang tắt / thiếu để báo lỗi dễ đọc, kèm danh sách JOB_ID cho lệnh bật lại */
                SET @SdeOn  = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id AND IS_ACTIVE_FLG = 1);
                SET @SilCnt = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id + 100 AND STAGE_GROUP = N'SIL');
                SET @SilOn  = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE JOB_ID = @Id + 100 AND STAGE_GROUP = N'SIL' AND IS_ACTIVE_FLG = 1);

                IF @SdeOn = 0 OR @SilOn = 0
                BEGIN
                    SET @OffIds = @OffIds
                                + CASE WHEN @OffIds = N'' THEN N'' ELSE N'; ' END
                                + N'job ' + CAST(@Id AS NVARCHAR(10)) + N': '
                                + CASE WHEN @SdeOn = 0 AND @SilOn = 0 AND @SilCnt = 1
                                       THEN N'SDE ' + CAST(@Id AS NVARCHAR(10)) + N' và SIL ' + CAST(@Id + 100 AS NVARCHAR(10)) + N' đang tắt'
                                       WHEN @SdeOn = 0 AND @SilCnt = 0
                                       THEN N'SDE ' + CAST(@Id AS NVARCHAR(10)) + N' đang tắt, chưa có SIL ' + CAST(@Id + 100 AS NVARCHAR(10))
                                       WHEN @SdeOn = 0
                                       THEN N'SDE ' + CAST(@Id AS NVARCHAR(10)) + N' đang tắt'
                                       WHEN @SilCnt = 0
                                       THEN N'chưa có SIL ' + CAST(@Id + 100 AS NVARCHAR(10)) + N' trong ADF.PA_JOB'
                                       ELSE N'SIL ' + CAST(@Id + 100 AS NVARCHAR(10)) + N' đang tắt' END;

                    IF @SdeOn = 0
                        SET @OffKeys = @OffKeys + CASE WHEN @OffKeys = N'' THEN N'' ELSE N', ' END + CAST(@Id AS NVARCHAR(10));
                    IF @SilOn = 0 AND @SilCnt = 1
                        SET @OffKeys = @OffKeys + CASE WHEN @OffKeys = N'' THEN N'' ELSE N', ' END + CAST(@Id + 100 AS NVARCHAR(10));
                END

                IF @Ids NOT LIKE N'%,' + CAST(@Id AS NVARCHAR(10)) + N',%'
                    SET @Ids = @Ids + CAST(@Id AS NVARCHAR(10)) + N',';
            END
        END
    END

    IF @BadIds <> N''
    BEGIN
        SET @Err = LEFT(N'job_id không đúng:' + @BadIds + N'. Nhập JOB_ID của job SDE có trong ADF.PA_JOB, nhiều job cách nhau dấu phẩy, vd 11 hoặc 10,11,12. Job SIL đi cặp tự chạy theo.', 2048);
        THROW 50022, @Err, 1;
    END

    IF @Ids = N','
        THROW 50022, N'Chưa nhập job_id: nhập JOB_ID của job SDE, nhiều job cách nhau dấu phẩy, vd 11 hoặc 10,11,12.', 1;

    IF @OffIds <> N''
    BEGIN
        SET @Err = LEFT(N'Không tạo yêu cầu vì có job đang tắt: ' + @OffIds + N'.'
                        + CASE WHEN @OffKeys <> N''
                               THEN N' Bật lại (bật cả SDE và SIL): UPDATE ADF.PA_JOB SET IS_ACTIVE_FLG = 1, UPDATED_AT = SYSDATETIME() WHERE JOB_ID IN (' + @OffKeys + N');'
                               ELSE N' Chạy lại script/01_ADF_PA_Job_Seed.sql để nạp đủ job.' END, 2048);
        THROW 50023, @Err, 1;
    END

    /* 2. Loại job: DAY, MONTH cần from, to */
    SET @RangeJobs = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE @Ids LIKE N'%,' + CAST(JOB_ID AS NVARCHAR(10)) + N',%'
                                                        AND JOB_TYPE IN (N'DAY', N'MONTH'));
    SET @OtherJobs = (SELECT COUNT(*) FROM ADF.PA_JOB WHERE @Ids LIKE N'%,' + CAST(JOB_ID AS NVARCHAR(10)) + N',%'
                                                        AND JOB_TYPE NOT IN (N'MASTERDATA', N'DAY', N'MONTH'));

    IF @OtherJobs > 0
        THROW 50029, N'JOB_TYPE của job phải là MASTERDATA, DAY hoặc MONTH.', 1;

    SET @MonthCnt = 1;

    IF @RangeJobs > 0
    BEGIN
        IF @FromDate IS NULL
            THROW 50024, N'Phải nhập from dạng yyyyMM hoặc yyyy-MM-dd, vd 202601 hoặc 2026-01-01.', 1;

        SET @ToDate = ISNULL(@ToDate, @FromDate);

        /* Sai cú pháp hoặc ngày không có thật -> NULL */
        SET @From = CASE WHEN @FromDate LIKE N'[0-9][0-9][0-9][0-9][0-9][0-9]'             THEN TRY_CONVERT(DATE, @FromDate + N'01', 112)
                         WHEN @FromDate LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN TRY_CONVERT(DATE, @FromDate, 23) END;
        SET @To   = CASE WHEN @ToDate   LIKE N'[0-9][0-9][0-9][0-9][0-9][0-9]'             THEN EOMONTH(TRY_CONVERT(DATE, @ToDate + N'01', 112))
                         WHEN @ToDate   LIKE N'[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]' THEN TRY_CONVERT(DATE, @ToDate, 23) END;

        IF @From IS NULL OR @To IS NULL
            THROW 50025, N'from, to phải là tháng hoặc ngày có thật, đúng dạng yyyyMM hoặc yyyy-MM-dd, vd 202601 hoặc 2026-01-01.', 1;

        IF @From > @To
            THROW 50026, N'from lớn hơn to.', 1;

        SET @MonthCnt = DATEDIFF(MONTH, @From, @To) + 1;
        SET @Month1   = DATEADD(DAY, 1, EOMONTH(@From, -1));

        IF @MonthCnt > 12
            THROW 50028, N'Mỗi lần tạo tối đa 12 tháng.', 1;
    END

    /* 3. Mỗi dòng 1 cặp yêu cầu */
    IF OBJECT_ID(N'tempdb..#Req') IS NOT NULL DROP TABLE #Req;
    CREATE TABLE #Req
    WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
    AS
    SELECT j.JOB_ID, j.JOB_NAME,
           CASE WHEN j.JOB_TYPE = N'DAY'
                THEN CASE WHEN n.N = 0 THEN @From ELSE DATEADD(MONTH, n.N, @Month1) END END AS FROM_DATE,
           CASE WHEN j.JOB_TYPE = N'DAY'
                THEN CASE WHEN n.N = @MonthCnt - 1 THEN @To ELSE EOMONTH(@Month1, n.N) END END AS TO_DATE,
           CASE WHEN j.JOB_TYPE = N'MONTH' THEN CONVERT(CHAR(6), DATEADD(MONTH, n.N, @Month1), 112) END AS CYCLE,
           DATEADD(SECOND, n.N, @Now) AS REQUESTED_AT
    FROM   ADF.PA_JOB AS j,
          (SELECT 0 AS N UNION ALL SELECT 1 UNION ALL SELECT 2  UNION ALL SELECT 3 UNION ALL
           SELECT 4      UNION ALL SELECT 5 UNION ALL SELECT 6  UNION ALL SELECT 7 UNION ALL
           SELECT 8      UNION ALL SELECT 9 UNION ALL SELECT 10 UNION ALL SELECT 11) AS n
    WHERE  @Ids LIKE N'%,' + CAST(j.JOB_ID AS NVARCHAR(10)) + N',%'
      AND  n.N < CASE WHEN j.JOB_TYPE = N'MASTERDATA' THEN 1 ELSE @MonthCnt END;

    /* 4. Tạo SDE và SIL trong 1 lệnh, cùng tham số, cùng RUN_DATE */
    INSERT INTO ADF.PA_RUN_REQUEST
          (RUN_DATE, JOB_ID, JOB_NAME, STAGE_GROUP, JOB_TYPE, REQUEST_TYPE, FROM_DATE, TO_DATE, CYCLE, STATUS, IS_ACTIVE_FLG,
           RUN_ID, STARTED_AT, FINISHED_AT, MESSAGE, REQUESTED_BY, REQUESTED_AT, UPDATED_AT)
    SELECT @RunDay, j.JOB_ID, j.JOB_NAME, j.STAGE_GROUP, j.JOB_TYPE, N'MANUAL', q.FROM_DATE, q.TO_DATE, q.CYCLE, N'PENDING', 1,
           NULL, NULL, NULL, N'Tạo từ PA CREATE REQUEST', @RequestedBy, q.REQUESTED_AT, @Now
    FROM   #Req AS q, ADF.PA_JOB AS j
    WHERE  j.JOB_ID = q.JOB_ID
    UNION ALL
    SELECT @RunDay, j.JOB_ID, j.JOB_NAME, j.STAGE_GROUP, j.JOB_TYPE, N'MANUAL', q.FROM_DATE, q.TO_DATE, q.CYCLE, N'PENDING', 1,
           NULL, NULL, NULL, N'Tạo từ PA CREATE REQUEST', @RequestedBy, q.REQUESTED_AT, @Now
    FROM   #Req AS q, ADF.PA_JOB AS j
    WHERE  j.JOB_ID = q.JOB_ID + 100;

    /* 5. Kết quả */
    SELECT JOB_ID, JOB_NAME, COUNT(*) AS PAIR_CNT, CONVERT(CHAR(10), @RunDay, 23) AS RUN_DATE
    FROM   #Req
    GROUP BY JOB_ID, JOB_NAME
    ORDER BY JOB_ID;

    DROP TABLE #Req;
END
GO
