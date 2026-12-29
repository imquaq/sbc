/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_CALL_EXCLUSION_F
   Nguồn           : DWH.PA_EXC_CALL_EXCLUSION_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_CALL_EXCLUSION_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/06_PA_EXC_CallExclusion.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_CALL_EXCLUSION_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_CALL_EXCLUSION_F;
GO
CREATE VIEW DWH.VW_PA_EXC_CALL_EXCLUSION_F
AS
SELECT
    EmployeeCode,
    EmployeeName,
    Position,
    ExclusionType,
    ExclusionReason,
    Note,
    ExplanationDate,
    AttachmentImage,
    UpdatedAt
FROM DWH.PA_EXC_CALL_EXCLUSION_F
WHERE IsDeleted = 0;
GO