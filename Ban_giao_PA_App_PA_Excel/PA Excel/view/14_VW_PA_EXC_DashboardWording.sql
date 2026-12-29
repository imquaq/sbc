/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_DASHBOARD_WORDING_D
   Nguồn           : DWH.PA_EXC_DASHBOARD_WORDING_D (danh mục), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_DASHBOARD_WORDING_D TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/14_PA_EXC_DashboardWording.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_DASHBOARD_WORDING_D') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_DASHBOARD_WORDING_D;
GO
CREATE VIEW DWH.VW_PA_EXC_DASHBOARD_WORDING_D
AS
SELECT
    WordingID,
    Version,
    KPI,
    PageName,
    ImageName,
    CurrentText,
    FinalVI,
    FinalEN,
    ShortVI,
    ShortEN,
    DraftNote,
    UpdatedAt
FROM DWH.PA_EXC_DASHBOARD_WORDING_D
WHERE IsDeleted = 0;
GO