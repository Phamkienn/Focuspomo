# Bảo mật

## Nguyên tắc

1. **Repo private + bật 2FA** cho tài khoản GitHub.
2. **Không bao giờ commit secret:** token Notion, mật khẩu, khoá ký (`.jks`), file `.env`.
   `.gitignore` đã chặn sẵn các loại file này. **gitleaks** quét toàn bộ lịch sử git mỗi lần push (CI),
   và trước mỗi commit nếu bật hook (`git config core.hooksPath .githooks`).
3. **Quyền của app tối thiểu.** CI đọc bản APK: nếu app xin quyền nào ngoài danh sách
   [`tool/allowed_android_permissions.txt`](tool/allowed_android_permissions.txt) thì build báo lỗi.
   Thêm một dòng vào danh sách đó là một quyết định bảo mật, phải ghi lý do trong commit.
   Hiện app chỉ xin: **thông báo** (`POST_NOTIFICATIONS`), **báo thức đúng giờ**
   (`USE_EXACT_ALARM`, và `SCHEDULE_EXACT_ALARM` chỉ cho Android 12) để báo hết giờ khi app đóng,
   và **Internet** (từ v0.6.0) chỉ cho Notion (mục 7). Phase 0–2 (v0.1–v0.5) không có quyền Internet.
   **Màn hình khoá**: đếm ngược và mọi thông báo của Pomo (Samsung), Hoạt động trực tiếp (iPad) chỉ ghi "Đang tập trung",
   "Nghỉ ngắn", số cycle và giờ; **không có tên task**, tên block hay nội dung Notion nào. Test trong CI kiểm tra từng chữ
   app gửi vào thông báo. Hoạt động trực tiếp trên iPad không xin push token: chỉ app trên máy cập nhật được.
   `POST_PROMOTED_NOTIFICATIONS` (Live Update của Android 16, v0.5.1–v1.0.0) đã bỏ từ v1.1.0: thông báo đếm ngược
   giờ có bố cục riêng, Android không đưa loại này lên chip thanh trạng thái nên quyền đó không còn dùng.
   Giữ màn hình sáng (v1.1.0) dùng cờ của cửa sổ app (Android), `isIdleTimerDisabled` (iPad) và
   `SetThreadExecutionState` (Windows), chỉ khi Pomo đang mở và đang chạy: không cần quyền gì.
4. **Không SDK bên thứ ba** (analytics, quảng cáo, báo lỗi). Ngoài Notion (mục 7), app không gửi dữ liệu đi đâu.
   Analytics của Flutter cũng tắt khi build.
5. **Dữ liệu trên máy** (từ Phase 1a): một file SQLite mã hoá bằng SQLite3MultipleCiphers (ChaCha20-Poly1305).
   Khoá là 32 byte ngẫu nhiên, tạo trên máy lúc mở app lần đầu, chỉ nằm trong kho khoá của hệ điều hành
   (Android Keystore; iPad Keychain, chỉ máy này, không lên iCloud; Windows DPAPI gắn với tài khoản Windows).
   Mất khoá (ví dụ xoá dữ liệu app) thì app báo lỗi và **không bao giờ tự ghi đè** dữ liệu cũ;
   bạn chọn "Bắt đầu lại" thì file cũ được cất sang bên (vẫn mã hoá).
   Android tắt sao lưu lên cloud (`allowBackup=false` + `data_extraction_rules.xml`).
   Test trong CI kiểm tra: file không đọc được khi thiếu khoá, khoá sai bị từ chối, không có chữ nào lộ ra trong file.
6. **Chặn app** (từ Phase 2) **không đọc nội dung màn hình** và không gửi gì đi đâu.
   - **Samsung**: một dịch vụ Trợ năng chỉ nhận sự kiện "cửa sổ đổi" (`typeWindowStateChanged`) và chỉ dùng **tên gói
     của app vừa mở** để so với danh sách chặn. Cấu hình `res/xml/pomo_blocker.xml` khai báo
     `canRetrieveWindowContent=false` (hệ thống không cho đọc chữ hay nút trên màn hình), không thực hiện cử chỉ,
     không đọc phím gõ. Không cần thêm quyền Android nào (kiểm tra quyền trong CI vẫn chạy như cũ), không dùng
     `QUERY_ALL_PACKAGES`: danh sách app để chọn chỉ gồm app có biểu tượng ở màn hình chính.
     Danh sách chặn và phiên đang chặn (tên gói, tên task, giờ kết thúc) nằm trong bộ nhớ riêng của app, không có lịch sử
     app đã mở; phiên hết là xoá ngay tên task và danh sách của phiên. Màn chặn là một màn của chính Pomo, không xuất ra
     cho app khác gọi. Danh sách **luôn cho phép** (Điện thoại, cuộc gọi khẩn cấp, Tin nhắn, màn hình chính, bàn phím,
     Cài đặt, app xác thực…) được chính dịch vụ kiểm tra lại trước khi che, nên dù danh sách chặn có gì cũng không che được
     cuộc gọi hay màn hình chính.
   - **Play Protect** chặn cài mọi app ngoài Play Store có dịch vụ Trợ năng. Chỉ tắt **Quét ứng dụng bằng Play Protect**
     trong lúc cài file `.apk` tải từ mục Releases của repo này, cài xong bật lại ngay (các bước trong README).
   - **Windows**: chỉ khi đang chặn, vài lần mỗi giây Pomo hỏi Windows cửa sổ đang ở trên cùng thuộc chương trình nào
     (tên file `.exe`) và tiêu đề của nó; khớp danh sách thì thu nhỏ cửa sổ đó. Không chụp màn hình, không đọc phím,
     không cài hook vào chương trình khác, không cần quyền Administrator. Tiêu đề cửa sổ chỉ được so trong bộ nhớ, không lưu.
     Thu nhỏ cửa sổ không chờ chương trình kia trả lời, nên chương trình bị treo không làm Pomo treo theo.
   - **iPad**: không chặn (Apple không cho), chỉ nhắc bật Tập trung (Focus).
7. **Mạng và Notion** (từ v0.6.0). Internet chỉ dùng cho hai việc: đọc và ghi tiến độ database Schedule, và (từ v0.7.0)
   đồng bộ các phiên giữa các máy qua database Focus Log. Chưa kết nối Notion thì app không gửi gì ra ngoài.
   - **Một cửa duy nhất.** Mọi kết nối đi qua một file, [`lib/services/notion/notion_http.dart`](lib/services/notion/notion_http.dart).
     Trước khi gửi, file này kiểm tra: HTTPS, đúng `api.notion.com`, cổng 443, đường dẫn `/v1/…`;
     không đi theo chuyển hướng, không qua proxy, chứng chỉ sai là ngắt. Phía Android, `network_security_config.xml`
     cấm HTTP thường và chỉ tin chứng chỉ gốc của hệ thống (chứng chỉ người dùng tự cài không được tin, nên không
     "nghe lén" được token qua proxy).
   - **CI chặn đường khác:** [`tool/check_network.sh`](tool/check_network.sh) báo lỗi nếu trong code có địa chỉ nào khác
     `https://api.notion.com`, có code mở kết nối ngoài file trên (Dart, Kotlin, Swift, C++), hoặc `pubspec.lock` có
     thư viện HTTP, WebView, analytics, báo lỗi hay quảng cáo.
   - **Chỉ những yêu cầu cần thiết.** App chỉ được đọc (tìm, xem database, xem trang và to-do) và ghi đúng 4 kiểu:
     đổi **Status** của một buổi, **tick một to-do**, **tạo** và **sửa một dòng Focus Log**. Lệnh xoá, đổi tên, tạo trang
     khác hay sửa nội dung bị chặn ngay trong code (test kiểm tra). Trước khi ghi Schedule, app đọc lại để chắc trang đó nằm
     trong Schedule và to-do đó thuộc đúng buổi; chỉ đặt Done khi mọi to-do đã tick. Tắt "Ghi tiến độ vào Notion" thì app
     chỉ đọc Schedule.
   - **Focus Log** (v0.7.0). `notion_http.dart` chỉ cho `POST /v1/pages` khi trang mới nằm trong một data source
     (`data_source_id`) và chỉ có các cột của Focus Log; mọi lệnh ghi dòng (tạo hay sửa) phải có cột **Pomo ID**, nên
     nếu lỡ nhắm vào trang khác (một dòng Schedule), Notion từ chối vì trang đó không có cột này. Mỗi giá trị chỉ được là
     chữ, số, select hay ngày; không có nội dung trang, không có file, không có link. App không bao giờ xoá dòng: phiên bị
     xoá chỉ đổi `Result` thành `Deleted`. Dòng đọc về được kiểm tra (mã phiên, số phút 0–1440, giờ kết thúc sau giờ bắt đầu,
     màu dạng `#RRGGBB`); dòng sai bị bỏ qua. Trước mỗi lần sync app kiểm tra lại các cột; sai thì dừng, không đọc, không ghi.
     Tắt "Đồng bộ phiên giữa các máy" thì Focus Log không được đọc hay ghi.
   - **Mỗi máy một connection** (Notion trước đây gọi là integration) với API token riêng, quyền Read + Update + Insert
     content (Insert chỉ để tạo dòng Focus Log; không comment, không thông tin người dùng), Content access chỉ có 2 database
     Schedule và Focus Log. App kiểm tra và báo nếu connection thấy trang nằm ngoài hai database này. **Không dùng Personal access token**: loại đó mang
     quyền của chính bạn và thấy toàn bộ Notion. Ô token chỉ chặn những thứ chắc chắn không phải token (link, khoá của
     dịch vụ khác, có dấu cách), vì Notion không cố định dạng token.
     Token chỉ nằm trong **kho khoá của máy** (Android Keystore; iPad Keychain, chỉ máy này, không lên iCloud;
     Windows DPAPI gắn với tài khoản Windows), không trong database của app, log hay thông báo lỗi;
     ngắt kết nối là xoá token.
     Không bao giờ dán token vào chat, email hay repo.
   - **Dữ liệu Notion trên máy:** bản sao các buổi gần đây (14 ngày trước đến 30 ngày tới), các phiên nhận từ Focus Log
     và nhật ký sync nằm trong database mã hoá của app (mục 5). Lỗi chỉ ghi mã lỗi của Notion, không ghi nội dung trả về.
   - Trong repo chỉ có dữ liệu Notion **giả** (test, ảnh chụp màn hình).
8. **Chuỗi cung ứng:**
   - `pubspec.lock` phải khớp và đúng hash (`flutter pub get --enforce-lockfile`).
   - GitHub Actions ghim theo commit SHA và chỉ dùng action của chính GitHub (`actions/*`).
   - Flutter tải thẳng từ repo chính thức `flutter/flutter`, không qua action bên thứ ba.
   - Dependabot mở PR cập nhật hằng tuần.
9. **Quyền của CI tối thiểu:** mặc định `permissions: {}`. Chỉ bước đăng bản release có quyền ghi.

## Khoá ký Android (làm một lần, trước khi dùng hằng ngày)

- Android chỉ cho cài bản mới đè lên bản cũ khi **cùng khoá ký**. Mất khoá thì phải gỡ app, mất dữ liệu chưa sync.
- Khoá được giữ ở 2 nơi: **GitHub Secrets** (mã hoá, CI dùng để ký) và **một bản sao lưu offline của bạn**
  (file `.7z` mã hoá, cất trên USB hoặc ổ riêng). Không gửi khoá qua chat hay email.
- CI đọc 4 secret: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
  Chưa có secret thì CI vẫn build, nhưng ký bằng khoá tạm (có cảnh báo trong lần chạy).

### Tạo khoá (khoảng 10 phút, không cần cài gì lên máy)

Workflow **Create Android release key** tạo khoá trên máy ảo của GitHub rồi tự lưu vào 4 secret.
Khoá không hiện trong log, không vào repo, không đi qua chat.

1. **Tạo token tạm** để workflow ghi được secret:
   GitHub → ảnh đại diện → **Settings** → **Developer settings** → **Personal access tokens** →
   **Fine-grained tokens** → **Generate new token**.
   - Token name: `pomo-key-setup`
   - Expiration: **7 days** (hoặc Custom → ngày mai). Xong bước 5 bạn xoá token luôn.
   - Repository access: **Only select repositories** → `Focuspomo`
   - Permissions (quyền của repository): thêm **Secrets** → **Read and write**. Không cần quyền nào khác.
   - **Generate token** → copy token (GitHub chỉ hiện một lần).
2. **Thêm 2 secret tạm:** repo `Focuspomo` → **Settings** → **Secrets and variables** → **Actions** →
   tab **Secrets** (không dùng tab *Variables*, vì variable không được ẩn) → **New repository secret**.
   Trang này chỉ có 2 ô, **Name** và **Secret**, và mỗi lần chỉ tạo một secret. Làm 2 lần, mỗi lần bấm **Add secret**:
   - Lần 1: ô Name gõ `KEY_SETUP_TOKEN`, ô Secret dán token vừa copy.
   - Lần 2: bấm lại **New repository secret**. Ô Name gõ `KEY_BACKUP_PASSPHRASE`, ô Secret gõ một passphrase dài,
     ít nhất 12 ký tự (ví dụ 4–5 từ ngẫu nhiên), chỉ dùng chữ **không dấu**, số và ký hiệu, không thừa dấu cách ở đầu hay cuối.
     **Lưu nó vào trình quản lý mật khẩu trước khi dán.** Đây là chìa duy nhất mở bản sao lưu khoá.

   Xong, mục *Repository secrets* hiện đủ 2 tên. Giá trị luôn bị ẩn, kể cả với bạn.
3. **Chạy workflow:** tab **Actions** → **Create Android release key** → **Run workflow** → **Run workflow**.
   Đợi dấu ✓ xanh (khoảng 1–2 phút). Nếu khoá đã có thì workflow tự dừng, nên lỡ bấm thêm lần nữa
   cũng không ghi đè khoá cũ.
4. **Tải bản sao lưu:** mở lần chạy vừa xong → cuối trang, mục **Artifacts** → **android-key-backup**.
   File tải về là `.zip`, bên trong có `pomo-android-key-backup.7z`.
   - Mở thử bằng [7-Zip](https://www.7-zip.org) với passphrase ở bước 2, để chắc chắn mở được.
   - Cất file `.7z` vào USB hoặc ổ riêng, không để trên máy dùng chung.
   - GitHub tự xoá artifact sau 3 ngày, nên tải trong hôm đó.
   - Không mở được? Khi **chưa cài** APK nào ký bằng khoá này, cứ xoá 4 secret `ANDROID_*` rồi làm lại từ bước 3.
5. **Dọn dẹp:**
   - Xoá 2 secret `KEY_SETUP_TOKEN` và `KEY_BACKUP_PASSPHRASE` (Settings → Secrets and variables → Actions →
     biểu tượng thùng rác). Chỉ giữ lại 4 secret `ANDROID_*`.
   - Xoá token `pomo-key-setup` (Developer settings → Fine-grained tokens → **Delete**).
6. **Phát hành bản ký bằng khoá mới:** Actions → **Release** → **Run workflow** → gõ phiên bản, ví dụ `v0.2.0`.
   Trên Samsung: gỡ bản cũ **một lần**, rồi cài APK mới. Từ đó các bản sau cài đè lên và giữ nguyên dữ liệu.

### Khôi phục khoá (lỡ xoá secret, hoặc chuyển repo)

Giải nén `pomo-android-key-backup.7z` bằng passphrase. File `README.txt` bên trong ghi mật khẩu khoá.
Tạo lại 4 secret, mỗi secret một lần **New repository secret** (tên ở ô Name, giá trị ở ô Secret):

| Secret | Giá trị |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | Nội dung base64 của `release.jks`. Trên Windows, mở PowerShell trong thư mục đó và chạy `[Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path .\release.jks).Path)) \| Set-Clipboard`, rồi dán. |
| `ANDROID_KEYSTORE_PASSWORD` | Mật khẩu trong `README.txt` |
| `ANDROID_KEY_PASSWORD` | Mật khẩu trong `README.txt` (giống dòng trên) |
| `ANDROID_KEY_ALIAS` | `pomo` |

Xong thì xoá thư mục vừa giải nén và lịch sử clipboard (**Win + V** → **Clear all**).

## Nếu lộ secret

| Bị lộ | Làm ngay |
|---|---|
| Token Notion | Developer portal của Notion (`app.notion.com/developers/connections`) → connection của máy đó → **Refresh** token hoặc xoá connection |
| Khoá ký Android | Xoá 4 secret `ANDROID_*`, làm lại mục "Tạo khoá" ở trên, gỡ app cũ rồi cài bản mới |
| Tài khoản GitHub | Đổi mật khẩu, xem lại Settings → Sessions, gỡ token và app lạ |

Lỡ commit secret thì **coi như đã lộ**: thu hồi và tạo lại secret trước, sau đó mới xoá khỏi lịch sử git.
