IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'DWH.VW_PA_COMPETITOR_SKU_D', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_COMPETITOR_SKU_D;
GO
CREATE VIEW DWH.VW_PA_COMPETITOR_SKU_D
AS
SELECT
    [CompInvtID],
    [CompInvtName],
    [CompID],
    [CompName],
    [Unit],
    [Status],
    [StatusCode],
    [UpdatedAt]
FROM DWH.PA_COMPETITOR_SKU_D
WHERE [IsDeleted] = 0;
GO

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'DWH.VW_PA_SKU_D', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_SKU_D;
GO
CREATE VIEW DWH.VW_PA_SKU_D
AS
SELECT
    [ClassID],
    [InvtID],
    [InvtName],
    [NameForSales],
    [StockingUnit],
    [SalesUnit],
    [ReportUnit],
    [CompanyName],
    [CategoryName],
    [SubCatName],
    [BrandName],
    [PackType],
    [PackSize],
    [Capacity],
    [SKUCode],
    [SKUName],
    [Status],
    [SubCatCode],
    [BrandCode],
    [StatusCode],
    [UpdatedAt]
FROM DWH.PA_SKU_D
WHERE [IsDeleted] = 0;
GO

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'DWH.VW_PA_SURVEY_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_SURVEY_F;
GO
CREATE VIEW DWH.VW_PA_SURVEY_F
AS
SELECT
    [SalesAreaCode],
    [SalesAreaName],
    [BranchCode],
    [BranchName],
    [ProvinceCode],
    [ProvinceName],
    [DistrictCode],
    [DistrictName],
    [PACode],
    [PAName],
    [PAType],
    [PALCode],
    [PALName],
    [PASCode],
    [PASName],
    [CustId],
    [CustName],
    [ConsumerName],
    [Phone],
    [ContactName],
    [Email],
    [Territory],
    [Addr],
    [Note],
    [SurveyDate],
    [SurveyTime],
    [SurveyCode],
    [SurveyName],
    [NoQuestions],
    [Question],
    [Answers],
    [UpdatedAt]
FROM DWH.PA_SURVEY_F
WHERE [IsDeleted] = 0;
GO

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'DWH.VW_PA_PA_LIST_MONTHLY_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_PA_LIST_MONTHLY_F;
GO
CREATE VIEW DWH.VW_PA_PA_LIST_MONTHLY_F
AS
SELECT
    [Cycle],
    [ReportYear],
    [ReportMonth],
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
    [DataSource],
    [RegionCode],
    [Territory],
    [State],
    [DistrictCode],
    [CpnyID],
    [UpdatedAt]
FROM DWH.PA_PA_LIST_MONTHLY_F
WHERE [IsDeleted] = 0;
GO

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

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'DWH.VW_PA_COACHING_HEADER_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_COACHING_HEADER_F;
GO
CREATE VIEW DWH.VW_PA_COACHING_HEADER_F
AS
SELECT
    CONCAT([CoachingID], N'|', [CheckID], N'|', [PACode], N'|', [CustID]) AS [CheckKey],
    [CoachingID],
    [CheckID],
    [Cycle],
    [CycleNbr],
    [VisitDate],
    [RegionCode],
    [RegionName],
    [AreaCode],
    [AreaName],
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
    [CustID],
    [CustName],
    [Address],
    [ExecutorCode],
    [Executor],
    [ScoringResults],
    [ActAch1],
    TRY_CAST(REPLACE(REPLACE(LTRIM(RTRIM([ActAch1])), N'%', N''), N',', N'.') AS DECIMAL(9, 2)) AS [ActAchPct],
    [Status],
    [CriteriaCnt],
    [PassCnt],
    [FailCnt],
    [UpdatedAt]
FROM
(
    SELECT
        f.*,
        ROW_NUMBER() OVER (PARTITION BY f.[CoachingID], f.[CheckID], f.[PACode], f.[CustID]
                           ORDER BY f.[UpdatedAt] DESC, f.[GeneralID], f.[CriteriaID])               AS [RowNo],
        COUNT(*)     OVER (PARTITION BY f.[CoachingID], f.[CheckID], f.[PACode], f.[CustID])       AS [CriteriaCnt],
        SUM(CASE WHEN f.[PassFlag] = 1 THEN 1 ELSE 0 END)
                     OVER (PARTITION BY f.[CoachingID], f.[CheckID], f.[PACode], f.[CustID])       AS [PassCnt],
        SUM(CASE WHEN f.[PassFlag] = 0 THEN 1 ELSE 0 END)
                     OVER (PARTITION BY f.[CoachingID], f.[CheckID], f.[PACode], f.[CustID])       AS [FailCnt]
    FROM
    (
        SELECT
            d.[CoachingID], d.[CheckID], d.[GeneralID], d.[CriteriaID],
            d.[Cycle], d.[CycleNbr], d.[VisitDate],
            d.[RegionCode], d.[RegionName], d.[AreaCode], d.[AreaName],
            d.[ProvinceCode], d.[Province], d.[DistrictCode], d.[District],
            d.[PACode], d.[PAName], d.[PAType], d.[PALCode], d.[PALName], d.[PASCode], d.[PASName],
            d.[CustID], d.[CustName], d.[Address],
            d.[ExecutorCode], d.[Executor], d.[ScoringResults], d.[ActAch1], d.[Status],
            d.[UpdatedAt],
            CASE WHEN LTRIM(d.[Response]) LIKE N'Không đạt%' THEN 0
                 WHEN LTRIM(d.[Response]) LIKE N'Đạt%'       THEN 1
            END AS [PassFlag]
        FROM DWH.PA_COACHING_F AS d
        WHERE d.[IsDeleted] = 0
    ) AS f
) AS x
WHERE x.[RowNo] = 1;
GO
IF OBJECT_ID(N'DWH.VW_PA_COACHING_ANSWER_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_COACHING_ANSWER_F;
GO
CREATE VIEW DWH.VW_PA_COACHING_ANSWER_F
AS
SELECT
    CONCAT([CoachingID], N'|', [CheckID], N'|', [PACode], N'|', [CustID]) AS [CheckKey],
    [CoachingID],
    [CheckID],
    [VisitDate],
    [GeneralID],
    CAST([General]  AS NVARCHAR(4000))                                        AS [General],
    [CriteriaID],
    CAST([Criteria] AS NVARCHAR(4000))                                        AS [Criteria],
    DENSE_RANK() OVER (PARTITION BY [CoachingID] ORDER BY [GeneralID], [CriteriaID]) AS [QuestionOrder],
    CAST([Response] AS NVARCHAR(4000))                                        AS [Response],
    CASE WHEN LTRIM([Response]) LIKE N'Không đạt%' THEN 0
         WHEN LTRIM([Response]) LIKE N'Đạt%'       THEN 1
    END                                                                       AS [PassFlag],
    [UpdatedAt]
FROM DWH.PA_COACHING_F
WHERE [IsDeleted] = 0;
GO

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

IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'DWH.VW_PA_FIELD_CHECK_HEADER_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_FIELD_CHECK_HEADER_F;
GO
CREATE VIEW DWH.VW_PA_FIELD_CHECK_HEADER_F
AS
SELECT
    CONCAT([FieldCheckID], N'|', [CheckID], N'|', [PACode], N'|', [CustID]) AS [CheckKey],
    [FieldCheckID],
    [CheckID],
    [Cycle],
    [CycleNbr],
    [VisitDate],
    [RegionCode],
    [RegionName],
    [AreaCode],
    [AreaName],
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
    [CustID],
    [CustName],
    [Address],
    [ExecutorCode],
    [Executor],
    [ScoringResults],
    [ActAch1],
    TRY_CAST(REPLACE(REPLACE(LTRIM(RTRIM([ActAch1])), N'%', N''), N',', N'.') AS DECIMAL(9, 2)) AS [ActAchPct],
    [Status],
    [CriteriaCnt],
    [PassCnt],
    [FailCnt],
    [UpdatedAt]
FROM
(
    SELECT
        f.*,
        ROW_NUMBER() OVER (PARTITION BY f.[FieldCheckID], f.[CheckID], f.[PACode], f.[CustID]
                           ORDER BY f.[UpdatedAt] DESC, f.[GeneralID], f.[CriteriaID])               AS [RowNo],
        COUNT(*)     OVER (PARTITION BY f.[FieldCheckID], f.[CheckID], f.[PACode], f.[CustID])       AS [CriteriaCnt],
        SUM(CASE WHEN f.[PassFlag] = 1 THEN 1 ELSE 0 END)
                     OVER (PARTITION BY f.[FieldCheckID], f.[CheckID], f.[PACode], f.[CustID])       AS [PassCnt],
        SUM(CASE WHEN f.[PassFlag] = 0 THEN 1 ELSE 0 END)
                     OVER (PARTITION BY f.[FieldCheckID], f.[CheckID], f.[PACode], f.[CustID])       AS [FailCnt]
    FROM
    (
        SELECT
            d.[FieldCheckID], d.[CheckID], d.[GeneralID], d.[CriteriaID],
            d.[Cycle], d.[CycleNbr], d.[VisitDate],
            d.[RegionCode], d.[RegionName], d.[AreaCode], d.[AreaName],
            d.[ProvinceCode], d.[Province], d.[DistrictCode], d.[District],
            d.[PACode], d.[PAName], d.[PAType], d.[PALCode], d.[PALName], d.[PASCode], d.[PASName],
            d.[CustID], d.[CustName], d.[Address],
            d.[ExecutorCode], d.[Executor], d.[ScoringResults], d.[ActAch1], d.[Status],
            d.[UpdatedAt],
            CASE WHEN LTRIM(d.[Response]) LIKE N'Không đạt%' THEN 0
                 WHEN LTRIM(d.[Response]) LIKE N'Đạt%'       THEN 1
            END AS [PassFlag]
        FROM DWH.PA_FIELD_CHECK_F AS d
        WHERE d.[IsDeleted] = 0
    ) AS f
) AS x
WHERE x.[RowNo] = 1;
GO
IF OBJECT_ID(N'DWH.VW_PA_FIELD_CHECK_ANSWER_F', N'V') IS NOT NULL
    DROP VIEW DWH.VW_PA_FIELD_CHECK_ANSWER_F;
GO
CREATE VIEW DWH.VW_PA_FIELD_CHECK_ANSWER_F
AS
SELECT
    CONCAT([FieldCheckID], N'|', [CheckID], N'|', [PACode], N'|', [CustID]) AS [CheckKey],
    [FieldCheckID],
    [CheckID],
    [VisitDate],
    [GeneralID],
    CAST([General]  AS NVARCHAR(4000))                                        AS [General],
    [CriteriaID],
    CAST([Criteria] AS NVARCHAR(4000))                                        AS [Criteria],
    DENSE_RANK() OVER (PARTITION BY [FieldCheckID] ORDER BY [GeneralID], [CriteriaID]) AS [QuestionOrder],
    CAST([Response] AS NVARCHAR(4000))                                        AS [Response],
    CASE WHEN LTRIM([Response]) LIKE N'Không đạt%' THEN 0
         WHEN LTRIM([Response]) LIKE N'Đạt%'       THEN 1
    END                                                                       AS [PassFlag],
    [UpdatedAt]
FROM DWH.PA_FIELD_CHECK_F
WHERE [IsDeleted] = 0;
GO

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
