/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_TC_F
   Nguồn           : DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
                     thêm MonthDate = ngày đầu tháng (từ TargetYear, TargetMonth) để nối với bảng lịch.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_TC_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/09_PA_EXC_ProductivityTargetTC.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_TC_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_TC_F;
GO
CREATE VIEW DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_TC_F
AS
SELECT
    TargetYear,
    TargetMonth,
    TCCode,
    Target,
    DATEFROMPARTS(TargetYear, TargetMonth, 1) AS MonthDate,
    UpdatedAt
FROM DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F
WHERE IsDeleted = 0;
GO