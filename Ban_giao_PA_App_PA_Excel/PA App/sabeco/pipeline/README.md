# Pipeline lấy dữ liệu PA

## Sơ đồ

```
TR_PA_DAILY_00 (8:10, 11:10, 14:10, 16:10, 19:10), TR_PA_DAILY_30 (4:30, 17:30, 21:30), giờ VN
└── PA MASTER PIPELINE (concurrency = 1)
    ├── Start_Synapse       : gọi pipeline PA SYS RESUME SYNAPSE  -> bật Synapse nếu đang tạm dừng, chờ đến khi Online
    │                         (lỗi -> Fail_Start_Synapse, không chạy bước nào khác)
    ├── Prepare_Run_Request : EXEC ADF.PA_PREPARE_RUN_REQUEST    -> mở log ADF.PA_PIPELINE_RUN (RUNNING), tạo yêu cầu theo lịch
    │                         (lỗi -> Log_Prepare_Error -> Fail_Prepare)
    ├── Exec_SDE_Master     : PA SDE MASTER
    │   ├── Get_Run_Jobs    : EXEC ADF.PA_GET_RUN_JOBS 'SDE'     -> nhận yêu cầu, chuyển RUNNING
    │   ├── Set_Folder_Date, ForEach_Excel_File : lấy ngày kéo (giờ VN) và danh sách SRC_PATH của các job Excel sắp chạy
    │   │                     Get_File_Time lấy giờ sửa của từng file gốc (trước khi copy)
    │   ├── Filter_Unchanged, ForEach_Unchanged : job theo lịch có file không đổi -> EXEC ADF.PA_SKIP_RUN_REQUEST (SDE + SIL thành SKIPPED)
    │   ├── ForEach_Excel_Path : mỗi SRC_PATH copy các file nằm ngay trong đó vào <container>/BACKUP/yyyyMMdd/<thư mục nguồn>, xóa file cũ ở đó trước nếu đã có
    │   ├── ForEach_Cleanup -> PA SDE EXCEL CLEANUP (không chờ): BACKUP của mỗi container giữ 30 thư mục ngày mới nhất, xóa thư mục cũ hơn
    │   └── Filter_Job, ForEach (4 song song), If_Excel theo SRC_TYPE : các job còn lại
    │       ├── PA_APP -> PA SDE JOB
    │       │   ├── Copy_To_STG  : TRUNCATE STG, copy SRC_QUERY từ PA App
    │       │   └── Set_Done / Set_Failed + Fail_Job
    │       └── EXCEL  -> PA SDE EXCEL JOB
    │           ├── If_File_Copied : thư mục ngày xóa / copy lại bị lỗi -> FAILED, không đọc bản cũ
    │           ├── Copy_To_STG  : TRUNCATE STG, copy 1 sheet từ file trong thư mục ngày (gồm dòng tiêu đề)
    │           ├── Check_Header : EXEC ADF.PA_CHECK_EXCEL_HEADER -> so tiêu đề, xóa dòng tiêu đề và dòng trống khỏi STG
    │           ├── Save_File_Key : EXEC ADF.PA_SET_FILE_KEY -> lưu tên + giờ sửa file lên yêu cầu; lỗi thì chỉ làm lần sau nạp lại
    │           └── Set_Done / Set_Failed_* + Fail_*
    ├── Exec_SIL_Master     : PA SIL MASTER (chạy cả khi SDE có lỗi; chỉ merge bảng có SDE đi cặp DONE trong lần chạy này)
    │   ├── Get_Run_Jobs    : EXEC ADF.PA_GET_RUN_JOBS 'SIL'
    │   └── ForEach (4 song song) -> PA SIL JOB
    │       ├── Count_STG   : đếm dòng SRC_TABLE
    │       ├── có dữ liệu  : Run_Merge (Script, EXEC proc merge) -> Set_Done / Set_Failed + Fail_Merge
    │       └── STG rỗng    : Set_Done_Skip (ghi chú "STG rỗng - bỏ qua merge")
    ├── Log_SDE_Error / Log_SIL_Error : SDE / SIL lỗi -> EXEC ADF.PA_SET_PIPELINE_RUN 'FAILED', nội dung lỗi
    ├── If_Refresh_PBI      : refresh_pbi = true -> PA SYS REFRESH PBI, chờ xong (chạy cả khi có job lỗi; lỗi -> Log_Refresh_Error)
    │                         mỗi dataset 1 PA SYS REFRESH PBI DATASET, song song: gọi API refresh -> hỏi trạng thái mỗi 30 giây, tối đa 20 phút
    ├── End_Pipeline_Run    : sau SIL và refresh (kể cả lỗi) -> EXEC ADF.PA_SET_PIPELINE_RUN 'DONE': đếm yêu cầu theo RUN_ID, đóng log
    ├── If_Pause_Synapse    : lần chạy theo lịch -> gọi PA SYS PAUSE SYNAPSE (kể cả khi SDE / SIL lỗi); do PA MANUAL PIPELINE gọi -> bỏ qua
    ├── Pause_Done          : chờ 1 giây, để tạm dừng Synapse bị lỗi không làm lần chạy bị báo lỗi
    └── Fail_SDE / Fail_SIL / Fail_Refresh_PBI : sau Pause_Done, báo lỗi pipeline nếu SDE / SIL / refresh lỗi
```

```
PA MANUAL PIPELINE (chạy tay 1 hoặc nhiều job: job_id, from, to, refresh_pbi)
├── Start_Synapse         : PA SYS RESUME SYNAPSE
├── Create_Manual_Request : EXEC ADF.PA_CREATE_MANUAL_REQUEST -> mỗi job, mỗi tháng 1 cặp yêu cầu SDE + SIL (danh mục: 1 cặp), trả về số lượt cần chạy
├── ForEach_Request (mỗi lượt 1 lần, lần lượt) -> PA MASTER PIPELINE, requested_by = PIPELINE:<RunId> -> chỉ chạy các yêu cầu vừa tạo; refresh_pbi = true thì lượt cuối refresh Power BI
├── Close_Manual_Request  : EXEC ADF.PA_CLOSE_MANUAL_REQUEST  -> yêu cầu còn PENDING -> FAILED, đếm yêu cầu không DONE
├── Pause_Synapse         : PA SYS PAUSE SYNAPSE, 1 lần sau khi xong mọi lượt (kể cả khi lỗi) -> Pause_Done
├── If_Not_Done           : có yêu cầu không DONE -> Fail_Manual
└── Fail_Master           : yêu cầu DONE hết nhưng master báo lỗi (vd refresh Power BI)
(Create_Manual_Request lỗi -> Fail_Create_Request: chỉ hiện câu báo lỗi của proc, bỏ phần vỏ lỗi của ADF)
```

```
PA CREATE REQUEST (chỉ tạo yêu cầu, không chạy: job_id, from, to, run_date; run_date trống = hôm nay)
├── Start_Synapse      : PA SYS RESUME SYNAPSE
├── Create_Run_Request : EXEC ADF.PA_CREATE_RUN_REQUEST -> mỗi job, mỗi tháng 1 cặp yêu cầu SDE + SIL, REQUESTED_BY = REQUEST:<RunId>
├── Pause_Synapse      : PA SYS PAUSE SYNAPSE -> Pause_Done
└── (lỗi -> Fail_Create_Request)
PA MASTER PIPELINE theo lịch tự lấy các yêu cầu này, mỗi lần 1 yêu cầu / bảng STG
```

```
PA REFRESH PBI ONLY (chỉ refresh Power BI, không nạp dữ liệu; không có tham số)
└── Exec_PA_Master : PA MASTER PIPELINE không kèm yêu cầu nào, refresh_pbi = true -> Pause_Synapse -> Fail_Master nếu lỗi
```

Log mỗi lần chạy: `ADF.PA_PIPELINE_RUN`, 1 dòng / RunId, xem [`../rules/ADF_PA_PIPELINE_RUN.md`](../rules/ADF_PA_PIPELINE_RUN.md).
Log chi tiết theo pipeline / job / merge (thành công, trùng dữ liệu, lỗi): `ADF.PA_LOG`, xem [`../rules/ADF_PA_LOG.md`](../rules/ADF_PA_LOG.md).
Synapse không bật được thì không ghi được log (chỉ xem trên ADF Monitor).

## Các file

| File | Pipeline / trigger |
|---|---|
| `pa_master_pipeline.json` | `PA MASTER PIPELINE` (tham số `requested_by`, mặc định rỗng = chạy theo lịch; `refresh_pbi`, mặc định `true`) |
| `pa_manual_pipeline.json` | `PA MANUAL PIPELINE` (chạy tay 1 hoặc nhiều job, không gắn trigger; `refresh_pbi` mặc định `false`) |
| `pa_refresh_pbi_only.json` | `PA REFRESH PBI ONLY` (chỉ refresh Power BI, không gắn trigger) |
| `pa_sys_refresh_pbi.json` | `PA SYS REFRESH PBI` (tham số `workspace_id`, `dataset_ids`: danh sách dataset cần refresh, sửa ở giá trị mặc định) |
| `pa_sys_refresh_pbi_dataset.json` | `PA SYS REFRESH PBI DATASET` (refresh 1 dataset, chờ xong) |
| `pa_create_request.json` | `PA CREATE REQUEST` (chỉ tạo yêu cầu, lịch tự chạy, không gắn trigger) |
| `pa_sys_resume_synapse.json` | `PA SYS RESUME SYNAPSE` (bật Synapse, chờ đến khi `Online`, quá 15 phút thì báo lỗi; tham số `subscriptions`, `resourceGroups`, `servers`, `databases` mặc định trỏ tới `dwhdev`) |
| `pa_sys_pause_synapse.json` | `PA SYS PAUSE SYNAPSE` (tạm dừng Synapse, trừ khi có lần chạy PA khác đang nạp; cùng 4 tham số) |
| `pa_sde_master.json` | `PA SDE MASTER` |
| `pa_sde_job.json` | `PA SDE JOB` |
| `pa_sde_excel_job.json` | `PA SDE EXCEL JOB` |
| `pa_sde_excel_cleanup.json` | `PA SDE EXCEL CLEANUP` (tham số `src_path`, `keep_folders` mặc định 30) |
| `pa_sil_master.json` | `PA SIL MASTER` |
| `pa_sil_job.json` | `PA SIL JOB` |
| `tr_pa_daily_00.json` | `TR_PA_DAILY_00`: 8:10, 11:10, 14:10, 16:10, 19:10, lùi 10 phút để tránh giờ tạm dừng Synapse (tạo ở trạng thái Stopped) |
| `tr_pa_daily_30.json` | `TR_PA_DAILY_30`: 4:30, 17:30, 21:30 (tạo ở trạng thái Stopped) |

## Cần có sẵn trên ADF

| Đối tượng | Tên | Dùng cho |
|---|---|---|
| Dataset nguồn | `PA` (tham số `TABLE_SCHEMA`, `TABLE_NAME`) | Copy từ PA App |
| Dataset nguồn Excel | `PA_EXC_EXCEL` (file `PA Excel/dataset/pa_exc_excel.json`, linked service `SBC_Blob_Storage`) | Đọc file Excel, lấy giờ sửa file. **Phải tạo mới** nếu chưa có |
| Dataset thư mục Excel | `PA_EXC_FOLDER` (file `PA Excel/dataset/pa_exc_folder.json`, Binary, cùng linked service) | Copy file vào thư mục ngày; liệt kê, xóa thư mục ngày; linked service cần quyền ghi và xóa. **Phải tạo mới** |
| Dataset đích | `Sql_Server_Dev` (tham số `Schema_Name`, `Table_Name`) | Copy vào STG, Lookup trên Synapse |
| Linked service | `sbcdwddev` | Stored procedure, Script trên Synapse |
| Quyền | Managed identity của ADF | Đọc trạng thái, resume và pause `dwhdev` (`PA SYS RESUME SYNAPSE` dùng cùng cách xác thực với `CR SYS RESUME SYNAPSE` có sẵn) |
| Quyền | Managed identity của ADF trên Power BI | Tenant setting cho service principal gọi API Power BI (Power BI admin bật cho security group chứa managed identity), và quyền **Member** ở workspace chứa dataset |

Trừ `PA_EXC_EXCEL`, `PA_EXC_FOLDER`, các đối tượng này đã có trên ADF (dùng chung với CR), không phải tạo mới.

## Thứ tự tạo trên ADF

1. Synapse đã có: `table/dwh`, `table/adf`, `sp/adf`, `sp/dwh`, và dữ liệu job trong `ADF.PA_JOB`.
2. Tạo pipeline theo thứ tự con trước, cha sau: `PA SYS RESUME SYNAPSE`, `PA SYS PAUSE SYNAPSE`, `PA SYS REFRESH PBI DATASET`, `PA SYS REFRESH PBI`, `PA SDE JOB`, `PA SDE EXCEL JOB`, `PA SDE EXCEL CLEANUP`, `PA SIL JOB`, `PA SDE MASTER`, `PA SIL MASTER`, `PA MASTER PIPELINE`, `PA MANUAL PIPELINE`, `PA CREATE REQUEST`, `PA REFRESH PBI ONLY`.
3. Chạy thử `PA MASTER PIPELINE` bằng Trigger now (trigger chưa Start), kiểm tra `ADF.PA_PIPELINE_RUN`, `ADF.PA_LOG` và `ADF.PA_RUN_REQUEST`.
4. Tạo 2 trigger `TR_PA_DAILY_00`, `TR_PA_DAILY_30`, gắn vào `PA MASTER PIPELINE`, rồi Start và Publish. Tham số `requested_by` điền **1 dấu cách**: để trống thì ADF báo `has no default value`, điền chữ thì pipeline không tạo yêu cầu theo lịch.
   Phải tách 2 trigger vì ADF ghép mọi giờ với mọi phút; để chung sẽ chạy dư 4:00, 8:30...

## Ghi chú

- `RUN_ID` của mọi yêu cầu trong một lần chạy là RunId của `PA MASTER PIPELINE`. Tra lỗi trên ADF Monitor theo RunId này.
- `PA MASTER PIPELINE` có `concurrency = 1`: lần chạy sau chờ lần trước xong mới chạy, để không ghi đè bảng STG.
  Lần chạy kéo dài sang giờ trigger kế tiếp thì lần sau xếp hàng chờ. Báo cáo có số mới khi bước refresh trong lần chạy xong.
- `PA SDE MASTER`, `PA SIL MASTER` cũng có `concurrency = 1`: cancel master mà không chọn **Cancel recursive** thì pipeline con còn chạy tiếp, lần chạy sau chờ nó xong mới nạp.
- **Cancel:** ADF không chạy thêm activity nào nên yêu cầu còn `RUNNING`; lần chạy master kế tiếp chuyển ngay sang `CANCELLED`, tạo yêu cầu mới và chạy luôn. Bước tạm dừng Synapse cũng không chạy khi bị cancel, Synapse vẫn bật đến khi có lần chạy sau kết thúc.
- `PA SYS RESUME SYNAPSE` kiểm tra lại trạng thái mỗi 30 giây đến khi `Online` rồi mới cho chạy bước tiếp, kể cả khi Synapse đang `Pausing` hoặc `Resuming`. Không dùng `CR SYS RESUME SYNAPSE` vì pipeline đó không chờ trong 2 trạng thái này và gọi API `2014-04-01` đã hết hạn hỗ trợ (30/06/2026).
  Đổi sang môi trường khác thì sửa giá trị mặc định của 4 tham số.
- Cuối lần chạy theo lịch, cuối `PA MANUAL PIPELINE` và cuối `PA CREATE REQUEST`, `PA SYS PAUSE SYNAPSE` tạm dừng Synapse ngay, **không xét truy vấn của người khác**: truy vấn đang chạy của Power BI, CR, SSMS sẽ bị hủy. Chỉ để nguyên khi `ADF.PA_PIPELINE_RUN` còn dòng `RUNNING` (có lần chạy PA khác đang nạp).
  Tạm dừng lỗi thì chỉ `PA SYS PAUSE SYNAPSE` báo Failed trên Monitor, lần nạp dữ liệu vẫn thành công.
- **Power BI:** dataset Import, refresh trong lần chạy nên Synapse chắc chắn đang bật. **Phải tắt lịch refresh trên Power BI Service** của các dataset này: lịch đó chạy lúc Synapse đã tắt sẽ lỗi và vẫn tính vào giới hạn.
  Workspace Pro giới hạn 8 lần refresh / ngày mỗi dataset, 8 lần chạy theo lịch đã dùng hết. Chạy tay có refresh thì vượt giới hạn; muốn chừa chỗ thì đặt `refresh_pbi` = `false` ở trigger của 1 khung giờ.
  Refresh lỗi thì dữ liệu trong Synapse vẫn đủ và Synapse vẫn được tắt; `PA MASTER PIPELINE` báo Failed, `ADF.PA_PIPELINE_RUN.MESSAGE` ghi `Lỗi refresh Power BI: ...`. Refresh lại bằng `PA REFRESH PBI ONLY`.
- Pipeline khác (CR) dùng chung `dwhdev`: đang chạy lúc PA kết thúc thì sẽ bị lỗi, cần xếp lịch tránh nhau.
- `PA SDE JOB` ghép cột theo tên: tên cột kết quả `SRC_QUERY` phải trùng tên cột bảng STG, trừ khi job có khai `ADF.PA_JOB_COLUMN`. `PA SDE EXCEL JOB` luôn ghép theo `ADF.PA_JOB_COLUMN`.
- Tham số `translator` là JSON mapping do `ADF.PA_GET_RUN_JOBS` dựng. Lần chạy thử đầu cần xác nhận: job không khai mapping (`{"type":"TabularTranslator"}`) vẫn ghép theo tên như trước; mapping `ordinal` chạy đúng với nguồn Excel.
- **Chạy tay:** mở `PA MANUAL PIPELINE` → Add trigger → **Trigger now** → nhập tham số, xem [README](../README.md) mục 5.1.
  Khi tự chạy `PA MASTER PIPELINE`, `requested_by` để trống hoặc điền 1 dấu cách; giá trị khác do `PA MANUAL PIPELINE` điền.
  `PA MASTER PIPELINE` đang bận thì lần gọi từ `PA MANUAL PIPELINE` xếp hàng chờ; được chạy nhiều `PA MANUAL PIPELINE` cùng lúc, các lần gọi master vẫn chạy lần lượt.
- **Chạy lại job lỗi:** dùng `PA MANUAL PIPELINE`, hoặc tạo yêu cầu tay trong `ADF.PA_RUN_REQUEST` rồi Trigger now (hoặc chờ lần trigger sau).
  Không dùng **Rerun** / **Rerun from failed activity** trên ADF Monitor: RunId mới, yêu cầu FAILED không quay về PENDING
  nên không job nào chạy lại (Rerun from failed activity còn bỏ qua Prepare; `ADF.PA_SET_PIPELINE_RUN` tự tạo dòng log thiếu).
- **Không Debug khi trigger đang Started.** Debug không bị giới hạn concurrency; 2 lần chạy song song có thể cùng ghi 1 bảng STG, và lần chạy sau đánh dấu `CANCELLED` yêu cầu đang chạy của lần trước. Debug xong hoặc đã cancel Debug rồi mới Trigger now.
  `ADF.PA_GET_RUN_JOBS` chỉ nhận yêu cầu còn PENDING và chỉ trả yêu cầu mang RunId của mình, nhưng không chặn tuyệt đối.
  Khi trigger đang bật, chạy tay bằng **Trigger now** (tuân concurrency = 1).
- Quy tắc cấu hình job và yêu cầu: xem [`../rules`](../rules).
