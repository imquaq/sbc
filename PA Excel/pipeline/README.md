# Pipeline PA Excel

> **Từ 2026-12-24, 14 sheet Excel nạp qua `PA MASTER PIPELINE`** (job 14–27 trong `ADF.PA_JOB`, mapping cột trong `ADF.PA_JOB_COLUMN`). Cách cấu hình: `PA App/sabeco/rules/ADF_PA_JOB.md` mục 8.
> **Không dùng `PA EXC PIPELINE` nữa:** proc merge bản mới báo lỗi 50001 khi STG còn dòng tiêu đề, nên pipeline này sẽ lỗi; nếu đã tạo trên ADF thì gỡ trigger. Dataset `PA_EXC_EXCEL` vẫn dùng. Phần dưới chỉ để tham khảo.

Blob (Excel) → `STG.PA_EXC_*` → `ADF.MERGE_PA_EXC_*` → `DWH.PA_EXC_*` → `DWH.VW_PA_EXC_*`

## Cài đặt

1. **Synapse**, theo thứ tự:
   - `script/00a_Create_Tables.sql` (xóa và tạo lại 14 cặp bảng, mất dữ liệu cũ; nạp lại được từ file);
   - `script/00b_Create_Procs.sql` (14 proc merge).
   - `script/00c_Create_Views.sql` (14 view), rồi `PA App/sabeco/script/03_ADF_PA_Job_Excel_Seed.sql` (28 job).
2. **Dataset** `dataset/pa_exc_excel.json`: tạo dataset Excel tên `PA_EXC_EXCEL`, dán JSON.
   - Dùng linked service có sẵn `SBC_Blob_Storage` (Azure Blob Storage).
   - Nếu sau này đổi sang linked service ADLS Gen2: trong dataset đổi `AzureBlobStorageLocation` → `AzureBlobFSLocation`, `container` → `fileSystem` (chỉ tên thuộc tính trong `location`); trong pipeline đổi `AzureBlobStorageReadSettings` → `AzureBlobFSReadSettings`.
3. **Pipeline** `pipeline/pa_exc_pipeline.json`: tạo pipeline `PA EXC PIPELINE`, dán JSON. Dùng lại `Sql_Server_Dev`, `sbcdwddev`, `CR SYS RESUME SYNAPSE`.

## Tham số

| Tham số | Mặc định | Ý nghĩa |
|---|---|---|
| `container` | `pa-excel` | Tên container |
| `master_folder` | rỗng | Thư mục 6 file danh mục, chỉ tiêu, tính từ gốc container; rỗng = file nằm ngay gốc |
| `raw_folder` | rỗng | Thư mục 2 file Tracking Call, Tồn kho; rỗng = gốc container |
| `job_no` | rỗng | Rỗng = chạy cả 13 sheet; `02` hoặc `02,05` = chỉ chạy các bảng đó |
| `delete_missing` | `false` | `false` = chỉ thêm, cập nhật. `true` = xóa mềm thêm các dòng không còn trong file |
| `jobs` | 13 sheet | File, sheet, ô bắt đầu, bảng STG, proc, mapping cột |

Phạm vi xóa mềm khi `delete_missing = true`: toàn bảng, cả `_D` và `_F`. **Không bật nếu file chỉ chứa một phần dữ liệu.**

Tên file phải khớp với `jobs`. Tên file Tracking Call có kỳ dữ liệu (`T1-T10-2026`): đổi tên file thì sửa `file` của `no` 12 và 13.

## Chạy thử lần đầu

1. Debug với `job_no = 04`: bảng 04 phải trả `ExcelRows = 214` (output của `Run_Merge`).
2. Debug với `job_no = 05,06,07`: đối chiếu cột ngày, giờ ở DWH với Excel.
3. Chạy hết với `job_no` rỗng, rồi mới Publish và gắn trigger.

## Khi báo lỗi

| Lỗi | Nguyên nhân thường gặp |
|---|---|
| Không có dòng tiêu đề khớp | File đổi thứ tự hoặc tên cột, sai sheet, sai ô bắt đầu |
| Giá trị không đổi được sang kiểu | Có ô sai định dạng; thông báo nêu tên cột và 1 giá trị ví dụ |
| Có dòng trống cột khóa | Dòng thiếu mã nhân viên, mã điểm bán, tháng... |

Merge lỗi thì không ghi gì vào DWH của bảng đó; các sheet còn lại vẫn chạy.

## Ghi chú thiết kế

- Dòng tiêu đề được copy vào STG và cột map theo thứ tự (`ordinal`), vì nhiều sheet trùng tên cột; proc so tiêu đề để chặn lệch cột.
- Ngày nhận 3 dạng: số ngày Excel, `yyyy-MM-dd...`, `M/d/yyyy`. Cột tháng (05, 08) phải là ngày 1.
- Chưa chạy trên ADF / Synapse thật: cần xác nhận mapping `ordinal` với nguồn Excel và dạng ngày ADF trả về.
