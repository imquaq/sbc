/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
   Nguồn           : DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
                     thêm MonthDate = ngày đầu tháng (từ ReportYear, ReportMonth) để nối với bảng lịch.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/11_PA_EXC_SfaInventoryUpdateMonthly.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F;
GO
CREATE VIEW DWH.VW_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
AS
SELECT
    ReportYear,
    ReportMonth,
    SalesAreaName,
    ProvinceName,
    OutletCode,
    RefOutletCode,
    OutletName,
    PASCode,
    PASName,
    PALCode,
    PALName,
    SBCStock,
    CompetitorStock,
    DATEFROMPARTS(ReportYear, ReportMonth, 1) AS MonthDate,
    UpdatedAt
FROM DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
WHERE IsDeleted = 0;
GO