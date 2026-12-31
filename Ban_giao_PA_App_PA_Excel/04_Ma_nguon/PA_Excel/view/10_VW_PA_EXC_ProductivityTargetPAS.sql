/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_PAS_F
   Nguồn           : DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
                     thêm MonthDate = ngày đầu tháng (từ TargetYear, TargetMonth) để nối với bảng lịch.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_PAS_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/10_PA_EXC_ProductivityTargetPAS.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_PAS_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_PAS_F;
GO
CREATE VIEW DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_PAS_F
AS
SELECT
    TargetYear,
    TargetMonth,
    TCCode,
    PASCode,
    PASName,
    Target,
    DATEFROMPARTS(TargetYear, TargetMonth, 1) AS MonthDate,
    UpdatedAt
FROM DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F
WHERE IsDeleted = 0;
GO