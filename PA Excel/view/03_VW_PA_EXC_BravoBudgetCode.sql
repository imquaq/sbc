/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_BRAVO_BUDGET_CODE_D
   Nguồn           : DWH.PA_EXC_BRAVO_BUDGET_CODE_D (danh mục), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_BRAVO_BUDGET_CODE_D TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/03_PA_EXC_BravoBudgetCode.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_BRAVO_BUDGET_CODE_D') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_BRAVO_BUDGET_CODE_D;
GO
CREATE VIEW DWH.VW_PA_EXC_BRAVO_BUDGET_CODE_D
AS
SELECT
    BudgetCode,
    BudgetName,
    CostCode,
    StaffType,
    CostGroup,
    UpdatedAt
FROM DWH.PA_EXC_BRAVO_BUDGET_CODE_D
WHERE IsDeleted = 0;
GO