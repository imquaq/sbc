/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_CICO_EXTRA_HOUR_F
   Nguồn           : DWH.PA_EXC_CICO_EXTRA_HOUR_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_CICO_EXTRA_HOUR_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/07_PA_EXC_CicoExtraHour.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_CICO_EXTRA_HOUR_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_CICO_EXTRA_HOUR_F;
GO
CREATE VIEW DWH.VW_PA_EXC_CICO_EXTRA_HOUR_F
AS
SELECT
    BranchCode,
    BranchName,
    SalesRegion,
    SalesArea,
    ProvinceName,
    WardName,
    OutletCode,
    OutletName,
    PACode,
    PAName,
    PAType,
    PALCode,
    PALName,
    PASCode,
    PASName,
    WorkingDay,
    WorkingShiftCode,
    StartTime,
    EndTime,
    PAAbsent,
    OutletOperation,
    CheckinTime,
    CheckoutTime,
    TotalWorkingHour,
    CheckinLatitude,
    CheckinLongitude,
    CheckoutLatitude,
    CheckoutLongitude,
    CheckinNote,
    CheckoutNote,
    IsEvent,
    EventCode,
    EventType,
    CombinedNote,
    ExtraHour,
    UpdatedAt
FROM DWH.PA_EXC_CICO_EXTRA_HOUR_F
WHERE IsDeleted = 0;
GO