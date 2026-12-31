# Bàn giao PA App và PA Excel

Nạp dữ liệu PA App và các file Excel vào Azure Synapse bằng Azure Data Factory (ADF), để Power BI đọc.

## Thư mục

| Thư mục | Nội dung |
|---|---|
| `01_Tai_lieu` | Tài liệu triển khai (Word), [hướng dẫn sử dụng](01_Tai_lieu/Huong_dan_su_dung.md), [hướng dẫn pipeline](01_Tai_lieu/Huong_dan_pipeline_ADF.md), quy tắc cấu hình (`Quy_tac`) |
| `02_Synapse/1_Cai_moi` | Script cài từ đầu, chạy theo số thứ tự |
| `02_Synapse/2_Nang_cap` | Script cho hệ thống đã có dữ liệu, chạy theo số thứ tự |
| `02_Synapse/3_Van_hanh` | Script tạo yêu cầu chạy tay, chỉ dùng khi vận hành |
| `03_ADF` | JSON dataset, pipeline (đánh số theo thứ tự tạo), trigger |
| `04_Ma_nguon` | Mã nguồn có chú thích của từng bảng, proc, view và câu truy vấn PA App. Để tra cứu, **không cần chạy** |

## Cài mới

1. **Synapse:** chạy file `01` → `08` trong `02_Synapse/1_Cai_moi`.
2. **ADF:** tạo 2 dataset, rồi 11 pipeline theo số thứ tự; Publish.
3. **Synapse:** chạy file `09` trong `02_Synapse/1_Cai_moi`.
4. **ADF:** chạy thử, tạo 2 trigger, Start, Publish.

Quyền cần có, cách kiểm tra và chạy thử: [hướng dẫn sử dụng](01_Tai_lieu/Huong_dan_su_dung.md) mục 2.

> **File `01` và `06` xóa rồi tạo lại bảng, mất toàn bộ dữ liệu của các bảng đó.** Hệ thống đã có dữ liệu thì làm theo mục dưới.

## Nâng cấp hệ thống đã có dữ liệu

1. Tắt 2 trigger `TR_PA_DAILY_00`, `TR_PA_DAILY_30`, chờ mọi pipeline PA chạy xong.
2. **Synapse:** chạy theo thứ tự các file trong `02_Synapse/2_Nang_cap`. File `01`, `02` chạy lại không ảnh hưởng dữ liệu; file `03` đã chạy rồi thì bỏ qua.

| File | Nội dung |
|---|---|
| `01_ADF_PA_JOB_RUN_REQUEST_file_key.sql` | Thêm cột để chỉ nạp Excel khi file thay đổi |
| `02_PA_App_Create_Procs.sql` | Tạo lại proc bản mới nhất (cùng nội dung file `02` của bản cài mới) |
| `03_PA_EXC_ShareOfTableTarget_M09.sql` | Thêm chỉ tiêu SOT tháng 9 (job 28 / 128). Tạo lại đúng bảng này nên phải chạy job 28 sau đó |

3. **ADF:** dán lại các pipeline trong `03_ADF/2_Pipeline` theo số thứ tự (chưa có thì tạo mới), Publish.
4. Chạy thử `PA MASTER PIPELINE` bằng Trigger now. Đạt thì bật lại 2 trigger.
