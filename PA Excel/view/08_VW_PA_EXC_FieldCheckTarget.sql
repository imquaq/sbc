/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_FIELD_CHECK_TARGET_F
   Nguồn           : DWH.PA_EXC_FIELD_CHECK_TARGET_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_FIELD_CHECK_TARGET_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/08_PA_EXC_FieldCheckTarget.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_FIELD_CHECK_TARGET_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_FIELD_CHECK_TARGET_F;
GO
CREATE VIEW DWH.VW_PA_EXC_FIELD_CHECK_TARGET_F
AS
SELECT
    MonthDate,
    AreaName,
    PASCode,
    PASName,
    PASFieldCheckTarget,
    PASCoachingTarget,
    PASNote,
    PALCode,
    PALName,
    PALFieldCheckTarget,
    PALCoachingTarget,
    PALNote,
    PALStatus,
    PALProvince,
    UpdatedAt
FROM DWH.PA_EXC_FIELD_CHECK_TARGET_F
WHERE IsDeleted = 0;
GO