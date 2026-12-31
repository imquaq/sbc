# PA ETL — hướng dẫn sử dụng

Nạp dữ liệu PA App vào Azure Synapse bằng Azure Data Factory (ADF), để Power BI đọc.

```
PA App ──(ADF Copy, job SDE)──> STG.PA_* ──(proc merge, job SIL)──> DWH.PA_* ──> DWH.VW_PA_* ──> Power BI
```

- **SDE**: chép dữ liệu từ PA App vào bảng tạm `STG.PA_<NAME>_<DS|FS>` (xóa sạch rồi chép lại mỗi lần).
- **SIL**: proc `ADF.MERGE_PA_<NAME>` đồng bộ STG vào `DWH.PA_<NAME>_<D|F>`: thêm dòng mới, sửa dòng đổi, xóa mềm dòng không còn (`IsDeleted = 1`).
- **Power BI** đọc view `DWH.VW_PA_<NAME>_<D|F>` (chỉ dòng chưa xóa), cùng hậu tố với bảng DWH. Coaching, FieldCheck đọc 2 view `_HEADER_F` (1 dòng / lượt) và `_ANSWER_F` (câu hỏi + câu trả lời), nối 1 - n bằng `CheckKey`. Survey là 1 view `DWH.VW_PA_SURVEY_F`, 1 dòng / câu trả lời như bảng DWH.
- Bảng `_D` = danh mục (01, 02, 05, 07), `_F` = dữ liệu phát sinh (còn lại). Bảng STG thêm `S` ở cuối: `_DS`, `_FS` (vd `STG.PA_OUTLET_DS` → `DWH.PA_OUTLET_D`). Tên bảng, view, proc viết hoa, các từ tách bằng dấu `_` (vd `DWH.PA_SHARE_OF_TABLE_F`, `ADF.MERGE_PA_SHARE_OF_TABLE`).

Ngoài PA App, 15 sheet Excel trên Blob cũng nạp qua cùng pipeline này (job 14–28, vào `DWH.PA_EXC_*`), file gốc ở `pa-excel/01. MASTER DATA` và `pa-excel/02. RAW DATA`, bản sao theo ngày ở `pa-excel/BACKUP`: xem [rules/ADF_PA_JOB.md](rules/ADF_PA_JOB.md) mục 8.

Pipeline dùng 5 bảng điều khiển và theo dõi trên Synapse:

| Bảng | Dùng để |
|---|---|
| `ADF.PA_JOB` | Cấu hình job: loại job (danh mục / ngày / tháng), câu lệnh, bảng đích, lịch, khoảng ngày, bật/tắt |
| `ADF.PA_JOB_COLUMN` | Mapping cột: bắt buộc với job Excel, tùy chọn với job stored / script |
| `ADF.PA_RUN_REQUEST` | Yêu cầu chạy job: tự tạo theo lịch hoặc tạo tay; trạng thái và kết quả từng lần chạy job |
| `ADF.PA_PIPELINE_RUN` | Mỗi lần chạy pipeline 1 dòng theo `RUN_ID`: thời gian, số job, kết quả |
| `ADF.PA_LOG` | Log chi tiết theo `RUN_ID`, phân loại theo pipeline / job / merge: thành công, trùng dữ liệu, lỗi |

Quy tắc chi tiết: [rules/ADF_PA_JOB.md](rules/ADF_PA_JOB.md), [rules/ADF_PA_RUN_REQUEST.md](rules/ADF_PA_RUN_REQUEST.md), [rules/ADF_PA_PIPELINE_RUN.md](rules/ADF_PA_PIPELINE_RUN.md), [rules/ADF_PA_LOG.md](rules/ADF_PA_LOG.md).

---

## 1. Thư mục

| Thư mục | Nội dung |
|---|---|
| `script` | File cài đặt: `00a_Create_Tables.sql`, `00b_Create_Procs.sql`, `00c_Create_Views.sql`, `01_ADF_PA_Job_Seed.sql`, `02_ADF_PA_Job_PrevMonth_Seed.sql`, `03_ADF_PA_Job_Excel_Seed.sql`. `script/manual`: script vận hành, không thuộc bản cài. |
| `table`, `sp`, `view` | Bản gốc từng bảng / proc / view (có chú thích). `script/00a`, `00b`, `00c` gom từ đây |
| `view` | 13 file view cho Power BI, 1 file / bảng; Coaching, FieldCheck tách 2 view Header + Answer |
| `query` | Câu truy vấn nguồn trên PA App của từng bảng |
| `pipeline` | JSON pipeline và trigger ADF, xem [pipeline/README.md](pipeline/README.md) |
| `rules` | Quy tắc cấu hình và vận hành |

---

## 2. Cài đặt

Các script cài từ đầu; đã có đối tượng PA thì xóa và tạo lại.

> **`00a_Create_Tables.sql` xóa rồi tạo lại bảng: chạy lại là mất dữ liệu.** Bản ở `script` xóa mọi bảng PA App và `ADF.PA_*` (dữ liệu DWH, cấu hình job, lịch sử yêu cầu chạy, log). Bản ở `PA Excel/script` chỉ xóa các bảng `PA_EXC_*`.
>
> `00b` (proc), `00c` (view) chạy lại bao nhiêu lần cũng được, không ảnh hưởng dữ liệu.

### 2.1. Synapse

Có 2 cách, tùy phạm vi cần làm lại. Trước khi chạy: tắt 2 trigger `TR_PA_DAILY_00`, `TR_PA_DAILY_30`, chờ mọi pipeline PA chạy xong; chạy xong bật lại.

**Cách 1 – Chỉ phần Excel** (giữ nguyên dữ liệu, job và log PA App). Cần đã có các bảng, proc `ADF.*` bản hiện tại:

| # | File | Tạo |
|---|---|---|
| 1 | `PA Excel/script/00a_Create_Tables.sql` (**xóa và tạo lại** 15 cặp bảng `PA_EXC_*`) | Bảng STG, DWH |
| 2 | `PA Excel/script/00b_Create_Procs.sql` | 15 proc merge |
| 3 | `PA Excel/script/00c_Create_Views.sql` | 15 view |
| 4 | `script/03_ADF_PA_Job_Excel_Seed.sql` (**xóa và nạp lại** mọi job Excel) | 30 job Excel, 218 dòng mapping |

Sau đó chạy `PA MANUAL PIPELINE` với các job 14–28: dữ liệu nạp lại đủ từ file.

**Cách 2 – Toàn bộ PA App + Excel** (**mất toàn bộ dữ liệu** `DWH.PA_*`, cấu hình job, lịch sử chạy, log). Dữ liệu PA App các kỳ cũ phải kéo lại bằng `PA MANUAL PIPELINE`. Chạy lần lượt trên database Synapse (linked service `sbcdwddev`):

| # | File | Tạo |
|---|---|---|
| 1 | `script/00a_Create_Tables.sql` (**xóa và tạo lại**) | Schema `STG`, `DWH`, `ADF`; 13 cặp bảng STG/DWH; `ADF.PA_JOB`, `ADF.PA_RUN_REQUEST`, `ADF.PA_PIPELINE_RUN`, `ADF.PA_LOG`, `ADF.PA_JOB_COLUMN` |
| 2 | `script/00b_Create_Procs.sql` | 13 proc merge `ADF.MERGE_PA_*`; 9 proc điều khiển và ghi log `ADF.PA_*` |
| 3 | `script/00c_Create_Views.sql` (gom 13 file `view/NN_VW_PA_<Name>.sql`, đã bỏ chú thích) | 11 view `DWH.VW_PA_<NAME>_D|_F`; 4 view câu hỏi - câu trả lời cho Coaching, FieldCheck: `DWH.VW_PA_<NAME>_HEADER_F` (1 dòng / lượt) + `DWH.VW_PA_<NAME>_ANSWER_F` (câu hỏi + câu trả lời) |
| 4 | `script/01_ADF_PA_Job_Seed.sql` | 26 job thường (13 SDE + 13 SIL) |
| 5 | `script/02_ADF_PA_Job_PrevMonth_Seed.sql` | 6 job chốt tháng trước cho bảng 09, 11, 12 |
| 6 | `PA Excel/script/00a_Create_Tables.sql` → `00b_Create_Procs.sql` → `00c_Create_Views.sql` | 15 cặp bảng, 15 proc merge, 15 view Excel |
| 7 | `script/03_ADF_PA_Job_Excel_Seed.sql` (sau khi tạo pipeline ở mục 2.3) | 30 job Excel (15 SDE + 15 SIL), 218 dòng mapping cột |

Kiểm tra:

```sql
SELECT STAGE_GROUP, COUNT(*) AS SO_JOB FROM ADF.PA_JOB GROUP BY STAGE_GROUP;   -- SDE 30, SIL 30 (chưa chạy script 7: 16, 16)
```

Chạy lại script 4, 5 chỉ cập nhật tên, loại job, câu lệnh, bảng; **không ghi đè** lịch, khoảng ngày, bật/tắt. Chạy lại script 7 thì **xóa và nạp lại** mọi job `*_PA_EXC_*`: lịch, bật/tắt, đường dẫn file, mapping cột sửa tay trở về giá trị nạp sẵn.

### 2.2. PA App

Tài khoản ADF trên PA App cần quyền đọc (`SELECT`) các bảng, view trong `query`, **và** quyền chạy các proc, hàm mà câu truy vấn gọi tới (chỉ có quyền đọc bảng thì 11/13 bảng sẽ lỗi). Nhờ DBA PA App cấp:

| Đối tượng | Quyền | Bảng dùng |
|---|---|---|
| `dbo.PR_PAmanage` (proc) | `EXECUTE` | 05, 11, 12, 13 |
| `dbo.PR_PAmanage_His` (proc) | `EXECUTE` | 03, 04, 06, 08, 09, 10 |
| `dbo.fr_OM_GetCnvFactFromUnit` (hàm trả 1 giá trị) | `EXECUTE` | 11, 13 |
| `dbo.fr_GetLang` (hàm trả 1 giá trị) | `EXECUTE` | 07 |
| `dbo.fr_SplitStringMAX` (hàm trả bảng) | `SELECT` | 04–08, 10 |

Sau này job SDE nào đổi sang gọi stored procedure riêng thì cấp thêm `GRANT EXECUTE` cho proc đó (xem [rules/ADF_PA_JOB.md](rules/ADF_PA_JOB.md) mục 3).

Thư mục `querytest` (câu truy vấn thử) chỉ để tham khảo, **không chạy khi cài đặt**.

Proc báo cáo gốc của PA App để ở `Documents/PA/sp` (ngoài `sabeco`) cũng chỉ để đối chiếu. Đó là lệnh `ALTER PROC`: chạy lên PA App là ghi đè proc đang dùng.

### 2.3. ADF

Cần có sẵn (dùng chung với CR): dataset `PA`, dataset `Sql_Server_Dev`, linked service `sbcdwddev`. Managed identity của ADF cần quyền đọc trạng thái, resume và pause `dwhdev`; và để refresh Power BI: được phép gọi API Power BI (tenant setting cho service principal), quyền **Member** ở workspace chứa dataset.

1. Tạo pipeline theo thứ tự con trước, cha sau: `PA SYS RESUME SYNAPSE`, `PA SYS PAUSE SYNAPSE` → `PA SYS REFRESH PBI DATASET` → `PA SYS REFRESH PBI` → `PA SDE JOB` → `PA SDE EXCEL JOB`, `PA SDE EXCEL CLEANUP` (cần dataset `PA_EXC_EXCEL`, `PA_EXC_FOLDER`) → `PA SIL JOB` → `PA SDE MASTER` → `PA SIL MASTER` → `PA MASTER PIPELINE` → `PA MANUAL PIPELINE`, `PA CREATE REQUEST`, `PA REFRESH PBI ONLY` (file trong `pipeline`).
2. Chạy thử `PA MASTER PIPELINE` bằng **Trigger now**, rồi kiểm tra (mục 4).
3. Tạo 2 trigger `TR_PA_DAILY_00`, `TR_PA_DAILY_30` (tham số `requested_by` điền 1 dấu cách), **Start** rồi **Publish**.
4. Trên Power BI Service, tắt lịch refresh của các dataset mà `PA SYS REFRESH PBI` refresh.

Lần chạy thử đầu tiên cần xác nhận:
- `PA SYS RESUME SYNAPSE` bật đúng pool mà `sbcdwddev` trỏ tới: thử khi Synapse đang tạm dừng (chờ đến `Online` mới xong) và khi đang bật sẵn (xong ngay).
- `PA SYS PAUSE SYNAPSE` tắt được Synapse (truy vấn đang chạy của người khác sẽ bị hủy).
- `PA REFRESH PBI ONLY` refresh được mọi dataset: Refresh history trên Power BI Service có lần refresh mới, trạng thái Completed.
- `PA MANUAL PIPELINE` (chạy thử 1 bảng nhỏ): Lookup `Create_Manual_Request` chỉ tạo 1 cặp yêu cầu SDE + SIL cho mỗi job (mỗi tháng 1 cặp); khi `PA MASTER PIPELINE` đang bận thì lần gọi xếp hàng chờ, không lỗi.
- Lookup `Get_Run_Jobs` gọi proc đúng 1 lần: số dòng Lookup trả về (ADF Monitor) bằng số yêu cầu có `RUN_ID` của lần chạy đó.

---

### 2.4. Nâng cấp hệ thống đã cài và đã có dữ liệu

Không chạy lại `script/00a` (xóa hết dữ liệu). Làm theo [script/update/README.md](script/update/README.md).

---

## 3. Pipeline chạy thế nào

Trigger gọi `PA MASTER PIPELINE` **8 lần mỗi ngày**, trước giờ cần có số trên báo cáo 50 phút đến 1 giờ (giờ Việt Nam):

| Báo cáo cần có số lúc | 5:30 | 9:00 | 12:00 | 15:00 | 17:00 | 18:30 | 20:00 | 22:30 |
|---|---|---|---|---|---|---|---|---|
| **Pipeline chạy** | 4:30 | 8:10 | 11:10 | 14:10 | 16:10 | 17:30 | 19:10 | 21:30 |

`TR_PA_DAILY_00` chạy các giờ phút 10 (lùi 10 phút để tránh giờ tạm dừng Synapse), `TR_PA_DAILY_30` chạy các giờ phút 30. Dữ liệu phát sinh sau 21:30 được nạp ở lần 4:30 hôm sau. Mỗi lần chạy:

1. Bật Synapse nếu đang tạm dừng.
2. Proc `ADF.PA_PREPARE_RUN_REQUEST`: mở log; yêu cầu PENDING của ngày trước → EXPIRED; yêu cầu RUNNING còn lại của lần chạy bị cancel → CANCELLED; tạo yêu cầu cho job đến lịch.
3. **SDE**: lấy yêu cầu SDE hôm nay (mỗi bảng STG 1 yêu cầu), chép PA App → STG, tối đa 4 job song song.
   Job Excel theo lịch chỉ nạp khi file gốc đã thay đổi từ lần nạp thành công trước; không đổi thì chuyển `SKIPPED`, không đọc file, không merge.
4. **SIL**: với mỗi job SDE vừa DONE trong lần chạy này, merge STG → DWH bằng job SIL đi cặp (STG rỗng thì bỏ qua).
5. Refresh các dataset Power BI và chờ xong (tối đa 20 phút), kể cả khi có job lỗi.
6. Đóng log, báo lỗi nếu có bước lỗi. Kết quả từng job, trùng khóa và lỗi nằm ở `ADF.PA_LOG`.
7. Tạm dừng Synapse ngay, kể cả khi có job lỗi hoặc có người khác đang truy vấn (truy vấn đó bị hủy); chỉ để nguyên khi có lần chạy PA khác đang nạp.

Chỉ 1 lần chạy tại một thời điểm; lần chạy kéo dài sang giờ kế tiếp thì lần sau xếp hàng chờ. Lần chạy lâu hơn 50 phút (lần phút 10) hoặc 1 giờ (lần phút 30) thì báo cáo có số mới trễ hơn giờ trên.

**Lịch mặc định sau khi cài:**

| Bảng | Chạy | Khoảng ngày |
|---|---|---|
| 03, 10, 11, 12, 13 (giao dịch theo ngày) | Mỗi lần trigger (8 lần / ngày) | Hôm qua + hôm nay |
| 01, 02, 05, 07 (danh mục) | Mỗi lần trigger (8 lần / ngày) | Nạp toàn bộ |
| 04, 06, 08, 09 (theo tháng) | Mỗi lần trigger (8 lần / ngày) | Kỳ tháng hiện tại |
| Excel (14–28) | Mỗi lần trigger (8 lần / ngày), **chỉ nạp khi file có thay đổi** | Nạp nguyên file; DWH theo đúng file: thêm, sửa, xóa mềm mọi dòng không còn trong file, kể cả tháng cũ |
| 09 chốt tháng trước (`_PrevMonth`) | Ngày 5 hằng tháng, 1 lần | Kỳ tháng trước |
| 11, 12 chốt tháng trước (`_PrevMonth`) | Ngày 5 hằng tháng, 1 lần | Trọn tháng trước, từ ngày 1 (tháng dưới 31 ngày thì dư 1–3 ngày đầu tháng này) |

Ngày chạy tính theo **giờ Việt Nam**. Các cột thời điểm (`STARTED_AT`, `FINISHED_AT`, `REQUESTED_AT`, `UPDATED_AT`, `LOGGED_AT`) là **giờ UTC**, cộng 7 để ra giờ Việt Nam.

---

## 4. Theo dõi

**Các lần chạy gần nhất:**

```sql
SELECT TOP 50 RUN_ID, TRIGGER_TYPE, STATUS, STARTED_AT, FINISHED_AT,
       REQ_CREATED_CNT, SDE_DONE_CNT, SDE_PICKED_CNT, SIL_DONE_CNT, SIL_PICKED_CNT, MESSAGE
FROM   ADF.PA_PIPELINE_RUN
ORDER BY STARTED_AT DESC;
```

**Yêu cầu hôm nay:**

```sql
DECLARE @Today DATE;
SET @Today = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);

SELECT REQUEST_ID, JOB_ID, JOB_NAME, STAGE_GROUP, JOB_TYPE, REQUEST_TYPE, FROM_DATE, TO_DATE, CYCLE, STATUS,
       STARTED_AT, FINISHED_AT, MESSAGE
FROM   ADF.PA_RUN_REQUEST
WHERE  RUN_DATE = @Today
ORDER BY REQUESTED_AT DESC, JOB_ID;
```

**Trạng thái yêu cầu:**

| STATUS | Ý nghĩa |
|---|---|
| `PENDING` | Đang chờ chạy |
| `RUNNING` | Đang chạy |
| `DONE` | Xong. `MESSAGE`: `Copy xong: N dòng...` (SDE), `Merge xong...` hoặc `STG rỗng - bỏ qua merge` (SIL) |
| `FAILED` | Lỗi, xem `MESSAGE` |
| `SKIPPED` | Job Excel: file không đổi từ lần nạp thành công trước nên bỏ qua (cả SDE và SIL). Không phải lỗi |
| `CANCELLED` | Lần chạy bị cancel hoặc dừng giữa chừng. Lần chạy sau tự đánh dấu và tạo yêu cầu mới |
| `EXPIRED` | Hết ngày mà chưa được chạy |

**Lỗi và trùng dữ liệu gần đây:**

```sql
SELECT TOP 100 LOGGED_AT, LOG_SOURCE, SOURCE_NAME, JOB_ID, LOG_TYPE, MESSAGE, STEP_NAME, ROW_CNT, DUP_KEY_CNT, DUP_ROW_CNT, ERROR_CODE, RUN_ID
FROM   ADF.PA_LOG
WHERE  LOG_TYPE IN (N'ERROR', N'DUPLICATE')
ORDER BY LOGGED_AT DESC;
```

`DUPLICATE` chỉ để theo dõi, job vẫn chạy tiếp. Cách đọc: [rules/ADF_PA_LOG.md](rules/ADF_PA_LOG.md).

Khi có lỗi: tìm lần chạy `FAILED` trong `ADF.PA_PIPELINE_RUN` → lọc `ADF.PA_LOG` theo `RUN_ID` đó để biết job nào lỗi, ở bước nào → cần thêm thì tra cùng `RUN_ID` trên ADF Monitor.

Truy vấn khác: [rules/ADF_PA_RUN_REQUEST.md](rules/ADF_PA_RUN_REQUEST.md) mục 8, [rules/ADF_PA_PIPELINE_RUN.md](rules/ADF_PA_PIPELINE_RUN.md).

---

## 5. Thao tác thường gặp

### 5.1. Nạp lại một khoảng ngày / chạy ngoài lịch

**Cách 1 (nên dùng): `PA MANUAL PIPELINE`.** Trên ADF mở pipeline → **Add trigger** → **Trigger now** → nhập tham số:

| Tham số | Nhập |
|---|---|
| `job_id` | `JOB_ID` của job SDE = số bảng, vd `11`. Nhiều job cách nhau dấu phẩy, vd `10,11,12`. Job SIL đi cặp tự chạy theo |
| `from` | `yyyyMM` (từ ngày đầu tháng) hoặc `yyyy-MM-dd`. Dùng chung cho mọi job |
| `to` | `yyyyMM` (đến ngày cuối tháng) hoặc `yyyy-MM-dd`. Để trống = bằng `from` |

| Loại job (`JOB_TYPE`) | `from`, `to` | Cách nạp |
|---|---|---|
| `MASTERDATA` (01, 02, 05, 07) | Không cần nhập; có nhập cũng bỏ qua | Nạp toàn bộ |
| `DAY` (03, 10–13) | Bắt buộc `from`, tối đa 12 tháng | Mỗi tháng 1 lượt, đúng khoảng ngày đã nhập |
| `MONTH` (04, 06, 08, 09) | Bắt buộc `from`, tối đa 12 tháng | Mỗi tháng 1 lượt, luôn nạp trọn tháng |

Tham số `refresh_pbi`: `true` = nạp xong mọi lượt thì refresh Power BI 1 lần; mặc định `false`, vì workspace Pro chỉ cho 8 lần refresh / ngày mỗi dataset và 8 lần chạy theo lịch đã dùng hết. Chỉ cần refresh, không nạp dữ liệu: chạy `PA REFRESH PBI ONLY`.

Nhập sai thì pipeline báo lỗi ở `Fail_Create_Request` bằng câu ngắn, ví dụ `Không tạo yêu cầu vì có job đang tắt: job 1: SIL 101 đang tắt. Bật lại ...`, và không tạo yêu cầu nào. Ví dụ:

| Cần nạp | `job_id` | `from` | `to` |
|---|---|---|---|
| Sản lượng, trọn tháng 11/2026 | 11 | 2026-11-01 | 2026-11-30 |
| Chỉ tiêu (bảng tháng), tháng 5, 6, 7 | 9 | 202605 | 202607 |
| Danh sách điểm bán (danh mục, nạp toàn bộ) | 7 | | |
| Check-in, sản lượng, share of table, ngày 1–5/11/2026 | 10,11,12 | 2026-11-01 | 2026-11-05 |
| Coaching và Field Check, tháng 10, 11 | 6,8 | 202610 | 202611 |
| Mọi job ngày và tháng, trọn tháng 9/2026 | 3,4,6,8,9,10,11,12,13 | 202609 | |

- Nhiều job dùng chung `from`, `to`, nhập chung được job ngày, job tháng và danh mục. Một job sai thì không job nào chạy.
- Các bảng khác nhau chạy chung 1 lượt, tối đa 4 job song song. Một job lỗi không ảnh hưởng job khác.
- Job ngày và job tháng: mỗi tháng trong khoảng chạy 1 lượt, lần lượt, tối đa 12 tháng. Một tháng lỗi thì các tháng sau vẫn chạy; nhập lại riêng tháng lỗi.
- Pipeline chỉ chạy yêu cầu vừa tạo, không chạy kèm job theo lịch. `PA MASTER PIPELINE` đang bận thì xếp hàng chờ.
- Pipeline **Succeeded** = mọi yêu cầu đều DONE. **Failed** thì xem thông báo lỗi, hoặc lọc `ADF.PA_RUN_REQUEST` theo `REQUESTED_BY = 'PIPELINE:<RunId của PA MANUAL PIPELINE>'`.
- Job đang tắt (`IS_ACTIVE_FLG = 0`) không chạy tay được; bật cả SDE và SIL trước.
- Nên chạy xong trước 0h: yêu cầu chưa chạy khi sang ngày mới sẽ bị EXPIRED.

**Cách 2: `PA CREATE REQUEST`, chỉ tạo yêu cầu, để lịch tự chạy.** Hợp với khoảng dài, nhiều job. **Trigger now** 1 lần, vd nạp lại nửa năm: `job_id` = `3,4,6,8,9,10,11,12,13`, `from` = `202607`, `to` = `202612`.

- Nhập chung được job ngày, job tháng, danh mục. `from`, `to` dạng `yyyyMM` (trọn tháng) hoặc `yyyy-MM-dd`; tối đa 12 tháng; `to` trống = `from`.
- Mỗi tháng 1 cặp yêu cầu SDE + SIL. Mỗi lần trigger chạy 1 tháng cho mỗi bảng, từ cũ đến mới, tức tối đa 8 tháng / ngày; nhiều hơn thì dùng `PA MANUAL PIPELINE` hoặc bấm **Trigger now** thêm.
- `run_date` = ngày chạy, dạng `yyyy-MM-dd`, từ hôm nay trở đi; trống = hôm nay (giờ VN). Mọi yêu cầu của lần tạo cùng 1 ngày chạy; yêu cầu nào chưa kịp chạy khi hết ngày đó thì EXPIRED, phải tạo lại. Tạo muộn trong ngày hoặc nhiều tháng thì nên nhập `run_date` = ngày mai.
- 2 trigger `TR_PA_DAILY_00`, `TR_PA_DAILY_30` phải đang Started. Muốn nhanh hơn thì bấm **Trigger now** trên `PA MASTER PIPELINE` (chỉ chạy được phần của hôm nay).
- Trong lúc còn yêu cầu chờ của hôm nay, bảng đó tạm không chạy yêu cầu theo lịch thường.
- Pipeline **Succeeded** chỉ nghĩa là đã tạo xong yêu cầu. Kết quả chạy xem trong `ADF.PA_RUN_REQUEST`, lọc `REQUESTED_BY LIKE N'REQUEST:%'`.
- Bấm 2 lần thì tạo 2 bộ yêu cầu, dữ liệu bị kéo 2 lần.

**Cách 3: tự `INSERT` yêu cầu tay.** Dùng sẵn [script/manual/ADF_PA_Insert_Run_Request.sql](script/manual/ADF_PA_Insert_Run_Request.sql): sửa 3 tham số đầu file (`@JobIds`, `@FromDate`, `@ToDate`; `@ToDate` NULL = hôm nay) rồi chạy. Script tạo cặp SDE + SIL cho nhiều job cùng lúc, mỗi tháng 1 cặp, tối đa 12 tháng (mỗi lần chạy `PA MASTER PIPELINE` lấy 1 tháng cho mỗi bảng, phải chạy hết trước 0h), trộn được job ngày với job tháng, bỏ qua job đang tắt hoặc đã có yêu cầu PENDING / RUNNING hôm nay (chạy lại không tạo trùng), cuối file có câu theo dõi trạng thái. Hoặc tự viết lệnh: tạo yêu cầu cho **cả SDE và SIL** (SIL = SDE + 100), `RUN_DATE` = hôm nay. Ví dụ nạp lại trọn tháng trước bảng 11 (sản lượng):

```sql
DECLARE @Today DATE;
SET @Today = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);

INSERT INTO ADF.PA_RUN_REQUEST
      (RUN_DATE, JOB_ID, REQUEST_TYPE, FROM_DATE, TO_DATE, STATUS, IS_ACTIVE_FLG,
       REQUESTED_BY, REQUESTED_AT, UPDATED_AT)
SELECT @Today, 11, N'MANUAL', DATEADD(DAY, 1, EOMONTH(@Today, -2)), EOMONTH(@Today, -1),
       N'PENDING', 1, N'<tên người tạo>', SYSDATETIME(), SYSDATETIME()
UNION ALL
SELECT @Today, 111, N'MANUAL', DATEADD(DAY, 1, EOMONTH(@Today, -2)), EOMONTH(@Today, -1),
       N'PENDING', 1, N'<tên người tạo>', SYSDATETIME(), SYSDATETIME();
```

Yêu cầu chạy ở lần trigger kế tiếp, hoặc bấm **Trigger now**. Lưu ý:
- Mỗi yêu cầu SDE PENDING cần **đúng 1** yêu cầu SIL PENDING đi cặp; kiểm tra bằng truy vấn ở [rules/ADF_PA_RUN_REQUEST.md](rules/ADF_PA_RUN_REQUEST.md) mục 5.
- Nhiều yêu cầu cùng bảng chạy lần lượt, mỗi lần trigger 1 yêu cầu. Cần chạy sớm thì bấm **Trigger now** sau khi lần trước xong.
- Điền tham số theo loại job: bảng ngày điền `FROM_DATE`, `TO_DATE`; bảng tháng (04, 06, 08, 09) điền `CYCLE`, vd `'202611'`, để trống 2 cột ngày (SDE thiếu `CYCLE` sẽ FAILED); danh mục để trống cả 3.

### 5.2. Chạy lại job bị lỗi

Cách nhanh nhất: chạy `PA MANUAL PIPELINE` với `job_id` và `from`, `to` của yêu cầu lỗi (mục 5.1). Yêu cầu SIL cũ còn PENDING thì để nguyên. Hoặc sửa tay:

| Trường hợp | Cách làm |
|---|---|
| SDE FAILED hôm nay | Đưa yêu cầu SDE về PENDING: `UPDATE ADF.PA_RUN_REQUEST SET STATUS = N'PENDING', UPDATED_AT = SYSDATETIME() WHERE REQUEST_ID = ...;` (SIL đi cặp vẫn đang chờ) |
| SIL FAILED hôm nay | Đưa yêu cầu SIL về PENDING **và** tạo 1 yêu cầu tay cho SDE |
| Lỗi / EXPIRED ngày trước | Tạo yêu cầu tay mới cho cả SDE và SIL (mục 5.1) |

Job thường (01–13) và job Excel (14–28) chạy ở mọi lần trigger nên tự chạy lại ở lần sau; với Excel, sửa file hoặc cấu hình (nhớ cập nhật `UPDATED_AT`) xong là đủ. Cần ngay thì chạy `PA MANUAL PIPELINE`, job Excel để trống `from`, `to`. Job chốt tháng trước (209, 211, 212) chỉ chạy 1 lần vào ngày 5 nên **không tự chạy lại**; lỗi thì chạy tay bằng `PA MANUAL PIPELINE` với tháng trước.

**Đã cancel pipeline:** bấm **Trigger now** trên `PA MASTER PIPELINE` là chạy lại ngay; yêu cầu còn RUNNING tự chuyển `CANCELLED` và được tạo lại theo lịch. Khi cancel chọn **Cancel recursive** để dừng cả pipeline con. Yêu cầu tay bị cancel thì tạo lại bằng `PA MANUAL PIPELINE` / `PA CREATE REQUEST`. Sau khi cancel Synapse vẫn bật cho đến khi có lần chạy sau kết thúc.

**Không dùng Rerun / Rerun from failed activity trên ADF Monitor**: yêu cầu đã FAILED không được chạy lại theo cách này.

### 5.3. Tắt / bật job

```sql
UPDATE ADF.PA_JOB
SET    IS_ACTIVE_FLG = 0, UPDATED_AT = SYSDATETIME()   -- 1 = bật lại
WHERE  JOB_ID IN (11, 111);                         -- luôn sửa cả SDE và SIL
```

Tạm dừng toàn bộ: **Stop** 2 trigger `TR_PA_DAILY_00`, `TR_PA_DAILY_30` trên ADF. Ngày bị bỏ lỡ không được bù tự động; dùng yêu cầu tay.

### 5.4. Đổi lịch / khoảng ngày

```sql
UPDATE ADF.PA_JOB
SET    RUN_DAYS_OF_MONTH = N'1,15,L', UPDATED_AT = SYSDATETIME()
WHERE  JOB_ID IN (4, 104);
```

| Cột | Ý nghĩa |
|---|---|
| `RUN_DAYS_OF_MONTH` | Ngày chạy trong tháng, vd `'1,15,L'` (L = cuối tháng); NULL = mọi ngày |
| `MAX_RUNS_PER_DAY` | Số lần chạy theo lịch tối đa trong một ngày chạy; NULL hoặc 0 = chạy mỗi lần trigger. Job chốt tháng trước đặt 1 |
| `MONTHS_BACK`, `DAYS_BACK`, `DAYS_FORWARD` | Ngày gốc = hôm nay lùi `MONTHS_BACK` tháng. Job `DAY`: từ ngày gốc − `DAYS_BACK` đến ngày gốc + `DAYS_FORWARD`. Job `MONTH`: tháng của ngày gốc, không dùng `DAYS_*`. Job `MASTERDATA`: không dùng |

Áp dụng từ lần trigger kế tiếp. Job SDE và SIL của cùng bảng phải có lịch giống nhau. Chi tiết và ví dụ: [rules/ADF_PA_JOB.md](rules/ADF_PA_JOB.md) mục 4, 5.

### 5.5. Sửa câu truy vấn nguồn

1. Sửa file trong `query`.
2. Sửa khối `SET @SrcQuery` tương ứng trong `script/01_ADF_PA_Job_Seed.sql` (và `02_...` nếu là bảng 09, 11, 12): bỏ chú thích, nhân đôi dấu `'`.
3. Chạy lại script đó trên Synapse.

Không sửa `SRC_QUERY` trực tiếp trong bảng. Tên cột kết quả phải trùng tên cột bảng STG.

---

## 6. Không được làm

- Không chạy **Debug** khi trigger đang Started hoặc khi có pipeline PA khác đang chạy (2 lần chạy song song có thể ghi đè cùng bảng STG, yêu cầu đang chạy bị đánh dấu `CANCELLED` nhầm). Chạy tay bằng **Trigger now**.
- Không xóa dòng trong `ADF.PA_RUN_REQUEST`, `ADF.PA_PIPELINE_RUN`, `ADF.PA_LOG` (lịch sử chạy).
- Không sửa `STATUS` của yêu cầu đang RUNNING khi pipeline còn chạy. Yêu cầu bị kẹt do cancel sẽ tự chuyển CANCELLED ở lần chạy sau.
- Không sửa yêu cầu DONE về PENDING; muốn nạp lại thì tạo yêu cầu tay mới.
- Không tạo yêu cầu `SCHEDULE` bằng tay; dùng `MANUAL`.
- Không xóa hay ghi tay vào bảng `STG.*`, `DWH.*`.
