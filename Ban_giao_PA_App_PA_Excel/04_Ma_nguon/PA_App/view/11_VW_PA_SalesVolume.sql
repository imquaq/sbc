/* =====================================================================
   View Power BI: DWH.VW_PA_SALES_VOLUME_F
   Nguồn           : DWH.PA_SALES_VOLUME_F, chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_SALES_VOLUME_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/11_PA_SalesVolume.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

IF OBJECT_ID(N'DWH.VW_PA_SALES_VOLUME_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_SALES_VOLUME_F;
GO
CREATE VIEW DWH.VW_PA_SALES_VOLUME_F
AS
SELECT
    [OrderDate],
    [OrderNumber],
    [TCCode],
    [TCName],
    [SalesRegionCode],
    [SalesRegion],
    [SalesAreaCode],
    [SalesArea],
    [ProvinceCode],
    [Province],
    [WardCode],
    [Ward],
    [PACode],
    [PAName],
    [PAType],
    [PALCode],
    [PALName],
    [PASCode],
    [PASName],
    [DMSCode],
    [OutletCode],
    [OutletName],
    [Address],
    [ChannelName],
    [Segment],
    [SubSegment],
    [ShiftName],
    [ProductCode],
    [ProductName],
    [SubCatCode],
    [SubCatName],
    [BrandCode],
    [BrandName],
    [SKUCode],
    [SKUName],
    [SalesVolume],
    [SOUnit],
    [CoefficientCnv],
    [ReportActual],
    [ReportUnit],
    [Price],
    [IsEvent],
    [EventType],
    [OrderRemark],
    [UpdatedAt]
FROM DWH.PA_SALES_VOLUME_F
WHERE [IsDeleted] = 0;
GO
