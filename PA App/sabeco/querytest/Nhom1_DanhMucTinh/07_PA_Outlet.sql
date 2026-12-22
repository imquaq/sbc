SET NOCOUNT ON;
DECLARE @LangID INT = 1
DECLARE @token    VARCHAR(MAX);
DECLARE @AC       NVARCHAR(100) = dbo.fr_GetLang(@LangID, 'AC');
DECLARE @InActive NVARCHAR(100) = dbo.fr_GetLang(@LangID, 'InActive');
DECLARE @Hold     NVARCHAR(100) = dbo.fr_GetLang(@LangID, 'Hold');
DECLARE @None     NVARCHAR(100) = dbo.fr_GetLang(@LangID, 'None');
SELECT @token = a.Value FROM dbo.PPC_Setting a WITH (NOLOCK) WHERE a.[Key] = 'TokenAzureBlob';
SELECT
    SalesRegionCode      = sz.Code,
    SalesRegionName      = sz.Descr,
    SalesAreaCode        = st.Territory,
    SalesAreaName        = st.Descr,
    ProvinceCode         = c.District,
    ProvinceName         = ISNULL(di.DistrictName,
                             (SELECT STRING_AGG(vd.Name, ',') FROM dbo.SI_District vd WITH (NOLOCK)
                              WHERE vd.District IN (SELECT part FROM dbo.fr_SplitStringMAX(c.District, ',')))),
    WardCode             = w.Ward,
    WardName             = ISNULL(w.Name,
                             (SELECT STRING_AGG(vd.Name, ',') FROM dbo.SI_Ward vd WITH (NOLOCK)
                              WHERE vd.Ward IN (SELECT part FROM dbo.fr_SplitStringMAX(c.Ward, ',')))),
    BranchID             = ISNULL(c.BranchID, c.EventBranch),
    BranchName           = co.CpnyName,
    CustID               = c.CustId,
    CustName             = c.CustName,
    ContactPerson        = ISNULL(c.Attn, ''),
    MultiplePA           = CASE WHEN c.MultiplePA = 1 THEN 'Yes' ELSE 'No' END,
    RefCustID            = c.RefCustID,
    Address              = ISNULL(c.Addr1 + ', ', '') + ISNULL(c.Addr2 + ', ', '') + ISNULL(w.Name + ', ', '')
                           + ISNULL(di.DistrictName + ', ', '') + ISNULL(sat.Descr, ''),
    Phone                = c.Phone,
    Channel              = ch.Descr,
    ShopType             = sty.Descr,
    Segment              = s.Descr,
    SubSegment           = sm.Descr,
    OutletClassification = c.OutletClassification,
    OutletSegment        = c.OutletSegment,
    TaxRegNbr            = c.TaxRegNbr,
    CrtdUser             = c.Crtd_User,
    CrtdDatetime         = c.Crtd_Datetime,
    LUpdUser             = c.LUpd_User,
    LUpdDatetime         = c.LUpd_Datetime,
    Status               = CASE WHEN c.Status = 'A' THEN @AC
                                WHEN c.Status = 'I' THEN @InActive
                                WHEN c.Status = 'H' THEN @Hold
                                ELSE @None END,
    Image                = cf.TextVal + c.ProfilePic + '?' + @token,
    Latitude             = TRY_CAST(ISNULL(AL.Lat, 0) AS DECIMAL(11, 7)),
    Longitude            = TRY_CAST(ISNULL(AL.Lng, 0) AS DECIMAL(11, 7)),
    IsEvent              = CASE WHEN c.isEvent = '1' THEN N'Có' ELSE N'' END,
    EventCode            = ISNULL(c.EventType, 'G'),
    EventType            = CASE WHEN c.EventType = 'G' THEN N'Điểm bán GT'
                                WHEN c.EventType = 'M' THEN N'Hội Họp'
                                WHEN c.EventType = 'E' THEN N'Sự kiện'
                                ELSE N'Điểm bán GT' END,
    StatusCode           = c.Status
FROM dbo.AR_Customer c WITH (NOLOCK)
LEFT JOIN dbo.AR_customerLocation AL WITH (NOLOCK) ON AL.CustID = c.CustId AND c.BranchID = AL.BranchID
LEFT JOIN dbo.vs_Company co WITH (NOLOCK) ON c.BranchID = co.CpnyID
LEFT JOIN dbo.SYS_Company cy WITH (NOLOCK) ON c.BranchID = cy.CpnyID
LEFT JOIN dbo.SI_Territory st WITH (NOLOCK) ON st.Territory = cy.Territory
LEFT JOIN dbo.SI_Zone sz WITH (NOLOCK) ON sz.Code = st.Zone
LEFT JOIN dbo.AR_ShopType sty WITH (NOLOCK) ON sty.Code = c.ShopType
LEFT JOIN dbo.AR_Channel ch WITH (NOLOCK) ON ch.Code = c.Channel
LEFT JOIN dbo.SI_Ward w WITH (NOLOCK) ON w.Ward = c.Ward
LEFT JOIN dbo.vs_Geography di WITH (NOLOCK) ON c.District = di.District
LEFT JOIN dbo.SI_State sat WITH (NOLOCK) ON c.State = sat.State
LEFT JOIN dbo.SI_Segment s WITH (NOLOCK) ON s.Code = c.Segment
LEFT JOIN dbo.SI_SubSegment sm WITH (NOLOCK) ON sm.Code = c.SubSegment
LEFT JOIN dbo.SYS_Configurations cf WITH (NOLOCK) ON cf.Code = 'ImagePublic';
