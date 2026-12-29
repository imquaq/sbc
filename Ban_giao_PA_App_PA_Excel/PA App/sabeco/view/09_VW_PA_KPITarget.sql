/* =====================================================================
   View Power BI: DWH.VW_PA_KPI_TARGET_F
   Nguồn           : DWH.PA_KPI_TARGET_F, chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_KPI_TARGET_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/09_PA_KPITarget.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

IF OBJECT_ID(N'DWH.VW_PA_KPI_TARGET_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_KPI_TARGET_F;
GO
CREATE VIEW DWH.VW_PA_KPI_TARGET_F
AS
SELECT
    [Cycle],
    [CycleNbr],
    [ReportMonth],
    [TCCode],
    [TCName],
    [SalesRegionCode],
    [SalesRegion],
    [SalesAreaCode],
    [SalesArea],
    [ProvinceCode],
    [Province],
    [DistrictCode],
    [District],
    [PACode],
    [PAName],
    [PAType],
    [PALCode],
    [PALName],
    [PASCode],
    [PASName],
    [OutletCode],
    [OutletName],
    [DMSCode],
    [SubCatCode],
    [SubCatName],
    [BrandCode],
    [BrandName],
    [SKUCode],
    [SKUName],
    [Unit],
    [Target],
    [ConversionFactor],
    [ReportTarget],
    [UpdatedAt]
FROM DWH.PA_KPI_TARGET_F
WHERE [IsDeleted] = 0;
GO
