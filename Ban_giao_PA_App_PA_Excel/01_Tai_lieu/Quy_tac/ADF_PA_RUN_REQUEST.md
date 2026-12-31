# Quy tắc bảng `ADF.PA_RUN_REQUEST`

Bảng các yêu cầu chạy job. Mỗi dòng là một lần cần chạy một job (SDE hoặc SIL) trong một ngày run. Pipeline chỉ chạy những job có yêu cầu ở bảng này.

Script tạo bảng: [`04_Ma_nguon/PA_App/table/adf/02_ADF_PA_Run_Request.sql`](../../04_Ma_nguon/PA_App/table/adf/02_ADF_PA_Run_Request.sql)
Cấu hình job: [ADF_PA_JOB.md](ADF_PA_JOB.md)

## 1. Các cột

| Cột | Ý nghĩa |
|---|---|
| `REQUEST_ID` | Mã yêu cầu, không trùng. Trên Synapse số không bảo đảm tăng theo thứ tự tạo: muốn xem yêu cầu mới nhất thì sắp theo `REQUESTED_AT` |
| `RUN_DATE` | Ngày run, giờ Việt Nam. SDE chỉ lấy yêu cầu có `RUN_DATE` = hôm nay; SIL lấy yêu cầu cùng `RUN_DATE` với SDE đi cặp |
| `JOB_ID` | Job cần chạy (`ADF.PA_JOB.JOB_ID`) |
| `JOB_NAME`, `STAGE_GROUP`, `JOB_TYPE` | Tên job, giai đoạn (SDE / SIL), loại job, chép từ `ADF.PA_JOB` lúc tạo yêu cầu. Chỉ để dễ theo dõi, pipeline vẫn đọc cấu hình từ `ADF.PA_JOB`. Tự `INSERT` thì để trống được, lần chạy kế tiếp tự điền |
| `REQUEST_TYPE` | `SCHEDULE` (tự tạo theo lịch) hoặc `MANUAL` (người tạo tay) |
| `FROM_DATE`, `TO_DATE` | Khoảng ngày, thay vào token `{FromDate}`, `{ToDate}` của `SRC_QUERY`. Chỉ job `DAY`; job khác để NULL |
| `CYCLE` | Tháng cần nạp, `yyyyMM`, thay vào token `{Cycle}`. Chỉ job `MONTH`; job khác để NULL |
| `STATUS` | `PENDING` / `RUNNING` / `DONE` / `FAILED` / `SKIPPED` / `CANCELLED` / `EXPIRED` |
| `IS_ACTIVE_FLG` | 1 = được chạy. Khi còn PENDING, cột này lấy theo trạng thái bật/tắt của job |
| `RUN_ID` | RunId của pipeline đã nhận yêu cầu |
| `STARTED_AT`, `FINISHED_AT` | Thời điểm bắt đầu, kết thúc |
| `MESSAGE` | Thông báo của bước gần nhất: tạo, đang chạy, thành công, lỗi, hết hạn (xem mục 2) |
| `REQUESTED_BY` | `SCHEDULE`, tên người tạo yêu cầu, hoặc `PIPELINE:<RunId>` nếu do `PA MANUAL PIPELINE` tạo, `REQUEST:<RunId>` nếu do `PA CREATE REQUEST` tạo |
| `REQUESTED_AT`, `UPDATED_AT` | Thời điểm tạo, sửa |
| `SRC_FILE_KEY` | Chỉ SDE Excel: `SRC_PATH/SRC_FILE\|giờ sửa file gốc` của file đã nạp vào STG. NULL = không lấy được giờ, hoặc job chưa nạp xong |

Các cột thời điểm (`STARTED_AT`, `FINISHED_AT`, `REQUESTED_AT`, `UPDATED_AT`) lấy `SYSDATETIME()` của Synapse, là **giờ UTC** (giờ VN = +7). Riêng `RUN_DATE` là ngày theo giờ VN.

## 2. Vòng đời yêu cầu

```
PENDING ──(pipeline nhận)──> RUNNING ──(thành công)──> DONE
   │                            ├──────(lỗi)─────────> FAILED
   │                            ├──(lần chạy bị cancel hoặc chết)──> CANCELLED
   │                            └──(job Excel, file không đổi)───> SKIPPED
   ├──(SIL Excel, SDE đi cặp SKIPPED)────────────────────> SKIPPED
   ├──(FROM_DATE > TO_DATE, job thiếu SRC_QUERY, hoặc job MONTH thiếu CYCLE)──> FAILED
   └──(qua ngày mới mà chưa được chạy)─────────────────> EXPIRED
```

| Bước | Proc | Việc làm |
|---|---|---|
| Dọn | `ADF.PA_PREPARE_RUN_REQUEST` | Đầu mỗi lần chạy: PENDING có `RUN_DATE` trước hôm nay → `EXPIRED` (`Hết hạn: hết ngày run, chưa được chạy`); RUNNING của lần chạy khác → `CANCELLED` (`Đã hủy: ...`), không cần chờ |
| Tạo | `ADF.PA_PREPARE_RUN_REQUEST` | Tạo yêu cầu SCHEDULE cho job đến lịch; đồng bộ `IS_ACTIVE_FLG` của yêu cầu PENDING hôm nay theo job |
| Nhận | `ADF.PA_GET_RUN_JOBS` | Lấy yêu cầu để chạy, chuyển sang RUNNING (chỉ khi vẫn còn PENDING), ghi `RUN_ID`, `STARTED_AT`; chỉ trả về yêu cầu mang `RUN_ID` của lần chạy đó |
| Bỏ qua | `ADF.PA_SKIP_RUN_REQUEST` | Job Excel theo lịch mà file gốc không đổi: yêu cầu SDE và yêu cầu SIL đi cặp → `SKIPPED`; thêm 1 dòng `SUCCESS` vào [`ADF.PA_LOG`](ADF_PA_LOG.md). Quy tắc: [`ADF_PA_JOB.md`](ADF_PA_JOB.md) mục 8 |
| Kết thúc | `ADF.PA_SET_RUN_STATUS` | Ghi DONE hoặc FAILED, `FINISHED_AT`, `MESSAGE`; thêm dòng `SUCCESS` / `ERROR` (nguồn `JOB`) vào [`ADF.PA_LOG`](ADF_PA_LOG.md) |

Nội dung cột `MESSAGE` theo từng bước:

| Bước | `STATUS` | `MESSAGE` |
|---|---|---|
| Proc tạo yêu cầu theo lịch | PENDING | `Tạo theo lịch` (yêu cầu tay: người tạo tự ghi, hoặc để NULL) |
| Pipeline nhận yêu cầu | RUNNING | `Đang chạy` |
| SDE thành công | DONE | `Copy xong: <số dòng> dòng vào STG.PA_xxx` |
| SIL thành công | DONE | `Merge xong: STG <số dòng> dòng -> DWH` |
| Job Excel, file không đổi | SKIPPED | `Bỏ qua: file không đổi từ lần nạp thành công trước` |
| SIL, STG rỗng | DONE | `STG rỗng - bỏ qua merge` |
| Copy / merge / đếm STG lỗi | FAILED | `Lỗi: <nội dung lỗi của activity>` (tối đa 3.900 ký tự) |
| `PA MANUAL PIPELINE` tạo yêu cầu | PENDING | `Tạo từ PA MANUAL PIPELINE` |
| `PA CREATE REQUEST` tạo yêu cầu | PENDING | `Tạo từ PA CREATE REQUEST` |
| `PA MANUAL PIPELINE` kết thúc, yêu cầu chưa chạy | FAILED | `Lỗi: chưa được chạy - SDE đi cặp lỗi hoặc PA MASTER PIPELINE lỗi` |
| `FROM_DATE > TO_DATE` | FAILED | `Lỗi: FROM_DATE lớn hơn TO_DATE` |
| SDE của job `MONTH` có `CYCLE` trống hoặc sai | FAILED | `Lỗi: job theo tháng phải có CYCLE dạng yyyyMM, vd 202611` |
| `JOB_TYPE` không đúng | FAILED | `Lỗi: JOB_TYPE phải là MASTERDATA, DAY hoặc MONTH` |
| Job thiếu `SRC_QUERY` | FAILED | `Lỗi: job chưa có SRC_QUERY ...` |
| Lần chạy bị cancel hoặc chết | CANCELLED | `Đã hủy: lần chạy trước bị cancel hoặc dừng giữa chừng - xem RUN_ID trên ADF Monitor` |
| PENDING qua ngày mới | EXPIRED | `Hết hạn: hết ngày run, chưa được chạy` |

## 3. Quy tắc lấy yêu cầu để chạy

Một yêu cầu chỉ được chạy khi đủ tất cả điều kiện:
- SDE: `RUN_DATE` = hôm nay (giờ Việt Nam). **Yêu cầu SDE của ngày khác không bao giờ được chạy.**
- SIL: xem điều kiện SIL bên dưới (lấy theo `RUN_ID`, không theo hôm nay).
- `STATUS = 'PENDING'`, `IS_ACTIVE_FLG = 1`.
- Job đang bật.
- Yêu cầu có `REQUESTED_BY` bắt đầu bằng `PIPELINE:` chỉ được chạy trong lần chạy `PA MANUAL PIPELINE` đã tạo ra nó. Lần chạy theo lịch bỏ qua, và ngược lại lần chạy tay chỉ lấy yêu cầu của mình. Bước kiểm tra lỗi (khoảng ngày sai, thiếu `SRC_QUERY`, thiếu `CYCLE`) cũng theo quy tắc này.

Mỗi lần chạy pipeline, yêu cầu cũ nhất (theo `REQUESTED_AT`, rồi `REQUEST_ID`) được chọn như sau. Các yêu cầu còn lại chờ những lần chạy sau.
- **SDE:** mỗi bảng STG (`TGT_TABLE`) chỉ nhận 1 yêu cầu, vì các yêu cầu cùng bảng ghi đè STG của nhau (kể cả job khác nhau, vd 11 và 211).
- **SIL:** lấy theo `RUN_ID` của lần chạy. Job SDE đi cặp (`JOB_ID` − 100) đã DONE với `RUN_ID` này thì lấy 1 yêu cầu SIL PENDING của job, **cùng `RUN_DATE` với yêu cầu SDE đó**: ưu tiên yêu cầu cùng `FROM_DATE`, `TO_DATE`, `CYCLE` với SDE, không có thì lấy yêu cầu cũ nhất và ghi lại 3 cột này theo SDE. Dòng SIL đã chạy vì vậy luôn hiện đúng khoảng đã merge. Không lọc theo hôm nay, nên lần chạy vắt qua 0h (SDE lúc 23:58, SIL lúc 00:05) vẫn merge đúng. SDE lỗi thì yêu cầu SIL vẫn PENDING, chờ SDE chạy lại thành công.

## 4. Yêu cầu tự động (SCHEDULE)

Do proc tạo, không tạo tay. Điều kiện tạo và cách tính `FROM_DATE` / `TO_DATE` / `CYCLE` theo `JOB_TYPE` xem [ADF_PA_JOB.md](ADF_PA_JOB.md) mục 4 và 5.

`FROM_DATE` / `TO_DATE` / `CYCLE` được tính **lúc tạo yêu cầu**. Sửa cấu hình job sau đó không làm thay đổi các yêu cầu đã tạo.

## 5. Yêu cầu tay (MANUAL)

Dùng khi cần nạp một khoảng ngày khác lịch, hoặc chạy lại. Có 3 cách:

**Cách 1 (nên dùng): `PA MANUAL PIPELINE`.** Nhập `job_id` (job SDE, nhiều job cách nhau dấu phẩy, vd `10,11,12`), `from`, `to` dùng chung; pipeline tự tạo cặp SDE + SIL, chạy và báo kết quả. Cách nhập: [README](../Huong_dan_su_dung.md) mục 5.1. Proc `ADF.PA_CREATE_MANUAL_REQUEST` tạo yêu cầu theo quy tắc:
- `MASTERDATA`: không cần `from`, `to` (có nhập cũng bỏ qua); 1 cặp.
- `from`, `to` dạng `yyyyMM` (trọn tháng) hoặc `yyyy-MM-dd`, tối đa 12 tháng, dùng chung cho mọi loại job.
- `DAY`: bắt buộc `from`; mỗi tháng 1 cặp, `FROM_DATE`, `TO_DATE` là phần của tháng nằm trong khoảng.
- `MONTH`: bắt buộc `from`; mỗi tháng 1 cặp, điền `CYCLE`, luôn nạp trọn tháng.
- `DAY`, `MONTH` để trống `to`: lấy bằng `from`. Không tự tính ngày theo cấu hình job. Sai cú pháp, thiếu `from` hoặc quá giới hạn: báo lỗi, không tạo yêu cầu nào.
- Nhập nhiều job: nhập chung được mọi loại. Có 1 job sai thì không tạo yêu cầu nào.
- Các bảng khác nhau chạy chung 1 lượt `PA MASTER PIPELINE`; các yêu cầu cùng bảng STG chạy ở các lượt khác nhau. Ví dụ 3 job × 1 tháng = 1 lượt; 5 job × 3 tháng = 3 lượt.
- SDE và SIL của 1 cặp có cùng tham số và cùng `REQUESTED_AT`.
- Các yêu cầu này không ảnh hưởng việc tạo yêu cầu SCHEDULE.
- Kết thúc, `ADF.PA_CLOSE_MANUAL_REQUEST` chuyển yêu cầu còn PENDING sang FAILED. Hủy pipeline giữa chừng thì yêu cầu còn PENDING không chạy nữa, hôm sau thành EXPIRED.

**Cách 2: `PA CREATE REQUEST`**, chỉ tạo yêu cầu, lần chạy theo lịch tự lấy. Proc `ADF.PA_CREATE_RUN_REQUEST`:
- Nhập chung được mọi loại job; `from`, `to` dạng `yyyyMM` hoặc `yyyy-MM-dd`, tối đa 12 tháng, `to` trống = `from`.
- `DAY`: mỗi tháng 1 cặp, `FROM_DATE`, `TO_DATE` là phần của tháng nằm trong khoảng. `MONTH`: mỗi tháng 1 cặp, nạp trọn tháng. `MASTERDATA`: 1 cặp.
- `RUN_DATE` = tham số `run_date` (`yyyy-MM-dd`, từ hôm nay trở đi; trống = hôm nay, giờ VN), giống nhau cho mọi yêu cầu của lần tạo. Ngày sau thì yêu cầu nằm chờ, đến ngày đó mới chạy.
- Mỗi lần trigger (8 lần / ngày) chạy 1 yêu cầu cho mỗi bảng STG. Yêu cầu chưa kịp chạy khi hết ngày `RUN_DATE` thì EXPIRED, phải tạo lại.
- Các yêu cầu này được tính như yêu cầu tay tự tạo: còn chờ trong ngày thì job không tạo yêu cầu SCHEDULE.

**Cách 3: tự `INSERT`**, chạy ở lần trigger kế tiếp. Không đặt `REQUESTED_BY` bắt đầu bằng `PIPELINE:`, yêu cầu sẽ không được chạy.

Quy tắc cho cách 3:
- `RUN_DATE` = **hôm nay giờ Việt Nam**, không dùng `GETDATE()` vì Synapse chạy giờ UTC.
- `REQUEST_TYPE = 'MANUAL'`, `STATUS = 'PENDING'`, `IS_ACTIVE_FLG = 1`.
- `REQUESTED_BY` = tên người tạo.
- **Mỗi yêu cầu SDE PENDING phải có đúng 1 yêu cầu SIL PENDING đi cặp** (job SIL = job SDE + 100). Mỗi lần SDE chạy DONE sẽ "dùng" 1 yêu cầu SIL; thiếu SIL thì dữ liệu chỉ vào STG mà không vào DWH, thừa SIL thì yêu cầu SIL nằm chờ đến khi EXPIRED.
  - **Nạp thêm một khoảng ngày** (yêu cầu mới): tạo **cả SDE và SIL**.
  - **Chạy lại SDE bị FAILED hôm nay**: yêu cầu SIL đi cặp vẫn đang PENDING → **chỉ** đưa SDE về PENDING (hoặc tạo SDE tay), **không** tạo thêm SIL.
  - Không chắc thì kiểm tra bằng truy vấn bên dưới: số SDE PENDING phải bằng số SIL PENDING.
- Điền tham số theo `JOB_TYPE` của job: `DAY` → `FROM_DATE`, `TO_DATE`; `MONTH` → `CYCLE` (bắt buộc với SDE); `MASTERDATA` → để NULL cả 3.
- Job SIL ghi cùng tham số với SDE để dễ tra cứu; proc merge không dùng các cột này.
- Job `DAY` để NULL `FROM_DATE` / `TO_DATE` thì câu truy vấn tự lấy giá trị mặc định của nó.
- Đặt `FROM_DATE <= TO_DATE`, nếu không yêu cầu sẽ bị đánh FAILED.
- Yêu cầu tay có thể chưa chạy ngay: nếu job đang có yêu cầu cũ hơn đang chờ, yêu cầu tay chạy sau yêu cầu đó.
- Yêu cầu tay không tính vào `MAX_RUNS_PER_DAY`. Nhưng khi còn yêu cầu tay đang PENDING hoặc RUNNING, job sẽ không được tạo thêm yêu cầu tự động.

Ví dụ: nạp lại trọn tháng trước cho bảng sản lượng.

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

Ví dụ: nạp lại kỳ 202611 cho bảng chỉ tiêu (job `MONTH`).

```sql
DECLARE @Today DATE;
SET @Today = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);

INSERT INTO ADF.PA_RUN_REQUEST
      (RUN_DATE, JOB_ID, REQUEST_TYPE, CYCLE, STATUS, IS_ACTIVE_FLG,
       REQUESTED_BY, REQUESTED_AT, UPDATED_AT)
SELECT @Today, 9, N'MANUAL', '202611', N'PENDING', 1, N'<tên người tạo>', SYSDATETIME(), SYSDATETIME()
UNION ALL
SELECT @Today, 109, N'MANUAL', '202611', N'PENDING', 1, N'<tên người tạo>', SYSDATETIME(), SYSDATETIME();
```

Kiểm tra cặp SDE / SIL đang chờ của hôm nay (cột `LECH` khác 0 là thiếu hoặc thừa SIL):

```sql
DECLARE @Today DATE;
SET @Today = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);

SELECT j.JOB_ID AS SDE_JOB_ID, j.JOB_NAME,
       SUM(CASE WHEN r.JOB_ID = j.JOB_ID       THEN 1 ELSE 0 END) AS SDE_PENDING,
       SUM(CASE WHEN r.JOB_ID = j.JOB_ID + 100 THEN 1 ELSE 0 END) AS SIL_PENDING,
       SUM(CASE WHEN r.JOB_ID = j.JOB_ID       THEN 1 ELSE 0 END)
     - SUM(CASE WHEN r.JOB_ID = j.JOB_ID + 100 THEN 1 ELSE 0 END) AS LECH
FROM   ADF.PA_JOB AS j
JOIN   ADF.PA_RUN_REQUEST AS r
       ON r.JOB_ID IN (j.JOB_ID, j.JOB_ID + 100)
WHERE  j.STAGE_GROUP = N'SDE'
  AND  r.RUN_DATE = @Today
  AND  r.REQUESTED_BY NOT LIKE N'PIPELINE:%'
  AND  r.STATUS IN (N'PENDING', N'RUNNING')
GROUP BY j.JOB_ID, j.JOB_NAME
ORDER BY j.JOB_ID;
```

Một số khoảng ngày hay dùng cho job `DAY`:

| Khoảng | FROM_DATE | TO_DATE |
|---|---|---|
| Trọn tháng trước | `DATEADD(DAY, 1, EOMONTH(@Today, -2))` | `EOMONTH(@Today, -1)` |
| Đầu tháng này đến hôm nay | `DATEADD(DAY, 1, EOMONTH(@Today, -1))` | `@Today` |

## 6. Chạy lại

Cách nhanh nhất: `PA MANUAL PIPELINE` với `job_id` và `from`, `to` của yêu cầu lỗi; không cần sửa yêu cầu cũ. Hoặc sửa tay:

| Trường hợp | Cách làm |
|---|---|
| SDE FAILED hôm nay, đã sửa nguyên nhân | Chỉ đưa yêu cầu SDE về PENDING: `UPDATE ADF.PA_RUN_REQUEST SET STATUS = N'PENDING', UPDATED_AT = SYSDATETIME() WHERE REQUEST_ID = ...;`. Yêu cầu SIL đi cặp vẫn PENDING, sẽ chạy sau khi SDE DONE |
| SIL FAILED hôm nay (lỗi merge), đã sửa nguyên nhân | Đưa yêu cầu SIL về PENDING **và** tạo thêm 1 yêu cầu tay cho SDE (SIL chỉ chạy khi có SDE đi cặp DONE trong cùng lần chạy) |
| Yêu cầu FAILED / EXPIRED của ngày trước | Tạo yêu cầu tay mới cho **cả SDE và SIL** với `RUN_DATE` = hôm nay, cùng `FROM_DATE` / `TO_DATE` / `CYCLE` của yêu cầu SDE cũ. Không sửa yêu cầu cũ về PENDING (yêu cầu ngày trước không được chạy, sẽ lại bị EXPIRED) |
| Yêu cầu RUNNING bị kẹt (pipeline đã dừng, không còn chạy) | Trigger now `PA MASTER PIPELINE`: tự chuyển CANCELLED và tạo lại yêu cầu theo lịch ngay. Yêu cầu tay thì tạo lại |

Sau khi chạy lại, kiểm tra cặp SDE / SIL bằng truy vấn ở mục 5.

Không sửa yêu cầu `DONE` về PENDING. Muốn nạp lại thì tạo yêu cầu tay mới, để giữ lịch sử.

## 7. Không được làm

- Không xóa dòng trong bảng. Đây là lịch sử chạy job.
- Không sửa `STATUS` của yêu cầu đang RUNNING khi pipeline còn chạy.
- Không tạo yêu cầu SCHEDULE bằng tay. Dùng MANUAL.
- Không đổi `JOB_ID` hay `RUN_DATE` của yêu cầu đã tạo.

## 8. Truy vấn theo dõi

```sql
-- Yêu cầu hôm nay
DECLARE @Today DATE;
SET @Today = CAST(DATEADD(HOUR, 7, GETUTCDATE()) AS DATE);

SELECT REQUEST_ID, JOB_ID, JOB_NAME, STAGE_GROUP, JOB_TYPE, REQUEST_TYPE, FROM_DATE, TO_DATE, CYCLE, STATUS,
       IS_ACTIVE_FLG, STARTED_AT, FINISHED_AT, MESSAGE
FROM   ADF.PA_RUN_REQUEST
WHERE  RUN_DATE = @Today
ORDER BY REQUESTED_AT DESC, JOB_ID;

-- Yêu cầu lỗi 7 ngày gần nhất
SELECT r.REQUEST_ID, r.RUN_DATE, j.JOB_NAME, r.RUN_ID, r.MESSAGE
FROM   ADF.PA_RUN_REQUEST AS r
JOIN   ADF.PA_JOB AS j ON j.JOB_ID = r.JOB_ID
WHERE  r.STATUS = N'FAILED' AND r.RUN_DATE >= DATEADD(DAY, -6, @Today)
ORDER BY r.REQUESTED_AT DESC, r.JOB_ID;

-- Yêu cầu EXPIRED 7 ngày gần nhất (chưa được chạy trong ngày run)
SELECT r.REQUEST_ID, r.RUN_DATE, j.JOB_NAME, r.REQUEST_TYPE, r.FROM_DATE, r.TO_DATE, r.CYCLE
FROM   ADF.PA_RUN_REQUEST AS r
JOIN   ADF.PA_JOB AS j ON j.JOB_ID = r.JOB_ID
WHERE  r.STATUS = N'EXPIRED' AND r.RUN_DATE >= DATEADD(DAY, -6, @Today)
ORDER BY r.REQUESTED_AT DESC, r.JOB_ID;

-- Yêu cầu RUNNING (không có pipeline nào đang chạy thì là bị kẹt; lần chạy kế tiếp sẽ tự chuyển CANCELLED)
SELECT * FROM ADF.PA_RUN_REQUEST
WHERE  STATUS = N'RUNNING';
```
