/* =====================================================================
   View Power BI: DWH.VW_PA_PA_LIST_CURRENT_D
   Nguồn           : DWH.PA_PA_LIST_CURRENT_D (danh mục), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_PA_LIST_CURRENT_D TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/05_PA_PAListCurrent.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO

IF OBJECT_ID(N'DWH.VW_PA_PA_LIST_CURRENT_D', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_PA_LIST_CURRENT_D;
GO
CREATE VIEW DWH.VW_PA_PA_LIST_CURRENT_D
AS
SELECT
    [SnapshotDate],
    [SalesRegion],
    [SalesArea],
    [Province],
    [District],
    [PASupCode],
    [PASupName],
    [PALeaderCode],
    [PALeaderName],
    [PAType],
    [UserName],
    [FirstName],
    [Status],
    [PAAddress],
    [Tel],
    [Email],
    [CpnyName],
    [CpnyAddress],
    [StartWork],
    [EndWork],
    [LastUpdate],
    [Education],
    [Gender],
    [WorkExperience],
    [ContractType],
    [Grading],
    [JoinDate],
    [BirthDay],
    [Age],
    [Image],
    [NbrPAin],
    [NbrPAout],
    [InactiveReason],
    [RegionCode],
    [Territory],
    [State],
    [DistrictCode],
    [CpnyID],
    [UpdatedAt]
FROM DWH.PA_PA_LIST_CURRENT_D
WHERE [IsDeleted] = 0;
GO
