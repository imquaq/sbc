# Nâng cấp Synapse đã cài và đã có dữ liệu

- **Cài mới:** không chạy file nào trong thư mục này, các file `script/00a`–`03` luôn là bản mới nhất.
- **Đã có dữ liệu:** không chạy lại `script/00a` (xóa hết dữ liệu). Chạy các file dưới đây theo thứ tự trong bảng; chạy lại cũng không sao (file ghi "tạo bảng" thì chạy lại sẽ xóa và tạo lại đúng bảng đó, phải nạp lại từ file Excel).
- Trước khi chạy: tắt 2 trigger `TR_PA_DAILY_00`, `TR_PA_DAILY_30`, chờ mọi pipeline PA chạy xong. Xong hết mới bật lại.

| File | Nội dung | Cần nạp lại dữ liệu |
|---|---|---|
| `20261229_ADF_PA_JOB_RUN_REQUEST_file_key.sql` | Chỉ nạp Excel khi file thay đổi: thêm cột `LOADED_FILE_KEY`, `LOADED_AT` vào `ADF.PA_JOB`, `SRC_FILE_KEY` vào `ADF.PA_RUN_REQUEST` | Không |
| `20261229_PA_EXC_ShareOfTableTarget_M09.sql` | Thêm chỉ tiêu SOT tháng 9: tạo bảng `STG.PA_EXC_SHARE_OF_TABLE_TARGET_M09_FS`, `DWH.PA_EXC_SHARE_OF_TABLE_TARGET_M09_F`, proc merge, view, job 28 / 128 và mapping. Nếu đã chạy bản trước (tên không có `_M09`) thì tự xóa bảng, proc, view, job tên cũ. Không đụng bảng và job khác, không cần sửa pipeline | Chạy job 28 |

## Các bước cho bản 2026-12-31 (cancel xong chạy lại ngay, tắt Synapse cuối lần chạy, refresh Power BI)

1. Chạy lại `script/00b_Create_Procs.sql` (sau khi đã chạy file `..._file_key.sql` ở bảng trên). Không ảnh hưởng dữ liệu.
2. Trên ADF tạo hoặc dán lại theo thứ tự: `pa_sys_pause_synapse.json`, `pa_sys_refresh_pbi_dataset.json`, `pa_sys_refresh_pbi.json`, `pa_sde_master.json`, `pa_sil_master.json`, `pa_master_pipeline.json`, `pa_manual_pipeline.json`, `pa_create_request.json`, `pa_refresh_pbi_only.json`; Publish.
3. Cấp quyền Power BI cho managed identity của ADF (`pipeline/README.md`), chạy thử `PA REFRESH PBI ONLY`, rồi tắt lịch refresh trên Power BI Service.

## Các bước cho bản 2026-12-29 (chỉ nạp khi file thay đổi)

1. Chạy `20261229_ADF_PA_JOB_RUN_REQUEST_file_key.sql`.
2. Chạy lại `script/00b_Create_Procs.sql` (chỉ tạo lại proc, không ảnh hưởng dữ liệu). Phải chạy **sau** bước 1.
3. Trên ADF dán lại `pa_sde_excel_job.json` **trước**, rồi `pa_sde_master.json`, Publish. Pipeline cũ vẫn chạy được với proc mới, nhưng chưa bỏ qua file nào.
4. Chạy `PA MASTER PIPELINE` 2 lần bằng Trigger now: lần 1 nạp đủ các job Excel, lần 2 mọi job Excel phải là `SKIPPED` (nếu không ai sửa file giữa 2 lần).
