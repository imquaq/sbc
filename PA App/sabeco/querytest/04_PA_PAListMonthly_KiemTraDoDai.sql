/* Kiểm tra độ dài cột chuỗi của bảng 04 PAListMonthly - tìm cột gây lỗi "String or binary data would be truncated".
   Chạy trên PA App, chỉ đọc. Không phải file cài đặt.
   GioiHan    = độ dài đang khai báo trong @Result của câu nguồn và bảng STG / DWH.
   SoDongVuot > 0 -> cột gây lỗi; KyDau, KyCuoi = kỳ đầu, kỳ cuối bị vượt.
   Nguon      : BL_PAList = tháng đã chốt (từ kỳ 202601), Users = tháng chưa chốt (KyDau, KyCuoi để NULL).
   CpnyID từng bị vượt (dài 3.992, giới hạn 100), đã đổi thành NVARCHAR(MAX); GioiHan 4000 trong câu này chỉ để theo dõi.
   Các cột NVARCHAR(MAX) (Province, District, State, DistrictCode, PAAddress, CpnyAddress, Image) không cần kiểm tra. */
SELECT x.Nguon, x.Cot, x.GioiHan, MAX(LEN(x.GiaTri)) AS DaiNhat,
       SUM(CASE WHEN LEN(x.GiaTri) > x.GioiHan THEN 1 ELSE 0 END) AS SoDongVuot,
       MIN(CASE WHEN LEN(x.GiaTri) > x.GioiHan THEN x.Ky END) AS KyDau,
       MAX(CASE WHEN LEN(x.GiaTri) > x.GioiHan THEN x.Ky END) AS KyCuoi
FROM (
    SELECT 'BL_PAList' AS Nguon, CAST(p.CycleNbr AS VARCHAR(10)) AS Ky, v.Cot, v.GioiHan, v.GiaTri
    FROM dbo.BL_PAList p WITH (NOLOCK)
    LEFT JOIN dbo.SYS_Role b WITH (NOLOCK) ON b.RoleID = p.PAType
    LEFT JOIN dbo.SI_Territory c WITH (NOLOCK) ON c.Territory = p.Territory
    LEFT JOIN dbo.SI_Zone d WITH (NOLOCK) ON d.Code = c.Zone
    LEFT JOIN dbo.SYS_Company i WITH (NOLOCK) ON i.CpnyID = p.CpnyID
    CROSS APPLY (VALUES
        ('CpnyID', 4000, CAST(p.CpnyID AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('Territory', 100, CAST(p.Territory AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('RegionCode', 100, CAST(p.Region AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('PASupCode', 100, CAST(p.PAS AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('PALeaderCode', 100, CAST(p.PAL AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('Grading', 100, CAST(p.Grading AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('InactiveReason', 200, CAST(p.InactiveReason AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('ContractType', 200, CAST(p.ContractType AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('Status', 200, CAST(p.Status AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('Gender', 50, CAST(p.gender AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('UserName', 50, CAST(p.UserName AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('FirstName', 500, CAST(p.FirstName AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('PASupName', 500, CAST(p.PASName AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('PALeaderName', 500, CAST(p.PALName AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('Email', 500, CAST(p.Email AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('Education', 500, CAST(p.Education AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('WorkExperience', 500, CAST(p.WorkExperience AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('PAType', 500, CAST(b.[Desc] AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('SalesRegion', 500, CAST(d.Descr AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('SalesArea', 500, CAST(c.Descr AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('CpnyName', 500, CAST(i.CpnyName AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT)
    ) v (Cot, GioiHan, GiaTri)
    WHERE p.CycleNbr >= '202601'
    UNION ALL
    SELECT 'Users', NULL, v.Cot, v.GioiHan, v.GiaTri
    FROM dbo.Users a WITH (NOLOCK)
    CROSS APPLY (VALUES
        ('CpnyID', 4000, CAST(a.CpnyID AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('Grading', 100, CAST(a.Grading AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('InactiveReason', 200, CAST(a.InactiveReason AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('ContractType', 200, CAST(a.ContractType AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('Gender', 50, CAST(a.Sex AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('UserName', 50, CAST(a.UserName AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('FirstName', 500, CAST(a.FirstName AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('Email', 500, CAST(a.Email AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT),
        ('WorkExperience', 500, CAST(a.WorkExperience AS NVARCHAR(MAX)) COLLATE DATABASE_DEFAULT)
    ) v (Cot, GioiHan, GiaTri)
    INNER JOIN dbo.SYS_Role r WITH (NOLOCK) ON r.RoleID = a.UserTypes AND r.IsMobile = 1
) x
GROUP BY x.Nguon, x.Cot, x.GioiHan
ORDER BY SoDongVuot DESC, 1.0 * MAX(LEN(x.GiaTri)) / x.GioiHan DESC;
