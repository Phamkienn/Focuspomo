# Bảo mật

## Nguyên tắc

1. **Repo private + bật 2FA** cho tài khoản GitHub.
2. **Không bao giờ commit secret:** token Notion, mật khẩu, khoá ký (`.jks`), file `.env`.
   `.gitignore` đã chặn sẵn các loại file này. **gitleaks** quét toàn bộ lịch sử git mỗi lần push (CI),
   và trước mỗi commit nếu bật hook (`git config core.hooksPath .githooks`).
3. **Phase 0–2 không có quyền Internet** (khung app, lõi offline, App Blocker không cần mạng).
   CI đọc bản APK: nếu app xin quyền nào ngoài danh sách
   [`tool/allowed_android_permissions.txt`](tool/allowed_android_permissions.txt) thì build báo lỗi.
   Thêm một dòng vào danh sách đó là một quyết định bảo mật, phải ghi lý do trong commit.
   Hiện app chỉ xin: **thông báo** (`POST_NOTIFICATIONS`) và **báo thức đúng giờ**
   (`USE_EXACT_ALARM`, và `SCHEDULE_EXACT_ALARM` chỉ cho Android 12) để báo hết giờ khi app đóng.
   Màn hình khoá chỉ hiện đồng hồ đếm ngược, không hiện tên task.
   **Từ Phase 3** (sync với Notion) mới thêm quyền Internet, và chỉ dùng cho **api.notion.com** qua HTTPS:
   code có danh sách địa chỉ được phép (gọi địa chỉ khác là bị chặn) và CI kiểm tra không có địa chỉ mạng nào khác trong code.
   Android chỉ có quyền Internet kiểu bật/tắt, không giới hạn được theo địa chỉ, nên lớp giới hạn này nằm trong code của repo.
4. **Không SDK bên thứ ba** (analytics, quảng cáo, báo lỗi). App không gửi dữ liệu đi đâu.
   Analytics của Flutter cũng tắt khi build.
5. **Dữ liệu trên máy** (từ Phase 1a): một file SQLite mã hoá bằng SQLite3MultipleCiphers (ChaCha20-Poly1305).
   Khoá là 32 byte ngẫu nhiên, tạo trên máy lúc mở app lần đầu, chỉ nằm trong kho khoá của hệ điều hành
   (Android Keystore; iPad Keychain, chỉ máy này, không lên iCloud; Windows DPAPI gắn với tài khoản Windows).
   Mất khoá (ví dụ xoá dữ liệu app) thì app báo lỗi và **không bao giờ tự ghi đè** dữ liệu cũ;
   bạn chọn "Bắt đầu lại" thì file cũ được cất sang bên (vẫn mã hoá).
   Android tắt sao lưu lên cloud (`allowBackup=false` + `data_extraction_rules.xml`).
   Test trong CI kiểm tra: file không đọc được khi thiếu khoá, khoá sai bị từ chối, không có chữ nào lộ ra trong file.
6. **Notion** (từ Phase 3): mỗi máy một integration token riêng, quyền tối thiểu, chỉ kết nối database Schedule.
   Token chỉ lưu trong kho khoá của máy, không bao giờ nằm trong repo hay file.
   App chỉ nói chuyện qua HTTPS với `api.notion.com`.
7. **Chuỗi cung ứng:**
   - `pubspec.lock` phải khớp và đúng hash (`flutter pub get --enforce-lockfile`).
   - GitHub Actions ghim theo commit SHA và chỉ dùng action của chính GitHub (`actions/*`).
   - Flutter tải thẳng từ repo chính thức `flutter/flutter`, không qua action bên thứ ba.
   - Dependabot mở PR cập nhật hằng tuần.
8. **Quyền của CI tối thiểu:** mặc định `permissions: {}`. Chỉ bước đăng bản release có quyền ghi.

## Khoá ký Android (làm trước Phase 1)

- Android chỉ cho cài bản mới đè lên bản cũ khi **cùng khoá ký**. Mất khoá thì phải gỡ app, mất dữ liệu chưa sync.
- Khoá được giữ ở 2 nơi: **GitHub Secrets** (mã hoá, CI dùng để ký) và **một bản backup offline của bạn**
  (USB hoặc trình quản lý mật khẩu). Không gửi khoá qua chat hay email.
- CI đọc 4 secret: `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`, `ANDROID_KEY_ALIAS`, `ANDROID_KEY_PASSWORD`.
  Chưa có secret thì CI vẫn build, nhưng ký bằng khoá tạm (có cảnh báo trong lần chạy).

## Nếu lộ secret

| Bị lộ | Làm ngay |
|---|---|
| Token Notion | Vào trang quản lý integration của Notion (`notion.so/profile/integrations`) → chọn integration của máy đó → tạo lại secret hoặc xoá integration |
| Khoá ký Android | Tạo khoá mới, cập nhật 4 secret, gỡ app cũ rồi cài bản mới |
| Tài khoản GitHub | Đổi mật khẩu, xem lại Settings → Sessions, gỡ token và app lạ |

Lỡ commit secret thì **coi như đã lộ**: thu hồi và tạo lại secret trước, sau đó mới xoá khỏi lịch sử git.
