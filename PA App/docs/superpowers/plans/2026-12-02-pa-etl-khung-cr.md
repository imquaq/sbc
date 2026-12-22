# PA ETL theo mô hình 2 (metadata-driven + SDE/SIL theo khung CR) – Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Viết lại quy trình nạp dữ liệu PA App theo mô hình 2: bảng cấu hình job `ADF.PA_JOB` điều khiển 2 giai đoạn **SDE** (Copy câu truy vấn PA App → STG) và **SIL** (proc merge STG → DWH), quản lý theo lô của khung ETL Sabeco (mã lô, log chung, Finalize, refresh Power BI); thay 3 pipeline viết tay `PA_CP_MasterData`, `PA_CP_Monthly`, `PA_CP_Daily`.

**Architecture:**
```
PA MASTER PIPELINE (tham số groups, stages, Cycle, FromDate, ToDate)
  Start_Synapse → Start_Batch → Set_Batch_ID
  → PA SDE MASTER : Lookup ADF.PA_JOB (STAGE_GROUP='SDE', LOAD_GROUP ∈ groups) → ForEach(4) → PA SDE JOB (Copy SRC_QUERY → TGT_TABLE)
  → PA SIL MASTER : Lookup ADF.PA_JOB (STAGE_GROUP='SIL', LOAD_GROUP ∈ groups) → ForEach(4) → PA SIL JOB (exec PROC_NAME)
  → Refresh_PBI → Finalize_Success
  lỗi ở bước nào → Finalize_Fail_<bước> → Fail_<bước>
```
SIL chỉ chạy khi **toàn bộ** SDE thành công (cả lô nhất quán, giống CR). `stages = "SIL"` cho phép chạy lại riêng SIL từ dữ liệu STG còn giữ, không đọc lại PA App. 13 proc merge, 13 bảng STG/DWH, 13 câu truy vấn và `ETL.PA_Pipeline_History` giữ nguyên.

**Tech Stack:** Azure Data Factory (JSON pipeline/trigger), Azure Synapse Dedicated SQL Pool (T-SQL), Node.js ≥ 20 (`node:test`, không thêm package), PowerShell + ScriptDom (Azure Data Studio) kiểm tra cú pháp SQL.

**Spec:** Không có spec riêng. Nguồn yêu cầu: hội thoại 2026-12-02 → 2026-12-03 (chọn khung CR, bảng job riêng `ADF.PA_JOB` trong thư mục `v2`, cột `SRC_TABLE`, tách SDE/SIL, "mô hình 2"); khung CR: `Pipelines/cr_master_pipeline.json`, `cr_sde_master.json`, `cr_sde_if.json`; hiện trạng PA: `Sql/sbcdev/README.md`, `Sql/sbcdev/{table,sp,query,pipeline}/`.

## Global Constraints

- Toàn bộ phần mới nằm trong `v2/` (`v2/table`, `v2/pipeline`, `v2/tools`, `v2/README.md`). `Sql/sbcdev` chỉ được đọc (nguồn câu truy vấn, proc merge), trừ Task 7 xóa pipeline cũ.
- Không tạo/sửa đối tượng nào trên CSDL PA App; câu truy vấn chạy bằng tài khoản chỉ đọc qua dataset `PA` (tham số `TABLE_SCHEMA`, `TABLE_NAME`).
- Synapse: proc không có tham số mặc định; mỗi `SET` một biến; `INSERT` một dòng mỗi lệnh; file SQL kết thúc bằng `GO`, chạy lại nhiều lần không lỗi.
- Không sửa `Sql/sbcdev/sp/*.sql`, `Sql/sbcdev/table/01..13`, `Sql/sbcdev/query/**`.
- Linked service Synapse PA: `sbcdwddev`; dataset đích `Sql_Server_Dev` (tham số `Schema_Name`, `Table_Name`). Activity gọi `ADF.PROC_ETL_*` dùng linked service trỏ tới database chứa schema `ADF` (xác nhận ở Task 1; mặc định `sbcdwddev`).
- Bảng job: `ADF.PA_JOB` (file `v2/table/adf/01_ADF_PA_Job.sql`). Không ghi vào `ADF.ETL_JOB` của CR.
- Cột `ADF.PA_JOB`: `JOB_ID INT NOT NULL, JOB_NAME NVARCHAR(100) NOT NULL, JOB_DESC NVARCHAR(500) NULL, STAGE_GROUP NVARCHAR(10) NOT NULL, LOAD_GROUP NVARCHAR(20) NOT NULL, JOB_ORDER INT NOT NULL, SRC_QUERY NVARCHAR(MAX) NULL, SRC_TABLE NVARCHAR(128) NULL, TGT_TABLE NVARCHAR(128) NOT NULL, PROC_NAME NVARCHAR(128) NULL, IS_ACTIVE_FLG BIT NOT NULL, UPDATED_AT DATETIME2(0) NOT NULL`, `ROUND_ROBIN, HEAP`.
- Quy ước dòng job (bảng số NN, tên `<Name>`):

  | | SDE | SIL |
  |---|---|---|
  | JOB_ID | `9000 + NN` | `9100 + NN` |
  | JOB_NAME | `SDE_PA_<Name>` | `SIL_PA_<Name>` |
  | SRC_QUERY | câu truy vấn có token | NULL |
  | SRC_TABLE | NULL | `STG.PA_<Name>` |
  | TGT_TABLE | `STG.PA_<Name>` | `DWH.PA_<Name>` |
  | PROC_NAME | NULL | `[ETL].[Merge_PA_<Name>]` |
- LOAD_GROUP: `MASTER` = 01, 02, 05, 07; `MONTHLY` = 04, 06, 08, 09; `DAILY` = 03, 10, 11, 12, 13. JOB_ORDER = NN.
- Token: `@{pipeline().parameters.X}` → `{X}`, X ∈ {Cycle, FromDate, ToDate}. Giá trị rỗng giữ ý nghĩa hiện tại (Cycle rỗng = tháng hiện tại; FromDate/ToDate rỗng = 7 ngày gần nhất), logic mặc định nằm trong câu truy vấn.
- Lọc nhóm trong SQL Lookup: `CHARINDEX(',' + LOAD_GROUP + ',', ',' + '@{pipeline().parameters.groups}' + ',') > 0`.
- Ghi log qua `[ADF].[PROC_ETL_LOG_MESSAGE]`, `pSTAGE_GROUP = 'PA_' + STAGE_GROUP` (`PA_SDE` / `PA_SIL`), `pJOB_ID = JOB_ID`, `pJOB_NAME = JOB_NAME`.
- Copy: `preCopyScript = TRUNCATE TABLE <TGT_TABLE>`; không khai báo `mappings` (423/423 mapping hiện tại trùng tên); `typeConversion: true`, `allowDataTruncation: true`; `queryTimeout 02:00:00`.
- Mọi nhánh lỗi kết thúc bằng activity `Fail` (lần chạy hiện Failed trên ADF Monitor).
- ID workspace/dataset Power BI là tham số, không viết cứng. `pause_dwh_after_finish` default **0**. `concurrency: 1` cho `PA MASTER PIPELINE`.
- Thư mục không phải git repo: thay bước commit bằng backup `<file>.bak_YYYYMMDD` trước khi sửa file đã có.

## Review Focus

1. **Một job SDE lỗi** → các job SDE khác chạy xong, `PA SDE MASTER` Failed, SIL **không** chạy (DWH của cả 13 bảng giữ nguyên), Finalize chạy, master Failed. Test Task 5 (dependency SIL ← SDE Succeeded) + kiểm tra thật Task 6.
2. **Chạy riêng SIL (`stages = "SIL"`) khi STG đang rỗng hoặc là dữ liệu cũ** → proc merge nhóm MASTER đã chặn STG rỗng (THROW 50001); nhóm theo kỳ chỉ xóa mềm trong phạm vi STG. README ghi rõ chỉ chạy riêng SIL ngay sau một lần SDE thành công. Test Task 5: `stages` default `"SDE,SIL"`.
3. **Câu truy vấn có dấu nháy đơn / Unicode** khi sinh seed → seed hỏng. Test Task 2: round-trip 13 câu truy vấn.
4. **Tham số chạy tay sai định dạng** (`Cycle = 2026-11`, `FromDate > ToDate`) → câu truy vấn lỗi, log ERROR có JOB_NAME, lô được Finalize, không treo. Kiểm tra thật Task 6.
5. **`CR MASTER PIPELINE` pause Synapse khi PA đang chạy** (hoặc ngược lại) → PA mặc định không pause; test Task 5 default `pause_dwh_after_finish = 0`; Task 1 xác nhận lịch CR để đặt giờ trigger PA không trùng.

---

## File Structure

| File | Trách nhiệm |
|---|---|
| `v2/table/adf/01_ADF_PA_Job.sql` (sửa) | Bảng `ADF.PA_JOB` theo cột ở Global Constraints |
| `v2/tools/build_pa_jobs.js` (tạo) | Đọc `Sql/sbcdev/query/**`, sinh `v2/table/02_ETL_PA_Job_Seed.sql` (26 dòng) |
| `v2/table/02_ETL_PA_Job_Seed.sql` (sinh ra) | Nạp 13 job SDE + 13 job SIL, chạy lại được |
| `v2/pipeline/pa_sde_job.json` | 1 job SDE: log → Copy → log; lỗi → log → Fail |
| `v2/pipeline/pa_sil_job.json` | 1 job SIL: log → proc merge → log; lỗi → log → Fail |
| `v2/pipeline/pa_sde_master.json`, `pa_sil_master.json` | Lookup job theo giai đoạn + nhóm → ForEach → job pipeline |
| `v2/pipeline/pa_master_pipeline.json` | Lô: Resume → Start Batch → SDE → SIL → Refresh PBI → Finalize |
| `v2/pipeline/pa_tr_daily.json`, `pa_tr_monthly_close.json` | Trigger hằng ngày, chốt tháng trước |
| `v2/tools/test/*.test.js` | Test sinh seed, test cấu trúc JSON |
| `v2/tools/parse_sql.ps1` (chuyển từ scratchpad `parse.ps1`) | Kiểm tra cú pháp SQL |
| `v2/tools/cr_framework_check.sql` | Truy vấn xác nhận khung CR (Task 1) |
| `v2/README.md` | Thứ tự triển khai, vận hành, chạy lại |

---

### Task 1: Xác nhận khung CR (gate, không viết pipeline)

**Files:**
- Create: `v2/tools/cr_framework_check.sql`
- Create: `docs/superpowers/plans/2026-12-02-cr-framework-facts.md`

**Interfaces:**
- Produces: tham số thật của `ADF.PROC_ETL_START_BATCH`, `ADF.PROC_ETL_LOG_MESSAGE`; `log_status` mà `CR FINALIZE PIPELINE` chấp nhận; tham số `CR REFRESH PBI DATASET`, `CR SYS RESUME SYNAPSE`; `batch_type` dành cho PA; linked service chứa schema `ADF`; lịch chạy `CR MASTER PIPELINE`; workspace/dataset Power BI của PA.

Giả định đang dùng (suy từ JSON):
- `PROC_ETL_START_BATCH(@pBATCH_TYPE_ID INT)` → 1 dòng, cột `BATCH_ID`.
- `PROC_ETL_LOG_MESSAGE(@pBATCH_ID BIGINT, @pJOB_ID BIGINT, @pJOB_NAME, @pSTAGE_GROUP, @pLOG_STATUS, @pLOG_MESSAGE, @pERROR_CODE, @pERROR_MESSAGE)`, `pLOG_STATUS` ∈ {`INFO`, `ERROR`}; không bắt buộc JOB_ID có trong `ADF.ETL_JOB`.
- `CR FINALIZE PIPELINE(batch_id, log_status, pause_dwh)`, `CR REFRESH PBI DATASET(PBIAppWorkspaceId, PBIDatasetId)`, `CR SYS RESUME SYNAPSE()` không tham số.

- [ ] **Step 1:** Viết `cr_framework_check.sql`: `sys.parameters` của 2 proc; `OBJECT_DEFINITION` (hoặc `sp_helptext`) của 2 proc; `SELECT DISTINCT LOG_STATUS` từ bảng log mà proc ghi vào.
- [ ] **Step 2:** Sabeco chạy script; export JSON `CR FINALIZE PIPELINE`, `CR REFRESH PBI DATASET`, `CR SYS RESUME SYNAPSE` vào `Pipelines/`; cho biết lịch trigger CR, `batch_type` cho PA, workspace/dataset Power BI PA.
- [ ] **Step 3:** Ghi kết quả vào file facts, đối chiếu từng giả định. **Gate:** khác giả định thì sửa Global Constraints và Task 3–5 trước khi làm tiếp.

---

### Task 2: Bảng `ADF.PA_JOB` + script sinh seed 26 job

**Files:**
- Modify: `v2/table/adf/01_ADF_PA_Job.sql` (thêm `STAGE_GROUP`; `SRC_QUERY`, `SRC_TABLE` cho phép NULL; `MERGE_PROC` → `PROC_NAME` NULL; header comment cập nhật quy ước SDE/SIL)
- Create: `v2/tools/build_pa_jobs.js`, `v2/tools/parse_sql.ps1`
- Create (sinh ra): `v2/table/02_ETL_PA_Job_Seed.sql`
- Test: `v2/tools/test/build_pa_jobs.test.js`

**Interfaces:**
- Produces:
  - `loadJobs(queryDir: string): Job[]` và `renderSeed(jobs: Job[]): string`; chạy `node v2/tools/build_pa_jobs.js` → ghi `v2/table/02_ETL_PA_Job_Seed.sql` (đọc `Sql/sbcdev/query`).
  - `Job = { jobId: number, jobName: string, jobDesc: string, stageGroup: 'SDE'|'SIL', loadGroup: 'MASTER'|'MONTHLY'|'DAILY', jobOrder: number, srcQuery: string|null, srcTable: string|null, tgtTable: string, procName: string|null }` theo bảng quy ước ở Global Constraints.
  - File `query/<NhomX>/<NN>_<Name>.sql`; `loadGroup`: `Nhom1_DanhMucTinh`→MASTER, `Nhom3_TheoThang`→MONTHLY, `Nhom4_GiaoDichTheoNgay`→DAILY, thư mục khác → throw có tên thư mục. `jobDesc` = dòng đầu comment header của file query.
  - Seed: mỗi job `DELETE FROM ADF.PA_JOB WHERE JOB_ID = <id>;` rồi `INSERT INTO ADF.PA_JOB (...) VALUES (...);` một dòng, `IS_ACTIVE_FLG = 1`, `UPDATED_AT = SYSDATETIME()`, chuỗi `N'...'` nhân đôi `'`, NULL viết `NULL`; mỗi job một khối kết thúc `GO`.

- [ ] **Step 1: Viết test thất bại** (`node:test`, `node:assert/strict`)

```js
test('26 job, đúng giai đoạn và nhóm', () => {
  const jobs = loadJobs(QUERY_DIR);
  assert.equal(jobs.length, 26);
  const ids = (st, g) => jobs.filter(j => j.stageGroup === st && j.loadGroup === g).map(j => j.jobId).sort();
  assert.deepEqual(ids('SDE', 'MASTER'), [9001, 9002, 9005, 9007]);
  assert.deepEqual(ids('SIL', 'MONTHLY'), [9104, 9106, 9108, 9109]);
  assert.deepEqual(ids('SDE', 'DAILY'), [9003, 9010, 9011, 9012, 9013]);
  const sde = jobs.find(j => j.jobId === 9003), sil = jobs.find(j => j.jobId === 9103);
  assert.deepEqual([sde.jobName, sde.srcTable, sde.tgtTable, sde.procName], ['SDE_PA_Survey', null, 'STG.PA_Survey', null]);
  assert.deepEqual([sil.jobName, sil.srcQuery, sil.srcTable, sil.tgtTable, sil.procName],
    ['SIL_PA_Survey', null, 'STG.PA_Survey', 'DWH.PA_Survey', '[ETL].[Merge_PA_Survey]']);
});
test('token đã thay', () => {
  for (const j of loadJobs(QUERY_DIR).filter(j => j.stageGroup === 'SDE')) {
    assert.ok(!j.srcQuery.includes('@{'), j.jobName);
    if (j.loadGroup === 'MONTHLY') assert.ok(j.srcQuery.includes("'{Cycle}'"));
    if (j.loadGroup === 'DAILY') assert.ok(j.srcQuery.includes("'{FromDate}'") && j.srcQuery.includes("'{ToDate}'"));
    if (j.loadGroup === 'MASTER') assert.ok(!/\{(Cycle|FromDate|ToDate)\}/.test(j.srcQuery));
  }
});
test('seed round-trip và 1 dòng mỗi INSERT', () => {
  const jobs = loadJobs(QUERY_DIR), seed = renderSeed(jobs);
  for (const j of jobs.filter(j => j.srcQuery)) assert.ok(seed.includes("N'" + j.srcQuery.replace(/'/g, "''") + "'"), j.jobName);
  assert.equal((seed.match(/INSERT INTO ADF\.PA_JOB /g) || []).length, 26);
  assert.ok(!/ADF\.ETL_JOB/.test(seed));
});
test('thư mục nhóm lạ thì báo lỗi', () => { assert.throws(() => loadJobs(tmpDirWith('Nhom9_X/99_PA_X.sql')), /Nhom9_X/); });
```

- [ ] **Step 2:** `node --test v2/tools/test/` → FAIL (`Cannot find module`).
- [ ] **Step 3:** Sửa `01_ADF_PA_Job.sql`; viết `build_pa_jobs.js` (đọc UTF-8, bỏ BOM, regex `/@\{pipeline\(\)\.parameters\.(Cycle|FromDate|ToDate)\}/g` → `{$1}`, giữ nguyên phần còn lại).
- [ ] **Step 4:** `node --test v2/tools/test/` → PASS; `node v2/tools/build_pa_jobs.js` → tạo file 02.
- [ ] **Step 5:** Chuyển scratchpad `parse.ps1` thành `v2/tools/parse_sql.ps1 -Path <file>`; chạy cho file 01, 02 → không có dòng `LOI`.

---

### Task 3: Pipeline job `PA SDE JOB` và `PA SIL JOB`

**Files:**
- Create: `v2/pipeline/pa_sde_job.json`, `v2/pipeline/pa_sil_job.json`
- Test: `v2/tools/test/pipelines.test.js` (tạo helper `loadPipeline(file)`, `validate(p)`; task sau thêm test)

**Interfaces:**
- Consumes: Task 1 (`PROC_ETL_LOG_MESSAGE`, linked service `ADF`).
- Produces:
  - `PA SDE JOB` tham số (string): `batch_id, job_id, job_name, stage_group, src_query, tgt_table`. Activities: `Log_Start` (INFO) → `Copy_To_Staging` (source `SqlServerSource`, `sqlReaderQuery = @pipeline().parameters.src_query`, dataset `PA`; sink `SqlServerSink`, `preCopyScript = @concat('TRUNCATE TABLE ', pipeline().parameters.tgt_table)`, dataset `Sql_Server_Dev` với `Schema_Name = @split(pipeline().parameters.tgt_table,'.')[0]`, `Table_Name = @split(...)[1]`) → `Log_Success` (INFO, có `rowsCopied` của Copy); `Copy` Failed → `Log_Error` (ERROR, message cắt 3900 ký tự như `Sql/sbcdev/pipeline/pa_cp_daily.json`) → `Fail_Copy` (errorCode `PA_SDE`).
  - `PA SIL JOB` tham số (string): `batch_id, job_id, job_name, stage_group, proc_name`. Activities: `Log_Start` → `Run_Proc` (SqlServerStoredProcedure, `storedProcedureName = @pipeline().parameters.proc_name`, `PipelineRunId = @pipeline().RunId`, linked service `sbcdwddev`, retry 1) → `Log_Success`; `Run_Proc` Failed → `Log_Error` → `Fail_Proc` (errorCode `PA_SIL`).

- [ ] **Step 1: Viết test thất bại.** `validate(p)` trả mảng lỗi khi: `dependsOn.activity` không tồn tại; `pipeline().parameters.X` không khai báo; có GUID (`/[0-9a-f]{8}-[0-9a-f]{4}-/i`); activity có nhánh `Failed` không dẫn tới `Fail` (trực tiếp hoặc qua 1 activity với `Completed`). Test: cả 2 file `validate` rỗng; SDE Copy không có `translator.mappings`, `preCopyScript` chứa `TRUNCATE TABLE`; SIL `storedProcedureName` là expression từ `proc_name`; mỗi file đúng 1 activity `Fail`.
- [ ] **Step 2:** `node --test v2/tools/test/` → FAIL.
- [ ] **Step 3:** Viết 2 file JSON (thụt 4 space như file hiện có).
- [ ] **Step 4:** `node --test v2/tools/test/` → PASS.

---

### Task 4: Pipeline giai đoạn `PA SDE MASTER` và `PA SIL MASTER`

**Files:**
- Create: `v2/pipeline/pa_sde_master.json`, `v2/pipeline/pa_sil_master.json`
- Test: `v2/tools/test/pipelines.test.js` (thêm)

**Interfaces:**
- Consumes: Task 2 (dữ liệu `ADF.PA_JOB`), Task 3.
- Produces:
  - `PA SDE MASTER` tham số `batch_id, groups, Cycle, FromDate, ToDate`. `Get_Jobs` (Lookup, `firstRowOnly: false`):
    ```sql
    SELECT JOB_ID, JOB_NAME, STAGE_GROUP, SRC_QUERY, TGT_TABLE
    FROM ADF.PA_JOB
    WHERE STAGE_GROUP = 'SDE' AND IS_ACTIVE_FLG = 1
      AND CHARINDEX(',' + LOAD_GROUP + ',', ',' + '@{pipeline().parameters.groups}' + ',') > 0
    ORDER BY JOB_ORDER
    ```
    → `ForEach_Job` (`isSequential: false`, `batchCount: 4`) → ExecutePipeline `PA SDE JOB` (`waitOnCompletion: true`), `stage_group = @concat('PA_', item().STAGE_GROUP)`, `src_query = @replace(replace(replace(item().SRC_QUERY,'{Cycle}',pipeline().parameters.Cycle),'{FromDate}',pipeline().parameters.FromDate),'{ToDate}',pipeline().parameters.ToDate)`.
  - `PA SIL MASTER` tham số `batch_id, groups`. Lookup giống trên với `STAGE_GROUP = 'SIL'`, lấy `JOB_ID, JOB_NAME, STAGE_GROUP, PROC_NAME` → ForEach (`batchCount: 4`) → `PA SIL JOB`.
  - Cả hai: `Get_Jobs` Failed → `Fail_Lookup`; `ForEach_Job` Failed → `Fail_Stage` (message `@concat('Giai đoạn ', <SDE|SIL>, ' có job lỗi, batch ', batch_id)`).

- [ ] **Step 1: Viết test thất bại:** `validate` rỗng; Lookup `firstRowOnly === false`, SQL chứa `STAGE_GROUP = 'SDE'` (hoặc `'SIL'`), `IS_ACTIVE_FLG = 1`, `CHARINDEX`; ForEach `isSequential === false`, `batchCount === 4`; SDE thay đủ 3 token.
- [ ] **Step 2:** Chạy test → FAIL.
- [ ] **Step 3:** Viết 2 file JSON.
- [ ] **Step 4:** Chạy test → PASS.

---

### Task 5: `PA MASTER PIPELINE` + trigger

**Files:**
- Create: `v2/pipeline/pa_master_pipeline.json`, `v2/pipeline/pa_tr_daily.json`, `v2/pipeline/pa_tr_monthly_close.json`
- Test: `v2/tools/test/pipelines.test.js` (thêm)

**Interfaces:**
- Consumes: Task 1 (`batch_type`, tham số Finalize/Refresh/Resume), Task 4.
- Produces: `PA MASTER PIPELINE`, `concurrency: 1`, tham số: `batch_type` (int, từ Task 1), `pause_dwh_after_finish` (int, default 0), `groups` (default `"MASTER,DAILY,MONTHLY"`), `stages` (default `"SDE,SIL"`), `Cycle`, `FromDate`, `ToDate`, `PBIAppWorkspaceId`, `PBIDatasetId` (string, default `""`); biến `batch_id`.
  - Thành công: `Start_Synapse` (`CR SYS RESUME SYNAPSE`) → `Start_Batch` (Lookup `[ADF].[PROC_ETL_START_BATCH]`) → `Set_Batch_ID` → `Run_SDE` (IfCondition `@contains(split(pipeline().parameters.stages, ','), 'SDE')` → `PA SDE MASTER`) → `Run_SIL` (IfCondition `'SIL'` → `PA SIL MASTER`) → `Refresh_PBI` (IfCondition `PBIDatasetId` khác rỗng → `CR REFRESH PBI DATASET`) → `Finalize_Success` (`CR FINALIZE PIPELINE`, `log_status 'INFO'`).
  - Lỗi: `Start_Synapse`/`Start_Batch`/`Set_Batch_ID` → `Fail_Start` (chưa có lô). `Run_SDE`, `Run_SIL`, `Refresh_PBI` mỗi bước một cặp `Finalize_Fail_<Bước>` (log_status theo Task 1, mặc định `ERROR`) → `Fail_<Bước>` (ADF `dependsOn` là AND nên không gộp được một Finalize chung).
  - `pa_tr_daily.json`: ScheduleTrigger hằng ngày 05:00 `SE Asia Standard Time` (điều chỉnh theo lịch CR ở Task 1), tham số mặc định.
  - `pa_tr_monthly_close.json`: ngày 2 hằng tháng 06:00, `groups = "MONTHLY"`, `Cycle = @formatDateTime(addToTime(trigger().scheduledTime, -1, 'Month'), 'yyyyMM')`.

- [ ] **Step 1: Viết test thất bại:** `validate` rỗng; default `pause_dwh_after_finish === 0`, `stages === 'SDE,SIL'`; `Run_SIL` phụ thuộc `Run_SDE` Succeeded; `Finalize_Success` phụ thuộc `Refresh_PBI` Succeeded; có `Fail` cho mỗi nhánh lỗi; không GUID; trigger tháng `groups === 'MONTHLY'`, Cycle chứa `-1, 'Month'`.
- [ ] **Step 2:** Chạy test → FAIL.
- [ ] **Step 3:** Viết 3 file JSON.
- [ ] **Step 4:** Chạy test → PASS.

---

### Task 6: Triển khai Dev, chạy song song với pipeline cũ

**Files:**
- Create: `v2/README.md` (thứ tự: `v2/table/01` → `02` → import 6 pipeline theo thứ tự job → giai đoạn → master → 2 trigger; cách chạy lại theo `groups`/`stages`/tham số; câu xem log theo batch; cách tắt job)

- [ ] **Step 1:** Synapse Dev: chạy `v2/table/adf/01_ADF_PA_Job.sql`, `02_ETL_PA_Job_Seed.sql`. `SELECT STAGE_GROUP, LOAD_GROUP, COUNT(*) FROM ADF.PA_JOB GROUP BY STAGE_GROUP, LOAD_GROUP` → SDE/SIL mỗi bên MASTER 4, MONTHLY 4, DAILY 5. Chạy lại file 02 → vẫn 26 dòng.
- [ ] **Step 2:** Import 6 pipeline lên ADF Dev (chưa bật trigger). Debug `PA MASTER PIPELINE` mặc định → Succeeded; log batch có Start/Done cho 26 job; `ETL.PA_Pipeline_History` có 13 dòng Succeeded.
- [ ] **Step 3:** Chạy pipeline cũ `PA_CP_*` cùng tham số; so `COUNT(*)` và tổng cột số 13 bảng DWH → bằng nhau.
- [ ] **Step 4 (Review Focus 1, 2, 4):** (a) tắt quyền / sửa tạm `TGT_TABLE` một job SDE sai tên → SDE Failed, SIL không chạy, DWH không đổi, Finalize chạy, master Failed; hoàn tác. (b) `stages = "SIL"` ngay sau lần chạy thành công → Succeeded, không có Copy nào. (c) `Cycle = 2026-11`, `groups = MONTHLY` → log ERROR có JOB_NAME, master Failed. (d) `IS_ACTIVE_FLG = 0` cho mọi job DAILY, `groups = DAILY` → Succeeded, 0 job; bật lại.
- [ ] **Step 5:** Viết `v2/README.md`.

---

### Task 7: Chuyển hẳn sang quy trình mới

**Files:**
- Delete: `Sql/sbcdev/pipeline/pa_cp_masterdata.json`, `pa_cp_monthly.json`, `pa_cp_daily.json`
- Modify: `Sql/sbcdev/README.md` (trỏ sang `v2/README.md`; ghi chú: sửa câu truy vấn thì chạy lại `node v2/tools/build_pa_jobs.js` + `v2/table/02_ETL_PA_Job_Seed.sql`)

- [ ] **Step 1 (gate):** Sabeco xác nhận kết quả Task 6 Step 3; bật 2 trigger mới, tắt trigger cũ; theo dõi ít nhất 3 ngày Succeeded liên tiếp.
- [ ] **Step 2:** Backup rồi xóa 3 file pipeline cũ và pipeline cũ trên ADF.
- [ ] **Step 3:** `node --test v2/tools/test/` → PASS.

---

## Ngoài phạm vi

- Sửa pipeline CR (không Fail, `log_status INFO`, `JOB_ORDER` không có hiệu lực).
- Vùng Landing Parquet (mô hình 3), sao chép bảng gốc (mô hình 4), CDC (mô hình 5).
- Cảnh báo email (dùng Azure Monitor alert "pipeline failed", hoạt động nhờ activity `Fail`).
- Cập nhật file Excel đề xuất.
