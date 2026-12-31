# Quy tắc bảng `ADF.PA_JOB`

Bảng cấu hình các job nạp dữ liệu PA. Mỗi dòng là một job; riêng job nguồn Excel xem mục 8. Pipeline đọc bảng này để biết chạy câu lệnh gì, ghi vào đâu và chạy lúc nào.

Script tạo bảng: [`04_Ma_nguon/PA_App/table/adf/01_ADF_PA_Job.sql`](../../04_Ma_nguon/PA_App/table/adf/01_ADF_PA_Job.sql)

## 1. Mỗi bảng nguồn có 2 job

| Loại | Chạy ở đâu | Activity ADF | Việc làm |
|---|---|---|---|
| **SDE** | PA App | Copy | Chạy `SRC_QUERY` trên PA App, ghi kết quả vào `TGT_TABLE` (`STG.PA_<NAME>_<X>S`) |
| **SIL** | Synapse | Script | Chạy `SRC_QUERY` (EXEC proc merge), đồng bộ `STG.PA_<NAME>_<X>S` → `DWH.PA_<NAME>_<X>` |

Trong mỗi lần chạy, các job SDE chạy xong mới đến các job SIL. **Job SIL chỉ chạy khi job SDE đi cặp (`JOB_ID` của SIL − 100) đã DONE trong cùng lần chạy**; SDE lỗi hoặc chưa chạy thì yêu cầu SIL chờ lần sau.

## 2. Đặt tên và đánh số

Mỗi bảng có số `NN` (01–13), tên `<Name>` và hậu tố loại bảng `<X>`, ví dụ `11`, `SalesVolume`, `F`.

| Hậu tố `<X>` | Loại | Bảng |
|---|---|---|
| `D` | Danh mục (dimension) | 01 CompetitorSKU, 02 SKU, 05 PAListCurrent, 07 Outlet |
| `F` | Dữ liệu phát sinh (fact) | 03 Survey, 04 PAListMonthly, 06 Coaching, 08 FieldCheck, 09 KPITarget, 10 CheckinCheckout, 11 SalesVolume, 12 ShareOfTable, 13 InventoryEndShift |

Bảng DWH và view dùng hậu tố `_<X>` (`DWH.PA_<NAME>_<X>`, `DWH.VW_PA_<NAME>_<X>`). Bảng STG thêm `S` ở cuối: `_DS`, `_FS` (vd `STG.PA_OUTLET_DS`, `STG.PA_SALES_VOLUME_FS`). Tên job và proc merge (`ADF.MERGE_PA_<NAME>`) không có hậu tố.

| Cột | Job SDE | Job SIL |
|---|---|---|
| `JOB_ID` | `NN` (vd 11) | `100 + NN` (vd 111) |
| `JOB_ID` job chốt tháng trước | `200 + NN` (vd 211) | `300 + NN` (vd 311) |
| `JOB_ID` job Excel | `13 + NN` (14–28), `NN` = số bảng Excel 1–15; bảng thêm mới (PA App hoặc Excel) lấy số từ 29 | `113 + NN` (114–128) |
| `JOB_NAME` | `SDE_PA_<Name>` | `SIL_PA_<Name>` |
| `STAGE_GROUP` | `SDE` | `SIL` |
| `JOB_TYPE` | `MASTERDATA`, `DAY` hoặc `MONTH` (xem mục 4) | Giống job SDE đi cặp |
| `SRC_TYPE` | `PA_APP` (hoặc `EXCEL`, mục 8) | `SYNAPSE` |
| `SRC_TABLE` | `PROC` + tên stored báo cáo gốc trên PA App (vd `PROC dbo.PR_RawdataSalesVolumn`). Chỉ để tra cứu: job chạy `SRC_QUERY`, không gọi stored này | `STG.PA_<NAME>_<X>S` (vd `STG.PA_SALES_VOLUME_FS`) |
| `TGT_TABLE` | `STG.PA_<NAME>_<X>S` | `DWH.PA_<NAME>_<X>` (vd `DWH.PA_OUTLET_D`) |

- `JOB_ID` không được trùng. Không dùng lại `JOB_ID` của job đã xóa.
- `JOB_ORDER` là thứ tự trả về trong cùng giai đoạn SDE hoặc SIL. Thường đặt bằng `NN`.
- `JOB_DESC` ghi tên báo cáo raw data trong spec.

## 3. `SRC_QUERY`: câu lệnh của job

Bắt buộc với mọi job, trừ job SDE Excel (`SRC_TYPE = 'EXCEL'`, để NULL). Job có `SRC_QUERY` trống sẽ bị đánh FAILED khi đến lượt chạy.

### Job SDE: viết một trong 2 dạng

**Dạng 1: câu truy vấn**

```sql
DECLARE @InputDate VARCHAR(30) = NULLIF('{FromDate}', '');
...
SELECT ... FROM ...
```

**Dạng 2: gọi stored procedure trên PA App**

```sql
EXEC rpt.PA_SalesVolume @FromDate = '{FromDate}', @ToDate = '{ToDate}';
```

Stored procedure trên PA App phải tuân theo:
- Tham số `@FromDate`, `@ToDate` kiểu `VARCHAR(10)`, đổi sang ngày bằng `TRY_CONVERT(DATE, NULLIF(@FromDate, ''), 23)`.
  **Không khai báo kiểu `DATE`**: chuỗi rỗng sẽ bị đổi thành 1900-01-01 mà không báo lỗi.
- Có `SET NOCOUNT ON`.
- Chỉ trả về **1 result set**, không có `PRINT` hay `SELECT` phụ. Tên cột phải trùng bảng STG.
- DBA PA App tạo proc và cấp `GRANT EXECUTE` cho tài khoản ADF.

Hai dạng dùng chung được: job này dùng câu truy vấn, job khác gọi stored.

### Job SIL

```sql
EXEC [ADF].[MERGE_PA_<NAME>] @PipelineRunId = '{RunId}';
```

### Token

| Token | Được thay bằng | Ghi chú |
|---|---|---|
| `{FromDate}` | `FROM_DATE` của yêu cầu, dạng `yyyy-MM-dd` | NULL thì thay bằng chuỗi rỗng |
| `{ToDate}` | `TO_DATE` của yêu cầu, dạng `yyyy-MM-dd` | NULL thì thay bằng chuỗi rỗng |
| `{Cycle}` | `CYCLE` của yêu cầu, dạng `yyyyMM` | Job `MONTH` |
| `{RunId}` | RunId của pipeline đang chạy | Dùng cho job SIL |

- Token phải đặt **trong dấu nháy đơn**: `'{FromDate}'`.
- Job `DAY` dùng `{FromDate}`, `{ToDate}`; job `MONTH` dùng `{Cycle}`, ví dụ `'{Cycle}'` → `'202611'`.
- Câu lệnh không có token (danh mục, job SIL) thì bỏ qua ngày.

`SRC_QUERY` của job SDE lấy từ file `.sql` trong thư mục `04_Ma_nguon/PA_App/query`, nạp bằng `02_Synapse/1_Cai_moi/04_ADF_PA_Job_Seed.sql` (job thường) và `02_Synapse/1_Cai_moi/05_ADF_PA_Job_PrevMonth_Seed.sql` (job chốt tháng trước). Sửa câu truy vấn thì sửa file query, sửa khối tương ứng trong script nạp job rồi chạy lại script; không sửa tay trực tiếp trong bảng, để file và bảng luôn khớp nhau.

## 4. Loại job và tham số: `JOB_TYPE`, `MONTHS_BACK`, `DAYS_BACK`, `DAYS_FORWARD`

`JOB_TYPE` quyết định yêu cầu chạy được điền cột nào. Cột để trống tính là 0.

```
ngày gốc = hôm nay lùi MONTHS_BACK tháng
```

| `JOB_TYPE` | Job | `FROM_DATE` | `TO_DATE` | `CYCLE` | Token trong `SRC_QUERY` (SDE) |
|---|---|---|---|---|---|
| `MASTERDATA` | 01, 02, 05, 07 | NULL | NULL | NULL | Không có, nạp toàn bộ |
| `DAY` | 03, 10, 11, 12, 13; chốt tháng 211, 212 | ngày gốc − `DAYS_BACK` | ngày gốc + `DAYS_FORWARD` | NULL | `{FromDate}`, `{ToDate}` |
| `MONTH` | 04, 06, 08, 09; chốt tháng 209 | NULL | NULL | tháng của ngày gốc, `yyyyMM` | `{Cycle}` |

Job SDE và SIL cùng cặp phải có `JOB_TYPE` giống nhau. `PA MANUAL PIPELINE` cũng điền các cột theo loại job, nhưng giá trị lấy từ `from`, `to` người chạy nhập, không tính từ `MONTHS_BACK`, `DAYS_*`.

| Cần lấy | JOB_TYPE | MONTHS_BACK | DAYS_BACK | DAYS_FORWARD |
|---|---|---|---|---|
| Hôm nay | `DAY` | | | |
| 7 ngày gần nhất, tính cả hôm nay | `DAY` | | 6 | |
| 3 ngày trước, không tính hôm nay | `DAY` | | 3 | -1 |
| Hôm nay và 7 ngày tới | `DAY` | | | 7 |
| Cùng ngày tháng trước | `DAY` | 1 | | |
| Từ 4 ngày trước đến cùng ngày, của tháng trước | `DAY` | 1 | 4 | |
| Trọn tháng trước, chạy ngày 5 (có thể dư 1–3 ngày) | `DAY` | 1 | 4 | 26 |
| Kỳ tháng hiện tại | `MONTH` | | | |
| Kỳ tháng trước | `MONTH` | 1 | | |

Lưu ý:
- Script nạp job đặt `DAYS_BACK = 1` (hôm qua + hôm nay) cho bảng 03, 10, 11, 12, 13. Muốn nạp lại nhiều ngày hơn thì tăng `DAYS_BACK` (vd 6 = 7 ngày gần nhất) hoặc dùng `PA MANUAL PIPELINE`.
- Lùi tháng giữ nguyên ngày trong tháng. Tháng đích không có ngày đó thì lấy ngày cuối tháng, ví dụ 31/03 lùi 1 tháng = 28/02 (hoặc 29/02 năm nhuận).
- Số ngày mỗi tháng khác nhau, nên job `DAY` **không cấu hình được để dừng đúng ngày cuối tháng trước với mọi tháng**; job chốt tháng trước chấp nhận dư 1–3 ngày (xem mục 5). Cần đúng từng ngày thì dùng `PA MANUAL PIPELINE` (xem [ADF_PA_RUN_REQUEST.md](ADF_PA_RUN_REQUEST.md)).
- Nếu `FROM_DATE > TO_DATE` (vd `DAYS_FORWARD` âm quá mức), yêu cầu bị đánh FAILED.

## 5. Lịch chạy: `RUN_DAYS_OF_MONTH`, `MAX_RUNS_PER_DAY`

ADF có **2 trigger** (`TR_PA_DAILY_00`, `TR_PA_DAILY_30`) chạy pipeline 8 lần / ngày: 4:30, 8:10, 11:10, 14:10, 16:10, 17:30, 19:10, 21:30 (giờ VN). Mỗi lần chạy, proc `ADF.PA_PREPARE_RUN_REQUEST` tạo yêu cầu cho job đến lịch, khi **đủ cả 4 điều kiện**:

1. Job đang bật (`IS_ACTIVE_FLG = 1`).
2. Hôm nay nằm trong `RUN_DAYS_OF_MONTH`. NULL = mọi ngày.
3. Job không còn yêu cầu PENDING hay RUNNING trong hôm nay, kể cả yêu cầu tay (trừ yêu cầu của `PA MANUAL PIPELINE`).
4. Số yêu cầu tự động hôm nay (không tính `CANCELLED`) nhỏ hơn `MAX_RUNS_PER_DAY`. NULL hoặc 0 = không giới hạn, chạy mỗi lần trigger.

Giá trị script nạp job đã đặt:

| Job | `RUN_DAYS_OF_MONTH` | `MAX_RUNS_PER_DAY` | Chạy |
|---|---|---|---|
| Job thường, mọi loại (01–13) | NULL | NULL | Mỗi lần trigger |
| Excel (14–28) | NULL | NULL | Mỗi lần trigger |
| Chốt tháng trước (209, 211, 212) | 5 | 1 | 1 lần vào ngày 5 hằng tháng |

`RUN_DAYS_OF_MONTH`: các ngày cách nhau dấu phẩy, `L` = ngày cuối tháng, vd `'1,15,L'`. Khoảng trắng được bỏ qua.

| Cần chạy | Cấu hình |
|---|---|
| 1 lần / ngày | `MAX_RUNS_PER_DAY = 1` |
| Mỗi lần trigger | `MAX_RUNS_PER_DAY` = NULL hoặc 0 |
| Ngày 1, 2 và cuối tháng, mỗi ngày 1 lần | `RUN_DAYS_OF_MONTH = '1,2,L'`, `MAX_RUNS_PER_DAY = 1` |
| Ngày 5 hằng tháng, kỳ tháng trước | `RUN_DAYS_OF_MONTH = '5'`, `MAX_RUNS_PER_DAY = 1`, `MONTHS_BACK = 1` |

Lưu ý:
- **Job SDE và job SIL của cùng bảng phải giống nhau `JOB_TYPE`, `RUN_DAYS_OF_MONTH` và `MAX_RUNS_PER_DAY`.** Nếu khác nhau, STG có thể được nạp mới mà không merge.
- `MAX_RUNS_PER_DAY` lớn hơn 1 thì các lần chạy nằm ở những lần trigger đầu tiên trong ngày, không rải đều. Giờ chạy đặt ở trigger, chung cho mọi job; không cấu hình được giờ riêng cho từng job.
- Job có `RUN_DAYS_OF_MONTH` mà để trống `MAX_RUNS_PER_DAY` sẽ chạy ở mọi lần trigger của ngày đó.
- Chạy bằng `PA MANUAL PIPELINE` hoặc yêu cầu tay không tính vào `MAX_RUNS_PER_DAY`.
- Yêu cầu FAILED vẫn tính là đã chạy trong ngày. Muốn chạy lại thì dùng `PA MANUAL PIPELINE` hoặc yêu cầu tay.
- Mỗi job chỉ có một cấu hình. Cùng một bảng mà cần 2 lịch khác nhau (vd kỳ tháng này hằng ngày, kỳ tháng trước vào ngày 5) thì tạo thêm một cặp job SDE và SIL với `JOB_ID` mới (SIL = SDE + 100), dùng cùng `SRC_QUERY` và bảng STG. Đang có: job chốt tháng trước 2NN/3NN, chạy ngày 5, `MONTHS_BACK = 1`: bảng 09 lấy kỳ tháng trước (`MONTH`); bảng 11, 12 có `DAYS_BACK = 4`, `DAYS_FORWARD = 26` → trọn tháng trước; tháng dưới 31 ngày thì dư 1–3 ngày đầu tháng này, không ảnh hưởng dữ liệu (`DAY`). Không đặt nhỏ hơn 26: tháng 31 ngày sẽ thiếu ngày cuối.
- Các job SDE cùng ghi một bảng STG không chạy song song: mỗi lần chạy, mỗi bảng STG chỉ nhận 1 yêu cầu SDE (cũ nhất), job còn lại chạy ở lần sau.

## 6. Bật / tắt job

```sql
UPDATE ADF.PA_JOB
SET    IS_ACTIVE_FLG = 0, UPDATED_AT = SYSDATETIME()
WHERE  JOB_ID IN (11, 111);   -- tắt cả SDE và SIL của cùng bảng
```

- Job tắt thì không được tạo yêu cầu mới.
- Yêu cầu PENDING của hôm nay chuyển sang inactive ở lần chạy kế tiếp. Bật lại thì chúng active lại.
- Yêu cầu đang RUNNING vẫn chạy cho đến khi xong.

## 7. Khi sửa cấu hình

- Luôn cập nhật `UPDATED_AT = SYSDATETIME()`.
- Sửa cả job SDE và job SIL của cùng bảng nếu thay đổi liên quan đến lịch hoặc bật/tắt.
- Cấu hình mới chỉ áp dụng cho các yêu cầu tạo sau đó. Yêu cầu đã tạo giữ nguyên `FROM_DATE` / `TO_DATE` / `CYCLE`.
- Sau khi sửa, kiểm tra yêu cầu được tạo ở lần chạy kế tiếp:

```sql
SELECT TOP 20 * FROM ADF.PA_RUN_REQUEST WHERE JOB_ID IN (11, 111) ORDER BY REQUESTED_AT DESC;
```

## 8. Job nguồn Excel

File Excel trên Blob đi chung luồng với PA App: `PA MASTER PIPELINE` → `PA SDE MASTER` → `PA SDE EXCEL JOB` (Blob → STG) → `PA SIL JOB` (merge vào `DWH.PA_EXC_*`). Nạp sẵn 15 cặp job 14–28 / 114–128 bằng `02_Synapse/1_Cai_moi/09_ADF_PA_Job_Excel_Seed.sql`: `MASTERDATA`, `MAX_RUNS_PER_DAY` = NULL (xét mỗi lần trigger, chỉ nạp khi file gốc có thay đổi).

### Khai file: `ADF.PA_JOB` (chỉ job SDE)

Nạp sẵn: job 14–23, 27 lấy file ở `pa-excel/01. MASTER DATA`; job 24, 25, 26, 28 ở `pa-excel/02. RAW DATA`.

Job 28 (`Chỉ tiêu SOT Tháng 9.xlsx`) chỉ dành cho tháng 9: file không có cột năm, tháng nên bảng cũng không có. Mapping khai đúng tiêu đề `CHỈ TIÊU THÁNG 9`: đưa file tháng khác vào thì job báo lệch tiêu đề, không nạp đè.

| Cột | Ý nghĩa | Ví dụ |
|---|---|---|
| `SRC_TYPE` | `EXCEL` | |
| `SRC_PATH` | Container, hoặc container/thư mục. Storage account nằm trong linked service `SBC_Blob_Storage` | `pa-excel/01. MASTER DATA`, `pa-excel/02. RAW DATA` |
| `SRC_FILE` | Tên file, đúng cả dấu và đuôi | `Product Mapping.xlsx` |
| `SRC_SHEET` | Tên sheet | `Product` |
| `SRC_START_CELL` | Ô đầu tiên của dòng tiêu đề, 1 ô | `A2` |

```sql
UPDATE ADF.PA_JOB
SET    SRC_FILE = N'Tracking Call 2027.xlsx', UPDATED_AT = SYSDATETIME()
WHERE  JOB_ID IN (25, 26);
```

### Chỉ nạp khi file có thay đổi

Mỗi lần chạy, `PA SDE MASTER` lấy giờ sửa cuối (`Last modified` trên Blob) của từng file gốc, **trước** khi copy vào `BACKUP`, rồi so với lần nạp thành công gần nhất của job (`LOADED_FILE_KEY`):

| Trường hợp | Kết quả |
|---|---|
| Giờ sửa, đường dẫn và tên file giống lần trước | Bỏ qua: yêu cầu SDE và SIL → `SKIPPED`, STG và DWH giữ nguyên |
| File được upload đè, hoặc xóa rồi upload lại (kể cả nội dung y hệt) | Nạp |
| Job đổi `SRC_PATH`, `SRC_FILE` | Nạp |
| Job SDE, job SIL hoặc mapping cột có `UPDATED_AT` từ `LOADED_AT` trở đi | Nạp |
| Lần trước SDE hoặc SIL lỗi | Nạp lại ở mỗi lần trigger cho đến khi xong |
| Job chưa nạp thành công lần nào, hoặc không lấy được giờ sửa | Nạp |
| `PA MANUAL PIPELINE`, `PA CREATE REQUEST`, yêu cầu tay | Luôn nạp |

| Cột của `ADF.PA_JOB` (chỉ job SDE Excel, hệ thống tự ghi) | Ý nghĩa |
|---|---|
| `LOADED_FILE_KEY` | `SRC_PATH/SRC_FILE\|giờ sửa file (UTC)` của lần nạp gần nhất đã merge xong vào DWH |
| `LOADED_AT` | Lúc bắt đầu lần nạp đó, giờ UTC |

- So sánh khác hay giống, không so mới hơn: đưa lại file cũ cũng tính là thay đổi.
- File nhiều sheet: file đổi thì mọi job của file đó đều nạp. Mỗi job nhớ riêng, job nào lỗi thì chỉ job đó nạp lại.
- Copy vào `BACKUP` vẫn làm ở mỗi lần chạy, kể cả khi file không đổi: ngày nào cũng có đủ bản sao.
- **Sửa cấu hình phải cập nhật `UPDATED_AT`**, nếu không thì file chưa đổi vẫn bị bỏ qua (trừ đổi `SRC_PATH`, `SRC_FILE`).
- **Tự sửa hoặc xóa dữ liệu trong `DWH.PA_EXC_*`, hoặc sửa proc merge:** hệ thống không biết nên không tự nạp lại. Chạy `PA MANUAL PIPELINE` với `job_id` đó, hoặc buộc nạp lại ở lần trigger sau:

```sql
UPDATE ADF.PA_JOB SET LOADED_FILE_KEY = NULL WHERE JOB_ID IN (25, 26);
```

- Tạo lại bảng bằng `02_Synapse/1_Cai_moi/06_PA_Excel_Create_Tables.sql` thì phải chạy tiếp `02_Synapse/1_Cai_moi/09_ADF_PA_Job_Excel_Seed.sql` (nạp lại job nên xóa luôn `LOADED_FILE_KEY`).

### Thư mục sao lưu `BACKUP/yyyyMMdd`

Mỗi lần chạy có job Excel, `PA SDE MASTER` copy file ở mỗi `SRC_PATH` vào `<container>/BACKUP/yyyyMMdd/<thư mục nguồn>` (ngày kéo, giờ VN; xóa file cũ ở đó trước nếu đã có), rồi **chỉ đọc bản trong thư mục đó**. Ví dụ ngày 28/12/2026: `pa-excel/01. MASTER DATA/Product Mapping.xlsx` → `pa-excel/BACKUP/20261228/01. MASTER DATA/Product Mapping.xlsx`.

- `SRC_PATH` khai nơi người dùng để file gốc. Khai vào trong `BACKUP` thì `ADF.PA_GET_RUN_JOBS` đánh FAILED.
- Khai thẳng container (`pa-excel`) vẫn được: file lẻ ở gốc vào thẳng `BACKUP/yyyyMMdd`.
- Chỉ copy `SRC_PATH` của các job Excel trong lần chạy; thư mục không có job nào dùng thì không copy.
- Là copy, không phải di chuyển: file gốc giữ nguyên. Copy mọi file nằm ngay trong `SRC_PATH`, kể cả khi chạy tay 1 job; không copy thư mục con (vì vậy `BACKUP` không bao giờ bị copy lại). File trong thư mục con thì khai `SRC_PATH` tới đúng thư mục con đó.
- Một ngày chỉ có 1 thư mục dù chạy nhiều lần. Sau mỗi lần chạy, bản sao của mỗi `SRC_PATH` vừa kéo giống hệt file gốc lúc đó: file đã đổi tên hoặc bị xóa ở `SRC_PATH` không còn bản cũ.
- Thiếu file hoặc sai tên: chỉ các job của file đó FAILED ở bước đọc file. Xóa hoặc copy thư mục bị lỗi: mọi job Excel của `SRC_PATH` đó FAILED, không đọc bản cũ; job PA App vẫn chạy.
- **Dọn thư mục cũ:** sau khi copy, pipeline `PA SDE EXCEL CLEANUP` giữ **30 thư mục ngày mới nhất** trong `BACKUP` của mỗi container (tính chung mọi thư mục nguồn), xóa hẳn các thư mục cũ hơn.
  - Đếm theo số thư mục, không theo số ngày: ngày không kéo Excel thì không có thư mục nên không tính.
  - Chỉ xóa thư mục có tên đúng 8 chữ số và là ngày hợp lệ. File gốc và thư mục nằm ngoài `BACKUP` không bị đụng tới. Không tự đặt thư mục khác tên dạng `yyyyMMdd` trong `BACKUP`.
  - Dọn lỗi thì chỉ pipeline dọn báo Failed trên ADF Monitor (không ghi `ADF.PA_LOG`), không ảnh hưởng job; lần chạy Excel sau dọn lại.
  - Đổi số thư mục giữ lại: sửa `keep_folders` ở activity `Exec_Cleanup` trong `PA SDE MASTER`.

### Merge vào DWH: luôn theo file

Mỗi lần nạp, job SIL (114–128) gọi proc với `@DeleteMissing = 1`: thêm dòng mới, sửa dòng đổi, xóa mềm (`IsDeleted = 1`) dòng không còn trong file. Dòng có lại trong file thì tự khôi phục. View `DWH.VW_PA_EXC_*` chỉ lấy `IsDeleted = 0`.

Áp dụng toàn bảng cho cả 15 bảng: tháng hoặc ngày không còn trong file cũng bị xóa mềm.

- STG 0 dòng: không merge, DWH giữ nguyên.
- **File phải luôn chứa đủ mọi dữ liệu cần xem trên báo cáo, gồm cả các tháng cũ.** Đưa lên file chỉ có tháng mới thì các tháng cũ bị xóa mềm; đưa lại file đủ thì tự khôi phục ở lần kéo sau.

### Khai mapping cột: `ADF.PA_JOB_COLUMN`

Mỗi dòng ghép 1 cột nguồn với 1 cột STG. Script tạo bảng: [`04_Ma_nguon/PA_App/table/adf/05_ADF_PA_Job_Column.sql`](../../04_Ma_nguon/PA_App/table/adf/05_ADF_PA_Job_Column.sql)

| Cột | Job Excel (bắt buộc khai) | Job stored / script (không bắt buộc) |
|---|---|---|
| `JOB_ID` | Job SDE, vd 14 | Job SDE, vd 7 |
| `EXCEL_COL` | Chữ cái cột trong sheet: `A`, `B`, ... `ZZ` | NULL |
| `SRC_COLUMN` | Tiêu đề cột trong file | Tên cột câu lệnh trả về |
| `STG_COLUMN` | Tên cột bảng STG | Tên cột bảng STG |

- **Excel:** so tiêu đề bỏ qua khoảng trắng và xuống dòng. Thêm `*` ở cuối = chỉ cần bắt đầu bằng phần đó, vd `Tiêu chí 1*`. Cột không cần lấy thì không khai.
- **Stored / script:** không khai thì ghép theo tên cột như cũ. Đã khai thì phải khai **đủ mọi cột cần lấy**, cột không khai sẽ không được nạp. Job chốt tháng trước (2NN) là job riêng, phải khai riêng.
- Lấy thêm cột mới hoàn toàn: phải thêm cột vào bảng STG, DWH, proc merge và view trước.

```sql
-- Email chuyển từ cột C sang cột F
UPDATE ADF.PA_JOB_COLUMN SET EXCEL_COL = N'F', UPDATED_AT = SYSDATETIME()
WHERE  JOB_ID = 14 AND STG_COLUMN = N'Email';
```

### Khi lỗi

- Khai thiếu hoặc sai: `ADF.PA_GET_RUN_JOBS` đánh FAILED, nêu cột nào thiếu / sai.
- File lệch cột: `ADF.PA_CHECK_EXCEL_HEADER` đánh FAILED job SDE, nêu từng cột, vd `Cột C: cần "Email", đang là "Số điện thoại"`. Job SIL không chạy, DWH giữ nguyên.
- File chỉ có dòng tiêu đề, hoặc dưới tiêu đề toàn dòng trống: không phải lỗi. Job SDE và SIL đều DONE, không merge, DWH giữ nguyên (`STG rỗng - bỏ qua merge`). Có từ 1 dòng dữ liệu trở lên mới merge.
- Sheet trống hoàn toàn, không có cả tiêu đề: job SDE FAILED.
- Chỉ kiểm tra tiêu đề và kiểu dữ liệu: tiêu đề đúng mà dữ liệu dán nhầm giữa 2 cột chữ (vd ID và Code) thì **không** phát hiện được.
- Sửa xong, lần trigger sau tự chạy lại. Cần ngay thì chạy `PA MANUAL PIPELINE` với `job_id` = 14 (để trống `from`, `to`). Chưa sửa thì job lỗi lại ở mỗi lần trigger.
