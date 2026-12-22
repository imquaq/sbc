/* =====================================================================
   View Power BI: DWH.VW_PA_OUTLET_D
   Nguồn           : DWH.PA_OUTLET_D (danh mục), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_OUTLET_D TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/07_PA_Outlet.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

IF OBJECT_ID(N'DWH.VW_PA_OUTLET_D', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_OUTLET_D;
GO
CREATE VIEW DWH.VW_PA_OUTLET_D
AS
SELECT
    [SalesRegionCode],
    [SalesRegionName],
    [SalesAreaCode],
    [SalesAreaName],
    [ProvinceCode],
    [ProvinceName],
    [WardCode],
    [WardName],
    [BranchID],
    [BranchName],
    [CustID],
    [CustName],
    [ContactPerson],
    [MultiplePA],
    [RefCustID],
    [Address],
    [Phone],
    [Channel],
    [ShopType],
    [Segment],
    [SubSegment],
    [OutletClassification],
    [OutletSegment],
    [TaxRegNbr],
    [CrtdUser],
    [CrtdDatetime],
    [LUpdUser],
    [LUpdDatetime],
    [Status],
    [Image],
    [Latitude],
    [Longitude],
    [IsEvent],
    [EventCode],
    [EventType],
    [StatusCode],
    [UpdatedAt]
FROM DWH.PA_OUTLET_D
WHERE [IsDeleted] = 0;
GO
