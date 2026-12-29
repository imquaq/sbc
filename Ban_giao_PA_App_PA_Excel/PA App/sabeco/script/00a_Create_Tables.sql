IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_COMPETITOR_SKU_DS') IS NOT NULL
    DROP TABLE STG.PA_COMPETITOR_SKU_DS;
GO
CREATE TABLE STG.PA_COMPETITOR_SKU_DS
(
    CompInvtID    NVARCHAR(50)    NULL,
    CompInvtName  NVARCHAR(255)   NULL,
    CompID        NVARCHAR(50)    NULL,
    CompName      NVARCHAR(255)   NULL,
    Unit          NVARCHAR(50)    NULL,
    Status        NVARCHAR(50)    NULL,
    StatusCode    NVARCHAR(10)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_COMPETITOR_SKU_D') IS NOT NULL
    DROP TABLE DWH.PA_COMPETITOR_SKU_D;
GO
CREATE TABLE DWH.PA_COMPETITOR_SKU_D
(
    CompInvtID    NVARCHAR(50)    NOT NULL,
    CompInvtName  NVARCHAR(255)   NULL,
    CompID        NVARCHAR(50)    NULL,
    CompName      NVARCHAR(255)   NULL,
    Unit          NVARCHAR(50)    NULL,
    Status        NVARCHAR(50)    NULL,
    StatusCode    NVARCHAR(10)    NULL,
    IsDeleted     BIT             NOT NULL,
    CreatedAt     DATETIME2(0)    NOT NULL,
    UpdatedAt     DATETIME2(0)    NOT NULL,
    DeletedAt     DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = REPLICATE, CLUSTERED INDEX (CompInvtID) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_SKU_DS') IS NOT NULL
    DROP TABLE STG.PA_SKU_DS;
GO
CREATE TABLE STG.PA_SKU_DS
(
    ClassID       NVARCHAR(50)   NULL,
    InvtID        NVARCHAR(50)   NULL,
    InvtName      NVARCHAR(500)  NULL,
    NameForSales  NVARCHAR(500)  NULL,
    StockingUnit  NVARCHAR(50)   NULL,
    SalesUnit     NVARCHAR(50)   NULL,
    ReportUnit    NVARCHAR(50)   NULL,
    CompanyName   NVARCHAR(500)  NULL,
    CategoryName  NVARCHAR(500)  NULL,
    SubCatName    NVARCHAR(500)  NULL,
    BrandName     NVARCHAR(500)  NULL,
    PackType      NVARCHAR(100)  NULL,
    PackSize      NVARCHAR(100)  NULL,
    Capacity      NVARCHAR(100)  NULL,
    SKUCode       NVARCHAR(50)   NULL,
    SKUName       NVARCHAR(500)  NULL,
    Status        NVARCHAR(50)   NULL,
    SubCatCode    NVARCHAR(50)   NULL,
    BrandCode     NVARCHAR(50)   NULL,
    StatusCode    NVARCHAR(10)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_SKU_D') IS NOT NULL
    DROP TABLE DWH.PA_SKU_D;
GO
CREATE TABLE DWH.PA_SKU_D
(
    ClassID       NVARCHAR(50)   NULL,
    InvtID        NVARCHAR(50)   NOT NULL,
    InvtName      NVARCHAR(500)  NULL,
    NameForSales  NVARCHAR(500)  NULL,
    StockingUnit  NVARCHAR(50)   NULL,
    SalesUnit     NVARCHAR(50)   NULL,
    ReportUnit    NVARCHAR(50)   NULL,
    CompanyName   NVARCHAR(500)  NULL,
    CategoryName  NVARCHAR(500)  NULL,
    SubCatName    NVARCHAR(500)  NULL,
    BrandName     NVARCHAR(500)  NULL,
    PackType      NVARCHAR(100)  NULL,
    PackSize      NVARCHAR(100)  NULL,
    Capacity      NVARCHAR(100)  NULL,
    SKUCode       NVARCHAR(50)   NULL,
    SKUName       NVARCHAR(500)  NULL,
    Status        NVARCHAR(50)   NULL,
    SubCatCode    NVARCHAR(50)   NULL,
    BrandCode     NVARCHAR(50)   NULL,
    StatusCode    NVARCHAR(10)   NULL,
    IsDeleted     BIT            NOT NULL,
    CreatedAt     DATETIME2(0)   NOT NULL,
    UpdatedAt     DATETIME2(0)   NOT NULL,
    DeletedAt     DATETIME2(0)   NULL
)
WITH ( DISTRIBUTION = REPLICATE, CLUSTERED INDEX (InvtID) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_SURVEY_FS') IS NOT NULL
    DROP TABLE STG.PA_SURVEY_FS;
GO
CREATE TABLE STG.PA_SURVEY_FS
(
    SalesAreaCode  NVARCHAR(100)   NULL,
    SalesAreaName  NVARCHAR(500)   NULL,
    BranchCode     NVARCHAR(100)   NULL,
    BranchName     NVARCHAR(500)   NULL,
    ProvinceCode   NVARCHAR(100)   NULL,
    ProvinceName   NVARCHAR(500)   NULL,
    DistrictCode   NVARCHAR(100)   NULL,
    DistrictName   NVARCHAR(500)   NULL,
    PACode         NVARCHAR(50)    NULL,
    PAName         NVARCHAR(500)   NULL,
    PAType         NVARCHAR(500)   NULL,
    PALCode        NVARCHAR(100)   NULL,
    PALName        NVARCHAR(500)   NULL,
    PASCode        NVARCHAR(100)   NULL,
    PASName        NVARCHAR(500)   NULL,
    CustId         NVARCHAR(50)    NULL,
    CustName       NVARCHAR(500)   NULL,
    ConsumerName   NVARCHAR(500)   NULL,
    Phone          NVARCHAR(100)   NULL,
    ContactName    NVARCHAR(500)   NULL,
    Email          NVARCHAR(500)   NULL,
    Territory      NVARCHAR(500)   NULL,
    Addr           NVARCHAR(MAX)   NULL,
    Note           NVARCHAR(MAX)   NULL,
    SurveyDate     DATE            NULL,
    SurveyTime     TIME(0)         NULL,
    SurveyCode     NVARCHAR(50)    NULL,
    SurveyName     NVARCHAR(MAX)   NULL,
    NoQuestions    INT             NULL,
    Question       NVARCHAR(MAX)   NULL,
    Answers        NVARCHAR(MAX)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_SURVEY_F') IS NOT NULL
    DROP TABLE DWH.PA_SURVEY_F;
GO
CREATE TABLE DWH.PA_SURVEY_F
(
    SalesAreaCode  NVARCHAR(100)   NULL,
    SalesAreaName  NVARCHAR(500)   NULL,
    BranchCode     NVARCHAR(100)   NULL,
    BranchName     NVARCHAR(500)   NULL,
    ProvinceCode   NVARCHAR(100)   NULL,
    ProvinceName   NVARCHAR(500)   NULL,
    DistrictCode   NVARCHAR(100)   NULL,
    DistrictName   NVARCHAR(500)   NULL,
    PACode         NVARCHAR(50)    NOT NULL,
    PAName         NVARCHAR(500)   NULL,
    PAType         NVARCHAR(500)   NULL,
    PALCode        NVARCHAR(100)   NULL,
    PALName        NVARCHAR(500)   NULL,
    PASCode        NVARCHAR(100)   NULL,
    PASName        NVARCHAR(500)   NULL,
    CustId         NVARCHAR(50)    NULL,
    CustName       NVARCHAR(500)   NULL,
    ConsumerName   NVARCHAR(500)   NULL,
    Phone          NVARCHAR(100)   NULL,
    ContactName    NVARCHAR(500)   NULL,
    Email          NVARCHAR(500)   NULL,
    Territory      NVARCHAR(500)   NULL,
    Addr           NVARCHAR(MAX)   NULL,
    Note           NVARCHAR(MAX)   NULL,
    SurveyDate     DATE            NOT NULL,
    SurveyTime     TIME(0)         NOT NULL,
    SurveyCode     NVARCHAR(50)    NOT NULL,
    SurveyName     NVARCHAR(MAX)   NULL,
    NoQuestions    INT             NOT NULL,
    Question       NVARCHAR(MAX)   NULL,
    Answers        NVARCHAR(MAX)   NULL,
    IsDeleted      BIT             NOT NULL,
    CreatedAt      DATETIME2(0)    NOT NULL,
    UpdatedAt      DATETIME2(0)    NOT NULL,
    DeletedAt      DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (SurveyDate, PACode, SurveyCode, CustId, SurveyTime, NoQuestions) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_PA_LIST_MONTHLY_FS') IS NOT NULL
    DROP TABLE STG.PA_PA_LIST_MONTHLY_FS;
GO
CREATE TABLE STG.PA_PA_LIST_MONTHLY_FS
(
    Cycle           CHAR(6)         NULL,
    ReportYear      INT             NULL,
    ReportMonth     INT             NULL,
    SalesRegion     NVARCHAR(500)   NULL,
    SalesArea       NVARCHAR(500)   NULL,
    Province        NVARCHAR(MAX)   NULL,
    District        NVARCHAR(MAX)   NULL,
    PASupCode       NVARCHAR(100)   NULL,
    PASupName       NVARCHAR(500)   NULL,
    PALeaderCode    NVARCHAR(100)   NULL,
    PALeaderName    NVARCHAR(500)   NULL,
    PAType          NVARCHAR(500)   NULL,
    UserName        NVARCHAR(50)    NULL,
    FirstName       NVARCHAR(500)   NULL,
    Status          NVARCHAR(200)   NULL,
    PAAddress       NVARCHAR(MAX)   NULL,
    Tel             NVARCHAR(50)    NULL,
    Email           NVARCHAR(500)   NULL,
    CpnyName        NVARCHAR(500)   NULL,
    CpnyAddress     NVARCHAR(MAX)   NULL,
    StartWork       DATE            NULL,
    EndWork         DATE            NULL,
    LastUpdate      DATETIME2(0)    NULL,
    Education       NVARCHAR(500)   NULL,
    Gender          NVARCHAR(50)    NULL,
    WorkExperience  NVARCHAR(500)   NULL,
    ContractType    NVARCHAR(200)   NULL,
    Grading         NVARCHAR(100)   NULL,
    JoinDate        DATE            NULL,
    BirthDay        DATE            NULL,
    Age             INT             NULL,
    Image           NVARCHAR(MAX)   NULL,
    NbrPAin         INT             NULL,
    NbrPAout        INT             NULL,
    InactiveReason  NVARCHAR(200)   NULL,
    DataSource      VARCHAR(20)     NULL,
    RegionCode      NVARCHAR(100)   NULL,
    Territory       NVARCHAR(100)   NULL,
    State           NVARCHAR(MAX)   NULL,
    DistrictCode    NVARCHAR(MAX)   NULL,
    CpnyID          NVARCHAR(MAX)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_PA_LIST_MONTHLY_F') IS NOT NULL
    DROP TABLE DWH.PA_PA_LIST_MONTHLY_F;
GO
CREATE TABLE DWH.PA_PA_LIST_MONTHLY_F
(
    Cycle           CHAR(6)         NOT NULL,
    ReportYear      INT             NULL,
    ReportMonth     INT             NULL,
    SalesRegion     NVARCHAR(500)   NULL,
    SalesArea       NVARCHAR(500)   NULL,
    Province        NVARCHAR(MAX)   NULL,
    District        NVARCHAR(MAX)   NULL,
    PASupCode       NVARCHAR(100)   NULL,
    PASupName       NVARCHAR(500)   NULL,
    PALeaderCode    NVARCHAR(100)   NULL,
    PALeaderName    NVARCHAR(500)   NULL,
    PAType          NVARCHAR(500)   NULL,
    UserName        NVARCHAR(50)    NOT NULL,
    FirstName       NVARCHAR(500)   NULL,
    Status          NVARCHAR(200)   NULL,
    PAAddress       NVARCHAR(MAX)   NULL,
    Tel             NVARCHAR(50)    NULL,
    Email           NVARCHAR(500)   NULL,
    CpnyName        NVARCHAR(500)   NULL,
    CpnyAddress     NVARCHAR(MAX)   NULL,
    StartWork       DATE            NULL,
    EndWork         DATE            NULL,
    LastUpdate      DATETIME2(0)    NULL,
    Education       NVARCHAR(500)   NULL,
    Gender          NVARCHAR(50)    NULL,
    WorkExperience  NVARCHAR(500)   NULL,
    ContractType    NVARCHAR(200)   NULL,
    Grading         NVARCHAR(100)   NULL,
    JoinDate        DATE            NULL,
    BirthDay        DATE            NULL,
    Age             INT             NULL,
    Image           NVARCHAR(MAX)   NULL,
    NbrPAin         INT             NULL,
    NbrPAout        INT             NULL,
    InactiveReason  NVARCHAR(200)   NULL,
    DataSource      VARCHAR(20)     NULL,
    RegionCode      NVARCHAR(100)   NULL,
    Territory       NVARCHAR(100)   NULL,
    State           NVARCHAR(MAX)   NULL,
    DistrictCode    NVARCHAR(MAX)   NULL,
    CpnyID          NVARCHAR(MAX)   NULL,
    IsDeleted       BIT             NOT NULL,
    CreatedAt       DATETIME2(0)    NOT NULL,
    UpdatedAt       DATETIME2(0)    NOT NULL,
    DeletedAt       DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (Cycle, UserName) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_PA_LIST_CURRENT_DS') IS NOT NULL
    DROP TABLE STG.PA_PA_LIST_CURRENT_DS;
GO
CREATE TABLE STG.PA_PA_LIST_CURRENT_DS
(
    SnapshotDate    DATE            NULL,
    SalesRegion     NVARCHAR(MAX)   NULL,
    SalesArea       NVARCHAR(MAX)   NULL,
    Province        NVARCHAR(MAX)   NULL,
    District        NVARCHAR(MAX)   NULL,
    PASupCode       NVARCHAR(MAX)   NULL,
    PASupName       NVARCHAR(MAX)   NULL,
    PALeaderCode    NVARCHAR(MAX)   NULL,
    PALeaderName    NVARCHAR(MAX)   NULL,
    PAType          NVARCHAR(MAX)   NULL,
    UserName        NVARCHAR(50)    NULL,
    FirstName       NVARCHAR(MAX)   NULL,
    Status          NVARCHAR(MAX)   NULL,
    PAAddress       NVARCHAR(MAX)   NULL,
    Tel             NVARCHAR(MAX)   NULL,
    Email           NVARCHAR(MAX)   NULL,
    CpnyName        NVARCHAR(MAX)   NULL,
    CpnyAddress     NVARCHAR(MAX)   NULL,
    StartWork       DATE            NULL,
    EndWork         DATE            NULL,
    LastUpdate      DATETIME2(0)    NULL,
    Education       NVARCHAR(MAX)   NULL,
    Gender          NVARCHAR(MAX)   NULL,
    WorkExperience  NVARCHAR(MAX)   NULL,
    ContractType    NVARCHAR(MAX)   NULL,
    Grading         NVARCHAR(MAX)   NULL,
    JoinDate        DATE            NULL,
    BirthDay        DATE            NULL,
    Age             INT             NULL,
    Image           NVARCHAR(MAX)   NULL,
    NbrPAin         INT             NULL,
    NbrPAout        INT             NULL,
    InactiveReason  NVARCHAR(MAX)   NULL,
    RegionCode      NVARCHAR(MAX)   NULL,
    Territory       NVARCHAR(MAX)   NULL,
    State           NVARCHAR(MAX)   NULL,
    DistrictCode    NVARCHAR(MAX)   NULL,
    CpnyID          NVARCHAR(MAX)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_PA_LIST_CURRENT_D') IS NOT NULL
    DROP TABLE DWH.PA_PA_LIST_CURRENT_D;
GO
CREATE TABLE DWH.PA_PA_LIST_CURRENT_D
(
    SnapshotDate    DATE            NULL,
    SalesRegion     NVARCHAR(MAX)   NULL,
    SalesArea       NVARCHAR(MAX)   NULL,
    Province        NVARCHAR(MAX)   NULL,
    District        NVARCHAR(MAX)   NULL,
    PASupCode       NVARCHAR(MAX)   NULL,
    PASupName       NVARCHAR(MAX)   NULL,
    PALeaderCode    NVARCHAR(MAX)   NULL,
    PALeaderName    NVARCHAR(MAX)   NULL,
    PAType          NVARCHAR(MAX)   NULL,
    UserName        NVARCHAR(50)    NOT NULL,
    FirstName       NVARCHAR(MAX)   NULL,
    Status          NVARCHAR(MAX)   NULL,
    PAAddress       NVARCHAR(MAX)   NULL,
    Tel             NVARCHAR(MAX)   NULL,
    Email           NVARCHAR(MAX)   NULL,
    CpnyName        NVARCHAR(MAX)   NULL,
    CpnyAddress     NVARCHAR(MAX)   NULL,
    StartWork       DATE            NULL,
    EndWork         DATE            NULL,
    LastUpdate      DATETIME2(0)    NULL,
    Education       NVARCHAR(MAX)   NULL,
    Gender          NVARCHAR(MAX)   NULL,
    WorkExperience  NVARCHAR(MAX)   NULL,
    ContractType    NVARCHAR(MAX)   NULL,
    Grading         NVARCHAR(MAX)   NULL,
    JoinDate        DATE            NULL,
    BirthDay        DATE            NULL,
    Age             INT             NULL,
    Image           NVARCHAR(MAX)   NULL,
    NbrPAin         INT             NULL,
    NbrPAout        INT             NULL,
    InactiveReason  NVARCHAR(MAX)   NULL,
    RegionCode      NVARCHAR(MAX)   NULL,
    Territory       NVARCHAR(MAX)   NULL,
    State           NVARCHAR(MAX)   NULL,
    DistrictCode    NVARCHAR(MAX)   NULL,
    CpnyID          NVARCHAR(MAX)   NULL,
    IsDeleted       BIT             NOT NULL,
    CreatedAt       DATETIME2(0)    NOT NULL,
    UpdatedAt       DATETIME2(0)    NOT NULL,
    DeletedAt       DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (UserName) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_COACHING_FS') IS NOT NULL
    DROP TABLE STG.PA_COACHING_FS;
GO
CREATE TABLE STG.PA_COACHING_FS
(
    Cycle           CHAR(6)         NULL,
    CycleNbr        VARCHAR(20)     NULL,
    RegionCode      NVARCHAR(100)   NULL,
    RegionName      NVARCHAR(500)   NULL,
    AreaCode        NVARCHAR(100)   NULL,
    AreaName        NVARCHAR(500)   NULL,
    ProvinceCode    NVARCHAR(MAX)   NULL,
    Province        NVARCHAR(MAX)   NULL,
    DistrictCode    NVARCHAR(MAX)   NULL,
    District        NVARCHAR(MAX)   NULL,
    PACode          NVARCHAR(50)    NULL,
    PAName          NVARCHAR(500)   NULL,
    PAType          NVARCHAR(500)   NULL,
    PALCode         NVARCHAR(100)   NULL,
    PALName         NVARCHAR(500)   NULL,
    PASCode         NVARCHAR(100)   NULL,
    PASName         NVARCHAR(500)   NULL,
    VisitDate       DATE            NULL,
    CheckinTime     TIME(0)         NULL,
    CheckoutTime    TIME(0)         NULL,
    CustID          NVARCHAR(50)    NULL,
    CustName        NVARCHAR(500)   NULL,
    Address         NVARCHAR(MAX)   NULL,
    ExecutorCode    NVARCHAR(100)   NULL,
    Executor        NVARCHAR(500)   NULL,
    ScoringResults  NVARCHAR(500)   NULL,
    ActAch1         NVARCHAR(100)   NULL,
    Status          NVARCHAR(50)    NULL,
    CoachingID      NVARCHAR(50)    NULL,
    CheckID         INT             NULL,
    GeneralID       INT             NULL,
    General         NVARCHAR(MAX)   NULL,
    CriteriaID      INT             NULL,
    Criteria        NVARCHAR(MAX)   NULL,
    Response        NVARCHAR(MAX)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_COACHING_F') IS NOT NULL
    DROP TABLE DWH.PA_COACHING_F;
GO
CREATE TABLE DWH.PA_COACHING_F
(
    Cycle           CHAR(6)         NULL,
    CycleNbr        VARCHAR(20)     NULL,
    RegionCode      NVARCHAR(100)   NULL,
    RegionName      NVARCHAR(500)   NULL,
    AreaCode        NVARCHAR(100)   NULL,
    AreaName        NVARCHAR(500)   NULL,
    ProvinceCode    NVARCHAR(MAX)   NULL,
    Province        NVARCHAR(MAX)   NULL,
    DistrictCode    NVARCHAR(MAX)   NULL,
    District        NVARCHAR(MAX)   NULL,
    PACode          NVARCHAR(50)    NOT NULL,
    PAName          NVARCHAR(500)   NULL,
    PAType          NVARCHAR(500)   NULL,
    PALCode         NVARCHAR(100)   NULL,
    PALName         NVARCHAR(500)   NULL,
    PASCode         NVARCHAR(100)   NULL,
    PASName         NVARCHAR(500)   NULL,
    VisitDate       DATE            NULL,
    CheckinTime     TIME(0)         NULL,
    CheckoutTime    TIME(0)         NULL,
    CustID          NVARCHAR(50)    NOT NULL,
    CustName        NVARCHAR(500)   NULL,
    Address         NVARCHAR(MAX)   NULL,
    ExecutorCode    NVARCHAR(100)   NULL,
    Executor        NVARCHAR(500)   NULL,
    ScoringResults  NVARCHAR(500)   NULL,
    ActAch1         NVARCHAR(100)   NULL,
    Status          NVARCHAR(50)    NULL,
    CoachingID      NVARCHAR(50)    NOT NULL,
    CheckID         INT             NOT NULL,
    GeneralID       INT             NOT NULL,
    General         NVARCHAR(MAX)   NULL,
    CriteriaID      INT             NOT NULL,
    Criteria        NVARCHAR(MAX)   NULL,
    Response        NVARCHAR(MAX)   NULL,
    IsDeleted       BIT             NOT NULL,
    CreatedAt       DATETIME2(0)    NOT NULL,
    UpdatedAt       DATETIME2(0)    NOT NULL,
    DeletedAt       DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (CoachingID, CheckID, PACode, CustID, GeneralID, CriteriaID) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_OUTLET_DS') IS NOT NULL
    DROP TABLE STG.PA_OUTLET_DS;
GO
CREATE TABLE STG.PA_OUTLET_DS
(
    SalesRegionCode       NVARCHAR(50)    NULL,
    SalesRegionName       NVARCHAR(500)   NULL,
    SalesAreaCode         NVARCHAR(50)    NULL,
    SalesAreaName         NVARCHAR(500)   NULL,
    ProvinceCode          NVARCHAR(500)   NULL,
    ProvinceName          NVARCHAR(4000)  NULL,
    WardCode              NVARCHAR(500)   NULL,
    WardName              NVARCHAR(4000)  NULL,
    BranchID              NVARCHAR(50)    NULL,
    BranchName            NVARCHAR(500)   NULL,
    CustID                NVARCHAR(50)    NULL,
    CustName              NVARCHAR(500)   NULL,
    ContactPerson         NVARCHAR(500)   NULL,
    MultiplePA            NVARCHAR(10)    NULL,
    RefCustID             NVARCHAR(50)    NULL,
    Address               NVARCHAR(4000)  NULL,
    Phone                 NVARCHAR(100)   NULL,
    Channel               NVARCHAR(500)   NULL,
    ShopType              NVARCHAR(500)   NULL,
    Segment               NVARCHAR(500)   NULL,
    SubSegment            NVARCHAR(500)   NULL,
    OutletClassification  NVARCHAR(500)   NULL,
    OutletSegment         NVARCHAR(500)   NULL,
    TaxRegNbr             NVARCHAR(100)   NULL,
    CrtdUser              NVARCHAR(100)   NULL,
    CrtdDatetime          DATETIME2(0)    NULL,
    LUpdUser              NVARCHAR(100)   NULL,
    LUpdDatetime          DATETIME2(0)    NULL,
    Status                NVARCHAR(100)   NULL,
    Image                 NVARCHAR(4000)  NULL,
    Latitude              DECIMAL(11, 7)  NULL,
    Longitude             DECIMAL(11, 7)  NULL,
    IsEvent               NVARCHAR(10)    NULL,
    EventCode             NVARCHAR(10)    NULL,
    EventType             NVARCHAR(100)   NULL,
    StatusCode            NVARCHAR(10)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_OUTLET_D') IS NOT NULL
    DROP TABLE DWH.PA_OUTLET_D;
GO
CREATE TABLE DWH.PA_OUTLET_D
(
    SalesRegionCode       NVARCHAR(50)    NULL,
    SalesRegionName       NVARCHAR(500)   NULL,
    SalesAreaCode         NVARCHAR(50)    NULL,
    SalesAreaName         NVARCHAR(500)   NULL,
    ProvinceCode          NVARCHAR(500)   NULL,
    ProvinceName          NVARCHAR(4000)  NULL,
    WardCode              NVARCHAR(500)   NULL,
    WardName              NVARCHAR(4000)  NULL,
    BranchID              NVARCHAR(50)    NULL,
    BranchName            NVARCHAR(500)   NULL,
    CustID                NVARCHAR(50)    NOT NULL,
    CustName              NVARCHAR(500)   NULL,
    ContactPerson         NVARCHAR(500)   NULL,
    MultiplePA            NVARCHAR(10)    NULL,
    RefCustID             NVARCHAR(50)    NULL,
    Address               NVARCHAR(4000)  NULL,
    Phone                 NVARCHAR(100)   NULL,
    Channel               NVARCHAR(500)   NULL,
    ShopType              NVARCHAR(500)   NULL,
    Segment               NVARCHAR(500)   NULL,
    SubSegment            NVARCHAR(500)   NULL,
    OutletClassification  NVARCHAR(500)   NULL,
    OutletSegment         NVARCHAR(500)   NULL,
    TaxRegNbr             NVARCHAR(100)   NULL,
    CrtdUser              NVARCHAR(100)   NULL,
    CrtdDatetime          DATETIME2(0)    NULL,
    LUpdUser              NVARCHAR(100)   NULL,
    LUpdDatetime          DATETIME2(0)    NULL,
    Status                NVARCHAR(100)   NULL,
    Image                 NVARCHAR(4000)  NULL,
    Latitude              DECIMAL(11, 7)  NULL,
    Longitude             DECIMAL(11, 7)  NULL,
    IsEvent               NVARCHAR(10)    NULL,
    EventCode             NVARCHAR(10)    NULL,
    EventType             NVARCHAR(100)   NULL,
    StatusCode            NVARCHAR(10)    NULL,
    IsDeleted             BIT             NOT NULL,
    CreatedAt             DATETIME2(0)    NOT NULL,
    UpdatedAt             DATETIME2(0)    NOT NULL,
    DeletedAt             DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (BranchID, CustID) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_FIELD_CHECK_FS') IS NOT NULL
    DROP TABLE STG.PA_FIELD_CHECK_FS;
GO
CREATE TABLE STG.PA_FIELD_CHECK_FS
(
    Cycle           CHAR(6)         NULL,
    CycleNbr        VARCHAR(20)     NULL,
    RegionCode      NVARCHAR(100)   NULL,
    RegionName      NVARCHAR(500)   NULL,
    AreaCode        NVARCHAR(100)   NULL,
    AreaName        NVARCHAR(500)   NULL,
    ProvinceCode    NVARCHAR(MAX)   NULL,
    Province        NVARCHAR(MAX)   NULL,
    DistrictCode    NVARCHAR(MAX)   NULL,
    District        NVARCHAR(MAX)   NULL,
    PACode          NVARCHAR(50)    NULL,
    PAName          NVARCHAR(500)   NULL,
    PAType          NVARCHAR(500)   NULL,
    PALCode         NVARCHAR(100)   NULL,
    PALName         NVARCHAR(500)   NULL,
    PASCode         NVARCHAR(100)   NULL,
    PASName         NVARCHAR(500)   NULL,
    VisitDate       DATE            NULL,
    CheckinTime     TIME(0)         NULL,
    CheckoutTime    TIME(0)         NULL,
    CustID          NVARCHAR(50)    NULL,
    CustName        NVARCHAR(500)   NULL,
    Address         NVARCHAR(MAX)   NULL,
    ExecutorCode    NVARCHAR(100)   NULL,
    Executor        NVARCHAR(500)   NULL,
    ScoringResults  NVARCHAR(500)   NULL,
    ActAch1         NVARCHAR(100)   NULL,
    Status          NVARCHAR(50)    NULL,
    FieldCheckID    NVARCHAR(50)    NULL,
    CheckID         INT             NULL,
    GeneralID       INT             NULL,
    General         NVARCHAR(MAX)   NULL,
    CriteriaID      INT             NULL,
    Criteria        NVARCHAR(MAX)   NULL,
    Response        NVARCHAR(MAX)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_FIELD_CHECK_F') IS NOT NULL
    DROP TABLE DWH.PA_FIELD_CHECK_F;
GO
CREATE TABLE DWH.PA_FIELD_CHECK_F
(
    Cycle           CHAR(6)         NULL,
    CycleNbr        VARCHAR(20)     NULL,
    RegionCode      NVARCHAR(100)   NULL,
    RegionName      NVARCHAR(500)   NULL,
    AreaCode        NVARCHAR(100)   NULL,
    AreaName        NVARCHAR(500)   NULL,
    ProvinceCode    NVARCHAR(MAX)   NULL,
    Province        NVARCHAR(MAX)   NULL,
    DistrictCode    NVARCHAR(MAX)   NULL,
    District        NVARCHAR(MAX)   NULL,
    PACode          NVARCHAR(50)    NOT NULL,
    PAName          NVARCHAR(500)   NULL,
    PAType          NVARCHAR(500)   NULL,
    PALCode         NVARCHAR(100)   NULL,
    PALName         NVARCHAR(500)   NULL,
    PASCode         NVARCHAR(100)   NULL,
    PASName         NVARCHAR(500)   NULL,
    VisitDate       DATE            NULL,
    CheckinTime     TIME(0)         NULL,
    CheckoutTime    TIME(0)         NULL,
    CustID          NVARCHAR(50)    NOT NULL,
    CustName        NVARCHAR(500)   NULL,
    Address         NVARCHAR(MAX)   NULL,
    ExecutorCode    NVARCHAR(100)   NULL,
    Executor        NVARCHAR(500)   NULL,
    ScoringResults  NVARCHAR(500)   NULL,
    ActAch1         NVARCHAR(100)   NULL,
    Status          NVARCHAR(50)    NULL,
    FieldCheckID    NVARCHAR(50)    NOT NULL,
    CheckID         INT             NOT NULL,
    GeneralID       INT             NOT NULL,
    General         NVARCHAR(MAX)   NULL,
    CriteriaID      INT             NOT NULL,
    Criteria        NVARCHAR(MAX)   NULL,
    Response        NVARCHAR(MAX)   NULL,
    IsDeleted       BIT             NOT NULL,
    CreatedAt       DATETIME2(0)    NOT NULL,
    UpdatedAt       DATETIME2(0)    NOT NULL,
    DeletedAt       DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (FieldCheckID, CheckID, PACode, CustID, GeneralID, CriteriaID) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_KPI_TARGET_FS') IS NOT NULL
    DROP TABLE STG.PA_KPI_TARGET_FS;
GO
CREATE TABLE STG.PA_KPI_TARGET_FS
(
    Cycle             CHAR(6)        NULL,
    CycleNbr          VARCHAR(50)    NULL,
    ReportMonth       VARCHAR(100)   NULL,
    TCCode            NVARCHAR(100)  NULL,
    TCName            NVARCHAR(500)  NULL,
    SalesRegionCode   NVARCHAR(100)  NULL,
    SalesRegion       NVARCHAR(500)  NULL,
    SalesAreaCode     NVARCHAR(100)  NULL,
    SalesArea         NVARCHAR(500)  NULL,
    ProvinceCode      NVARCHAR(100)  NULL,
    Province          NVARCHAR(500)  NULL,
    DistrictCode      NVARCHAR(100)  NULL,
    District          NVARCHAR(500)  NULL,
    PACode            NVARCHAR(100)  NULL,
    PAName            NVARCHAR(500)  NULL,
    PAType            NVARCHAR(500)  NULL,
    PALCode           NVARCHAR(100)  NULL,
    PALName           NVARCHAR(500)  NULL,
    PASCode           NVARCHAR(100)  NULL,
    PASName           NVARCHAR(500)  NULL,
    OutletCode        NVARCHAR(100)  NULL,
    OutletName        NVARCHAR(500)  NULL,
    DMSCode           NVARCHAR(100)  NULL,
    SubCatCode        NVARCHAR(100)  NULL,
    SubCatName        NVARCHAR(500)  NULL,
    BrandCode         NVARCHAR(100)  NULL,
    BrandName         NVARCHAR(500)  NULL,
    SKUCode           NVARCHAR(100)  NULL,
    SKUName           NVARCHAR(500)  NULL,
    Unit              NVARCHAR(100)  NULL,
    [Target]          FLOAT          NULL,
    ConversionFactor  FLOAT          NULL,
    ReportTarget      FLOAT          NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_KPI_TARGET_F') IS NOT NULL
    DROP TABLE DWH.PA_KPI_TARGET_F;
GO
CREATE TABLE DWH.PA_KPI_TARGET_F
(
    Cycle             CHAR(6)        NOT NULL,
    CycleNbr          VARCHAR(50)    NULL,
    ReportMonth       VARCHAR(100)   NULL,
    TCCode            NVARCHAR(100)  NOT NULL,
    TCName            NVARCHAR(500)  NULL,
    SalesRegionCode   NVARCHAR(100)  NULL,
    SalesRegion       NVARCHAR(500)  NULL,
    SalesAreaCode     NVARCHAR(100)  NULL,
    SalesArea         NVARCHAR(500)  NULL,
    ProvinceCode      NVARCHAR(100)  NULL,
    Province          NVARCHAR(500)  NULL,
    DistrictCode      NVARCHAR(100)  NULL,
    District          NVARCHAR(500)  NULL,
    PACode            NVARCHAR(100)  NOT NULL,
    PAName            NVARCHAR(500)  NULL,
    PAType            NVARCHAR(500)  NULL,
    PALCode           NVARCHAR(100)  NOT NULL,
    PALName           NVARCHAR(500)  NULL,
    PASCode           NVARCHAR(100)  NOT NULL,
    PASName           NVARCHAR(500)  NULL,
    OutletCode        NVARCHAR(100)  NOT NULL,
    OutletName        NVARCHAR(500)  NULL,
    DMSCode           NVARCHAR(100)  NULL,
    SubCatCode        NVARCHAR(100)  NULL,
    SubCatName        NVARCHAR(500)  NULL,
    BrandCode         NVARCHAR(100)  NULL,
    BrandName         NVARCHAR(500)  NULL,
    SKUCode           NVARCHAR(100)  NOT NULL,
    SKUName           NVARCHAR(500)  NULL,
    Unit              NVARCHAR(100)  NULL,
    [Target]          FLOAT          NULL,
    ConversionFactor  FLOAT          NULL,
    ReportTarget      FLOAT          NULL,
    IsDeleted         BIT            NOT NULL,
    CreatedAt         DATETIME2(0)   NOT NULL,
    UpdatedAt         DATETIME2(0)   NOT NULL,
    DeletedAt         DATETIME2(0)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (Cycle, PACode, OutletCode, SKUCode) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_CHECKIN_CHECKOUT_FS') IS NOT NULL
    DROP TABLE STG.PA_CHECKIN_CHECKOUT_FS;
GO
CREATE TABLE STG.PA_CHECKIN_CHECKOUT_FS
(
    BranchCode         NVARCHAR(50)    NULL,
    BranchName         NVARCHAR(500)   NULL,
    SalesRegion        NVARCHAR(500)   NULL,
    SalesArea          NVARCHAR(500)   NULL,
    Province           NVARCHAR(MAX)   NULL,
    Ward               NVARCHAR(MAX)   NULL,
    Outlet             NVARCHAR(50)    NULL,
    OutletName         NVARCHAR(500)   NULL,
    PACode             NVARCHAR(50)    NULL,
    PAName             NVARCHAR(500)   NULL,
    PAType             NVARCHAR(500)   NULL,
    PALCode            NVARCHAR(100)   NULL,
    PALName            NVARCHAR(500)   NULL,
    PASCode            NVARCHAR(100)   NULL,
    PASName            NVARCHAR(500)   NULL,
    WorkingDay         DATE            NULL,
    WorkingShiftCode   NVARCHAR(50)    NULL,
    StartTime          TIME(0)         NULL,
    EndTime            TIME(0)         NULL,
    PAAbsent           NVARCHAR(500)   NULL,
    OutletOperation    VARCHAR(20)     NULL,
    CheckinTime        TIME(0)         NULL,
    CheckoutTime       TIME(0)         NULL,
    TotalWorkingHours  FLOAT           NULL,
    CheckinLatitude    DECIMAL(11, 7)  NULL,
    CheckinLongitude   DECIMAL(11, 7)  NULL,
    CheckoutLatitude   DECIMAL(11, 7)  NULL,
    CheckoutLongitude  DECIMAL(11, 7)  NULL,
    CheckinNote        NVARCHAR(MAX)   NULL,
    CheckoutNote       NVARCHAR(MAX)   NULL,
    IsEvent            NVARCHAR(10)    NULL,
    EventCode          NVARCHAR(10)    NULL,
    EventType          NVARCHAR(100)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_CHECKIN_CHECKOUT_F') IS NOT NULL
    DROP TABLE DWH.PA_CHECKIN_CHECKOUT_F;
GO
CREATE TABLE DWH.PA_CHECKIN_CHECKOUT_F
(
    BranchCode         NVARCHAR(50)    NULL,
    BranchName         NVARCHAR(500)   NULL,
    SalesRegion        NVARCHAR(500)   NULL,
    SalesArea          NVARCHAR(500)   NULL,
    Province           NVARCHAR(MAX)   NULL,
    Ward               NVARCHAR(MAX)   NULL,
    Outlet             NVARCHAR(50)    NOT NULL,
    OutletName         NVARCHAR(500)   NULL,
    PACode             NVARCHAR(50)    NOT NULL,
    PAName             NVARCHAR(500)   NULL,
    PAType             NVARCHAR(500)   NULL,
    PALCode            NVARCHAR(100)   NULL,
    PALName            NVARCHAR(500)   NULL,
    PASCode            NVARCHAR(100)   NULL,
    PASName            NVARCHAR(500)   NULL,
    WorkingDay         DATE            NOT NULL,
    WorkingShiftCode   NVARCHAR(50)    NOT NULL,
    StartTime          TIME(0)         NULL,
    EndTime            TIME(0)         NULL,
    PAAbsent           NVARCHAR(500)   NULL,
    OutletOperation    VARCHAR(20)     NULL,
    CheckinTime        TIME(0)         NULL,
    CheckoutTime       TIME(0)         NULL,
    TotalWorkingHours  FLOAT           NULL,
    CheckinLatitude    DECIMAL(11, 7)  NULL,
    CheckinLongitude   DECIMAL(11, 7)  NULL,
    CheckoutLatitude   DECIMAL(11, 7)  NULL,
    CheckoutLongitude  DECIMAL(11, 7)  NULL,
    CheckinNote        NVARCHAR(MAX)   NULL,
    CheckoutNote       NVARCHAR(MAX)   NULL,
    IsEvent            NVARCHAR(10)    NULL,
    EventCode          NVARCHAR(10)    NULL,
    EventType          NVARCHAR(100)   NULL,
    IsDeleted          BIT             NOT NULL,
    CreatedAt          DATETIME2(0)    NOT NULL,
    UpdatedAt          DATETIME2(0)    NOT NULL,
    DeletedAt          DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (WorkingDay, PACode, Outlet, WorkingShiftCode, BranchCode) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_SALES_VOLUME_FS') IS NOT NULL
    DROP TABLE STG.PA_SALES_VOLUME_FS;
GO
CREATE TABLE STG.PA_SALES_VOLUME_FS
(
    OrderDate        DATE            NULL,
    OrderNumber      NVARCHAR(50)    NULL,
    TCCode           NVARCHAR(50)    NULL,
    TCName           NVARCHAR(500)   NULL,
    SalesRegionCode  NVARCHAR(100)   NULL,
    SalesRegion      NVARCHAR(500)   NULL,
    SalesAreaCode    NVARCHAR(100)   NULL,
    SalesArea        NVARCHAR(500)   NULL,
    ProvinceCode     NVARCHAR(100)   NULL,
    Province         NVARCHAR(500)   NULL,
    WardCode         NVARCHAR(100)   NULL,
    Ward             NVARCHAR(500)   NULL,
    PACode           NVARCHAR(50)    NULL,
    PAName           NVARCHAR(500)   NULL,
    PAType           NVARCHAR(500)   NULL,
    PALCode          NVARCHAR(100)   NULL,
    PALName          NVARCHAR(500)   NULL,
    PASCode          NVARCHAR(100)   NULL,
    PASName          NVARCHAR(500)   NULL,
    DMSCode          NVARCHAR(100)   NULL,
    OutletCode       NVARCHAR(100)   NULL,
    OutletName       NVARCHAR(500)   NULL,
    Address          NVARCHAR(MAX)   NULL,
    ChannelName      NVARCHAR(500)   NULL,
    Segment          NVARCHAR(500)   NULL,
    SubSegment       NVARCHAR(500)   NULL,
    ShiftName        NVARCHAR(500)   NULL,
    ProductCode      NVARCHAR(50)    NULL,
    ProductName      NVARCHAR(500)   NULL,
    SubCatCode       NVARCHAR(100)   NULL,
    SubCatName       NVARCHAR(500)   NULL,
    BrandCode        NVARCHAR(100)   NULL,
    BrandName        NVARCHAR(500)   NULL,
    SKUCode          NVARCHAR(100)   NULL,
    SKUName          NVARCHAR(500)   NULL,
    SalesVolume      FLOAT           NULL,
    SOUnit           NVARCHAR(50)    NULL,
    CoefficientCnv   FLOAT           NULL,
    ReportActual     FLOAT           NULL,
    ReportUnit       NVARCHAR(100)   NULL,
    Price            FLOAT           NULL,
    IsEvent          NVARCHAR(10)    NULL,
    EventType        NVARCHAR(100)   NULL,
    OrderRemark      NVARCHAR(MAX)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_SALES_VOLUME_F') IS NOT NULL
    DROP TABLE DWH.PA_SALES_VOLUME_F;
GO
CREATE TABLE DWH.PA_SALES_VOLUME_F
(
    OrderDate        DATE            NULL,
    OrderNumber      NVARCHAR(50)    NOT NULL,
    TCCode           NVARCHAR(50)    NOT NULL,
    TCName           NVARCHAR(500)   NULL,
    SalesRegionCode  NVARCHAR(100)   NULL,
    SalesRegion      NVARCHAR(500)   NULL,
    SalesAreaCode    NVARCHAR(100)   NULL,
    SalesArea        NVARCHAR(500)   NULL,
    ProvinceCode     NVARCHAR(100)   NULL,
    Province         NVARCHAR(500)   NULL,
    WardCode         NVARCHAR(100)   NULL,
    Ward             NVARCHAR(500)   NULL,
    PACode           NVARCHAR(50)    NOT NULL,
    PAName           NVARCHAR(500)   NULL,
    PAType           NVARCHAR(500)   NULL,
    PALCode          NVARCHAR(100)   NULL,
    PALName          NVARCHAR(500)   NULL,
    PASCode          NVARCHAR(100)   NULL,
    PASName          NVARCHAR(500)   NULL,
    DMSCode          NVARCHAR(100)   NULL,
    OutletCode       NVARCHAR(100)   NULL,
    OutletName       NVARCHAR(500)   NULL,
    Address          NVARCHAR(MAX)   NULL,
    ChannelName      NVARCHAR(500)   NULL,
    Segment          NVARCHAR(500)   NULL,
    SubSegment       NVARCHAR(500)   NULL,
    ShiftName        NVARCHAR(500)   NULL,
    ProductCode      NVARCHAR(50)    NOT NULL,
    ProductName      NVARCHAR(500)   NULL,
    SubCatCode       NVARCHAR(100)   NULL,
    SubCatName       NVARCHAR(500)   NULL,
    BrandCode        NVARCHAR(100)   NULL,
    BrandName        NVARCHAR(500)   NULL,
    SKUCode          NVARCHAR(100)   NULL,
    SKUName          NVARCHAR(500)   NULL,
    SalesVolume      FLOAT           NULL,
    SOUnit           NVARCHAR(50)    NOT NULL,
    CoefficientCnv   FLOAT           NULL,
    ReportActual     FLOAT           NULL,
    ReportUnit       NVARCHAR(100)   NULL,
    Price            FLOAT           NOT NULL,
    IsEvent          NVARCHAR(10)    NULL,
    EventType        NVARCHAR(100)   NULL,
    OrderRemark      NVARCHAR(MAX)   NULL,
    IsDeleted        BIT             NOT NULL,
    CreatedAt        DATETIME2(0)    NOT NULL,
    UpdatedAt        DATETIME2(0)    NOT NULL,
    DeletedAt        DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (OrderNumber, TCCode, PACode, ProductCode, SOUnit, Price) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_SHARE_OF_TABLE_FS') IS NOT NULL
    DROP TABLE STG.PA_SHARE_OF_TABLE_FS;
GO
CREATE TABLE STG.PA_SHARE_OF_TABLE_FS
(
    SalesRegionCode         NVARCHAR(100)   NULL,
    SalesRegionName         NVARCHAR(500)   NULL,
    SalesAreaCode           NVARCHAR(100)   NULL,
    SalesAreaName           NVARCHAR(500)   NULL,
    BranchCode              NVARCHAR(50)    NULL,
    BranchName              NVARCHAR(500)   NULL,
    ProvinceCode            NVARCHAR(MAX)   NULL,
    ProvinceName            NVARCHAR(MAX)   NULL,
    DistrictCode            NVARCHAR(100)   NULL,
    DistrictName            NVARCHAR(500)   NULL,
    PASCode                 NVARCHAR(100)   NULL,
    PASName                 NVARCHAR(500)   NULL,
    PALCode                 NVARCHAR(100)   NULL,
    PALName                 NVARCHAR(500)   NULL,
    PACode                  NVARCHAR(50)    NULL,
    PAName                  NVARCHAR(500)   NULL,
    PAType                  NVARCHAR(500)   NULL,
    OutletCode              NVARCHAR(50)    NULL,
    OutletName              NVARCHAR(500)   NULL,
    ChannelCode             NVARCHAR(100)   NULL,
    ChannelName             NVARCHAR(500)   NULL,
    SubSegmentCode          NVARCHAR(100)   NULL,
    SubSegmentName          NVARCHAR(500)   NULL,
    TableConvert            FLOAT           NULL,
    SaigonBeer              FLOAT           NULL,
    Competitors             FLOAT           NULL,
    SoftDrink               FLOAT           NULL,
    SharedTable             FLOAT           NULL,
    Others                  FLOAT           NULL,
    TotalOfTable            FLOAT           NULL,
    ShareOfTable            DECIMAL(18, 2)  NULL,
    PctConversion           DECIMAL(18, 2)  NULL,
    TotalBeerTable          FLOAT           NULL,
    PctBSGShareOfBeerTable  DECIMAL(18, 2)  NULL,
    CreateDate              DATE            NULL,
    WorkingShiftCode        NVARCHAR(50)    NULL,
    StartTime               TIME(0)         NULL,
    EndTime                 TIME(0)         NULL,
    CreateTime              TIME(0)         NULL,
    CheckinTime             TIME(0)         NULL,
    CheckinNote             NVARCHAR(MAX)   NULL,
    CheckoutTime            TIME(0)         NULL,
    CheckoutNote            NVARCHAR(MAX)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_SHARE_OF_TABLE_F') IS NOT NULL
    DROP TABLE DWH.PA_SHARE_OF_TABLE_F;
GO
CREATE TABLE DWH.PA_SHARE_OF_TABLE_F
(
    SalesRegionCode         NVARCHAR(100)   NULL,
    SalesRegionName         NVARCHAR(500)   NULL,
    SalesAreaCode           NVARCHAR(100)   NULL,
    SalesAreaName           NVARCHAR(500)   NULL,
    BranchCode              NVARCHAR(50)    NOT NULL,
    BranchName              NVARCHAR(500)   NULL,
    ProvinceCode            NVARCHAR(MAX)   NULL,
    ProvinceName            NVARCHAR(MAX)   NULL,
    DistrictCode            NVARCHAR(100)   NULL,
    DistrictName            NVARCHAR(500)   NULL,
    PASCode                 NVARCHAR(100)   NULL,
    PASName                 NVARCHAR(500)   NULL,
    PALCode                 NVARCHAR(100)   NULL,
    PALName                 NVARCHAR(500)   NULL,
    PACode                  NVARCHAR(50)    NOT NULL,
    PAName                  NVARCHAR(500)   NULL,
    PAType                  NVARCHAR(500)   NULL,
    OutletCode              NVARCHAR(50)    NOT NULL,
    OutletName              NVARCHAR(500)   NULL,
    ChannelCode             NVARCHAR(100)   NULL,
    ChannelName             NVARCHAR(500)   NULL,
    SubSegmentCode          NVARCHAR(100)   NULL,
    SubSegmentName          NVARCHAR(500)   NULL,
    TableConvert            FLOAT           NULL,
    SaigonBeer              FLOAT           NULL,
    Competitors             FLOAT           NULL,
    SoftDrink               FLOAT           NULL,
    SharedTable             FLOAT           NULL,
    Others                  FLOAT           NULL,
    TotalOfTable            FLOAT           NULL,
    ShareOfTable            DECIMAL(18, 2)  NULL,
    PctConversion           DECIMAL(18, 2)  NULL,
    TotalBeerTable          FLOAT           NULL,
    PctBSGShareOfBeerTable  DECIMAL(18, 2)  NULL,
    CreateDate              DATE            NOT NULL,
    WorkingShiftCode        NVARCHAR(50)    NOT NULL,
    StartTime               TIME(0)         NULL,
    EndTime                 TIME(0)         NULL,
    CreateTime              TIME(0)         NOT NULL,
    CheckinTime             TIME(0)         NULL,
    CheckinNote             NVARCHAR(MAX)   NULL,
    CheckoutTime            TIME(0)         NULL,
    CheckoutNote            NVARCHAR(MAX)   NULL,
    IsDeleted               BIT             NOT NULL,
    CreatedAt               DATETIME2(0)    NOT NULL,
    UpdatedAt               DATETIME2(0)    NOT NULL,
    DeletedAt               DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (CreateDate, PACode, OutletCode, WorkingShiftCode, BranchCode, CreateTime) );
GO

IF SCHEMA_ID(N'STG') IS NULL EXEC (N'CREATE SCHEMA STG');
GO
IF SCHEMA_ID(N'DWH') IS NULL EXEC (N'CREATE SCHEMA DWH');
GO
IF OBJECT_ID(N'STG.PA_INVENTORY_END_SHIFT_FS') IS NOT NULL
    DROP TABLE STG.PA_INVENTORY_END_SHIFT_FS;
GO
CREATE TABLE STG.PA_INVENTORY_END_SHIFT_FS
(
    AreaCode         NVARCHAR(100)  NULL,
    AreaName         NVARCHAR(500)  NULL,
    BranchID         NVARCHAR(50)   NULL,
    CpnyName         NVARCHAR(500)  NULL,
    PASCode          NVARCHAR(100)  NULL,
    PASName          NVARCHAR(500)  NULL,
    PALCode          NVARCHAR(100)  NULL,
    PALName          NVARCHAR(500)  NULL,
    ProvinceName     NVARCHAR(500)  NULL,
    DistrictName     NVARCHAR(500)  NULL,
    PATypeName       NVARCHAR(500)  NULL,
    PACode           NVARCHAR(50)   NULL,
    PAName           NVARCHAR(500)  NULL,
    VisitDate        DATE           NULL,
    CustID           NVARCHAR(50)   NULL,
    CustName         NVARCHAR(500)  NULL,
    SKU              NVARCHAR(100)  NULL,
    InvtID           NVARCHAR(50)   NULL,
    Descr            NVARCHAR(500)  NULL,
    ReportUnit       NVARCHAR(100)  NULL,
    OpenStock        FLOAT          NULL,
    AddStock         FLOAT          NULL,
    SellStock        FLOAT          NULL,
    CloseStock       FLOAT          NULL,
    ExpDate          DATE           NULL,
    SalesAdd         VARCHAR(10)    NULL,
    EditSalesVolume  VARCHAR(10)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
IF OBJECT_ID(N'DWH.PA_INVENTORY_END_SHIFT_F') IS NOT NULL
    DROP TABLE DWH.PA_INVENTORY_END_SHIFT_F;
GO
CREATE TABLE DWH.PA_INVENTORY_END_SHIFT_F
(
    AreaCode         NVARCHAR(100)  NULL,
    AreaName         NVARCHAR(500)  NULL,
    BranchID         NVARCHAR(50)   NOT NULL,
    CpnyName         NVARCHAR(500)  NULL,
    PASCode          NVARCHAR(100)  NULL,
    PASName          NVARCHAR(500)  NULL,
    PALCode          NVARCHAR(100)  NULL,
    PALName          NVARCHAR(500)  NULL,
    ProvinceName     NVARCHAR(500)  NULL,
    DistrictName     NVARCHAR(500)  NULL,
    PATypeName       NVARCHAR(500)  NULL,
    PACode           NVARCHAR(50)   NOT NULL,
    PAName           NVARCHAR(500)  NULL,
    VisitDate        DATE           NOT NULL,
    CustID           NVARCHAR(50)   NOT NULL,
    CustName         NVARCHAR(500)  NULL,
    SKU              NVARCHAR(100)  NULL,
    InvtID           NVARCHAR(50)   NOT NULL,
    Descr            NVARCHAR(500)  NULL,
    ReportUnit       NVARCHAR(100)  NULL,
    OpenStock        FLOAT          NULL,
    AddStock         FLOAT          NULL,
    SellStock        FLOAT          NULL,
    CloseStock       FLOAT          NULL,
    ExpDate          DATE           NOT NULL,
    SalesAdd         VARCHAR(10)    NULL,
    EditSalesVolume  VARCHAR(10)    NULL,
    IsDeleted        BIT            NOT NULL,
    CreatedAt        DATETIME2(0)   NOT NULL,
    UpdatedAt        DATETIME2(0)   NOT NULL,
    DeletedAt        DATETIME2(0)   NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (VisitDate, BranchID, PACode, CustID, InvtID, ExpDate) );
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.PA_JOB') IS NOT NULL
    DROP TABLE ADF.PA_JOB;
GO
CREATE TABLE ADF.PA_JOB
(
    JOB_ID               INT             NOT NULL,
    JOB_NAME             NVARCHAR(100)   NOT NULL,
    JOB_DESC             NVARCHAR(500)   NULL,
    STAGE_GROUP          NVARCHAR(10)    NOT NULL,
    JOB_TYPE             NVARCHAR(20)    NOT NULL,
    JOB_ORDER            INT             NOT NULL,
    SRC_QUERY            NVARCHAR(MAX)   NULL,
    SRC_TABLE            NVARCHAR(128)   NULL,
    SRC_TYPE             NVARCHAR(20)    NULL,
    SRC_PATH             NVARCHAR(500)   NULL,
    SRC_FILE             NVARCHAR(260)   NULL,
    SRC_SHEET            NVARCHAR(100)   NULL,
    SRC_START_CELL       NVARCHAR(10)    NULL,
    TGT_TABLE            NVARCHAR(128)   NOT NULL,
    DAYS_BACK            INT             NULL,
    DAYS_FORWARD         INT             NULL,
    MONTHS_BACK          INT             NULL,
    RUN_DAYS_OF_MONTH    NVARCHAR(100)   NULL,
    MAX_RUNS_PER_DAY     INT             NULL,
    IS_ACTIVE_FLG        BIT             NOT NULL,
    UPDATED_AT           DATETIME2(0)    NOT NULL,
    LOADED_FILE_KEY      NVARCHAR(1000)  NULL,
    LOADED_AT            DATETIME2(0)    NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.PA_RUN_REQUEST') IS NOT NULL
    DROP TABLE ADF.PA_RUN_REQUEST;
GO
CREATE TABLE ADF.PA_RUN_REQUEST
(
    REQUEST_ID      BIGINT IDENTITY(1,1) NOT NULL,
    RUN_DATE        DATE            NOT NULL,
    JOB_ID          INT             NOT NULL,
    JOB_NAME        NVARCHAR(100)   NULL,
    STAGE_GROUP     NVARCHAR(10)    NULL,
    JOB_TYPE        NVARCHAR(20)    NULL,
    REQUEST_TYPE    NVARCHAR(20)    NOT NULL,
    FROM_DATE       DATE            NULL,
    TO_DATE         DATE            NULL,
    CYCLE           CHAR(6)         NULL,
    STATUS          NVARCHAR(20)    NOT NULL,
    IS_ACTIVE_FLG   BIT             NOT NULL,
    RUN_ID          NVARCHAR(100)   NULL,
    STARTED_AT      DATETIME2(0)    NULL,
    FINISHED_AT     DATETIME2(0)    NULL,
    MESSAGE         NVARCHAR(4000)  NULL,
    REQUESTED_BY    NVARCHAR(100)   NOT NULL,
    REQUESTED_AT    DATETIME2(0)    NOT NULL,
    UPDATED_AT      DATETIME2(0)    NOT NULL,
    SRC_FILE_KEY    NVARCHAR(1000)  NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (RUN_DATE, JOB_ID) );
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.PA_PIPELINE_RUN') IS NOT NULL
    DROP TABLE ADF.PA_PIPELINE_RUN;
GO
CREATE TABLE ADF.PA_PIPELINE_RUN
(
    RUN_ID          NVARCHAR(100)   NOT NULL,
    PIPELINE_NAME   NVARCHAR(100)   NOT NULL,
    TRIGGER_NAME    NVARCHAR(100)   NULL,
    TRIGGER_TYPE    NVARCHAR(50)    NULL,
    RUN_DATE        DATE            NOT NULL,
    STATUS          NVARCHAR(20)    NOT NULL,
    STARTED_AT      DATETIME2(0)    NOT NULL,
    FINISHED_AT     DATETIME2(0)    NULL,
    REQ_CREATED_CNT INT             NULL,
    REQ_EXPIRED_CNT INT             NULL,
    REQ_STUCK_CNT   INT             NULL,
    SDE_PICKED_CNT  INT             NULL,
    SDE_DONE_CNT    INT             NULL,
    SDE_FAILED_CNT  INT             NULL,
    SIL_PICKED_CNT  INT             NULL,
    SIL_DONE_CNT    INT             NULL,
    SIL_FAILED_CNT  INT             NULL,
    MESSAGE         NVARCHAR(4000)  NULL,
    UPDATED_AT      DATETIME2(0)    NOT NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (RUN_DATE, STARTED_AT) );
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.PA_LOG') IS NOT NULL
    DROP TABLE ADF.PA_LOG;
GO
CREATE TABLE ADF.PA_LOG
(
    LOG_ID          BIGINT IDENTITY(1,1) NOT NULL,
    RUN_ID          NVARCHAR(100)   NULL,
    LOG_SOURCE      NVARCHAR(20)    NOT NULL,
    SOURCE_NAME     NVARCHAR(100)   NULL,
    JOB_ID          INT             NULL,
    LOG_TYPE        NVARCHAR(20)    NOT NULL,
    MESSAGE         NVARCHAR(4000)  NULL,
    STEP_NAME       NVARCHAR(100)   NULL,
    ROW_CNT         BIGINT          NULL,
    DUP_KEY_CNT     BIGINT          NULL,
    DUP_ROW_CNT     BIGINT          NULL,
    ERROR_CODE      INT             NULL,
    LOGGED_AT       DATETIME2(0)    NOT NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, CLUSTERED INDEX (LOGGED_AT) );
GO

IF SCHEMA_ID(N'ADF') IS NULL EXEC (N'CREATE SCHEMA ADF');
GO
IF OBJECT_ID(N'ADF.PA_JOB_COLUMN') IS NOT NULL
    DROP TABLE ADF.PA_JOB_COLUMN;
GO
CREATE TABLE ADF.PA_JOB_COLUMN
(
    JOB_ID          INT             NOT NULL,
    EXCEL_COL       NVARCHAR(3)     NULL,
    SRC_COLUMN      NVARCHAR(500)   NOT NULL,
    STG_COLUMN      NVARCHAR(128)   NOT NULL,
    UPDATED_AT      DATETIME2(0)    NOT NULL
)
WITH ( DISTRIBUTION = ROUND_ROBIN, HEAP );
GO
