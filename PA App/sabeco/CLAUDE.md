# CLAUDE.md — PA ETL

## Phạm vi làm việc

- Chỉ làm việc trong thư mục `sabeco`. **Không tạo, sửa, xóa, đổi tên file nào ngoài `sabeco`.**
- Được đọc file ngoài `sabeco` để tham khảo (`Documents`, `docs`), nhưng không ghi vào đó.
- Muốn dùng nội dung từ ngoài `sabeco` thì copy vào `sabeco` rồi sửa bản copy.
- Trao đổi và viết chú thích, tài liệu bằng tiếng Việt.

## Dự án

Nạp dữ liệu PA App (SQL Server, tài khoản chỉ đọc) vào Azure Synapse dedicated SQL pool bằng Azure Data Factory. Power BI đọc từ DWH.

```
PA App --(ADF Copy, job SDE)--> STG.PA_* --(proc merge, job SIL)--> DWH.PA_* --> DWH.VW_PA_*_D|_F --> Power BI
```

Điều khiển bằng 2 bảng: `ADF.PA_JOB` (cấu hình job, lịch) và `ADF.PA_RUN_REQUEST` (yêu cầu chạy theo ngày). Mỗi lần chạy pipeline 1 dòng ở `ADF.PA_PIPELINE_RUN` (theo `RUN_ID`); log chi tiết (thành công, trùng khóa, lỗi) ở `ADF.PA_LOG`.
Nguồn thứ hai: file Excel trên Blob (job 14–28), đi chung pipeline, DWH luôn theo file mỗi lần kéo (chỉ nạp khi file có thay đổi; `@DeleteMissing = 1`, xóa mềm toàn bảng, không giới hạn theo tháng / ngày; STG 0 dòng thì không merge), đích `STG/DWH.PA_EXC_*`; bảng và proc merge nằm ở `PA Excel` (ngoài `sabeco`).
Quy tắc chi tiết: [`rules/ADF_PA_JOB.md`](rules/ADF_PA_JOB.md), [`rules/ADF_PA_RUN_REQUEST.md`](rules/ADF_PA_RUN_REQUEST.md), [`rules/ADF_PA_PIPELINE_RUN.md`](rules/ADF_PA_PIPELINE_RUN.md), [`rules/ADF_PA_LOG.md`](rules/ADF_PA_LOG.md).

## Cấu trúc

| Thư mục | Nội dung |
|---|---|
| `table/adf` | Bảng `ADF.PA_JOB`, `ADF.PA_JOB_COLUMN` (mapping cột), `ADF.PA_RUN_REQUEST`, `ADF.PA_PIPELINE_RUN`, `ADF.PA_LOG` (chỉ lệnh tạo bảng, không chú thích) |
| `table/dwh` | 13 file tạo schema `STG`, `DWH` và bảng `STG.PA_*`, `DWH.PA_*` |
| `sp/adf` | `ADF.PA_PREPARE_RUN_REQUEST`, `ADF.PA_GET_RUN_JOBS`, `ADF.PA_SET_RUN_STATUS`, `ADF.PA_SET_PIPELINE_RUN`, `ADF.PA_CREATE_MANUAL_REQUEST`, `ADF.PA_CLOSE_MANUAL_REQUEST`, `ADF.PA_CREATE_RUN_REQUEST`, `ADF.PA_WRITE_LOG` (proc ghi log chung), `ADF.PA_CHECK_EXCEL_HEADER` (so tiêu đề Excel, xóa dòng tiêu đề và dòng trống trong STG), `ADF.PA_SET_FILE_KEY`, `ADF.PA_SKIP_RUN_REQUEST` (bỏ qua job Excel khi file không đổi) |
| `sp/dwh` | 13 proc merge `ADF.MERGE_PA_*` (tạo schema `ADF` nếu chưa có; STG → DWH, xóa mềm; ghi số khóa trùng và lỗi vào `ADF.PA_LOG`) |
| `view` | 13 file `NN_VW_PA_<Name>.sql`, 1 file / bảng DWH, lọc `IsDeleted = 0`. Bảng thường: 1 view `DWH.VW_PA_<NAME>_D|_F`. 03 Survey cũng là 1 view `DWH.VW_PA_SURVEY_F`, giữ nguyên dòng như bảng DWH (1 dòng / câu trả lời). 06 Coaching, 08 FieldCheck: 2 view `DWH.VW_PA_<NAME>_HEADER_F` (1 dòng / lượt) và `DWH.VW_PA_<NAME>_ANSWER_F` (câu hỏi + câu trả lời), nối bằng khóa ghép `CheckKey` |
| `query` | Câu truy vấn nguồn trên PA App, theo nhóm: danh mục / theo tháng / theo ngày |
| `querytest` | Câu truy vấn thử, chỉ để đối chiếu, không phải file cài đặt. Proc báo cáo gốc của PA App nằm ngoài `sabeco`, ở `Documents/PA/sp` (lệnh `ALTER PROC`, **không chạy lên PA App**) |
| `pipeline` | JSON pipeline ADF + trigger, xem `pipeline/README.md` |
| `script` | `00a_Create_Tables.sql` gom `table/dwh` + `table/adf`; `00b_Create_Procs.sql` gom `sp/adf` + `sp/dwh`; `00c_Create_Views.sql` gom `view` (cùng thứ tự, bỏ hết chú thích; không thêm chú thích nào vào file gom, ghi chú để ở `README.md` hoặc file con). `01_ADF_PA_Job_Seed.sql` nạp 26 job thường; `02_ADF_PA_Job_PrevMonth_Seed.sql` nạp 6 job chốt tháng trước (bảng 09, 11, 12); `03_ADF_PA_Job_Excel_Seed.sql` nạp 30 job Excel + mapping cột, chạy lại thì xóa và nạp lại mọi job `*_PA_EXC_*` cùng mapping (cấu hình sửa tay mất). SRC_QUERY của SDE = nội dung file trong `query`, đã bỏ chú thích. `script/manual/ADF_PA_Insert_Run_Request.sql`: script vận hành (không thuộc bản cài), tạo yêu cầu tay SDE + SIL cho nhiều job, `REQUESTED_BY = N'SCRIPT'`, lần chạy theo lịch tự lấy |
| `rules` | Quy tắc cấu hình và vận hành 2 bảng ADF |

**Script cài mới** (`table`, `sp`, `view`, `script/00a`–`02`) dùng cho database chưa có các đối tượng PA: không viết `ALTER`, `RENAME` hay lệnh chuyển dữ liệu ở đây; đổi cấu trúc thì sửa thẳng lệnh `CREATE`.
**Script cập nhật** (`script/update`): các file trước 2026-12-25 đã dọn theo yêu cầu, bản cũ xem trong git; danh sách file hiện có ở `script/update/README.md`. Mỗi lần đổi cấu trúc bảng: sửa bản cài mới **và** thêm 1 file `yyyyMMdd_<bảng>_<nội dung>.sql` giữ nguyên dữ liệu. Nới cột chuỗi (kể cả lên `NVARCHAR(MAX)`) dùng thẳng `ALTER TABLE ... ALTER COLUMN` (đã chạy được trên Synapse thật); tạo lại proc, view liên quan sau khi nới. Thay đổi mà `ALTER` không làm được thì tạo bảng `_NEW`, chép dữ liệu, so số dòng rồi `RENAME OBJECT`, ghi vào bảng trong `script/update/README.md`. File `.sql` không có chú thích, ghi chú để ở README đó.

Thứ tự cài trên Synapse: `table/dwh/01..13` → `table/adf` → `sp/adf` → `sp/dwh` → `view` → `script/01_ADF_PA_Job_Seed.sql` → `script/02_ADF_PA_Job_PrevMonth_Seed.sql` → `script/03_ADF_PA_Job_Excel_Seed.sql` (sau khi đã có pipeline mới và proc của `PA Excel`).
Hoặc dùng file gom: `script/00a_Create_Tables.sql` → `script/00b_Create_Procs.sql` → `script/00c_Create_Views.sql` → `script/01_...` → `script/02_...` → `PA Excel/script/00a` → `00b` → `00c` → `script/03_...`.

`script/00a_...`, `script/00b_...`, `script/00c_...` là bản gom của `table/*`, `sp/*`, `view`. Sửa file trong `table`, `sp` hoặc `view` thì gom lại file tương ứng (bỏ chú thích `/* */`, `--`; giữ nguyên chuỗi và `[...]`), rồi so chuỗi token với file gốc bằng ScriptDom để chắc chỉ khác phần chú thích.

Sửa file trong `query` thì sửa cả khối `SET @SrcQuery` tương ứng trong `script/01_...` và `script/02_...` (bỏ chú thích, nhân đôi dấu `'`), để file và bảng luôn khớp.

## Thiết kế đã chốt (không tự ý đổi)

- **Schema:** `ADF` = bảng/proc điều khiển pipeline và proc merge `ADF.MERGE_PA_*`; `STG` = staging; `DWH` = bảng đích và view. Không dùng schema `ETL`. Lịch sử chạy: từng job ở `ADF.PA_RUN_REQUEST`, từng lần chạy pipeline ở `ADF.PA_PIPELINE_RUN` (1 dòng / RUN_ID; Prepare mở log, `ADF.PA_SET_PIPELINE_RUN` ghi lỗi và đóng log). Log chi tiết ở `ADF.PA_LOG`, theo `RUN_ID`, 1 dòng / sự kiện: `LOG_SOURCE` = `PIPELINE` / `JOB` / `MERGE` + `SOURCE_NAME` (tên pipeline / job / proc merge), `JOB_ID` (NULL với `PIPELINE`; nguồn `MERGE` do `ADF.PA_WRITE_LOG` tự tìm theo RUN_ID), `LOG_TYPE` = `SUCCESS` / `DUPLICATE` / `ERROR`; không có cột `REQUEST_ID`. Mọi yêu cầu FAILED có dòng `ERROR` nguồn `JOB`. Không lưu số dòng thêm/sửa/xóa.
- **Viết hoa tên đối tượng SBC:** tên bảng, view, proc trên Synapse (schema `ADF`, `STG`, `DWH`) viết HOA toàn bộ, các từ trong tên tách bằng dấu `_` (vd `SHARE_OF_TABLE`, `PA_LIST_MONTHLY`, `INVENTORY_END_SHIFT`), vd `DWH.PA_SHARE_OF_TABLE_F`, `ADF.MERGE_PA_SHARE_OF_TABLE`. Không đổi tên bảng/proc của PA App (trong `query` và `SRC_QUERY` của SDE), tên cột, tên job, tên file.
- **Tên bảng STG/DWH:** bảng DWH `DWH.PA_<NAME>_D` cho danh mục (01 CompetitorSKU, 02 SKU, 05 PAListCurrent, 07 Outlet), `DWH.PA_<NAME>_F` cho bảng còn lại (03, 04, 06, 08–13). Bảng STG thêm `S` vào hậu tố: `STG.PA_<NAME>_DS`, `STG.PA_<NAME>_FS` (vd `STG.PA_SHARE_OF_TABLE_FS` → `DWH.PA_SHARE_OF_TABLE_F`). View cùng hậu tố với bảng DWH: `DWH.VW_PA_<NAME>_D|_F`; riêng Coaching, FieldCheck có `_HEADER_F`, `_ANSWER_F` thay cho view phẳng (Survey giữ 1 view, không tách). Tên job, proc merge `ADF.MERGE_PA_<NAME>`, tên file không có hậu tố.
- **Job:** mỗi bảng NN có 2 job. SDE: `JOB_ID` = số bảng (1–13), `SDE_PA_<Name>`. SIL: `100+NN` (101–113), `SIL_PA_<Name>`. Job chốt tháng trước: SDE `200+NN`, SIL `300+NN`, hậu tố `_PrevMonth`. Job Excel (NN = số bảng Excel 1–15): SDE `13+NN` (14–28), SIL `113+NN` (114–128), `SDE_PA_EXC_<Name>`. Bảng thêm mới (PA App hoặc Excel) lấy số từ 29. Job 28 (chỉ tiêu SOT) chỉ có tháng 9 theo yêu cầu, bảng không có cột năm, tháng nên tên có hậu tố tháng `_M09` (`PA_EXC_SHARE_OF_TABLE_TARGET_M09`). Luôn có SIL = SDE + 100. Cột `JOB_ID` kiểu `INT`.
- **`SRC_TYPE`** = nguồn: `PA_APP` / `EXCEL` (SDE), `SYNAPSE` (SIL); `PA SDE MASTER` rẽ nhánh theo cột này, NULL tính là `PA_APP`. Không dùng `JOB_TYPE` để phân biệt nguồn. Job SDE Excel để `SRC_QUERY` NULL, khai `SRC_PATH` (container/thư mục), `SRC_FILE`, `SRC_SHEET`, `SRC_START_CELL`.
- **Excel chỉ nạp khi file đổi:** `PA SDE MASTER` lấy `lastModified` của file gốc trước khi copy vào `BACKUP`, tạo dấu `SRC_PATH/SRC_FILE|giờ sửa`. Yêu cầu `SCHEDULE` có dấu trùng `ADF.PA_JOB.LOADED_FILE_KEY` → `SKIPPED` cả SDE và SIL (`ADF.PA_SKIP_RUN_REQUEST`); yêu cầu tay luôn nạp; cấu hình có `UPDATED_AT` ≥ `LOADED_AT` thì nạp. Dấu ghi vào `PA_RUN_REQUEST.SRC_FILE_KEY` khi SDE xong (`ADF.PA_SET_FILE_KEY`), chỉ chép sang `PA_JOB` khi SIL DONE (`ADF.PA_SET_RUN_STATUS`). Không lấy được giờ thì nạp như thường. `BACKUP` vẫn copy mỗi lần chạy.
- **Mapping cột `ADF.PA_JOB_COLUMN`:** bắt buộc với Excel (ghép theo `EXCEL_COL`, so tiêu đề với `SRC_COLUMN`, `*` ở cuối = bắt đầu bằng); tùy chọn với stored / script (`SRC_COLUMN` = tên cột trả về; không khai = ghép theo tên). `ADF.PA_GET_RUN_JOBS` kiểm tra cấu hình và trả JSON `TRANSLATOR`.
- **`SRC_QUERY`** là câu lệnh duy nhất của job (trừ SDE Excel):
  - SDE: `SELECT ...` hoặc `EXEC <proc trên PA App> @FromDate = '{FromDate}', @ToDate = '{ToDate}'`; job tháng dùng token `{Cycle}` (yyyyMM);
  - SIL: `EXEC [ADF].[MERGE_PA_<NAME>] @PipelineRunId = '{RunId}'`.
  `SRC_TABLE`: SDE = `PROC` + tên stored báo cáo gốc trên PA App (vd `PROC dbo.PR_RawdataSalesVolumn`), chỉ để tra cứu, không được gọi; SIL = bảng STG, pipeline dùng để đếm dòng.
  Token thay trong `ADF.PA_GET_RUN_JOBS`; NULL → chuỗi rỗng. Không có `PROC_NAME`, `LOAD_GROUP`.
- **Loại job `JOB_TYPE`** (SDE và SIL cùng cặp giống nhau) quyết định cột tham số nào của yêu cầu được điền, áp dụng cho cả lịch và chạy tay (chạy tay lấy giá trị từ `from`, `to`). Với lịch, ngày gốc = hôm nay (giờ VN) lùi `MONTHS_BACK` tháng (NULL = 0):
  - `MASTERDATA` (01, 02, 05, 07): `FROM_DATE`, `TO_DATE`, `CYCLE` = NULL, nạp toàn bộ;
  - `DAY` (03, 10–13, 211, 212): `FROM_DATE` = gốc − `DAYS_BACK`, `TO_DATE` = gốc + `DAYS_FORWARD`, `CYCLE` = NULL;
  - `MONTH` (04, 06, 08, 09, 209): `CYCLE` = tháng của ngày gốc (yyyyMM), `FROM_DATE`, `TO_DATE` = NULL; không dùng `DAYS_*`. SDE thiếu `CYCLE` → FAILED.
- **Lịch:** 8 lần / ngày, trước lịch refresh Power BI 50 phút – 1 giờ: 4:30, 8:10, 11:10, 14:10, 16:10, 17:30, 19:10, 21:30 (giờ VN). Dùng 2 trigger vì ADF ghép mọi giờ với mọi phút: `TR_PA_DAILY_00` (8, 11, 14, 16, 19 giờ, phút 10 để tránh giờ tạm dừng Synapse; giữ tên `_00`), `TR_PA_DAILY_30` (4, 17, 21 giờ, phút 30); `requested_by` của trigger là 1 dấu cách (ADF không nhận giá trị rỗng, SQL so sánh bằng chuỗi rỗng). Proc tạo yêu cầu theo `RUN_DAYS_OF_MONTH` (`'1,15,L'`; NULL = mọi ngày) và `MAX_RUNS_PER_DAY` (số yêu cầu SCHEDULE tối đa / ngày; NULL hoặc 0 = chạy mỗi lần trigger). Giá trị nạp sẵn: mọi job thường (01–13, cả `MASTERDATA`, `MONTH`) và job Excel = NULL, chạy liên tục mỗi lần trigger; chỉ job `_PrevMonth` = 1. `JOB_TYPE` không quyết định lịch. Không có cột khoảng cách phút (đã bỏ `MIN_INTERVAL_MINUTES`). Khung giờ chỉ đặt ở trigger, chung cho mọi job; không có khung giờ theo job, không có bảng lịch riêng.
- **Cột theo dõi của yêu cầu:** `JOB_NAME`, `STAGE_GROUP`, `JOB_TYPE` trong `ADF.PA_RUN_REQUEST` chép từ `ADF.PA_JOB` lúc tạo, chỉ để người dùng dễ xem; các proc vẫn đọc cấu hình từ `ADF.PA_JOB`. Proc PREPARE điền cho dòng còn trống.
- **Yêu cầu:** PENDING → RUNNING → DONE / FAILED / SKIPPED (chỉ job Excel) / CANCELLED; Proc PREPARE dọn đầu mỗi lần chạy: PENDING của ngày trước → EXPIRED, RUNNING của lần chạy khác → CANCELLED ngay, không chờ (người dùng chốt 2026-12-31: cancel pipeline xong chạy lại liền, không phải bấm gì thêm; an toàn vì master, `PA SDE MASTER`, `PA SIL MASTER` có concurrency 1; CANCELLED không tính vào `MAX_RUNS_PER_DAY`). Mỗi SDE PENDING cần đúng 1 SIL PENDING đi cặp. Mỗi lần chạy: SDE lấy yêu cầu `RUN_DATE` = hôm nay, 1 yêu cầu mỗi bảng STG; SIL lấy theo RUN_ID (không theo hôm nay): job có SDE đi cặp (JOB_ID − 100) DONE cùng RUN_ID, 1 yêu cầu mỗi job, cùng `RUN_DATE` với yêu cầu SDE, ưu tiên yêu cầu cùng `FROM_DATE`, `TO_DATE`, `CYCLE` với SDE, không có thì lấy cũ nhất và ghi lại 3 cột đó theo SDE. `RUN_ID` = RunId của `PA MASTER PIPELINE`.
- **Pipeline:** `PA MASTER PIPELINE` (concurrency 1) → bật Synapse bằng `PA SYS RESUME SYNAPSE` (chờ đến khi `Online`, quá 15 phút thì báo lỗi; lệnh resume đặt `turnOffAsync` để chỉ vòng lặp tính giờ; không dùng và không sửa `CR SYS RESUME SYNAPSE`; cuối lần chạy tạm dừng bằng `PA SYS PAUSE SYNAPSE`, người dùng chốt 2026-12-31: PA xong là tắt, không kiểm tra truy vấn của người khác, chỉ không tắt khi có lần chạy PA khác `RUNNING`; trigger `CR SYS PAUSE SYNAPSE` 2 tiếng / lần của Sabeco không đổi được; `PA MANUAL PIPELINE` gọi master thì master không tắt, manual tắt 1 lần ở cuối; tắt lỗi không làm lần chạy lỗi) → Prepare (mở log, tạo yêu cầu) → `PA SDE MASTER` → `PA SDE JOB` (Copy từ PA App) hoặc `PA SDE EXCEL JOB` (mỗi lần chạy, master copy file nằm ngay trong mỗi `SRC_PATH` vào `<container>/BACKUP/yyyyMMdd/<thư mục nguồn>` (xóa file cũ ở đó trước, không xóa thư mục con), job đọc bản trong đó → so tiêu đề; `PA SDE EXCEL CLEANUP` giữ 30 thư mục ngày mới nhất trong `BACKUP`, không chờ, lỗi không ảnh hưởng job) → `PA SIL MASTER` → `PA SIL JOB` (Script; STG rỗng thì bỏ qua merge) → `End_Pipeline_Run` → `Fail_*` nếu có lỗi.
- **Chạy tay:** `PA MANUAL PIPELINE` (tham số `job_id` = job SDE, kiểu string, nhiều job cách nhau dấu phẩy; `from`, `to` dùng chung) → bật Synapse → `ADF.PA_CREATE_MANUAL_REQUEST` (tạo cặp SDE + SIL; tham số theo `JOB_TYPE`: `MASTERDATA` không cần nhập, 1 cặp; `DAY`, `MONTH` bắt buộc `from`, mỗi tháng 1 cặp, tối đa 12 tháng; `from`, `to` dạng yyyyMM hoặc yyyy-MM-dd, `to` rỗng = `from`; nhập chung được mọi loại job; 1 job sai → báo lỗi, không tạo yêu cầu nào) → proc trả 1 dòng / lượt (số lượt = số cặp nhiều nhất của 1 bảng STG; các bảng khác nhau chạy chung lượt) → mỗi lượt gọi `PA MASTER PIPELINE` 1 lần, lần lượt, truyền `requested_by` = `PIPELINE:<RunId>` → `ADF.PA_CLOSE_MANUAL_REQUEST` (PENDING còn lại → FAILED; có yêu cầu không DONE thì pipeline Failed).
  Yêu cầu có `REQUESTED_BY` bắt đầu bằng `PIPELINE:` chỉ chạy trong lần chạy tay đã tạo ra nó: lần chạy theo lịch (`requested_by` rỗng) bỏ qua, không tính khi xét tạo SCHEDULE; lần chạy tay không tạo SCHEDULE. Yêu cầu tay tự `INSERT` (tên người tạo) vẫn do lần chạy theo lịch lấy như cũ.
- **Chỉ tạo yêu cầu:** `PA CREATE REQUEST` (tham số `job_id`, `from`, `to`, `run_date`; không gọi master) → bật Synapse → `ADF.PA_CREATE_RUN_REQUEST`: nhập chung được mọi loại job; `from`, `to` dạng yyyyMM hoặc yyyy-MM-dd, tối đa 12 tháng; `DAY`, `MONTH` mỗi tháng 1 cặp SDE + SIL, `MASTERDATA` 1 cặp. `REQUESTED_BY` = `REQUEST:<RunId>` nên lần chạy theo lịch tự lấy, mỗi lần 1 yêu cầu / bảng STG. `RUN_DATE` = `run_date` (yyyy-MM-dd, từ hôm nay trở đi), trống = hôm nay (giờ VN), áp dụng cho mọi yêu cầu của lần tạo; không tự chuyển sang ngày mai, yêu cầu không kịp chạy trong ngày đó thì EXPIRED.
  Chạy lại job lỗi bằng `PA MANUAL PIPELINE` hoặc yêu cầu tay, không dùng Rerun trên ADF Monitor; không Debug khi trigger đang Started.
- **Thời gian:** ngày run (`RUN_DATE`, ngày trong tháng, `FROM_DATE`/`TO_DATE`) theo giờ VN; các cột thời điểm (`REQUESTED_AT`, `STARTED_AT`, `FINISHED_AT`, `UPDATED_AT`, `LOGGED_AT`) lấy `SYSDATETIME()` = giờ UTC của Synapse.
  Dùng lại dataset `PA`, `Sql_Server_Dev` và linked service `sbcdwddev`.
- SDE chỉ lấy yêu cầu `RUN_DATE` = hôm nay; yêu cầu SDE tạo lúc 23:5x mà lần lấy rơi sau 0h thì bị bỏ qua rồi EXPIRED. Chấp nhận (đã quyết định không sửa): bảng chạy liên tục lấy 2 ngày (`DAYS_BACK = 1`) nên lượt sau bù lại.
- Bảng danh mục (nạp toàn bộ) không đặt ngưỡng chặn xóa mềm hàng loạt khi STG thiếu dữ liệu (đã quyết định không làm).
- Proc merge: STG trùng khóa thì không báo lỗi: đếm (bảng tạm `#Dup`), ghi 1 dòng `DUPLICATE` trước `BEGIN TRAN` rồi chạy tiếp, mỗi khóa giữ 1 dòng (bảng tạm `#Src` bằng `ROW_NUMBER()`); UPDATE / xóa mềm / INSERT đọc từ `#Src`; riêng ShareOfTable không lọc trùng, không dùng `#Src`, không UPDATE: xóa hẳn ở DWH các dòng có khóa trong STG rồi INSERT lại toàn bộ STG (STG trùng khóa thì DWH cũng trùng). Dòng giữ lại chọn cố định theo thứ tự các cột không phải khóa (bỏ cột MAX); riêng InventoryEndShift ưu tiên `CloseStock`, `OpenStock`, `AddStock`, `SellStock` lớn nhất. STG rỗng hoặc khóa NULL vẫn báo lỗi.
- Không dùng CR batch (`ADF.ETL_JOB`, `PROC_ETL_START_BATCH`).

## Quy tắc viết SQL (Synapse dedicated SQL pool)

- Không có `CREATE OR ALTER`: dùng `IF OBJECT_ID(...) IS NOT NULL DROP ...; GO CREATE ...`.
- Bảng (STG, DWH, ADF): `IF OBJECT_ID(...) IS NOT NULL DROP TABLE ...; GO CREATE TABLE ... WITH (DISTRIBUTION = ROUND_ROBIN, HEAP | CLUSTERED INDEX (...))`. Script tạo bảng (`table/*`, `script/00a`) chỉ chạy 1 lần khi cài mới: chạy lại là xóa bảng, mất dữ liệu. Ghi rõ điều này trong chú thích đầu file `table/dwh` và trong `README.md` (không ghi vào `script/00a`).
- Bảng tạm bằng CTAS: `CREATE TABLE #x WITH (DISTRIBUTION = ROUND_ROBIN, HEAP) AS SELECT ...`.
- `DECLARE` và `SET` tách riêng, mỗi biến một `SET`.
- `UPDATE ... FROM` dùng join ngầm: `UPDATE T SET ... FROM B WHERE T.k = B.k`. Không dùng `UPDATE alias`.
- Tham số proc không đặt giá trị mặc định (`@x ... = N''`): Synapse báo lỗi khi tạo proc. Nơi gọi truyền đủ mọi tham số.
- Không dùng `RETURN` trong proc (Synapse báo "The RETURN statement can only be used in user-defined functions"): tách nhánh bằng `IF ... BEGIN ... END ELSE BEGIN ... END`.
- Tránh `STRING_SPLIT`, `STRING_AGG`, JSON, `VALUES` nhiều dòng. Bảng số nhỏ dùng `SELECT 0 UNION ALL SELECT 1 ...`.
- Hôm nay giờ Việt Nam: `CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE)`. Không dùng `GETDATE()` để tính ngày run.
- Chuỗi Unicode có tiền tố `N'...'`. File lưu UTF-8.
- Proc trên PA App: tham số ngày kiểu `VARCHAR(10)`, đổi bằng `TRY_CONVERT(DATE, NULLIF(@x, ''), 23)`. Không khai báo kiểu `DATE`, vì chuỗi rỗng bị đổi thành 1900-01-01.

## Kiểm tra sau khi sửa

- Cú pháp SQL: parse mọi file `.sql` trong `sabeco` bằng ScriptDom (DLL của Azure Data Studio):

```powershell
$dll = "$env:LOCALAPPDATA\Programs\Azure Data Studio\resources\app\extensions\mssql\sqltoolsservice\Windows\5.0.20250115.1\Microsoft.SqlServer.TransactSql.ScriptDom.dll"
Add-Type -Path $dll
foreach ($f in Get-ChildItem .\ -Recurse -Filter *.sql) {
  $p = New-Object Microsoft.SqlServer.TransactSql.ScriptDom.TSql160Parser($true); $e = $null
  [void]$p.Parse((New-Object IO.StringReader([IO.File]::ReadAllText($f.FullName))), [ref]$e)
  "{0}: {1} lỗi" -f $f.Name, $e.Count
}
```

  ScriptDom chỉ kiểm tra cú pháp T-SQL chung, không bắt được tính năng mà Synapse không hỗ trợ.
  Các file trong `query` dùng token `{FromDate}`, `{ToDate}`, `{Cycle}` đặt trong chuỗi, parse được bình thường.
- Pipeline JSON: kiểm tra tên pipeline gọi nhau, tham số truyền đủ, `dependsOn` trỏ đúng activity.
- Sửa thiết kế thì cập nhật luôn `rules/*.md` và `pipeline/README.md` cho khớp.
- Không có môi trường Synapse/ADF để chạy thử. Báo rõ phần nào chưa chạy thật.

## Việc còn mở

- Chưa chạy thật trên Synapse/ADF; chưa có kịch bản kiểm thử. Hướng dẫn cài đặt và vận hành: `README.md` (sửa thiết kế thì cập nhật cả file này).
- Chưa chạy thật phần bỏ qua file Excel không đổi trên ADF (`Get_File_Time` với dataset `PA_EXC_EXCEL`); logic SQL đã thử trên LocalDB.
- Chưa chạy thật `PA SYS PAUSE SYNAPSE`.
- Refresh Power BI từ ADF: người dùng tạm hoãn 2026-12-31, đã gỡ khỏi master và manual (bản có refresh ở commit `6f613ba`), 3 pipeline để ở `pipeline/chua_trien_khai`. Lỗi 401: workspace `PA Dashboard - UAT` mới cấp quyền cho service principal `Refresh PBI`, chưa cấp cho managed identity của ADF. Workspace Pro, 2 dataset Import, 8 lần refresh / ngày. Synapse tắt sau khi PA xong nên Power BI tự refresh cần bước bật lại.
- Chưa chạy thật `PA SYS RESUME SYNAPSE` (khi Synapse đang tạm dừng và khi đang bật sẵn), và chưa xác nhận `sbcdwddev` / `Sql_Server_Dev` trỏ tới đúng `sbcdwhdev` / `dwhdev`.
- Lần chạy thử đầu: xác nhận Lookup `Get_Run_Jobs` chỉ gọi `ADF.PA_GET_RUN_JOBS` 1 lần (số dòng trả về = số yêu cầu mang RUN_ID đó).
- Proc merge xác định phạm vi xóa mềm bằng MIN/MAX cột ngày trong STG, không theo `FROM_DATE`/`TO_DATE` của yêu cầu: ngày ở đầu/cuối khoảng mà nguồn đã xóa hết dòng thì không được xóa mềm.
- Chờ quyết định: cảnh báo khi lỗi, `GRANT SELECT` view cho Power BI.

## Thư mục bàn giao

`Ban_giao_PA_App_PA_Excel` (gốc dự án) có cấu trúc riêng theo thứ tự triển khai (`01_Tai_lieu`, `02_Synapse`, `03_ADF`, `04_Ma_nguon`), sinh từ nguồn bằng `node tools/dong_bo_ban_giao.js`. Không sửa tay trong đó; sửa nguồn (và file Word ở gốc dự án) rồi chạy lại. Thêm pipeline hoặc script nâng cấp thì xếp thứ tự trong `PIPELINE`, `NANG_CAP` của file này.
