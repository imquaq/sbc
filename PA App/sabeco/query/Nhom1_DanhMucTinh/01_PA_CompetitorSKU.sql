/* Danh sách SKU (Đối thủ) - nạp vào ADF.PA_JOB.SRC_QUERY của job SDE (viết theo proc gốc dbo.pr_OM_CompetitorInvt).
   Token: không có.
   Tham số để trống thì dùng giá trị mặc định. */
SET NOCOUNT ON;

-- (không có tham số)

SELECT
    CompInvtID   = oti.CompInvtID,    -- [Mã Sản Phẩm Đối Thủ]
    CompInvtName = oti.CompInvtName,  -- [Tên Sản Phẩm Đối Thủ]
    CompID       = oti.CompID,        -- [Mã Đối Thủ]
    CompName     = otv.CompName,      -- [Tên Đối Thủ]
    Unit         = oti.Unit,          -- [Đơn Vị]
    Status       = CASE WHEN oti.Status = 'A'  THEN N'Đang Hoạt Động'
                        WHEN oti.Status <> 'A' THEN N''
                   END,               -- [Trạng Thái]
    -- Cột kỹ thuật (ngoài spec)
    StatusCode   = oti.Status         -- [Mã Trạng Thái]
FROM dbo.OM_CompetitorInvt oti WITH (NOLOCK)
LEFT JOIN dbo.OM_CompetitorVendor otv WITH (NOLOCK) ON otv.CompID = oti.CompID;
