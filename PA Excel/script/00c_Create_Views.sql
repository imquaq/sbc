/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_DASHBOARD_USER_D
   Nguồn           : DWH.PA_EXC_DASHBOARD_USER_D (danh mục), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_DASHBOARD_USER_D TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/01_PA_EXC_DashboardUser.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_DASHBOARD_USER_D') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_DASHBOARD_USER_D;
GO
CREATE VIEW DWH.VW_PA_EXC_DASHBOARD_USER_D
AS
SELECT
    EmployeeCode,
    EmployeeName,
    Email,
    Role,
    Status,
    UpdatedAt
FROM DWH.PA_EXC_DASHBOARD_USER_D
WHERE IsDeleted = 0;
GO
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_WARD_MAPPING_D
   Nguồn           : DWH.PA_EXC_WARD_MAPPING_D (danh mục), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_WARD_MAPPING_D TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/02_PA_EXC_WardMapping.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_WARD_MAPPING_D') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_WARD_MAPPING_D;
GO
CREATE VIEW DWH.VW_PA_EXC_WARD_MAPPING_D
AS
SELECT
    MappingKey,
    SalesAreaName,
    ProvinceCode,
    ProvinceName,
    WardCode,
    WardName,
    OldProvinceCode,
    OldProvinceName,
    UpdatedAt
FROM DWH.PA_EXC_WARD_MAPPING_D
WHERE IsDeleted = 0;
GO
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_BRAVO_BUDGET_CODE_D
   Nguồn           : DWH.PA_EXC_BRAVO_BUDGET_CODE_D (danh mục), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_BRAVO_BUDGET_CODE_D TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/03_PA_EXC_BravoBudgetCode.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_BRAVO_BUDGET_CODE_D') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_BRAVO_BUDGET_CODE_D;
GO
CREATE VIEW DWH.VW_PA_EXC_BRAVO_BUDGET_CODE_D
AS
SELECT
    BudgetCode,
    BudgetName,
    CostCode,
    StaffType,
    CostGroup,
    UpdatedAt
FROM DWH.PA_EXC_BRAVO_BUDGET_CODE_D
WHERE IsDeleted = 0;
GO
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_PRODUCT_MAPPING_D
   Nguồn           : DWH.PA_EXC_PRODUCT_MAPPING_D (danh mục), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_PRODUCT_MAPPING_D TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/04_PA_EXC_ProductMapping.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_PRODUCT_MAPPING_D') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_PRODUCT_MAPPING_D;
GO
CREATE VIEW DWH.VW_PA_EXC_PRODUCT_MAPPING_D
AS
SELECT
    ProductGroup,
    ProductCode,
    ProductName,
    SalesName,
    StockUnit,
    SalesUnit,
    ReportUnit,
    Status,
    SKUCode,
    SKUName,
    BrandCode,
    BrandName,
    SKUShortName,
    SKUGroup,
    SubBrand,
    SalesFactor,
    VolumePerSalesUnit,
    ReportFactor,
    LiterFactor,
    UpdatedAt
FROM DWH.PA_EXC_PRODUCT_MAPPING_D
WHERE IsDeleted = 0;
GO
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_CALL_VISIT_TARGET_F
   Nguồn           : DWH.PA_EXC_CALL_VISIT_TARGET_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_CALL_VISIT_TARGET_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/05_PA_EXC_CallVisitTarget.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_CALL_VISIT_TARGET_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_CALL_VISIT_TARGET_F;
GO
CREATE VIEW DWH.VW_PA_EXC_CALL_VISIT_TARGET_F
AS
SELECT
    MonthDate,
    EmployeeCode,
    EmployeeName,
    Position,
    TargetCallPerDay,
    TargetCallDaysPerMonth,
    TargetHoursPerDay,
    ExtraExcludedDays,
    ExcludedDaysUnderHours,
    ExcludedWorkDays,
    UpdatedAt
FROM DWH.PA_EXC_CALL_VISIT_TARGET_F
WHERE IsDeleted = 0;
GO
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
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_TC_F
   Nguồn           : DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
                     thêm MonthDate = ngày đầu tháng (từ TargetYear, TargetMonth) để nối với bảng lịch.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_TC_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/09_PA_EXC_ProductivityTargetTC.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_TC_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_TC_F;
GO
CREATE VIEW DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_TC_F
AS
SELECT
    TargetYear,
    TargetMonth,
    TCCode,
    Target,
    DATEFROMPARTS(TargetYear, TargetMonth, 1) AS MonthDate,
    UpdatedAt
FROM DWH.PA_EXC_PRODUCTIVITY_TARGET_TC_F
WHERE IsDeleted = 0;
GO
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_PAS_F
   Nguồn           : DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
                     thêm MonthDate = ngày đầu tháng (từ TargetYear, TargetMonth) để nối với bảng lịch.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_PAS_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/10_PA_EXC_ProductivityTargetPAS.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_PAS_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_PAS_F;
GO
CREATE VIEW DWH.VW_PA_EXC_PRODUCTIVITY_TARGET_PAS_F
AS
SELECT
    TargetYear,
    TargetMonth,
    TCCode,
    PASCode,
    PASName,
    Target,
    DATEFROMPARTS(TargetYear, TargetMonth, 1) AS MonthDate,
    UpdatedAt
FROM DWH.PA_EXC_PRODUCTIVITY_TARGET_PAS_F
WHERE IsDeleted = 0;
GO
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
   Nguồn           : DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
                     thêm MonthDate = ngày đầu tháng (từ ReportYear, ReportMonth) để nối với bảng lịch.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/11_PA_EXC_SfaInventoryUpdateMonthly.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F;
GO
CREATE VIEW DWH.VW_PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
AS
SELECT
    ReportYear,
    ReportMonth,
    SalesAreaName,
    ProvinceName,
    OutletCode,
    RefOutletCode,
    OutletName,
    PASCode,
    PASName,
    PALCode,
    PALName,
    SBCStock,
    CompetitorStock,
    DATEFROMPARTS(ReportYear, ReportMonth, 1) AS MonthDate,
    UpdatedAt
FROM DWH.PA_EXC_SFA_INVENTORY_UPDATE_MONTHLY_F
WHERE IsDeleted = 0;
GO
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_TRACKING_CALL_PAL_F
   Nguồn           : DWH.PA_EXC_TRACKING_CALL_PAL_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
                     thêm MonthDate = ngày đầu tháng (từ ReportYear, ReportMonth) để nối với bảng lịch.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_TRACKING_CALL_PAL_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/12_PA_EXC_TrackingCallPAL.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_TRACKING_CALL_PAL_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_TRACKING_CALL_PAL_F;
GO
CREATE VIEW DWH.VW_PA_EXC_TRACKING_CALL_PAL_F
AS
SELECT
    ReportYear,
    ReportMonth,
    SalesAreaName,
    PASCode,
    PASName,
    PALCode,
    PALName,
    Status,
    RequiredVisitRate,
    TargetCall,
    ActualCall,
    CallAchievementRate,
    AvgCallPerDay,
    LowCallDays,
    LowCallDaysRate,
    TotalMarketHours,
    CallDays,
    AvgHoursPerDay,
    LowHourDays,
    LowHourDaysRate,
    TotalInstoreHours,
    ShortCallCount,
    ShortCallRate,
    AvgInstoreMinutesPerCall,
    TravelHours,
    AvgMinutesPerCall,
    VisitedRate,
    ManagedCount,
    VisitedCount,
    Criteria1Passed,
    Criteria2Passed,
    Criteria3Passed,
    Criteria4Passed,
    Criteria5Passed,
    Criteria6Passed,
    MonthlyResultRate,
    TotalCriteria,
    DATEFROMPARTS(ReportYear, ReportMonth, 1) AS MonthDate,
    UpdatedAt
FROM DWH.PA_EXC_TRACKING_CALL_PAL_F
WHERE IsDeleted = 0;
GO
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_TRACKING_CALL_PAS_F
   Nguồn           : DWH.PA_EXC_TRACKING_CALL_PAS_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
                     thêm MonthDate = ngày đầu tháng (từ ReportYear, ReportMonth) để nối với bảng lịch.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_TRACKING_CALL_PAS_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/13_PA_EXC_TrackingCallPAS.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_TRACKING_CALL_PAS_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_TRACKING_CALL_PAS_F;
GO
CREATE VIEW DWH.VW_PA_EXC_TRACKING_CALL_PAS_F
AS
SELECT
    ReportYear,
    ReportMonth,
    SalesAreaName,
    PASCode,
    PASName,
    Status,
    RequiredVisitRate,
    TargetCall,
    ActualCall,
    CallAchievementRate,
    AvgCallPerDay,
    LowCallDays,
    LowCallDaysRate,
    TotalMarketHours,
    CallDays,
    AvgHoursPerDay,
    LowHourDays,
    LowHourDaysRate,
    TotalInstoreHours,
    AvgInstoreMinutesPerCall,
    ShortCallCount,
    ShortCallRate,
    TravelHours,
    AvgMinutesPerCall,
    VisitedRate,
    ManagedCount,
    VisitedCount,
    Criteria1Passed,
    Criteria2Passed,
    Criteria3Passed,
    Criteria4Passed,
    Criteria5Passed,
    Criteria6Passed,
    MonthlyResultRate,
    TotalCriteria,
    DATEFROMPARTS(ReportYear, ReportMonth, 1) AS MonthDate,
    UpdatedAt
FROM DWH.PA_EXC_TRACKING_CALL_PAS_F
WHERE IsDeleted = 0;
GO
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_DASHBOARD_WORDING_D
   Nguồn           : DWH.PA_EXC_DASHBOARD_WORDING_D (danh mục), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_DASHBOARD_WORDING_D TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/14_PA_EXC_DashboardWording.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_DASHBOARD_WORDING_D') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_DASHBOARD_WORDING_D;
GO
CREATE VIEW DWH.VW_PA_EXC_DASHBOARD_WORDING_D
AS
SELECT
    WordingID,
    Version,
    KPI,
    PageName,
    ImageName,
    CurrentText,
    FinalVI,
    FinalEN,
    ShortVI,
    ShortEN,
    DraftNote,
    UpdatedAt
FROM DWH.PA_EXC_DASHBOARD_WORDING_D
WHERE IsDeleted = 0;
GO
/* =====================================================================
   View Power BI: DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
   Nguồn           : DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F (dữ kiện), chỉ lấy dòng chưa xóa mềm (IsDeleted = 0).
   Cột             : giữ toàn bộ cột nghiệp vụ; bỏ cột kỹ thuật IsDeleted, CreatedAt, DeletedAt;
                     giữ UpdatedAt (thời điểm dòng được nạp / cập nhật gần nhất).
                     Target là tỷ lệ 0 - 1, chỉ tiêu của tháng 9.
   Cấp quyền       : GRANT SELECT ON DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F TO <user/role Power BI>;  (Sabeco thực hiện)
   Chạy sau        : table/dwh/15_PA_EXC_ShareOfTableTarget_M09.sql. Chạy lại: drop và tạo lại view, không ảnh hưởng dữ liệu.
   Chạy trong database dedicated SQL pool (Azure Synapse).
   ===================================================================== */

IF OBJECT_ID(N'DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F') IS NOT NULL
    DROP VIEW DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F;
GO
CREATE VIEW DWH.VW_PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
AS
SELECT
    SalesArea,
    PASCode,
    PASName,
    PALCode,
    PALName,
    OutletCode,
    OutletName,
    Target,
    UpdatedAt
FROM DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F
WHERE IsDeleted = 0;
GO