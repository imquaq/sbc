/* Danh sách Điểm bán - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.pr_OM_MasterCustList_Rawdata).
   Token: không có.
   Tham số để trống thì dùng giá trị mặc định. */
SET NOCOUNT ON;

-- (không có tham số)

DECLARE @LangID INT = 1
DECLARE @token    VARCHAR(MAX);
DECLARE @AC       NVARCHAR(100) = dbo.fr_GetLang(@LangID, 'AC');
DECLARE @InActive NVARCHAR(100) = dbo.fr_GetLang(@LangID, 'InActive');
DECLARE @Hold     NVARCHAR(100) = dbo.fr_GetLang(@LangID, 'Hold');
DECLARE @None     NVARCHAR(100) = dbo.fr_GetLang(@LangID, 'None');

SELECT @token = a.Value FROM dbo.PPC_Setting a WITH (NOLOCK) WHERE a.[Key] = 'TokenAzureBlob';

SELECT
    SalesRegionCode      = sz.Code,                  -- [Mã Miền Bán Hàng]
    SalesRegionName      = sz.Descr,                 -- [Tên Miền Bán Hàng]
    SalesAreaCode        = st.Territory,             -- [Mã Vùng Bán Hàng]
    SalesAreaName        = st.Descr,                 -- [Tên Vùng Bán Hàng]
    ProvinceCode         = c.District,               -- [Mã Tỉnh]
    ProvinceName         = ISNULL(di.DistrictName,
                             (SELECT STRING_AGG(vd.Name, ',') FROM dbo.SI_District vd WITH (NOLOCK)
                              WHERE vd.District IN (SELECT part FROM dbo.fr_SplitStringMAX(c.District, ',')))),  -- [Tên Tỉnh]
    WardCode             = w.Ward,                   -- [Mã Phường Xã]
    WardName             = ISNULL(w.Name,
                             (SELECT STRING_AGG(vd.Name, ',') FROM dbo.SI_Ward vd WITH (NOLOCK)
                              WHERE vd.Ward IN (SELECT part FROM dbo.fr_SplitStringMAX(c.Ward, ',')))),          -- [Tên Phường Xã]
    BranchID             = ISNULL(c.BranchID, c.EventBranch),  -- [Mã Chi Nhánh]
    BranchName           = co.CpnyName,              -- [Tên Chi Nhánh]
    CustID               = c.CustId,                 -- [Mã Điểm Bán]
    CustName             = c.CustName,               -- [Tên Điểm Bán]
    ContactPerson        = ISNULL(c.Attn, ''),       -- [Người liên lạc]
    MultiplePA           = CASE WHEN c.MultiplePA = 1 THEN 'Yes' ELSE 'No' END,  -- [Nhiều PA]
    RefCustID            = c.RefCustID,              -- [Mã DMS-SFA]
    Address              = ISNULL(c.Addr1 + ', ', '') + ISNULL(c.Addr2 + ', ', '') + ISNULL(w.Name + ', ', '')
                           + ISNULL(di.DistrictName + ', ', '') + ISNULL(sat.Descr, ''),  -- [Địa chỉ]
    Phone                = c.Phone,                  -- [Số Điện Thoại]
    Channel              = ch.Descr,                 -- [Mã Kênh KH]
    ShopType             = sty.Descr,                -- [Occasion Group]
    Segment              = s.Descr,                  -- [Segment]
    SubSegment           = sm.Descr,                 -- [Sub Segment]
    OutletClassification = c.OutletClassification,   -- [OutletClassification]
    OutletSegment        = c.OutletSegment,          -- [Outlet Segment]
    TaxRegNbr            = c.TaxRegNbr,              -- [Mã Số Thuế]
    CrtdUser             = c.Crtd_User,              -- [Người Khởi tạo]
    CrtdDatetime         = c.Crtd_Datetime,          -- [Ngày Tạo]
    LUpdUser             = c.LUpd_User,              -- [Người Cập Nhật]
    LUpdDatetime         = c.LUpd_Datetime,          -- [Ngày Hoàn Tất]
    Status               = CASE WHEN c.Status = 'A' THEN @AC
                                WHEN c.Status = 'I' THEN @InActive
                                WHEN c.Status = 'H' THEN @Hold
                                ELSE @None END,      -- [Trạng Thái]
    Image                = cf.TextVal + c.ProfilePic + '?' + @token,  -- [Hình Ảnh]
    Latitude             = TRY_CAST(ISNULL(AL.Lat, 0) AS DECIMAL(11, 7)),  -- [Vĩ độ]
    Longitude            = TRY_CAST(ISNULL(AL.Lng, 0) AS DECIMAL(11, 7)),  -- [Longtitude]
    IsEvent              = CASE WHEN c.isEvent = '1' THEN N'Có' ELSE N'' END,  -- [isEvent]
    EventCode            = ISNULL(c.EventType, 'G'), -- [EventCode]
    EventType            = CASE WHEN c.EventType = 'G' THEN N'Điểm bán GT'
                                WHEN c.EventType = 'M' THEN N'Hội Họp'
                                WHEN c.EventType = 'E' THEN N'Sự kiện'
                                ELSE N'Điểm bán GT' END,  -- [Loại KH]
    -- Cột kỹ thuật (ngoài spec)
    StatusCode           = c.Status                  -- [Mã Trạng Thái]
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
