# ADF.PA_PIPELINE_RUN — quản lý từng lần chạy pipeline theo RUN_ID

Mỗi lần chạy `PA MASTER PIPELINE` có đúng 1 dòng, khóa là `RUN_ID` (`@pipeline().RunId`).
Bảng này chỉ giữ phần tổng của lần chạy. Trạng thái từng job ở `ADF.PA_RUN_REQUEST`, log chi tiết (thành công, trùng dữ liệu, lỗi) ở [`ADF.PA_LOG`](ADF_PA_LOG.md), cùng `RUN_ID`.

## Cột

| Cột | Ý nghĩa |
|---|---|
| `RUN_ID` | RunId của `PA MASTER PIPELINE`, trùng `RUN_ID` trong `ADF.PA_RUN_REQUEST` |
| `PIPELINE_NAME` | `@pipeline().Pipeline` |
| `TRIGGER_NAME`, `TRIGGER_TYPE` | `@pipeline().TriggerName`, `@pipeline().TriggerType`: phân biệt chạy theo lịch (`ScheduleTrigger`), chạy tay (`Manual`), Debug |
| `RUN_DATE` | Ngày chạy, giờ Việt Nam |
| `STATUS` | `RUNNING` → `DONE` / `FAILED` / `CANCELLED` |
| `STARTED_AT`, `FINISHED_AT` | Giờ mở log (lúc Prepare chạy) và giờ đóng log, **giờ UTC** (`SYSDATETIME()` của Synapse) |
| `REQ_CREATED_CNT` | Số yêu cầu SCHEDULE proc Prepare tạo trong lần chạy này |
| `REQ_EXPIRED_CNT` | Số yêu cầu PENDING của ngày trước bị chuyển EXPIRED |
| `REQ_STUCK_CNT` | Số yêu cầu RUNNING của lần chạy bị cancel, được chuyển CANCELLED |
| `SDE_PICKED_CNT`, `SDE_DONE_CNT`, `SDE_FAILED_CNT` | Số yêu cầu SDE gắn `RUN_ID` này: đã nhận / DONE / FAILED (gồm cả yêu cầu bị FAILED lúc kiểm tra trong `PA_GET_RUN_JOBS`) |
| `SIL_PICKED_CNT`, `SIL_DONE_CNT`, `SIL_FAILED_CNT` | Tương tự cho SIL. Yêu cầu `SKIPPED` (file Excel không đổi) không tính vào các cột đếm này, chỉ nêu trong `MESSAGE` |
| `MESSAGE` | Kết quả hoặc lỗi, xem bảng dưới |
| `UPDATED_AT` | Lần sửa gần nhất |

`SDE_*`, `SIL_*` để NULL cho đến khi đóng log. Prepare lỗi thì không có bước đóng log nên các cột này vẫn NULL.
`REQ_*_CNT` NULL nghĩa là bước Prepare không chạy trong lần chạy đó.

## Ai ghi

| Lúc | Ai | Việc |
|---|---|---|
| Đầu lần chạy | `ADF.PA_PREPARE_RUN_REQUEST` | Thêm dòng `RUNNING`, `MESSAGE = Đang chạy` (đã có `RUN_ID` thì giữ nguyên). Cuối proc ghi 3 cột `REQ_*_CNT`, cộng dồn nếu activity chạy lại. |
| Đầu lần chạy | `ADF.PA_PREPARE_RUN_REQUEST` | Dòng log khác còn `RUNNING` → `CANCELLED` (lần chạy cũ bị cancel hoặc chết), thêm dòng `ERROR` vào `ADF.PA_LOG`. |
| Prepare / SDE / SIL / refresh Power BI lỗi | `ADF.PA_SET_PIPELINE_RUN 'FAILED'` (activity `Log_*_Error`) | `STATUS = FAILED`, ghi lỗi activity vào `MESSAGE`; lỗi thứ hai nối thêm sau ` \| `. Thêm dòng `ERROR` vào `ADF.PA_LOG`. |
| Sau SIL và refresh Power BI (kể cả khi lỗi) | `ADF.PA_SET_PIPELINE_RUN 'DONE'` (activity `End_Pipeline_Run`) | Đếm yêu cầu theo `RUN_ID`, ghi `FINISHED_AT`, chốt `STATUS`. Thêm dòng `SUCCESS` hoặc `ERROR` vào `ADF.PA_LOG` (đã có dòng `ERROR` của lần chạy thì không thêm). |
| Chưa có dòng log của `RUN_ID` | `ADF.PA_SET_PIPELINE_RUN` (mọi lần gọi) | Tạo dòng log trước khi ghi: `PIPELINE_NAME = PA MASTER PIPELINE`, trigger NULL, `STARTED_AT` = lúc tạo, `REQ_*_CNT` NULL. Xảy ra khi "Rerun from failed activity" trên ADF Monitor (RunId mới, bước Prepare bị bỏ qua). |

`STATUS` cuối cùng là `FAILED` khi pipeline có lỗi **hoặc** có yêu cầu FAILED trong lần chạy; ngược lại `DONE`.
Job lỗi làm `PA SDE MASTER` / `PA SIL MASTER` lỗi theo, nên thường cả hai điều kiện cùng xảy ra.

## MESSAGE

| Trường hợp | STATUS | MESSAGE |
|---|---|---|
| Đang chạy | RUNNING | `Đang chạy` |
| Không lỗi | DONE | `Xong: SDE 5/5, SIL 5/5` (DONE / đã nhận) |
| Không lỗi, có job Excel bỏ qua | DONE | `Xong: SDE 13/13, SIL 13/13, bỏ qua 15 job Excel (file không đổi)` |
| Pipeline lỗi | FAILED | `Lỗi SDE: <lỗi activity>`, `Lỗi SIL: ...`, `Lỗi PREPARE: ...`, `Lỗi refresh Power BI: ...` (dữ liệu đã nạp, chỉ báo cáo chưa có số mới); nhiều lỗi nối bằng ` \| ` |
| Pipeline không lỗi nhưng có yêu cầu FAILED (vd FROM_DATE > TO_DATE, thiếu SRC_QUERY) | FAILED | `Lỗi: có N yêu cầu FAILED - xem ADF.PA_RUN_REQUEST theo RUN_ID` |
| Lần chạy bị cancel hoặc chết giữa chừng (lần chạy sau ghi) | CANCELLED | `Đã hủy: lần chạy trước bị cancel hoặc dừng giữa chừng - xem RUN_ID trên ADF Monitor` |

Synapse không bật được (`Fail_Start_Synapse`) thì không ghi được log; xem trên ADF Monitor.

## Vận hành

- Không xóa, không sửa tay dòng log.
- Lần chạy không có job nào đến lượt vẫn có 1 dòng log (`Xong: SDE 0/0, SIL 0/0`). Trigger 8 lần / ngày → khoảng 8 dòng/ngày, chưa kể chạy tay.

## Truy vấn

Các lần chạy gần nhất:

```sql
SELECT TOP 50 RUN_ID, TRIGGER_TYPE, STATUS, STARTED_AT, FINISHED_AT,
       DATEDIFF(SECOND, STARTED_AT, FINISHED_AT) AS SECONDS,
       REQ_CREATED_CNT, SDE_DONE_CNT, SDE_PICKED_CNT, SIL_DONE_CNT, SIL_PICKED_CNT, MESSAGE
FROM   ADF.PA_PIPELINE_RUN
ORDER BY STARTED_AT DESC;
```

Lần chạy lỗi và job lỗi trong đó:

```sql
SELECT l.RUN_ID, l.STARTED_AT, l.MESSAGE AS RUN_MESSAGE, j.JOB_NAME, r.STATUS, r.MESSAGE AS JOB_MESSAGE
FROM   ADF.PA_PIPELINE_RUN AS l
JOIN   ADF.PA_RUN_REQUEST AS r ON r.RUN_ID = l.RUN_ID
JOIN   ADF.PA_JOB AS j ON j.JOB_ID = r.JOB_ID
WHERE  l.STATUS = N'FAILED'
  AND  r.STATUS <> N'DONE'
  AND  l.RUN_DATE >= DATEADD(DAY, -7, CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE))
ORDER BY l.STARTED_AT DESC, j.JOB_ORDER;
```
