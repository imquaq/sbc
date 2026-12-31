// Tạo lại thư mục bàn giao (Ban_giao_PA_App_PA_Excel) từ PA App/sabeco và PA Excel.
// Chạy sau mỗi lần sửa nguồn:  node "PA App/sabeco/tools/dong_bo_ban_giao.js"
// Không sửa tay trong thư mục bàn giao: 4 thư mục 01_ - 04_ và README.md bị xóa và tạo lại mỗi lần chạy.
const fs = require("fs"), path = require("path");
const ROOT = path.resolve(__dirname, "../../.."), A = ROOT + "/PA App/sabeco/", X = ROOT + "/PA Excel/", H = ROOT + "/Ban_giao_PA_App_PA_Excel/";
const WORD = "Tai_lieu_trien_khai_PA_App_PA_Excel.docx";
const D = "01_Tai_lieu/", CM = "02_Synapse/1_Cai_moi/", NC = "02_Synapse/2_Nang_cap/", VH = "02_Synapse/3_Van_hanh/", DS = "03_ADF/1_Dataset/", PL = "03_ADF/2_Pipeline/", TG = "03_ADF/3_Trigger/", SA = "04_Ma_nguon/PA_App/", SX = "04_Ma_nguon/PA_Excel/";

/* Thứ tự chạy = thứ tự trong danh sách, file đích được đánh số theo đó */
const CAI_MOI = [
  [A + "script/00a_Create_Tables.sql", "PA_App_Create_Tables.sql", "**Xóa và tạo lại** 13 cặp bảng PA App và 5 bảng điều khiển `ADF.PA_*`"],
  [A + "script/00b_Create_Procs.sql", "PA_App_Create_Procs.sql", "13 proc merge, 9 proc điều khiển và ghi log"],
  [A + "script/00c_Create_Views.sql", "PA_App_Create_Views.sql", "15 view PA App"],
  [A + "script/01_ADF_PA_Job_Seed.sql", "ADF_PA_Job_Seed.sql", "26 job PA App"],
  [A + "script/02_ADF_PA_Job_PrevMonth_Seed.sql", "ADF_PA_Job_PrevMonth_Seed.sql", "6 job chốt tháng trước"],
  [X + "script/00a_Create_Tables.sql", "PA_Excel_Create_Tables.sql", "**Xóa và tạo lại** 15 cặp bảng `PA_EXC_*`"],
  [X + "script/00b_Create_Procs.sql", "PA_Excel_Create_Procs.sql", "15 proc merge Excel"],
  [X + "script/00c_Create_Views.sql", "PA_Excel_Create_Views.sql", "15 view Excel"],
  [A + "script/03_ADF_PA_Job_Excel_Seed.sql", "ADF_PA_Job_Excel_Seed.sql", "30 job Excel, 218 dòng mapping cột (**xóa và nạp lại**)"]];
const NANG_CAP = [
  [A + "script/update/20261229_ADF_PA_JOB_RUN_REQUEST_file_key.sql", "ADF_PA_JOB_RUN_REQUEST_file_key.sql", "Thêm cột để chỉ nạp Excel khi file thay đổi"],
  [A + "script/00b_Create_Procs.sql", "PA_App_Create_Procs.sql", "Tạo lại proc bản mới nhất (cùng nội dung file `02` của bản cài mới)"],
  [A + "script/update/20261229_PA_EXC_ShareOfTableTarget_M09.sql", "PA_EXC_ShareOfTableTarget_M09.sql", "Thêm chỉ tiêu SOT tháng 9 (job 28 / 128). Tạo lại đúng bảng này nên phải chạy job 28 sau đó"]];
const PIPELINE = ["pa_sys_resume_synapse", "pa_sys_pause_synapse", "pa_sde_job", "pa_sde_excel_job", "pa_sde_excel_cleanup", "pa_sil_job", "pa_sde_master", "pa_sil_master", "pa_master_pipeline", "pa_manual_pipeline", "pa_create_request"];
const no = i => String(i + 1).padStart(2, "0") + "_", ls = d => fs.readdirSync(d);
const dich = (f, ds, thu) => thu + no(ds.findIndex(d => d[0] === f)) + ds.find(d => d[0] === f)[1], cm = f => dich(f, CAI_MOI, CM);

for (const f of ls(A + "pipeline")) if (/^pa_.*\.json$/.test(f) && !PIPELINE.includes(f.slice(0, -5))) throw Error("Chưa xếp thứ tự trong PIPELINE: " + f);
for (const f of ls(A + "script/update")) if (/\.sql$/.test(f) && !NANG_CAP.some(d => d[0].endsWith("/" + f))) throw Error("Chưa xếp thứ tự trong NANG_CAP: " + f);

const ra = {}; // đường dẫn đích -> nội dung
const chep = (tu, den) => { ra[den] = fs.readFileSync(tu); };
const chepThuMuc = (tu, den) => { for (const f of ls(tu)) fs.statSync(tu + "/" + f).isDirectory() ? chepThuMuc(tu + "/" + f, den + "/" + f) : chep(tu + "/" + f, den + "/" + f); };
const thay = (s, rs) => rs.reduce((t, [a, b]) => t.split(a).join(b), s);

/* SQL: câu chữ nhắc tên script đổi theo tên mới */
const tenSql = [["script/01_ADF_PA_Job_Seed.sql", cm(A + "script/01_ADF_PA_Job_Seed.sql").split("/").pop()], ["script/manual/ADF_PA_Insert_Run_Request.sql", "ADF_PA_Insert_Run_Request.sql"], ["sau khi đã cài 5 script trong thư mục script", "sau khi đã cài các script trong " + CM.slice(0, -1)]];
const sql = (tu, den) => { ra[den] = thay(fs.readFileSync(tu, "utf8"), tenSql); };
CAI_MOI.forEach(d => sql(d[0], cm(d[0])));
NANG_CAP.forEach(d => sql(d[0], dich(d[0], NANG_CAP, NC)));
sql(A + "script/manual/ADF_PA_Insert_Run_Request.sql", VH + "ADF_PA_Insert_Run_Request.sql");
PIPELINE.forEach((f, i) => chep(A + "pipeline/" + f + ".json", PL + no(i) + f + ".json"));
ls(A + "pipeline").filter(f => /^tr_/.test(f)).forEach(f => chep(A + "pipeline/" + f, TG + f));
ls(X + "dataset").forEach(f => chep(X + "dataset/" + f, DS + f));
for (const d of ["query", "table", "sp", "view"]) chepThuMuc(A + d, SA + d);
for (const d of ["table", "sp", "view"]) chepThuMuc(X + d, SX + d);
for (const f of Object.keys(ra)) if (f.startsWith("04_") && f.endsWith(".sql")) ra[f] = thay(ra[f].toString("utf8"), tenSql);
chep(ROOT + "/" + WORD, D + WORD);

/* Tài liệu .md: đổi đường dẫn theo cấu trúc mới */
const duongDan = [
  ...CAI_MOI.map(d => [d[0].startsWith(X) ? "PA Excel/" + d[0].slice(X.length) : d[0].slice(A.length), cm(d[0])]).sort((a, b) => b[0].length - a[0].length),
  ["`PA Excel/script/00a`", "`" + cm(X + "script/00a_Create_Tables.sql") + "`"], ["`script/00a`", "`" + cm(A + "script/00a_Create_Tables.sql") + "`"],
  ["`PA Excel/dataset/", "`" + DS], ["`table/dwh`, `table/adf`, `sp/adf`, `sp/dwh`", "các script trong `" + CM.slice(0, -1) + "`"],
  ["thư mục `query`", "thư mục `" + SA + "query`"], ["trong `query`", "trong `" + SA + "query`"], ["`sp/dwh`", "`" + SA + "sp/dwh`"], ["`sp/adf`", "`" + SA + "sp/adf`"], ["`table/adf`", "`" + SA + "table/adf`"],
  ...PIPELINE.map((f, i) => ["`" + f + ".json`", "`" + no(i) + f + ".json`"])];
const md = (tu, den, them, sua = s => s) => { const g = fs.readFileSync(A + tu, "utf8"), c = g.includes("\r\n"), s = thay(sua(g.replace(/\r\n/g, "\n")), [...them, ...duongDan]); ra[den] = c ? s.replace(/\n/g, "\r\n") : s; };
const doan = (s, tu, den, moi) => { const i = s.indexOf(tu), j = s.indexOf(den, i); if (i < 0 || j < 0) throw Error("Không thấy đoạn: " + tu + " ... " + den); return s.slice(0, i) + moi + s.slice(j); };

ls(A + "rules").forEach(f => md("rules/" + f, D + "Quy_tac/" + f, [["`table/adf/", "`" + SA + "table/adf/"], ["[table/adf/", "[" + SA + "table/adf/"], ["](../table/", "](../../" + SA + "table/"], ["[../README.md]", "[Hướng dẫn sử dụng]"], ["](../README.md)", "](../Huong_dan_su_dung.md)"]]));
md("pipeline/README.md", D + "Huong_dan_pipeline_ADF.md", [["../rules/", "Quy_tac/"], ["../rules", "Quy_tac"], ["[README](../README.md)", "[Hướng dẫn sử dụng](Huong_dan_su_dung.md)"]], s => s.replace(/^- \*\*Refresh Power BI từ ADF \(tạm hoãn.*\n/m, "")); // ghi chú nội bộ, không bàn giao
const bang = (ds, thu) => "| File | Nội dung |\n|---|---|\n" + ds.map(d => `| \`${dich(d[0], ds, thu).split("/").pop()}\` | ${d[2]} |`).join("\n") + "\n";
md("README.md", D + "Huong_dan_su_dung.md", [["[rules/", "[Quy_tac/"], ["](rules/", "](Quy_tac/"], ["[script/manual/", "[" + VH], ["](script/manual/", "](../" + VH], ["(và `02_...` nếu là bảng 09, 11, 12)", "(và `05_...` nếu là bảng 09, 11, 12)"]], s => {
  s = doan(s, "## 1. Thư mục", "### 2.2. PA App", `## 1. Thư mục

Xem [README](../README.md) của thư mục bàn giao.

---

## 2. Cài đặt

### 2.1. Synapse

Chạy lần lượt 9 file trong \`${CM.slice(0, -1)}\` trên database Synapse (linked service \`sbcdwddev\`):

${bang(CAI_MOI, CM)}
> **File \`01\` và \`06\` xóa rồi tạo lại bảng: chạy lại là mất dữ liệu.** File \`01\` xóa mọi bảng PA App và \`ADF.PA_*\` (dữ liệu DWH, cấu hình job, lịch sử yêu cầu chạy, log). File \`06\` chỉ xóa các bảng \`PA_EXC_*\`.
>
> Các file tạo proc (\`02\`, \`07\`) và view (\`03\`, \`08\`) chạy lại bao nhiêu lần cũng được, không ảnh hưởng dữ liệu.

- Trước khi chạy: tắt 2 trigger \`TR_PA_DAILY_00\`, \`TR_PA_DAILY_30\`, chờ mọi pipeline PA chạy xong; chạy xong bật lại.
- File \`09\` chạy sau khi đã tạo pipeline (mục 2.3).
- **Chỉ làm lại phần Excel** (giữ nguyên dữ liệu, job và log PA App): chạy \`06\` → \`07\` → \`08\` → \`09\`, rồi chạy \`PA MANUAL PIPELINE\` với các job 14–28 để nạp lại từ file.
- Chạy lại file \`04\`, \`05\` chỉ cập nhật tên, loại job, câu lệnh, bảng; **không ghi đè** lịch, khoảng ngày, bật/tắt. Chạy lại file \`09\` thì **xóa và nạp lại** mọi job \`*_PA_EXC_*\`: lịch, bật/tắt, đường dẫn file, mapping cột sửa tay trở về giá trị nạp sẵn.

Kiểm tra:

\`\`\`sql
SELECT STAGE_GROUP, COUNT(*) AS SO_JOB FROM ADF.PA_JOB GROUP BY STAGE_GROUP;   -- SDE 30, SIL 30 (chưa chạy file 09: 16, 16)
\`\`\`

`);
  s = doan(s, "Thư mục `querytest`", "### 2.3. ADF", "");
  s = thay(s, [["(file trong `pipeline`)", "(file trong `" + PL.slice(0, -1) + "`, đã đánh số theo thứ tự này; dataset ở `" + DS.slice(0, -1) + "`). Chi tiết: [Hướng dẫn pipeline](Huong_dan_pipeline_ADF.md)"], ["(tham số `requested_by` điền 1 dấu cách)", "(file trong `" + TG.slice(0, -1) + "`, tham số `requested_by` điền 1 dấu cách)"]]);
  return doan(s, "Không chạy lại `script/00a`", "\n---", "Không chạy các file trong `" + CM.slice(0, -1) + "` (xóa hết dữ liệu). Làm theo mục \"Nâng cấp\" trong [README](../README.md) của thư mục bàn giao.\n");
});

ra["README.md"] = `# Bàn giao PA App và PA Excel

Nạp dữ liệu PA App và các file Excel vào Azure Synapse bằng Azure Data Factory (ADF), để Power BI đọc.

## Thư mục

| Thư mục | Nội dung |
|---|---|
| \`01_Tai_lieu\` | Tài liệu triển khai (Word), [hướng dẫn sử dụng](${D}Huong_dan_su_dung.md), [hướng dẫn pipeline](${D}Huong_dan_pipeline_ADF.md), quy tắc cấu hình (\`Quy_tac\`) |
| \`${CM.slice(0, -1)}\` | Script cài từ đầu, chạy theo số thứ tự |
| \`${NC.slice(0, -1)}\` | Script cho hệ thống đã có dữ liệu, chạy theo số thứ tự |
| \`${VH.slice(0, -1)}\` | Script tạo yêu cầu chạy tay, chỉ dùng khi vận hành |
| \`03_ADF\` | JSON dataset, pipeline (đánh số theo thứ tự tạo), trigger |
| \`04_Ma_nguon\` | Mã nguồn có chú thích của từng bảng, proc, view và câu truy vấn PA App. Để tra cứu, **không cần chạy** |

## Cài mới

1. **Synapse:** chạy file \`01\` → \`08\` trong \`${CM.slice(0, -1)}\`.
2. **ADF:** tạo 2 dataset, rồi ${PIPELINE.length} pipeline theo số thứ tự; Publish.
3. **Synapse:** chạy file \`09\` trong \`${CM.slice(0, -1)}\`.
4. **ADF:** chạy thử, tạo 2 trigger, Start, Publish.

Quyền cần có, cách kiểm tra và chạy thử: [hướng dẫn sử dụng](${D}Huong_dan_su_dung.md) mục 2.

> **File \`01\` và \`06\` xóa rồi tạo lại bảng, mất toàn bộ dữ liệu của các bảng đó.** Hệ thống đã có dữ liệu thì làm theo mục dưới.

## Nâng cấp hệ thống đã có dữ liệu

1. Tắt 2 trigger \`TR_PA_DAILY_00\`, \`TR_PA_DAILY_30\`, chờ mọi pipeline PA chạy xong.
2. **Synapse:** chạy theo thứ tự các file trong \`${NC.slice(0, -1)}\`. File \`01\`, \`02\` chạy lại không ảnh hưởng dữ liệu; file \`03\` đã chạy rồi thì bỏ qua.

${bang(NANG_CAP, NC)}
3. **ADF:** dán lại các pipeline trong \`${PL.slice(0, -1)}\` theo số thứ tự (chưa có thì tạo mới), Publish.
4. Chạy thử \`PA MASTER PIPELINE\` bằng Trigger now. Đạt thì bật lại 2 trigger.
`;

/* Kiểm tra liên kết và đường dẫn cũ còn sót trước khi ghi */
const loi = [];
for (const f in ra) if (f.endsWith(".md")) {
  const s = ra[f].toString();
  for (const [, l] of s.matchAll(/\]\(([^)#]+)\)/g)) if (!/^https?:/.test(l)) { const t = path.posix.normalize(path.posix.join(path.posix.dirname(f), l)); if (!Object.keys(ra).some(k => k === t || k.startsWith(t + "/"))) loi.push(f + ": liên kết hỏng " + l); }
  for (const [m] of s.matchAll(/`(?:PA App|PA Excel\/|script\/|pipeline\/|rules\/|table\/|sp\/|dataset\/|0[0-3]_ADF_PA_Job|00[abc])[^`]*`|script \d|querytest/g)) loi.push(f + ": đường dẫn cũ " + m);
}
if (loi.length) { console.error(loi.join("\n")); process.exit(1); }
for (const d of ["01_Tai_lieu", "02_Synapse", "03_ADF", "04_Ma_nguon", "README.md"]) fs.rmSync(H + d, { recursive: true, force: true });
for (const f in ra) { fs.mkdirSync(path.dirname(H + f), { recursive: true }); fs.writeFileSync(H + f, ra[f]); }
console.log("Đã tạo", Object.keys(ra).length, "file trong", H);
