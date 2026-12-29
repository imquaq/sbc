/* =====================================================================
   View Power BI: DWH.VW_PA_SURVEY_F
   Nguồn           : DWH.PA_SURVEY_F, chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Mức dòng        : giữ nguyên như bảng DWH, 1 dòng = 1 câu trả lời của 1 lượt khảo sát (không tách Header / Answer).
                     Thông tin lượt khảo sát (PA, điểm bán, người tiêu dùng) lặp lại theo số câu hỏi:
                     đếm số lượt thì đếm không trùng theo SurveyDate, SurveyTime, PACode, CustId, SurveyCode, không đếm dòng.
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Lưu ý           : có thông tin cá nhân người tiêu dùng (tên, điện thoại, email) - cần phân quyền.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_SURVEY_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/03_PA_Survey.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

IF OBJECT_ID(N'DWH.VW_PA_SURVEY_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_SURVEY_F;
GO
CREATE VIEW DWH.VW_PA_SURVEY_F
AS
SELECT
    [SalesAreaCode],
    [SalesAreaName],
    [BranchCode],
    [BranchName],
    [ProvinceCode],
    [ProvinceName],
    [DistrictCode],
    [DistrictName],
    [PACode],
    [PAName],
    [PAType],
    [PALCode],
    [PALName],
    [PASCode],
    [PASName],
    [CustId],
    [CustName],
    [ConsumerName],
    [Phone],
    [ContactName],
    [Email],
    [Territory],
    [Addr],
    [Note],
    [SurveyDate],
    [SurveyTime],
    [SurveyCode],
    [SurveyName],
    [NoQuestions],
    [Question],
    [Answers],
    [UpdatedAt]
FROM DWH.PA_SURVEY_F
WHERE [IsDeleted] = 0;
GO
