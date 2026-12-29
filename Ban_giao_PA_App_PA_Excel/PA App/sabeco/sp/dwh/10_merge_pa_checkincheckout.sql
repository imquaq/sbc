/* Đồng bộ STG.PA_CHECKIN_CHECKOUT_FS -> DWH.PA_CHECKIN_CHECKOUT_F (theo cấu trúc bảng trong sabeco/table/dwh/10_PA_CheckinCheckout.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_CHECKIN_CHECKOUT', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_CHECKIN_CHECKOUT;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp theo kỳ: xóa mềm giới hạn theo [WorkingDay] có trong staging.
   Khóa: [WorkingDay], [PACode], [Outlet], [WorkingShiftCode], [BranchCode]. BranchCode có thể NULL: không kiểm tra NULL, so khớp bằng ISNULL(BranchCode, N'').
   Trùng khóa trong staging: không báo lỗi, mỗi khóa giữ 1 dòng (bảng tạm #Src). Dòng giữ lại chọn cố định theo thứ tự
   các cột không phải khóa (bỏ cột NVARCHAR(MAX)), để chạy lại cùng dữ liệu luôn chọn cùng 1 dòng.
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_CHECKIN_CHECKOUT] @PipelineRunId [NVARCHAR](100) AS
BEGIN
    SET NOCOUNT ON;

    DECLARE @Now      DATETIME2(0);
    DECLARE @StgRows  INT;
    DECLARE @NullKeys INT;
    DECLARE @Msg      NVARCHAR(2048);
    DECLARE @Step     NVARCHAR(100);
    DECLARE @ErrCode  INT;
    DECLARE @DupKeys  BIGINT;
    DECLARE @DupRows  BIGINT;
    DECLARE @ScopeFrom DATE;
    DECLARE @ScopeTo   DATE;

    SET @Now = SYSDATETIME();

    BEGIN TRY
        SET @Step = N'Kiểm tra STG';

        /* 4.1 Kiểm tra dữ liệu staging trước khi đụng vào bảng đích */
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_CHECKIN_CHECKOUT_FS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_CHECKIN_CHECKOUT_FS
                         WHERE [WorkingDay] IS NULL
                            OR [PACode] IS NULL
                            OR [Outlet] IS NULL
                            OR [WorkingShiftCode] IS NULL
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([Outlet])) = N''
                            OR LTRIM(RTRIM([WorkingShiftCode])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([WorkingDay], [PACode], [Outlet], [WorkingShiftCode]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_CHECKIN_CHECKOUT_FS AS s
        GROUP BY s.[WorkingDay], s.[PACode], s.[Outlet], s.[WorkingShiftCode], ISNULL(s.[BranchCode], N'')
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_CHECKIN_CHECKOUT', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        SET @Step = N'Lọc trùng khóa';

        /* Lọc trùng khóa: mỗi khóa giữ 1 dòng */
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[BranchCode], x.[BranchName], x.[SalesRegion], x.[SalesArea], x.[Province], x.[Ward],
               x.[Outlet], x.[OutletName], x.[PACode], x.[PAName], x.[PAType], x.[PALCode],
               x.[PALName], x.[PASCode], x.[PASName], x.[WorkingDay], x.[WorkingShiftCode], x.[StartTime],
               x.[EndTime], x.[PAAbsent], x.[OutletOperation], x.[CheckinTime], x.[CheckoutTime], x.[TotalWorkingHours],
               x.[CheckinLatitude], x.[CheckinLongitude], x.[CheckoutLatitude], x.[CheckoutLongitude], x.[CheckinNote], x.[CheckoutNote],
               x.[IsEvent], x.[EventCode], x.[EventType]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[WorkingDay], s.[PACode], s.[Outlet], s.[WorkingShiftCode], ISNULL(s.[BranchCode], N'')
                                      ORDER BY s.[BranchName], s.[SalesRegion], s.[SalesArea], s.[OutletName], s.[PAName],
                                               s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName],
                                               s.[StartTime], s.[EndTime], s.[PAAbsent], s.[OutletOperation], s.[CheckinTime],
                                               s.[CheckoutTime], s.[TotalWorkingHours], s.[CheckinLatitude], s.[CheckinLongitude], s.[CheckoutLatitude],
                                               s.[CheckoutLongitude], s.[IsEvent], s.[EventCode], s.[EventType]) AS RowNo
            FROM STG.PA_CHECKIN_CHECKOUT_FS AS s
        ) AS x
        WHERE x.RowNo = 1;

        /* Phạm vi nạp của lần chạy này: chỉ xóa mềm trong khoảng [WorkingDay] có trong staging */
        SET @ScopeFrom = (SELECT MIN([WorkingDay]) FROM STG.PA_CHECKIN_CHECKOUT_FS);
        SET @ScopeTo   = (SELECT MAX([WorkingDay]) FROM STG.PA_CHECKIN_CHECKOUT_FS);

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* 4.2 UPDATE dòng có thay đổi (hoặc từng bị xóa mềm nay xuất hiện lại)
               So sánh an toàn với NULL cho mọi kiểu dữ liệu */

        -- Synapse: UPDATE ... FROM chỉ dùng join ngầm, không alias bảng đích
        UPDATE DWH.PA_CHECKIN_CHECKOUT_F
        SET    [BranchName] = s.[BranchName],
               [SalesRegion] = s.[SalesRegion],
               [SalesArea] = s.[SalesArea],
               [Province] = s.[Province],
               [Ward] = s.[Ward],
               [OutletName] = s.[OutletName],
               [PAName] = s.[PAName],
               [PAType] = s.[PAType],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [StartTime] = s.[StartTime],
               [EndTime] = s.[EndTime],
               [PAAbsent] = s.[PAAbsent],
               [OutletOperation] = s.[OutletOperation],
               [CheckinTime] = s.[CheckinTime],
               [CheckoutTime] = s.[CheckoutTime],
               [TotalWorkingHours] = s.[TotalWorkingHours],
               [CheckinLatitude] = s.[CheckinLatitude],
               [CheckinLongitude] = s.[CheckinLongitude],
               [CheckoutLatitude] = s.[CheckoutLatitude],
               [CheckoutLongitude] = s.[CheckoutLongitude],
               [CheckinNote] = s.[CheckinNote],
               [CheckoutNote] = s.[CheckoutNote],
               [IsEvent] = s.[IsEvent],
               [EventCode] = s.[EventCode],
               [EventType] = s.[EventType],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_CHECKIN_CHECKOUT_F.[WorkingDay] = s.[WorkingDay]
          AND DWH.PA_CHECKIN_CHECKOUT_F.[PACode] = s.[PACode]
          AND DWH.PA_CHECKIN_CHECKOUT_F.[Outlet] = s.[Outlet]
          AND DWH.PA_CHECKIN_CHECKOUT_F.[WorkingShiftCode] = s.[WorkingShiftCode]
          AND ISNULL(DWH.PA_CHECKIN_CHECKOUT_F.[BranchCode], N'') = ISNULL(s.[BranchCode], N'')
          AND (   DWH.PA_CHECKIN_CHECKOUT_F.IsDeleted = 1
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[BranchName] <> s.[BranchName]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[BranchName] IS NULL AND s.[BranchName] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[BranchName] IS NOT NULL AND s.[BranchName] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[SalesRegion] <> s.[SalesRegion]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[SalesRegion] IS NULL AND s.[SalesRegion] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[SalesRegion] IS NOT NULL AND s.[SalesRegion] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[SalesArea] <> s.[SalesArea]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[SalesArea] IS NULL AND s.[SalesArea] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[SalesArea] IS NOT NULL AND s.[SalesArea] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[Province] <> s.[Province]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[Province] IS NULL AND s.[Province] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[Province] IS NOT NULL AND s.[Province] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[Ward] <> s.[Ward]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[Ward] IS NULL AND s.[Ward] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[Ward] IS NOT NULL AND s.[Ward] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[OutletName] <> s.[OutletName]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[OutletName] IS NULL AND s.[OutletName] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[OutletName] IS NOT NULL AND s.[OutletName] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PAName] <> s.[PAName]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PAType] <> s.[PAType]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PALName] <> s.[PALName]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PASName] <> s.[PASName]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[StartTime] <> s.[StartTime]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[StartTime] IS NULL AND s.[StartTime] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[StartTime] IS NOT NULL AND s.[StartTime] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[EndTime] <> s.[EndTime]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EndTime] IS NULL AND s.[EndTime] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EndTime] IS NOT NULL AND s.[EndTime] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[PAAbsent] <> s.[PAAbsent]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAAbsent] IS NULL AND s.[PAAbsent] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[PAAbsent] IS NOT NULL AND s.[PAAbsent] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[OutletOperation] <> s.[OutletOperation]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[OutletOperation] IS NULL AND s.[OutletOperation] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[OutletOperation] IS NOT NULL AND s.[OutletOperation] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckinTime] <> s.[CheckinTime]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinTime] IS NULL AND s.[CheckinTime] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinTime] IS NOT NULL AND s.[CheckinTime] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutTime] <> s.[CheckoutTime]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutTime] IS NULL AND s.[CheckoutTime] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutTime] IS NOT NULL AND s.[CheckoutTime] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[TotalWorkingHours] <> s.[TotalWorkingHours]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[TotalWorkingHours] IS NULL AND s.[TotalWorkingHours] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[TotalWorkingHours] IS NOT NULL AND s.[TotalWorkingHours] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLatitude] <> s.[CheckinLatitude]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLatitude] IS NULL AND s.[CheckinLatitude] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLatitude] IS NOT NULL AND s.[CheckinLatitude] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLongitude] <> s.[CheckinLongitude]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLongitude] IS NULL AND s.[CheckinLongitude] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinLongitude] IS NOT NULL AND s.[CheckinLongitude] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLatitude] <> s.[CheckoutLatitude]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLatitude] IS NULL AND s.[CheckoutLatitude] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLatitude] IS NOT NULL AND s.[CheckoutLatitude] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLongitude] <> s.[CheckoutLongitude]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLongitude] IS NULL AND s.[CheckoutLongitude] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutLongitude] IS NOT NULL AND s.[CheckoutLongitude] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckinNote] <> s.[CheckinNote]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinNote] IS NULL AND s.[CheckinNote] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckinNote] IS NOT NULL AND s.[CheckinNote] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutNote] <> s.[CheckoutNote]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutNote] IS NULL AND s.[CheckoutNote] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[CheckoutNote] IS NOT NULL AND s.[CheckoutNote] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[IsEvent] <> s.[IsEvent]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[IsEvent] IS NULL AND s.[IsEvent] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[IsEvent] IS NOT NULL AND s.[IsEvent] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[EventCode] <> s.[EventCode]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EventCode] IS NULL AND s.[EventCode] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EventCode] IS NOT NULL AND s.[EventCode] IS NULL) )
               OR  (   DWH.PA_CHECKIN_CHECKOUT_F.[EventType] <> s.[EventType]
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EventType] IS NULL AND s.[EventType] IS NOT NULL)
               OR (DWH.PA_CHECKIN_CHECKOUT_F.[EventType] IS NOT NULL AND s.[EventType] IS NULL) ) );

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.3 Xóa mềm: có ở đích nhưng không còn ở nguồn */

        UPDATE DWH.PA_CHECKIN_CHECKOUT_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_CHECKIN_CHECKOUT_F.[WorkingDay] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[WorkingDay] = DWH.PA_CHECKIN_CHECKOUT_F.[WorkingDay]
                             AND s.[PACode] = DWH.PA_CHECKIN_CHECKOUT_F.[PACode]
                             AND s.[Outlet] = DWH.PA_CHECKIN_CHECKOUT_F.[Outlet]
                             AND s.[WorkingShiftCode] = DWH.PA_CHECKIN_CHECKOUT_F.[WorkingShiftCode]
                             AND ISNULL(s.[BranchCode], N'') = ISNULL(DWH.PA_CHECKIN_CHECKOUT_F.[BranchCode], N''));

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT dòng mới */

        INSERT INTO DWH.PA_CHECKIN_CHECKOUT_F
              ([BranchCode], [BranchName], [SalesRegion], [SalesArea], [Province], [Ward], [Outlet], [OutletName], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [WorkingDay], [WorkingShiftCode], [StartTime], [EndTime], [PAAbsent], [OutletOperation], [CheckinTime], [CheckoutTime], [TotalWorkingHours], [CheckinLatitude], [CheckinLongitude], [CheckoutLatitude], [CheckoutLongitude], [CheckinNote], [CheckoutNote], [IsEvent], [EventCode], [EventType], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[BranchCode], s.[BranchName], s.[SalesRegion], s.[SalesArea], s.[Province], s.[Ward], s.[Outlet], s.[OutletName], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[WorkingDay], s.[WorkingShiftCode], s.[StartTime], s.[EndTime], s.[PAAbsent], s.[OutletOperation], s.[CheckinTime], s.[CheckoutTime], s.[TotalWorkingHours], s.[CheckinLatitude], s.[CheckinLongitude], s.[CheckoutLatitude], s.[CheckoutLongitude], s.[CheckinNote], s.[CheckoutNote], s.[IsEvent], s.[EventCode], s.[EventType], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_CHECKIN_CHECKOUT_F AS t
                           WHERE t.[WorkingDay] = s.[WorkingDay]
                             AND t.[PACode] = s.[PACode]
                             AND t.[Outlet] = s.[Outlet]
                             AND t.[WorkingShiftCode] = s.[WorkingShiftCode]
                             AND ISNULL(t.[BranchCode], N'') = ISNULL(s.[BranchCode], N''));

        COMMIT TRAN;

        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_CHECKIN_CHECKOUT', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO
