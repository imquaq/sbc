# Script cập nhật cho Synapse đã cài và đã có dữ liệu

- **Cài mới:** không chạy file nào trong thư mục này. Chạy `script/00a` → `00b` → `00c` → `01` → `02`; các file đó luôn là bản mới nhất.
- **Đã có dữ liệu:** không chạy lại `script/00a` (xóa hết dữ liệu). Chạy các file dưới đây theo thứ tự trong bảng, mỗi file 1 lần, bỏ qua file đã chạy.
- Trước khi chạy: tắt trigger `TR_PA_EVERY_1_HOUR`, chờ mọi pipeline PA chạy xong. Chạy xong bật lại trigger.
- Tên file: `yyyyMMdd_<bảng>_<nội dung>.sql`.

| File | Nội dung | Cần nạp lại dữ liệu |
|---|---|---|
| `20261221_04_PAListMonthly_CpnyID.sql` | Bảng 04: `CpnyID` `NVARCHAR(100)` → `NVARCHAR(MAX)`, sửa lỗi "String or binary data would be truncated" của job 4 | Chỉ các tháng job 4 từng bị lỗi |
| `20261221_ADF_PA_RUN_REQUEST_ThemCotJob.sql` | `ADF.PA_RUN_REQUEST` thêm `JOB_NAME`, `STAGE_GROUP`, `JOB_TYPE`, điền cho dòng cũ; cập nhật 3 proc tạo yêu cầu (gồm chạy tay nhập chung mọi loại job, proc của `PA CREATE REQUEST`) | Không |
| `20261221_ADF_PA_RUN_REQUEST_ViTriCot.sql` | Chạy sau file `ThemCotJob`. Chuyển `JOB_NAME`, `STAGE_GROUP`, `JOB_TYPE` lên ngay sau `JOB_ID`: tạo bảng `_NEW`, chép dữ liệu (giữ nguyên `REQUEST_ID`), so số dòng, đổi tên, xóa bảng cũ. Bảng đã đúng vị trí thì không làm gì. Quyền `GRANT` riêng trên bảng này (nếu có) phải cấp lại | Không |
| `20261221_ADF_PA_CREATE_RUN_REQUEST_NgayChay.sql` | Proc của `PA CREATE REQUEST`: thêm `@RunDate` (ngày chạy, trống = hôm nay), không còn tự chuyển sang ngày mai. Chạy file này **trước**, rồi cập nhật pipeline `PA CREATE REQUEST` (thêm tham số `run_date`) trên ADF; phải làm cả hai, pipeline cũ sẽ báo thiếu tham số `@RunDate` | Không |
| `20261221_ADF_PA_GET_RUN_JOBS_SILKhopSDE.sql` | Proc `ADF.PA_GET_RUN_JOBS`: SIL ưu tiên yêu cầu cùng khoảng ngày / cùng tháng với SDE vừa DONE, không có thì lấy yêu cầu cũ nhất và ghi lại khoảng theo SDE; dòng SIL luôn đúng khoảng đã merge. Không cần sửa pipeline | Không |
| `20261221_09_KPITarget_BoKiemTraOutletCode.sql` | Proc `ADF.MERGE_PA_KPI_TARGET`: bỏ kiểm tra NULL/rỗng cột `OutletCode` (vẫn thuộc khóa merge) | Các tháng job 109 từng lỗi 50002 |
