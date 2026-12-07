# Kế hoạch app Pomodoro cá nhân (v2, 04/12/2026)

Tài liệu đi kèm: [`design/DESIGN_REFERENCE.md`](design/DESIGN_REFERENCE.md) (giao diện và animation tham khảo từ FocusPomo).

---

## 0. Tóm tắt

| Ý của bạn | Ý kiến của mình | Cách làm |
|---|---|---|
| 1. Sync với timetable Notion | ✅ Nên làm. Database **Schedule** của bạn đã có cấu trúc rất hợp | App đọc thẳng các block `(15–20 min)` trong từng trang. Chỉ database được "Connect" mới đọc được, có kiểm tra cấu trúc và xem trước trước khi ghi |
| 2. Chỉ cài qua repo private, có login + sync, không rò rỉ | ✅ Đúng hướng (local-first). Không tự làm hệ thống login/server | **Notion là cloud duy nhất**. Mỗi thiết bị một token Notion riêng, quyền tối thiểu, lưu trong kho khoá của hệ điều hành. Phase 0–2 app không có quyền Internet; từ Phase 3 chỉ mở đúng một cửa tới `api.notion.com` |
| 3. App Blocker + task có số cycle + gợi ý chia cycle | ✅ Làm được (blocker: Samsung + Windows; iPad để sau) | Chặn app theo từng task, có chế độ nghiêm ngặt. Gợi ý 2–3 cách chia cycle, đánh dấu ⭐ cách hợp nhất và học dần từ lựa chọn của bạn |

**Đã chốt (04/12):** dùng trên **Samsung + iPad + Windows** → viết bằng **Flutter** (một code cho cả 3) ·
**Notion là cloud duy nhất** · trang hướng dẫn sync **đã tạo** trong Notion · repo **private, SHA-1**.

---

## 1. Đồng bộ với Notion

### 1.1 Hiện trạng database "Schedule"
- Vị trí: trang **IELTS → Schedule** (kế hoạch TOEIC 6 tuần, bắt đầu 07/12/2026).
- Mỗi dòng = **1 buổi học trong 1 ngày**. Các cột: `Task name` (tiêu đề), `Due date` (ngày, chưa có giờ),
  `Status` (Not started / In progress / Done), `Task type` (🔤 Vocabulary, 🎧 Listening, 📖 Reading,
  ✍️ Writing, 🗣️ Speaking, 📝 Mock Test), `Effort level`, `Phase`, `Priority`, `Day`.
- Trong mỗi trang có **các to-do dạng block kèm thời lượng**, ví dụ "W1 · Part 5 + 6":
  - `Block 1 · Vocabulary (15–20 min)`
  - `Block 2 · Listening (10–15 min)`
  - `Block 3 · TOEIC drill (30–40 min)`
- Có dòng kéo dài nhiều ngày (vd `🏁 Foundation: finish all 622 cards…` từ 07/12 đến 27/12). Đây là **mục tiêu dài hạn**, không phải một buổi học.

→ **App đọc đúng cấu trúc này, bạn không phải nhập lại lịch.**

### 1.2 App đọc gì
1. Chỉ các dòng có `Due date` = **hôm nay** (hoặc tuần này ở màn lịch) **và** `Status` ≠ Done.
2. Trong mỗi trang: chỉ các **to-do cấp ngoài cùng**, đọc thời lượng theo mẫu
   `(20 min)`, `(15–20 min)`, `(15-20 min)`, `(20m)`, `(1h)`, `(1h30)`, `(20 phút)`.
   Thời lượng ghi trong tiêu đề cũng được, vd `Full Mock Test (200 Qs / 120 min)`.
3. Tên block sau dấu `·` (vd `Vocabulary`) được ghép với `Task type` → tag và màu trong app.
   **Màu tag lấy theo màu trong Notion** để hai bên nhìn thống nhất.
4. Dòng có khoảng ngày dài hiện thành **banner mục tiêu** (còn X ngày), không chia cycle.
5. To-do đã tick = block đã xong, app bỏ qua.

### 1.3 App ghi ngược gì (chỉ 3 thứ, có thể tắt)
- Bắt đầu block đầu tiên → `Status` = **In progress** (chỉ khi đang Not started).
- Xong các cycle của 1 block → **tick to-do** của block đó.
- Xong hết block → `Status` = **Done**. Số phút thật của từng phiên nằm ở database **Focus Log** (Phase 4, v0.7.0), nên
  không cần cột `Focused (min)` trong Schedule.
- **App không bao giờ xoá, đổi tên hay tạo dòng trong Schedule.**

### 1.4 Chống sync nhầm / lỗi
| Cơ chế | Tác dụng |
|---|---|
| **Quyền Notion** | Integration của app chỉ thấy database bạn "Connect". Các trang khác (Research, notes…) app **không thể** đọc |
| **App tự kiểm tra quyền** | Lúc kết nối, app liệt kê mọi thứ integration nhìn thấy. Nếu thấy nhiều hơn Schedule thì cảnh báo đỏ |
| **Kiểm tra cấu trúc** | Mỗi lần sync, kiểm tra tên + kiểu cột (`Task name`, `Due date`, `Status`, `Task type`). Sai thì **dừng, không ghi gì**, báo đúng cột nào sai |
| **Xem trước** | Lần đầu (và khi có thay đổi lớn): "Hôm nay sẽ nhập 3 block, 75 phút. Đồng ý?" |
| **Cảnh báo dòng lạ** | Block không có thời lượng → dùng mặc định của tag + hiện ⚠️ vàng. Tên block không khớp tag → hỏi 1 lần rồi nhớ |
| **Ghi lặp an toàn** | Mỗi block gắn với ID của Notion. Sync lại nhiều lần không tạo trùng |
| **Nhật ký sync** | Màn "Sync" hiện: database đang nối, lần sync gần nhất, đã đọc/ghi gì |

> **Lưu ý về "tab" (view) trong Notion:** các tab/view **không giới hạn** được những gì app đọc qua API.
> App luôn đọc cả database rồi tự lọc theo quy tắc ở 1.2. Muốn giới hạn thì dùng quyền "Connect", không dùng view.

### 1.5 Trang hướng dẫn trong Notion ✅ đã tạo
- Vị trí: **IELTS → ⚠️ Hướng dẫn sync với Pomodoro app**, phía trên database Schedule:
  https://app.notion.com/p/42c645864e61816f81f7ca08a408d8ee
- Nội dung: cái gì được sync, app đọc/ghi gì, cách điền, những việc **đừng làm**, cách cài integration (làm ở Phase 3).

---

## 2. Bảo mật và đồng bộ nhiều thiết bị

### 2.1 Nguyên tắc
1. **Local-first:** dữ liệu chính nằm trên máy, app chạy 100% không cần mạng. Sync chỉ là lớp thêm vào.
2. **Ít cửa nhất:** không tự dựng server, không có hệ thống mật khẩu riêng, không SDK bên thứ ba (analytics, crash, quảng cáo).
3. **Quyền tối thiểu:** token chỉ đọc/ghi đúng thứ cần.
4. **Lộ cũng ít hại:** token thu hồi được ngay, dữ liệu trên máy được mã hoá.

> Nói thật: không ai đảm bảo được "không có lỗ hổng nào". Mục tiêu thực tế là ít cửa vào nhất và nếu có lộ thì thiệt hại nhỏ nhất.
> Với app kiểu này, rủi ro thật hiếm khi là hacker bẻ HTTPS. Thường là: **token bị commit lên GitHub / nằm trong file cài đặt**,
> **database cloud cấu hình sai quyền**, **token có quyền quá rộng**, **mất máy**. Kế hoạch dưới đây chặn từng cái.

### 2.2 Kiến trúc: Notion là cloud duy nhất
```
 Samsung ──HTTPS──┐
 iPad    ──HTTPS──┼──▶ api.notion.com  (Schedule + sau này Focus Log)
 Windows ──HTTPS──┘
 Mỗi máy: SQLite mã hoá (dữ liệu chính) + token riêng trong kho khoá của hệ điều hành
```
- **"Đăng nhập"** = dán token Notion vào app. **Mỗi thiết bị một integration riêng** (`Pomo · Samsung`, `Pomo · iPad`, `Pomo · Windows`):
  mất máy nào chỉ cần xoá integration của máy đó, và lịch sử trang Notion cho biết máy nào đã sửa gì.
  Không có mật khẩu app để bị đoán hay lộ, và không có server của mình để bị tấn công.
- **Sync giữa máy:** lịch + trạng thái đi qua Schedule. Lịch sử phiên tập trung (để cà chua và thống kê giống nhau trên mọi máy)
  ghi vào database **Focus Log** riêng (Phase 4, v0.7.0 ✅): mỗi phiên một dòng có **Pomo ID**; mỗi máy đọc các dòng đổi từ
  lần trước (theo giờ sửa của Notion) rồi gửi các phiên của mình chưa gửi. Xoá phiên = dòng thành `Result = Deleted` (không
  xoá thật) để máy khác xoá theo. Thay đổi chưa gửi trên máy luôn thắng bản trong Notion.
- **Khi nào app có Internet:** Phase 0–2 không cần mạng nên app không có quyền Internet. Phase 3 mới bật, và chỉ cho `api.notion.com` qua HTTPS:
  code có danh sách địa chỉ được phép, CI kiểm tra code không gọi địa chỉ nào khác, không có SDK bên thứ ba.
  Android chỉ cho quyền Internet kiểu bật/tắt, nên phần giới hạn theo địa chỉ nằm trong code (code ở repo của bạn, kiểm tra được).
  Mất mạng vẫn dùng bình thường: phiên lưu trên máy, có mạng lại thì tự gửi lên Notion.
- **Vì sao không dùng nút "Login with Notion" (OAuth):** OAuth của Notion cần một *client secret*. Secret này không được nằm trong app,
  nên phải dựng thêm server giữ nó, tức là thêm một chỗ có thể bị tấn công. Token internal đơn giản và an toàn hơn cho app 1 người dùng.
- **Giới hạn:** Notion cho khoảng 3 request/giây, dư cho 1 người. Sync không tức thì (khi mở app, kéo để làm mới, hoặc 15 phút/lần).
- *Dự phòng (chỉ khi thật sự cần sync tức thì):* Supabase + mã hoá đầu-cuối, server chỉ giữ dữ liệu đã mã hoá.

### 2.3 Checklist bảo mật (bắt buộc)
| # | Việc | Ghi chú |
|---|---|---|
| 1 | **Không có secret trong code, repo hay file cài đặt** | Token nhập trong app, lưu trong kho khoá của hệ điều hành (Android Keystore / iPad Keychain / Windows Credential Manager) |
| 2 | Integration Notion **quyền tối thiểu** | Read + Update content. Insert chỉ khi có Focus Log. **Không** đọc thông tin user. Chỉ Connect đúng Schedule (+ Focus Log) |
| 3 | **Phase 0–2 không có quyền Internet** | Về kỹ thuật app không thể gửi dữ liệu ra ngoài. Từ Phase 3 chỉ được gọi `api.notion.com` (mục 2.2) |
| 4 | Khi có mạng: **chỉ HTTPS tới `api.notion.com`** | Chặn mọi host khác ngay trong code, tắt kết nối không mã hoá, không WebView |
| 5 | **Mã hoá dữ liệu trên máy** | SQLCipher, khoá nằm trong kho khoá của hệ điều hành. Tắt auto-backup. Tuỳ chọn khoá app bằng vân tay/Face ID/PIN |
| 6 | App Blocker **không đọc nội dung màn hình** | Samsung: Accessibility chỉ nhận tên app đang mở (`canRetrieveWindowContent=false`). Windows: chỉ đọc tên `.exe` và tiêu đề cửa sổ. Không gửi gì ra mạng |
| 7 | GitHub an toàn | Repo private, bật 2FA, **gitleaks** quét secret trước mỗi lần push (pre-commit + CI), bật Dependabot alerts |
| 8 | Khoá ký file cài giữ offline | Không commit keystore. Lưu bản sao trong trình quản lý mật khẩu |
| 9 | Phát hành | APK (Samsung) và bản Windows đính vào **Releases của repo private**, chỉ bạn tải được. iPad: xem mục 6.3 |
| 10 | Mất máy | Xoá integration của máy đó trong Notion → chỉ máy đó mất quyền, các máy khác vẫn chạy |

---

## 3. App Blocker ✅ (v0.5.0)

| Thiết bị | Chặn được? | Cách |
|---|---|---|
| **Samsung** | ✅ Đầy đủ | Accessibility nhận tên app vừa mở → che bằng màn hình chặn |
| **Windows** | ✅ | Theo dõi cửa sổ đang mở: tên `.exe` (Discord, game…) và từ khoá trong tiêu đề (vd "YouTube" trong Chrome) → che bằng màn hình chặn |
| **iPad** | ❌ Tạm thời không | Apple chỉ cho chặn app qua Screen Time API với quyền đặc biệt (cần tài khoản Apple Developer trả phí + Apple duyệt). Tạm thời: dùng chế độ **Tập trung (Focus)** của iPad, app nhắc bạn bật |

Chung cho Samsung và Windows:
- **Danh sách chặn theo task:** vd "Học" chặn TikTok/Facebook/YouTube; "Thư giãn" không chặn gì. Tuỳ chọn chặn cả lúc nghỉ.
- **Màn hình chặn:** nhân vật của app + thời gian còn lại + nút "Quay lại tập trung".
- **Chế độ nghiêm ngặt:** trong phiên không tắt được blocker. Dừng phiên phải giữ lâu hơn (vd 10 giây) hoặc gõ một câu xác nhận.
- **Luôn cho phép:** Điện thoại, tin nhắn, bản đồ, ngân hàng, xác thực 2FA.

Riêng Samsung:
- Android 13+ chặn bật Accessibility cho app cài ngoài CH Play. Phải vào
  *Cài đặt → Ứng dụng → [app] → ⋮ → "Cho phép cài đặt bị hạn chế" (Allow restricted settings)* trước. App sẽ hướng dẫn từng bước.
- One UI hay "cho app ngủ" để tiết kiệm pin, làm timer/blocker bị tắt. Cần thêm app vào
  *Cài đặt → Pin (máy cũ: Chăm sóc thiết bị → Pin) → Giới hạn sử dụng nền → **Ứng dụng không bao giờ ngủ***.
  Tên mục có thể hơi khác tuỳ phiên bản One UI.

**Giới hạn cần biết:** nếu chính bạn cố tình gỡ app hoặc buộc dừng thì vẫn thoát được. Blocker giúp chống phản xạ mở app, không phải nhà tù.

**Đã làm ở v0.5.0 (khác kế hoạch ở vài chỗ):**
- **Một danh sách chặn cho mỗi máy** + công tắc **Chặn app khi tập trung** trong từng task (mặc định bật), thay vì mỗi task một danh sách:
  đa số task chặn cùng những app, sửa một chỗ là xong; "Thư giãn" chỉ cần tắt công tắc. Mỗi máy một danh sách vì tên app Android
  và tên `.exe` Windows khác nhau. Sau này cần thì thêm danh sách riêng cho task mà không phải đổi dữ liệu cũ.
- **Windows** không vẽ màn chặn đè lên chương trình khác mà **thu nhỏ cửa sổ bị chặn** xuống thanh tác vụ, đưa Pomo lên trước và báo
  "Đã chặn …". Mở lại thì lại bị thu nhỏ. Chỉ chặn khi Pomo đang mở (thu nhỏ cũng được).
- **Nghiêm ngặt** chọn cách giữ 10 giây (không cần gõ câu xác nhận); trong lúc chặn không sửa được danh sách, công tắc chặn của task
  đang chạy, "Chặn cả lúc nghỉ" và chính "Nghiêm ngặt". Dừng nghỉ lúc đang chặn cũng phải giữ 10 giây.
  Từ v1.0.0, dừng tập trung luôn phải giữ 10 giây trên mọi máy (cả iPad, nơi không chặn được app), có Nghiêm ngặt hay không.
- **Luôn cho phép** trên Samsung: gọi điện, tin nhắn mặc định, bàn phím, màn hình chính, Cài đặt, Google Maps, Google/Microsoft
  Authenticator. App ngân hàng thì không tự nhận ra được; chúng không nằm trong gợi ý và chỉ bị chặn khi tự chọn.
- Đang tạm dừng (gián đoạn) vẫn chặn: tạm dừng không phải giờ nghỉ.
- Chưa làm: nút bật Không làm phiền khi tập trung, chặn trên iPad (Screen Time API cần tài khoản Apple Developer).
- **v0.5.1**: dịch vụ chặn tự kiểm tra lại danh sách luôn cho phép (không tin danh sách đã lưu), quên phiên ngay khi hết.
  Play Protect (Việt Nam, từ cuối 2024) chặn cài mọi app ngoài CH Play có dịch vụ Trợ năng: đã chọn giữ Trợ năng và tắt quét
  tạm thời lúc cài (README "Play Protect chặn cài"), thay vì bỏ chặn app trên Samsung.

---

## 4. Task, cycles và gợi ý chia cycle

### 4.1 Mỗi task (tag) có
Tên, màu, thời lượng 1 cycle, **số cycle mặc định** (vd *Study Digital Subject: 4 cycles × 25m*), nghỉ ngắn, nghỉ dài,
nghỉ dài sau mỗi N cycle, tự động chạy cycle tiếp, danh sách chặn app, loại trái cây (skin).

### 4.2 Gợi ý chia cycle (ý của bạn + thuật toán của mình)
- Đầu vào: thời lượng block (1 số hoặc khoảng, vd 30–40), **độ dài cycle bạn thích** (mặc định 25m, đổi được),
  giới hạn 10–50m/cycle, làm tròn 5 phút.
- App tính mọi cách chia hợp lệ (tổng thời gian nằm trong khoảng), chấm điểm theo độ gần với độ dài bạn thích
  (bằng điểm thì ưu tiên ít lần nghỉ hơn), rồi hiện **2–3 lựa chọn**, ⭐ = đề xuất.
- **Nghỉ được cộng thêm**, không trừ vào thời gian học, vì `(30–40 min)` trong Notion là thời gian học.
  Riêng dòng có giờ cố định (vd 19:00–20:00) thì nghỉ phải nằm gọn trong khung giờ.
- **Học dần:** app nhớ bạn hay chọn gì cho từng tag, và tag nào hay bỏ dở khi cycle dài, để lần sau đề xuất sát hơn.

Ví dụ (độ dài cycle thích = 25m):

| Block | Lựa chọn hiện ra |
|---|---|
| Vocabulary (15–20 min) | ⭐ 1×20m · 1×15m |
| Listening (10–15 min) | ⭐ 1×15m · 1×10m |
| TOEIC drill (30–40 min) | ⭐ 1×30m · 2×20m + nghỉ 5m · 2×15m + nghỉ 5m |
| Reading 30m (ví dụ của bạn) | ⭐ 1×30m · 2×15m + nghỉ 5m · 3×10m + 2 lần nghỉ |
| Full Mock Test (120 min) | 1×120m, **không chia, không nghỉ** (tag Mock Test đặt "chế độ thi thử") |

*(Nếu bạn đặt độ dài cycle thích = 15m, Reading 30m sẽ đề xuất ⭐ 2×15m + nghỉ 5m, đúng như ví dụ của bạn.)*

### 4.3 "Bắt đầu cả buổi"
Màn **Hôm nay** liệt kê các block của buổi. Nút "Bắt đầu cả buổi" chạy liên tục:
Block 1 → nghỉ → Block 2 → nghỉ → Block 3 (2 cycle) → xong. Notion được tick dần, chấm tiến độ ●●○○ hiện dưới đồng hồ.
Vd buổi W1 · Part 5+6, nếu chọn 1×20m + 1×15m + 2×20m: 4 cycle, 75 phút học, khoảng 90 phút tính cả 3 lần nghỉ.

---

## 5. Cải tiến thêm (từ review FocusPomo + ý của mình)
- **Tạm dừng vì bị làm phiền** (không bị cà chua buồn), giới hạn số lần và thời gian, có ghi lại.
- Giữ **hold-to-stop** để không lỡ tay dừng.
- Tự động chạy cycle/nghỉ tiếp theo (bật/tắt).
- **Mốc bắt đầu ngày** đổi được (vd 4:00 sáng), để học khuya vẫn tính cho hôm trước.
- Trái cây khác nhau theo tag, màu theo tag.
- Sau này: âm thanh nền, widget, nút trong Quick Settings, backup mã hoá ra file.

---

## 6. Thiết bị, công nghệ và cách cài

### 6.1 Công nghệ
- **Flutter (ngôn ngữ Dart):** một code chạy trên Samsung (Android), iPad (iPadOS) và Windows.
- Phần riêng từng máy viết native: **Kotlin** (blocker + chạy nền trên Samsung), **Win32** (blocker Windows), **Swift** (widget iPad, sau này).
- Dữ liệu: SQLite mã hoá (Drift + SQLCipher). Vật lý đống cà chua: Forge2D. Token: kho khoá của hệ điều hành.
- Trên Windows không có cảm biến nghiêng: đống cà chua phản ứng với chuột (giữ để lắc, kéo cửa sổ).

### 6.2 Cài trên từng máy
| Máy | Cài từ đâu | Lưu ý |
|---|---|---|
| **Samsung** | File APK trong Releases của repo private | Lần đầu cho phép "Cài app không rõ nguồn". Nếu máy bật **Auto Blocker** thì tắt tạm khi cài |
| **Windows** | File cài đặt/zip trong Releases | Windows SmartScreen sẽ cảnh báo vì app chưa ký số → "More info → Run anyway" |
| **iPad** | Không cài thẳng từ GitHub được | Xem 6.3 |

### 6.3 iPad: 2 cách (bạn không có máy Mac nên đều build trên cloud)
| | **A. Miễn phí** (đề xuất bắt đầu) | **B. 99 USD/năm** (Apple Developer) |
|---|---|---|
| Build | GitHub Actions (máy macOS trên cloud) tạo file `.ipa` | Như A, rồi tự gửi lên TestFlight |
| Cài | Trên Windows dùng **Sideloadly** hoặc **AltStore** ký bằng Apple ID miễn phí → cài qua cáp/Wi-Fi | Cài và tự cập nhật bằng app **TestFlight** (chỉ bạn thấy) |
| Hạn dùng | **7 ngày**, phải ký lại (AltStore tự làm nếu máy Windows bật cùng Wi-Fi). Dữ liệu vẫn còn | Mỗi bản build dùng 90 ngày |
| Giới hạn | Tối đa 3 app tự cài. Một số tính năng (widget…) có thể không chạy | Đủ tính năng. Bản build đi qua Apple (vẫn riêng tư), khác yêu cầu "chỉ tải từ repo" |

→ ✅ **Đã chọn A** (05/12/2026). Các bước cài: `README.md` mục "Cài trên iPad". Nếu việc ký lại mỗi tuần thấy phiền thì chuyển **B**.

### 6.4 Build ở đâu
- **Android:** build được ngay trong môi trường cloud này.
- **Windows và iPad:** build bằng GitHub Actions (máy Windows/macOS trên cloud). Repo private có quota phút build miễn phí hằng tháng.
  Máy macOS tốn quota nhanh hơn nhiều (khoảng 10 lần), nên chỉ build bản iPad khi có bản mới đáng cài.

### 6.5 Rủi ro cần biết
- **iPad** phụ thuộc vào việc Apple tiếp tục cho ký bằng Apple ID miễn phí. Nếu bị chặn thì vẫn còn cách B.
- **Android:** theo thông báo năm 2025, Google sẽ yêu cầu app cài ngoài CH Play phải đến từ nhà phát triển đã xác minh
  (ở Việt Nam dự kiến từ 2027). Google có nói sẽ có loại tài khoản miễn phí cho cá nhân/sinh viên và vẫn cho cài qua ADB. Mình sẽ theo dõi.

---

## 7. Lộ trình

| Phase | Nội dung | Xong khi |
|---|---|---|
| **0. Chuẩn bị** | Repo private (SHA-1) + quy tắc bảo mật (gitleaks, .gitignore, 2FA). Cài Flutter, dựng khung app cho Samsung + iPad + Windows. CI build APK, bản Windows và `.ipa`. ~~Trang hướng dẫn Notion~~ ✅ đã tạo | Cài được app (chưa có tính năng) lên cả 3 máy |
| **1. Lõi offline** | Timer, task/tag, chuỗi cycle + chấm tiến độ, hold-to-stop, tạm dừng do làm phiền, màn Good Job/nghỉ, **đống cà chua vật lý** (art tự vẽ), thống kê, lịch timeline, thêm/sửa phiên, thông báo đang chạy, điều hướng vuốt 4 hướng. **Không quyền Internet**. Chia 3 bước: **1a** ✅ bộ đếm giờ, task + cycle, gợi ý chia cycle, giữ để dừng, Good Job/nghỉ/+5 phút, thông báo, database mã hoá · **1b** ✅ đống cà chua vật lý (trọng lực theo mọi hướng, nghiêng/lật máy, chạm để đẩy), chuyển động đồng hồ, thước chỉnh giờ, thống kê, lịch (gộp các phiên liền nhau), thêm/sửa/xoá phiên, cài đặt, vuốt 4 hướng · **1c** ✅ tạm dừng do làm phiền (tối đa 2 lần × 5 phút mỗi cycle, tự chạy tiếp khi hết, không có ở chế độ thi, lưu số lần/phút tạm dừng), tự chạy tiếp nghỉ → cycle sau, giờ bắt đầu ngày cho người thức khuya | Dùng hằng ngày được, không cần mạng |
| **2. App Blocker** ✅ | Samsung trước, rồi Windows (iPad để sau, xem mục 3). Danh sách chặn theo task, màn chặn, chế độ nghiêm ngặt, danh sách luôn cho phép, hướng dẫn cấp quyền. **v0.5.0** ✅: một danh sách mỗi máy + công tắc theo task, chặn cả lúc nghỉ (tuỳ chọn), nghiêm ngặt giữ 10 giây, nhắc bật Tập trung trên iPad | Mở TikTok trên Samsung hoặc game trên Windows trong phiên học → bị chặn ngay |
| **3. Notion Schedule** ✅ | Kết nối token, kiểm tra quyền + cấu trúc, màn Hôm nay, gợi ý chia cycle, chạy cả buổi, ghi ngược (tick, Status, phút). **v0.6.0** ✅: token riêng mỗi máy trong kho khoá, kiểm tra cấu trúc + quyền, Hôm nay (hôm nay, buổi trễ, mục tiêu), chia cycle theo block, chạy cả buổi hoặc một block, ghi In progress → tick → Done (tắt được), offline giữ bản sao + hàng chờ ghi, nhật ký sync, chỉ HTTPS tới `api.notion.com` (CI kiểm tra). Ghi phút để sang Phase 4 | Học xong buổi → Notion tự Done |
| **4. Nhiều thiết bị** ✅ | Focus Log trên Notion, cà chua + thống kê giống nhau trên cả 3 máy. **v0.7.0** ✅: Focus Log (tạo/sửa dòng, xoá = Deleted, kiểm tra cột mỗi lần sync, chỉ cho ghi dòng có Pomo ID), lần đầu gửi cả lịch sử cũ, tắt được; **kế hoạch Notion trong Lịch** (dải Kế hoạch như sự kiện cả ngày, khối "dự kiến" nét đứt từ bây giờ hoặc đúng giờ của Due date, xem trước 30 ngày); xoay ngang thì đồng hồ to theo chiều thấp, Tự động = 100% | Học trên Samsung, mở iPad/Windows thấy ngay |
| **5. Hoàn thiện** | Widget, Quick Settings, âm thanh nền, gợi ý thông minh, backup | Theo nhu cầu |

---

## 8. Việc tiếp theo
1. ✅ Repo private SHA-1: `Phamkienn/Focuspomo`.
2. ✅ Khung Phase 0: app Flutter (Samsung + iPad + Windows), icon và nhân vật cà chua tự vẽ, CI (quét secret, test, build APK/Windows/iPad),
   kiểm tra tự động "không có quyền Internet". Xem `README.md` và `SECURITY.md`.
3. ✅ GitHub đã kết nối, code đã lên repo.
4. ✅ Khoá ký Android đã tạo (workflow **Create Android release key**); từ v0.2.0 bản mới cài đè được bản cũ, dữ liệu giữ nguyên.
5. ✅ iPad: chọn cách A (miễn phí, Sideloadly, ký lại mỗi 7 ngày).
6. ✅ Phase 1b (v0.3.0, sửa theo góp ý ở v0.3.1).
7. ✅ Phase 1c (v0.4.0): tạm dừng do làm phiền, tự chạy tiếp, giờ bắt đầu ngày.
8. ✅ Phase 2 (v0.5.0): chặn app trên Samsung (Trợ năng) và Windows, nhắc bật Tập trung trên iPad.
9. ✅ v0.5.1: đếm giờ trên màn hình khoá (Samsung: thông báo im lặng hiện trên màn hình khoá;
   iPad: Hoạt động trực tiếp, iPadOS 17+), thông báo không ghi tên task, **Cỡ giao diện** (Tự động to hơn trên iPad),
   chặn app chắc hơn, hướng dẫn cài khi Play Protect chặn.
10. ✅ Phase 3 (v0.6.0): Notion Schedule. Bạn tạo integration Notion cho từng máy (app hướng dẫn trong
   **Cài đặt** → **Notion**); từ bản này app có quyền Internet, chỉ tới `api.notion.com`.
   v0.6.1: Notion đổi "integration" thành **connection**, tạo ở **Developer portal**
   (`app.notion.com/developers/connections`, chỉ trên trình duyệt, cần là chủ workspace); hướng dẫn và ô token theo cách mới.
   Các chỗ còn ghi "integration" trong tài liệu này nghĩa là connection.
11. ✅ Phase 4 (v0.7.0): nhiều thiết bị qua database **Focus Log** (đã tạo sẵn cạnh Schedule). Mỗi connection bật thêm
   **Insert content** và thêm Focus Log ở Content access. Cùng bản: kế hoạch Notion trong Lịch, xoay ngang đồng hồ to hơn,
   sửa lỗi to-do của các buổi tạo trước không được đọc.
12. ✅ **v1.0.0** (bản hoàn chỉnh): giữ 10 giây để dừng trên mọi máy; xoay ngang trên Samsung không còn chữ, nút Tạm dừng
   và thanh giữ chồng lên nhau; xoay iPad thì đống cà chua xoay theo, trọng lực đúng hướng ngay.
13. ✅ **v1.1.0** (sửa theo lần dùng thử): xoay ngang từ cycle 2 không còn chồng khối, Bắt đầu và Về cycle 1 cạnh nhau, cả
   cụm nằm giữa màn hình, chữ phụ nhỏ lại; thông báo đếm ngược bố cục mới (đồng hồ to bên phải); giữ màn hình sáng khi
   đang chạy; âm thanh riêng cho bắt đầu, tạm dừng, tiếp tục, dừng, hết giờ, xong chuỗi, nghỉ; bấm Bắt đầu, hết giờ, Nghỉ
   mượt hơn (bỏ hiệu ứng nhoè, Notion và thông báo không chạy giữa chuyển cảnh).
14. Tiếp theo: Phase 5, hoàn thiện (widget, Quick Settings, âm thanh nền, backup), theo nhu cầu.
