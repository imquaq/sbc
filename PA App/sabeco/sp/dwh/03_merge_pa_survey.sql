/* Đồng bộ STG.PA_SURVEY_FS -> DWH.PA_SURVEY_F (theo cấu trúc bảng trong sabeco/table/dwh/03_PA_Survey.sql) */
IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.MERGE_PA_SURVEY', N'P') IS NOT NULL
    DROP PROCEDURE ADF.MERGE_PA_SURVEY;
GO
SET ANSI_NULLS ON
GO
SET QUOTED_IDENTIFIER ON
GO
/* Nạp theo kỳ: xóa mềm giới hạn theo [SurveyDate] có trong staging.
   Khóa: [SurveyDate], [PACode], [SurveyCode], [CustId], [SurveyTime], [NoQuestions]. CustId có thể NULL: không kiểm tra NULL, so khớp bằng ISNULL(CustId, N'').
   Trùng khóa trong staging: không báo lỗi, mỗi khóa giữ 1 dòng (bảng tạm #Src). Dòng giữ lại chọn cố định theo thứ tự
   các cột không phải khóa (bỏ cột NVARCHAR(MAX)), để chạy lại cùng dữ liệu luôn chọn cùng 1 dòng.
   Trùng khóa: chỉ đếm rồi ghi DUPLICATE vào ADF.PA_LOG để theo dõi, merge vẫn chạy tiếp. Lỗi: ghi ERROR kèm bước và mã lỗi. */
CREATE PROC [ADF].[MERGE_PA_SURVEY] @PipelineRunId [NVARCHAR](100) AS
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
        SET @StgRows  = (SELECT COUNT(*) FROM STG.PA_SURVEY_FS);

        SET @NullKeys = (SELECT COUNT(*) FROM STG.PA_SURVEY_FS
                         WHERE [SurveyDate] IS NULL
                            OR [PACode] IS NULL
                            OR [SurveyCode] IS NULL
                            OR [SurveyTime] IS NULL
                            OR [NoQuestions] IS NULL
                            OR LTRIM(RTRIM([PACode])) = N''
                            OR LTRIM(RTRIM([SurveyCode])) = N'');

        IF @StgRows = 0
        BEGIN
            THROW 50001, N'Staging rỗng - dừng lại để không xác định được phạm vi xóa mềm của bảng đích.', 1;
        END

        IF @NullKeys > 0
        BEGIN
            THROW 50002, N'Staging có cột khóa NULL/rỗng ([SurveyDate], [PACode], [SurveyCode], [SurveyTime], [NoQuestions]).', 1;
        END

        /* Đếm khóa trùng trong staging, có thì ghi log rồi chạy tiếp */
        SET @Step = N'Đếm trùng khóa';

        IF OBJECT_ID(N'tempdb..#Dup') IS NOT NULL DROP TABLE #Dup;
        CREATE TABLE #Dup
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT COUNT_BIG(*) AS CNT
        FROM   STG.PA_SURVEY_FS AS s
        GROUP BY s.[SurveyDate], s.[PACode], s.[SurveyCode], ISNULL(s.[CustId], N''), s.[SurveyTime], s.[NoQuestions]
        HAVING COUNT_BIG(*) > 1;

        SET @DupKeys = (SELECT COUNT_BIG(*) FROM #Dup);
        SET @DupRows = (SELECT ISNULL(SUM(CNT - 1), 0) FROM #Dup);

        DROP TABLE #Dup;

        IF @DupKeys > 0
        BEGIN
            SET @Msg = N'Trùng khóa: ' + CAST(@DupKeys AS NVARCHAR(20)) + N' khóa, dư ' + CAST(@DupRows AS NVARCHAR(20))
                       + N' dòng trên ' + CAST(@StgRows AS NVARCHAR(20)) + N' dòng STG - mỗi khóa giữ 1 dòng';
            EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SURVEY', N'DUPLICATE', @Step, @StgRows, @DupKeys, @DupRows, NULL, @Msg;
        END

        SET @Step = N'Lọc trùng khóa';

        /* Lọc trùng khóa: mỗi khóa giữ 1 dòng */
        IF OBJECT_ID(N'tempdb..#Src') IS NOT NULL DROP TABLE #Src;
        CREATE TABLE #Src
        WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP )
        AS
        SELECT x.[SalesAreaCode], x.[SalesAreaName], x.[BranchCode], x.[BranchName], x.[ProvinceCode], x.[ProvinceName],
               x.[DistrictCode], x.[DistrictName], x.[PACode], x.[PAName], x.[PAType], x.[PALCode],
               x.[PALName], x.[PASCode], x.[PASName], x.[CustId], x.[CustName], x.[ConsumerName],
               x.[Phone], x.[ContactName], x.[Email], x.[Territory], x.[Addr], x.[Note],
               x.[SurveyDate], x.[SurveyTime], x.[SurveyCode], x.[SurveyName], x.[NoQuestions], x.[Question],
               x.[Answers]
        FROM
        (
            SELECT s.*,
                   ROW_NUMBER() OVER (PARTITION BY s.[SurveyDate], s.[PACode], s.[SurveyCode], ISNULL(s.[CustId], N''), s.[SurveyTime], s.[NoQuestions]
                                      ORDER BY s.[SalesAreaCode], s.[SalesAreaName], s.[BranchCode], s.[BranchName], s.[ProvinceCode],
                                               s.[ProvinceName], s.[DistrictCode], s.[DistrictName], s.[PAName], s.[PAType],
                                               s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[CustName],
                                               s.[ConsumerName], s.[Phone], s.[ContactName], s.[Email], s.[Territory]) AS RowNo
            FROM STG.PA_SURVEY_FS AS s
        ) AS x
        WHERE x.RowNo = 1;

        /* Phạm vi nạp của lần chạy này: chỉ xóa mềm trong khoảng [SurveyDate] có trong staging */
        SET @ScopeFrom = (SELECT MIN([SurveyDate]) FROM STG.PA_SURVEY_FS);
        SET @ScopeTo   = (SELECT MAX([SurveyDate]) FROM STG.PA_SURVEY_FS);

        BEGIN TRAN;

        SET @Step = N'UPDATE DWH';

        /* 4.2 UPDATE dòng có thay đổi (hoặc từng bị xóa mềm nay xuất hiện lại)
               So sánh an toàn với NULL cho mọi kiểu dữ liệu */

        -- Synapse: UPDATE ... FROM chỉ dùng join ngầm, không alias bảng đích
        UPDATE DWH.PA_SURVEY_F
        SET    [SalesAreaCode] = s.[SalesAreaCode],
               [SalesAreaName] = s.[SalesAreaName],
               [BranchCode] = s.[BranchCode],
               [BranchName] = s.[BranchName],
               [ProvinceCode] = s.[ProvinceCode],
               [ProvinceName] = s.[ProvinceName],
               [DistrictCode] = s.[DistrictCode],
               [DistrictName] = s.[DistrictName],
               [PAName] = s.[PAName],
               [PAType] = s.[PAType],
               [PALCode] = s.[PALCode],
               [PALName] = s.[PALName],
               [PASCode] = s.[PASCode],
               [PASName] = s.[PASName],
               [CustName] = s.[CustName],
               [ConsumerName] = s.[ConsumerName],
               [Phone] = s.[Phone],
               [ContactName] = s.[ContactName],
               [Email] = s.[Email],
               [Territory] = s.[Territory],
               [Addr] = s.[Addr],
               [Note] = s.[Note],
               [SurveyName] = s.[SurveyName],
               [Question] = s.[Question],
               [Answers] = s.[Answers],
               IsDeleted = 0,
               DeletedAt = NULL,
               UpdatedAt = @Now
        FROM   #Src AS s
        WHERE  DWH.PA_SURVEY_F.[SurveyDate] = s.[SurveyDate]
          AND DWH.PA_SURVEY_F.[PACode] = s.[PACode]
          AND DWH.PA_SURVEY_F.[SurveyCode] = s.[SurveyCode]
          AND ISNULL(DWH.PA_SURVEY_F.[CustId], N'') = ISNULL(s.[CustId], N'')
          AND DWH.PA_SURVEY_F.[SurveyTime] = s.[SurveyTime]
          AND DWH.PA_SURVEY_F.[NoQuestions] = s.[NoQuestions]
          AND (   DWH.PA_SURVEY_F.IsDeleted = 1
               OR  (   DWH.PA_SURVEY_F.[SalesAreaCode] <> s.[SalesAreaCode]
               OR (DWH.PA_SURVEY_F.[SalesAreaCode] IS NULL AND s.[SalesAreaCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[SalesAreaCode] IS NOT NULL AND s.[SalesAreaCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[SalesAreaName] <> s.[SalesAreaName]
               OR (DWH.PA_SURVEY_F.[SalesAreaName] IS NULL AND s.[SalesAreaName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[SalesAreaName] IS NOT NULL AND s.[SalesAreaName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[BranchCode] <> s.[BranchCode]
               OR (DWH.PA_SURVEY_F.[BranchCode] IS NULL AND s.[BranchCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[BranchCode] IS NOT NULL AND s.[BranchCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[BranchName] <> s.[BranchName]
               OR (DWH.PA_SURVEY_F.[BranchName] IS NULL AND s.[BranchName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[BranchName] IS NOT NULL AND s.[BranchName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[ProvinceCode] <> s.[ProvinceCode]
               OR (DWH.PA_SURVEY_F.[ProvinceCode] IS NULL AND s.[ProvinceCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[ProvinceCode] IS NOT NULL AND s.[ProvinceCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[ProvinceName] <> s.[ProvinceName]
               OR (DWH.PA_SURVEY_F.[ProvinceName] IS NULL AND s.[ProvinceName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[ProvinceName] IS NOT NULL AND s.[ProvinceName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[DistrictCode] <> s.[DistrictCode]
               OR (DWH.PA_SURVEY_F.[DistrictCode] IS NULL AND s.[DistrictCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[DistrictCode] IS NOT NULL AND s.[DistrictCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[DistrictName] <> s.[DistrictName]
               OR (DWH.PA_SURVEY_F.[DistrictName] IS NULL AND s.[DistrictName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[DistrictName] IS NOT NULL AND s.[DistrictName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PAName] <> s.[PAName]
               OR (DWH.PA_SURVEY_F.[PAName] IS NULL AND s.[PAName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PAName] IS NOT NULL AND s.[PAName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PAType] <> s.[PAType]
               OR (DWH.PA_SURVEY_F.[PAType] IS NULL AND s.[PAType] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PAType] IS NOT NULL AND s.[PAType] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PALCode] <> s.[PALCode]
               OR (DWH.PA_SURVEY_F.[PALCode] IS NULL AND s.[PALCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PALCode] IS NOT NULL AND s.[PALCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PALName] <> s.[PALName]
               OR (DWH.PA_SURVEY_F.[PALName] IS NULL AND s.[PALName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PALName] IS NOT NULL AND s.[PALName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PASCode] <> s.[PASCode]
               OR (DWH.PA_SURVEY_F.[PASCode] IS NULL AND s.[PASCode] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PASCode] IS NOT NULL AND s.[PASCode] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[PASName] <> s.[PASName]
               OR (DWH.PA_SURVEY_F.[PASName] IS NULL AND s.[PASName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[PASName] IS NOT NULL AND s.[PASName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[CustName] <> s.[CustName]
               OR (DWH.PA_SURVEY_F.[CustName] IS NULL AND s.[CustName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[CustName] IS NOT NULL AND s.[CustName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[ConsumerName] <> s.[ConsumerName]
               OR (DWH.PA_SURVEY_F.[ConsumerName] IS NULL AND s.[ConsumerName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[ConsumerName] IS NOT NULL AND s.[ConsumerName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Phone] <> s.[Phone]
               OR (DWH.PA_SURVEY_F.[Phone] IS NULL AND s.[Phone] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Phone] IS NOT NULL AND s.[Phone] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[ContactName] <> s.[ContactName]
               OR (DWH.PA_SURVEY_F.[ContactName] IS NULL AND s.[ContactName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[ContactName] IS NOT NULL AND s.[ContactName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Email] <> s.[Email]
               OR (DWH.PA_SURVEY_F.[Email] IS NULL AND s.[Email] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Email] IS NOT NULL AND s.[Email] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Territory] <> s.[Territory]
               OR (DWH.PA_SURVEY_F.[Territory] IS NULL AND s.[Territory] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Territory] IS NOT NULL AND s.[Territory] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Addr] <> s.[Addr]
               OR (DWH.PA_SURVEY_F.[Addr] IS NULL AND s.[Addr] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Addr] IS NOT NULL AND s.[Addr] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Note] <> s.[Note]
               OR (DWH.PA_SURVEY_F.[Note] IS NULL AND s.[Note] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Note] IS NOT NULL AND s.[Note] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[SurveyName] <> s.[SurveyName]
               OR (DWH.PA_SURVEY_F.[SurveyName] IS NULL AND s.[SurveyName] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[SurveyName] IS NOT NULL AND s.[SurveyName] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Question] <> s.[Question]
               OR (DWH.PA_SURVEY_F.[Question] IS NULL AND s.[Question] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Question] IS NOT NULL AND s.[Question] IS NULL) )
               OR  (   DWH.PA_SURVEY_F.[Answers] <> s.[Answers]
               OR (DWH.PA_SURVEY_F.[Answers] IS NULL AND s.[Answers] IS NOT NULL)
               OR (DWH.PA_SURVEY_F.[Answers] IS NOT NULL AND s.[Answers] IS NULL) ) );

        SET @Step = N'Xóa mềm ở DWH';

        /* 4.3 Xóa mềm: có ở đích nhưng không còn ở nguồn */

        UPDATE DWH.PA_SURVEY_F
        SET    IsDeleted = 1,
               DeletedAt = @Now,
               UpdatedAt = @Now
        WHERE  IsDeleted = 0
          AND  DWH.PA_SURVEY_F.[SurveyDate] BETWEEN @ScopeFrom AND @ScopeTo
          AND  NOT EXISTS (SELECT 1 FROM #Src AS s
                           WHERE s.[SurveyDate] = DWH.PA_SURVEY_F.[SurveyDate]
                             AND s.[PACode] = DWH.PA_SURVEY_F.[PACode]
                             AND s.[SurveyCode] = DWH.PA_SURVEY_F.[SurveyCode]
                             AND ISNULL(s.[CustId], N'') = ISNULL(DWH.PA_SURVEY_F.[CustId], N'')
                             AND s.[SurveyTime] = DWH.PA_SURVEY_F.[SurveyTime]
                             AND s.[NoQuestions] = DWH.PA_SURVEY_F.[NoQuestions]);

        SET @Step = N'INSERT vào DWH';

        /* 4.4 INSERT dòng mới */

        INSERT INTO DWH.PA_SURVEY_F
              ([SalesAreaCode], [SalesAreaName], [BranchCode], [BranchName], [ProvinceCode], [ProvinceName], [DistrictCode], [DistrictName], [PACode], [PAName], [PAType], [PALCode], [PALName], [PASCode], [PASName], [CustId], [CustName], [ConsumerName], [Phone], [ContactName], [Email], [Territory], [Addr], [Note], [SurveyDate], [SurveyTime], [SurveyCode], [SurveyName], [NoQuestions], [Question], [Answers], IsDeleted, CreatedAt, UpdatedAt, DeletedAt)
        SELECT s.[SalesAreaCode], s.[SalesAreaName], s.[BranchCode], s.[BranchName], s.[ProvinceCode], s.[ProvinceName], s.[DistrictCode], s.[DistrictName], s.[PACode], s.[PAName], s.[PAType], s.[PALCode], s.[PALName], s.[PASCode], s.[PASName], s.[CustId], s.[CustName], s.[ConsumerName], s.[Phone], s.[ContactName], s.[Email], s.[Territory], s.[Addr], s.[Note], s.[SurveyDate], s.[SurveyTime], s.[SurveyCode], s.[SurveyName], s.[NoQuestions], s.[Question], s.[Answers], 0, @Now, @Now, NULL
        FROM   #Src AS s
        WHERE  NOT EXISTS (SELECT 1 FROM DWH.PA_SURVEY_F AS t
                           WHERE t.[SurveyDate] = s.[SurveyDate]
                             AND t.[PACode] = s.[PACode]
                             AND t.[SurveyCode] = s.[SurveyCode]
                             AND ISNULL(t.[CustId], N'') = ISNULL(s.[CustId], N'')
                             AND t.[SurveyTime] = s.[SurveyTime]
                             AND t.[NoQuestions] = s.[NoQuestions]);

        COMMIT TRAN;

        DROP TABLE #Src;
    END TRY
    BEGIN CATCH
        -- Synapse: phải ROLLBACK trước khi đọc ERROR_MESSAGE()
        IF @@TRANCOUNT > 0
            ROLLBACK TRAN;

        SET @Msg     = ISNULL(ERROR_MESSAGE(), N'Lỗi không xác định');
        SET @ErrCode = ERROR_NUMBER();

        EXEC ADF.PA_WRITE_LOG @PipelineRunId, N'MERGE', N'MERGE_PA_SURVEY', N'ERROR', @Step, @StgRows, @DupKeys, @DupRows, @ErrCode, @Msg;

        THROW 50000, @Msg, 1;   -- báo lỗi ra ADF để pipeline Failed
    END CATCH
END
GO
