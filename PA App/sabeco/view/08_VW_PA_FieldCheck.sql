/* =====================================================================
   View Power BI cho Field Check (dạng câu hỏi - câu trả lời)
   Nguồn           : DWH.PA_FIELD_CHECK_F (dạng dọc: mỗi dòng = 1 tiêu chí của 1 lượt chấm), chỉ lấy IsDeleted = 0.
   Tách 2 view để Power BI không bị nhân số liệu của lượt chấm theo số tiêu chí:
     DWH.VW_PA_FIELD_CHECK_HEADER_F  1 dòng / 1 lượt chấm   : PA, điểm bán, ngày, người chấm, xếp loại, % thực đạt, trạng thái
     DWH.VW_PA_FIELD_CHECK_ANSWER_F  1 dòng / 1 câu trả lời : câu hỏi (nhóm tiêu chí, tiêu chí, thứ tự) + kết quả
   Khóa (theo câu truy vấn nguồn query/Nhom3_TheoThang/08_PA_FieldCheck.sql):
     FieldCheckID = mã mẫu phiếu Field Check; CheckID = mã lượt chấm (OM_FieldCheckAccordingToCustomer.ID);
     GeneralID, CriteriaID = nhóm tiêu chí, tiêu chí trong mẫu phiếu.
     CheckKey = FieldCheckID|CheckID|PACode|CustID  (giống khóa merge, bỏ phần tiêu chí)
   Quan hệ trong Power BI: Header[CheckKey] 1 - n Answer[CheckKey].
   Cột thêm:
     Answer.PassFlag      1 = Đạt, 0 = Không đạt, NULL = câu không chấm Đạt/Không đạt (vd "Chủ động ngay (≤1–2 phút)").
     Answer.QuestionOrder thứ tự tiêu chí trong mẫu phiếu (1, 2, 3...), dùng để sắp xếp.
     Header.ActAchPct     % thực đạt dạng số (ActAch1 gốc là chuỗi); chuỗi không đổi được -> NULL.
     Header.CriteriaCnt, PassCnt, FailCnt : số tiêu chí, số Đạt, số Không đạt của lượt chấm.
   Chạy sau        : table/dwh/08_PA_FieldCheck.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

/* ---------- Lượt chấm: 1 dòng / lượt ---------- */
IF OBJECT_ID(N'DWH.VW_PA_FIELD_CHECK_HEADER_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_FIELD_CHECK_HEADER_F;
GO
CREATE VIEW DWH.VW_PA_FIELD_CHECK_HEADER_F
AS
SELECT
    CONCAT([FieldCheckID], N'|', [CheckID], N'|', [PACode], N'|', [CustID]) AS [CheckKey],
    [FieldCheckID],
    [CheckID],
    [Cycle],
    [CycleNbr],
    [VisitDate],
    [RegionCode],
    [RegionName],
    [AreaCode],
    [AreaName],
    [ProvinceCode],
    [Province],
    [DistrictCode],
    [District],
    [PACode],
    [PAName],
    [PAType],
    [PALCode],
    [PALName],
    [PASCode],
    [PASName],
    [CustID],
    [CustName],
    [Address],
    [ExecutorCode],
    [Executor],
    [ScoringResults],
    [ActAch1],
    TRY_CAST(REPLACE(REPLACE(LTRIM(RTRIM([ActAch1])), N'%', N''), N',', N'.') AS DECIMAL(9, 2)) AS [ActAchPct],
    [Status],
    [CriteriaCnt],
    [PassCnt],
    [FailCnt],
    [UpdatedAt]
FROM
(
    SELECT
        f.*,
        ROW_NUMBER() OVER (PARTITION BY f.[FieldCheckID], f.[CheckID], f.[PACode], f.[CustID]
                           ORDER BY f.[UpdatedAt] DESC, f.[GeneralID], f.[CriteriaID])               AS [RowNo],
        COUNT(*)     OVER (PARTITION BY f.[FieldCheckID], f.[CheckID], f.[PACode], f.[CustID])       AS [CriteriaCnt],
        SUM(CASE WHEN f.[PassFlag] = 1 THEN 1 ELSE 0 END)
                     OVER (PARTITION BY f.[FieldCheckID], f.[CheckID], f.[PACode], f.[CustID])       AS [PassCnt],
        SUM(CASE WHEN f.[PassFlag] = 0 THEN 1 ELSE 0 END)
                     OVER (PARTITION BY f.[FieldCheckID], f.[CheckID], f.[PACode], f.[CustID])       AS [FailCnt]
    FROM
    (
        SELECT
            d.[FieldCheckID], d.[CheckID], d.[GeneralID], d.[CriteriaID],
            d.[Cycle], d.[CycleNbr], d.[VisitDate],
            d.[RegionCode], d.[RegionName], d.[AreaCode], d.[AreaName],
            d.[ProvinceCode], d.[Province], d.[DistrictCode], d.[District],
            d.[PACode], d.[PAName], d.[PAType], d.[PALCode], d.[PALName], d.[PASCode], d.[PASName],
            d.[CustID], d.[CustName], d.[Address],
            d.[ExecutorCode], d.[Executor], d.[ScoringResults], d.[ActAch1], d.[Status],
            d.[UpdatedAt],
            CASE WHEN LTRIM(d.[Response]) LIKE N'Không đạt%' THEN 0
                 WHEN LTRIM(d.[Response]) LIKE N'Đạt%'       THEN 1
            END AS [PassFlag]
        FROM DWH.PA_FIELD_CHECK_F AS d
        WHERE d.[IsDeleted] = 0
    ) AS f
) AS x
WHERE x.[RowNo] = 1;
GO

/* ---------- Câu hỏi + câu trả lời: 1 dòng / tiêu chí của 1 lượt ---------- */
IF OBJECT_ID(N'DWH.VW_PA_FIELD_CHECK_ANSWER_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_FIELD_CHECK_ANSWER_F;
GO
CREATE VIEW DWH.VW_PA_FIELD_CHECK_ANSWER_F
AS
SELECT
    CONCAT([FieldCheckID], N'|', [CheckID], N'|', [PACode], N'|', [CustID]) AS [CheckKey],
    [FieldCheckID],
    [CheckID],
    [VisitDate],
    [GeneralID],
    CAST([General]  AS NVARCHAR(4000))                                        AS [General],
    [CriteriaID],
    CAST([Criteria] AS NVARCHAR(4000))                                        AS [Criteria],
    DENSE_RANK() OVER (PARTITION BY [FieldCheckID] ORDER BY [GeneralID], [CriteriaID]) AS [QuestionOrder],
    CAST([Response] AS NVARCHAR(4000))                                        AS [Response],
    CASE WHEN LTRIM([Response]) LIKE N'Không đạt%' THEN 0
         WHEN LTRIM([Response]) LIKE N'Đạt%'       THEN 1
    END                                                                       AS [PassFlag],
    [UpdatedAt]
FROM DWH.PA_FIELD_CHECK_F
WHERE [IsDeleted] = 0;
GO
