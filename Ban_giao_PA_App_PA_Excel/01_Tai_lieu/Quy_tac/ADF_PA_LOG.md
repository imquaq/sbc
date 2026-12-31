# ADF.PA_LOG — log chi tiết theo RUN_ID

Mỗi dòng là một sự kiện trong một lần chạy: thành công, trùng dữ liệu, hoặc lỗi.
Tổng kết cả lần chạy xem [`ADF.PA_PIPELINE_RUN`](ADF_PA_PIPELINE_RUN.md); nối với nhau bằng `RUN_ID`.

Script tạo bảng: [`04_Ma_nguon/PA_App/table/adf/04_ADF_PA_Log.sql`](../../04_Ma_nguon/PA_App/table/adf/04_ADF_PA_Log.sql)

## 1. Phân loại

`LOG_SOURCE`: log thuộc phần nào.

| `LOG_SOURCE` | `SOURCE_NAME` | Ghi |
|---|---|---|
| `PIPELINE` | Tên pipeline, vd `PA MASTER PIPELINE` | Kết quả cả lần chạy, lỗi của pipeline |
| `JOB` | `JOB_NAME`, vd `SDE_PA_Outlet` | Kết quả từng job SDE, SIL |
| `MERGE` | Tên proc, vd `MERGE_PA_OUTLET` | Trùng khóa, lỗi bên trong proc merge |

`LOG_TYPE`: kết quả gì.

| `LOG_TYPE` | Ý nghĩa |
|---|---|
| `SUCCESS` | Chạy xong |
| `DUPLICATE` | STG có khóa trùng. Chỉ để theo dõi, merge vẫn chạy tiếp; không trùng thì không có dòng này |
| `ERROR` | Lỗi |

Một lỗi merge có 3 dòng `ERROR`, mỗi `LOG_SOURCE` 1 dòng. Xem dòng `MERGE` để biết bước lỗi và mã lỗi. Đếm job lỗi thì lọc `LOG_SOURCE = 'JOB'`.

## 2. Các cột

| Cột | Ý nghĩa |
|---|---|
| `LOG_ID` | Số tự tăng, không bảo đảm đúng thứ tự thời gian |
| `RUN_ID` | RunId của `PA MASTER PIPELINE`. Riêng bước `Kết thúc chạy tay` là RunId của `PA MANUAL PIPELINE`, vì yêu cầu chưa từng được master chạy |
| `LOG_SOURCE`, `SOURCE_NAME`, `LOG_TYPE` | Xem mục 1 |
| `JOB_ID` | Job liên quan. Nguồn `MERGE`: job SIL đang gọi proc, phân biệt được job thường (1NN) và job chốt tháng trước (3NN). NULL với nguồn `PIPELINE`, hoặc khi chạy proc merge bằng tay |
| `MESSAGE` | Nội dung chi tiết |
| `STEP_NAME` | Bước đang chạy, xem mục 4. Dòng `PIPELINE` thường để NULL |
| `ROW_CNT` | Job SDE: số dòng copy vào STG. Job SIL và `MERGE`: số dòng trong STG |
| `DUP_KEY_CNT` | Số khóa xuất hiện từ 2 lần trở lên |
| `DUP_ROW_CNT` | Số dòng dư = tổng số dòng của các khóa trùng − số khóa trùng |
| `ERROR_CODE` | Mã lỗi SQL của proc merge (vd 50002 = khóa NULL). Nguồn khác thì NULL |
| `LOGGED_AT` | Lúc ghi, **giờ UTC** |

Ví dụ: khóa A có 3 dòng, khóa B có 2 dòng → `DUP_KEY_CNT = 2`, `DUP_ROW_CNT = 3`.

Bảng không lưu khoảng ngày hay tháng đã chạy; cần thì tra `ADF.PA_RUN_REQUEST` theo `RUN_ID` và `JOB_ID`.

## 3. Xử lý khi trùng khóa

Khóa để đếm trùng là khóa merge của từng proc (ghi ở đầu mỗi file `04_Ma_nguon/PA_App/sp/dwh`).

| Proc | Xử lý |
|---|---|
| `ADF.MERGE_PA_SHARE_OF_TABLE` | Nạp đủ mọi dòng, DWH cũng có dòng trùng khóa |
| 12 proc còn lại | Mỗi khóa giữ 1 dòng, bỏ các dòng dư |

## 4. Ai ghi

| Proc | `LOG_SOURCE` | Ghi | `STEP_NAME` |
|---|---|---|---|
| `ADF.MERGE_PA_*` | `MERGE` | `DUPLICATE`, `ERROR` | `Kiểm tra STG`, `Đếm trùng khóa`, `Lọc trùng khóa`, `UPDATE DWH`, `Xóa mềm ở DWH`, `INSERT vào DWH`; riêng ShareOfTable có `Xóa dòng trùng khóa ở DWH` |
| `ADF.PA_SET_RUN_STATUS` | `JOB` | `SUCCESS`, `ERROR` | `Copy PA App -> STG`, `Copy Excel -> STG` (gồm lỗi lệch tiêu đề), `Merge STG -> DWH` |
| `ADF.PA_SKIP_RUN_REQUEST` | `JOB` | `SUCCESS`: bỏ qua job SDE Excel vì file không đổi | `Kiểm tra file Excel` |
| `ADF.PA_GET_RUN_JOBS` | `JOB` | `ERROR`: khoảng ngày sai, thiếu `SRC_QUERY`, thiếu `CYCLE`, sai `JOB_TYPE`, cấu hình Excel hoặc mapping cột thiếu / sai | `Kiểm tra yêu cầu` |
| `ADF.PA_PREPARE_RUN_REQUEST` | `JOB`, `PIPELINE` | `ERROR`: yêu cầu, lần chạy bị cancel hoặc dừng giữa chừng | `Dọn yêu cầu treo`, `Dọn lần chạy treo` |
| `ADF.PA_CLOSE_MANUAL_REQUEST` | `JOB` | `ERROR`: yêu cầu chạy tay chưa được chạy | `Kết thúc chạy tay` |
| `ADF.PA_SET_PIPELINE_RUN` | `PIPELINE` | `SUCCESS` cuối lần chạy, hoặc `ERROR` | NULL |

- Proc merge và `ADF.PA_SET_PIPELINE_RUN` ghi qua proc chung `ADF.PA_WRITE_LOG`.
- `DUPLICATE` ghi trước khi sửa DWH, nên merge lỗi sau đó vẫn còn dòng này.
- Yêu cầu EXPIRED không ghi log. Synapse không bật được thì không ghi được log, xem trên ADF Monitor.
- Bảng này phải có sẵn trước khi chạy pipeline; thiếu bảng thì các proc trên báo lỗi.

## 5. Truy vấn

Mọi sự kiện của 1 lần chạy:

```sql
SELECT LOGGED_AT, LOG_SOURCE, SOURCE_NAME, JOB_ID, LOG_TYPE, MESSAGE, STEP_NAME, ROW_CNT, DUP_KEY_CNT, DUP_ROW_CNT, ERROR_CODE
FROM   ADF.PA_LOG
WHERE  RUN_ID = N'<RUN_ID>'
ORDER BY LOGGED_AT, LOG_ID;
```

Lỗi 7 ngày gần nhất:

```sql
SELECT LOGGED_AT, RUN_ID, LOG_SOURCE, SOURCE_NAME, JOB_ID, MESSAGE, STEP_NAME, ERROR_CODE
FROM   ADF.PA_LOG
WHERE  LOG_TYPE = N'ERROR'
  AND  LOGGED_AT >= DATEADD(DAY, -7, SYSDATETIME())
ORDER BY LOGGED_AT DESC;
```

Trùng dữ liệu theo proc merge, 7 ngày gần nhất:

```sql
SELECT SOURCE_NAME, COUNT(*) AS SO_LAN, MAX(DUP_KEY_CNT) AS MAX_KHOA_TRUNG, MAX(DUP_ROW_CNT) AS MAX_DONG_DU,
       MAX(LOGGED_AT) AS LAN_GAN_NHAT
FROM   ADF.PA_LOG
WHERE  LOG_TYPE = N'DUPLICATE'
  AND  LOGGED_AT >= DATEADD(DAY, -7, SYSDATETIME())
GROUP BY SOURCE_NAME
ORDER BY MAX_DONG_DU DESC;
```

Bảng chạy ở mọi lần trigger nên trùng kéo dài sẽ tạo 1 dòng `DUPLICATE` mỗi lần chạy cho mỗi bảng; không cộng dồn `DUP_ROW_CNT` giữa các lần chạy.
