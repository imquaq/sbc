/* =====================================================================
   View Power BI: DWH.VW_PA_CHECKIN_CHECKOUT_F
   Nguồn           : DWH.PA_CHECKIN_CHECKOUT_F, chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_CHECKIN_CHECKOUT_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/10_PA_CheckinCheckout.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

IF OBJECT_ID(N'DWH.VW_PA_CHECKIN_CHECKOUT_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_CHECKIN_CHECKOUT_F;
GO
CREATE VIEW DWH.VW_PA_CHECKIN_CHECKOUT_F
AS
SELECT
    [BranchCode],
    [BranchName],
    [SalesRegion],
    [SalesArea],
    [Province],
    [Ward],
    [Outlet],
    [OutletName],
    [PACode],
    [PAName],
    [PAType],
    [PALCode],
    [PALName],
    [PASCode],
    [PASName],
    [WorkingDay],
    [WorkingShiftCode],
    [StartTime],
    [EndTime],
    [PAAbsent],
    [OutletOperation],
    [CheckinTime],
    [CheckoutTime],
    [TotalWorkingHours],
    [CheckinLatitude],
    [CheckinLongitude],
    [CheckoutLatitude],
    [CheckoutLongitude],
    [CheckinNote],
    [CheckoutNote],
    [IsEvent],
    [EventCode],
    [EventType],
    [UpdatedAt]
FROM DWH.PA_CHECKIN_CHECKOUT_F
WHERE [IsDeleted] = 0;
GO
