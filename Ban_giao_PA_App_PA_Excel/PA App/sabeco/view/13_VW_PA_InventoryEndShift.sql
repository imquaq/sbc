/* =====================================================================
   View Power BI: DWH.VW_PA_INVENTORY_END_SHIFT_F
   Nguồn           : DWH.PA_INVENTORY_END_SHIFT_F, chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_INVENTORY_END_SHIFT_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/13_PA_InventoryEndShift.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

IF OBJECT_ID(N'DWH.VW_PA_INVENTORY_END_SHIFT_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_INVENTORY_END_SHIFT_F;
GO
CREATE VIEW DWH.VW_PA_INVENTORY_END_SHIFT_F
AS
SELECT
    [AreaCode],
    [AreaName],
    [BranchID],
    [CpnyName],
    [PASCode],
    [PASName],
    [PALCode],
    [PALName],
    [ProvinceName],
    [DistrictName],
    [PATypeName],
    [PACode],
    [PAName],
    [VisitDate],
    [CustID],
    [CustName],
    [SKU],
    [InvtID],
    [Descr],
    [ReportUnit],
    [OpenStock],
    [AddStock],
    [SellStock],
    [CloseStock],
    [ExpDate],
    [SalesAdd],
    [EditSalesVolume],
    [UpdatedAt]
FROM DWH.PA_INVENTORY_END_SHIFT_F
WHERE [IsDeleted] = 0;
GO
