/* =====================================================================
   View Power BI: DWH.VW_PA_SHARE_OF_TABLE_F
   Nguồn           : DWH.PA_SHARE_OF_TABLE_F, chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_SHARE_OF_TABLE_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/12_PA_ShareOfTable.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

IF OBJECT_ID(N'DWH.VW_PA_SHARE_OF_TABLE_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_SHARE_OF_TABLE_F;
GO
CREATE VIEW DWH.VW_PA_SHARE_OF_TABLE_F
AS
SELECT
    [SalesRegionCode],
    [SalesRegionName],
    [SalesAreaCode],
    [SalesAreaName],
    [BranchCode],
    [BranchName],
    [ProvinceCode],
    [ProvinceName],
    [DistrictCode],
    [DistrictName],
    [PASCode],
    [PASName],
    [PALCode],
    [PALName],
    [PACode],
    [PAName],
    [PAType],
    [OutletCode],
    [OutletName],
    [ChannelCode],
    [ChannelName],
    [SubSegmentCode],
    [SubSegmentName],
    [TableConvert],
    [SaigonBeer],
    [Competitors],
    [SoftDrink],
    [SharedTable],
    [Others],
    [TotalOfTable],
    [ShareOfTable],
    [PctConversion],
    [TotalBeerTable],
    [PctBSGShareOfBeerTable],
    [CreateDate],
    [WorkingShiftCode],
    [StartTime],
    [EndTime],
    [CreateTime],
    [CheckinTime],
    [CheckinNote],
    [CheckoutTime],
    [CheckoutNote],
    [UpdatedAt]
FROM DWH.PA_SHARE_OF_TABLE_F
WHERE [IsDeleted] = 0;
GO
