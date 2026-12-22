SET NOCOUNT ON;
SELECT
    CompInvtID   = oti.CompInvtID,
    CompInvtName = oti.CompInvtName,
    CompID       = oti.CompID,
    CompName     = otv.CompName,
    Unit         = oti.Unit,
    Status       = CASE WHEN oti.Status = 'A'  THEN N'Đang Hoạt Động'
                        WHEN oti.Status <> 'A' THEN N''
                   END,
    StatusCode   = oti.Status
FROM dbo.OM_CompetitorInvt oti WITH (NOLOCK)
LEFT JOIN dbo.OM_CompetitorVendor otv WITH (NOLOCK) ON otv.CompID = oti.CompID;
