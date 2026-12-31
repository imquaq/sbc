/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
   Nguồn           : DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
                     Target là tỷ lệ 0 - 1, chỉ tiêu của tháng 9.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/15_PA_EXC_ShareOfTableTarget_M09.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F;
GO
CREATE VIEW DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
AS
SELECT
    SalesArea,
    PASCode,
    PASName,
    PALCode,
    PALName,
    OutletCode,
    OutletName,
    Target,
    UpdatedAt
FROM DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
WHERE IsDeleted = 0;
GO