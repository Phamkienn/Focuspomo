# Pomo

App Pomodoro cá nhân cho **Samsung (Android), iPad và Windows**. Repo private, chỉ dành cho bạn.
"Pomo" là tên tạm, đổi lúc nào cũng được.

<p>
  <img src="docs/screenshots/phone-pile.png" width="160" alt="Đồng hồ và đống cà chua của tuần">
  <img src="docs/screenshots/phone-ruler.png" width="160" alt="Thước chỉnh thời gian tập trung">
  <img src="docs/screenshots/phone-focus.png" width="160" alt="Đang tập trung">
  <img src="docs/screenshots/phone-summary.png" width="160" alt="Thống kê">
  <img src="docs/screenshots/phone-calendar.png" width="160" alt="Lịch các phiên">
  <img src="docs/screenshots/phone-settings.png" width="160" alt="Cài đặt">
</p>

## Trạng thái

- **Phase 0** ✅ (v0.1.0): khung app, build tự động.
- **Phase 1a** ✅ (v0.2.0): bộ đếm giờ chạy thật, task với cycle, gợi ý chia cycle, giữ để dừng, thông báo, dữ liệu mã hoá.
- **Phase 1b** (v0.3.0, bản sửa v0.3.1 là bản này):
  - **Đống cà chua có trọng lực** thay cho quả cà chua to: mỗi phiên trong tuần là một quả (dừng sớm là quả vàng buồn),
    rơi xuống khi xong phiên, lăn theo hướng trọng lực thật khi nghiêng máy (lật ngược máy thì đổ lên đầu màn hình),
    chạm để đẩy. Tuần mới thì đống làm lại từ đầu.
  - **Thước chỉnh giờ** (v0.3.1): chạm vào số giờ, kéo thước để chọn số phút tập trung của task, bấm **Xong**.
  - **Chuyển động đồng hồ:** bấm Bắt đầu thì số trôi xuống giữa, đống cà chua trượt xuống khuất; xong phiên thì trồi lên lại.
    Đổi task thì từng chữ số lăn sang số mới.
  - **Vuốt 4 hướng** quanh đồng hồ: lên = Thống kê, trái = Lịch, phải = Cài đặt (mỗi màn cũng có nút).
  - **Thống kê** theo ngày/tuần/tháng: giờ tập trung (so với cùng thời điểm kỳ trước), trung bình mỗi ngày, biểu đồ cột,
    lưới cà chua, tỉ lệ từng task, tổng từ trước đến nay và chuỗi ngày liên tiếp.
  - **Lịch**: các phiên trên dòng thời gian (ngày hoặc tuần); thêm phiên quên bấm giờ, sửa hoặc xoá phiên.
    Các phiên liền nhau của cùng một task (nghỉ giữa không quá 15 phút) gộp thành **một khối**, giờ nghỉ là vạch nhạt
    hơn; bấm khối để chọn phiên cần sửa (v0.3.1).
  - **Cài đặt**: sáng/tối, âm thanh, rung, cà chua lăn theo độ nghiêng, tuần bắt đầu từ Thứ Hai hay Chủ Nhật.
- **Phase 1c** (tiếp theo): tạm dừng khi bị làm phiền (không mất cà chua).
- Lộ trình đầy đủ: [docs/PLAN.md](docs/PLAN.md) mục 7. Thiết kế: [docs/design/DESIGN_REFERENCE.md](docs/design/DESIGN_REFERENCE.md).

## Cách dùng nhanh

| Muốn | Làm |
|---|---|
| Chọn, sửa hoặc thêm task | Bấm tên task dưới đồng hồ. Bút chì = sửa, **+ Task mới** = thêm |
| Đổi số phút tập trung | **Chạm vào số giờ** → kéo thước (mỗi vạch 1 phút) → **Xong**. Lưu cho task đang chọn |
| Chia cycle cho một khoảng thời gian | Trong màn sửa task, mục **Gợi ý chia cycle**: gõ `30` hoặc `30-40` rồi bấm một gợi ý |
| Bắt đầu / dừng | **Bắt đầu**. Muốn dừng: **giữ ngón tay trên màn hình** khoảng 1,5 giây. Dừng trước 1 phút thì phiên không được lưu |
| Hết giờ tập trung | **Nghỉ** (ngắn/dài tuỳ cycle), **+5 phút**, hoặc **Bỏ qua nghỉ** để vào cycle tiếp ngay |
| Làm lại từ cycle 1 | Ở màn chờ, bấm **Về cycle 1** |
| Xem thống kê | Vuốt **lên** trên đồng hồ (hoặc nút biểu đồ). Vuốt **xuống** hoặc nút ⌄ để quay lại |
| Xem, thêm, sửa phiên | Vuốt **sang trái** (hoặc nút lịch). **+** thêm phiên quên bấm giờ; bấm vào một khối để sửa hoặc xoá (khối gộp nhiều phiên thì chọn phiên trong danh sách) |
| Cài đặt | Vuốt **sang phải** (hoặc nút ☰) |
| Đẩy đống cà chua | Chạm vào đống, hoặc nghiêng/lật máy (Samsung, iPad). Máy nằm phẳng thì cà chua nằm dưới đáy |

Đang tập trung thì không vuốt sang màn khác được, để khỏi lỡ tay. Nút Back của Samsung luôn đưa về đồng hồ.

Lần đầu bấm **Bắt đầu**, Samsung và iPad hỏi quyền thông báo: chọn **Cho phép** để được báo khi hết giờ lúc app đang đóng.
Windows chưa có thông báo khi app đóng; khi app đang mở (kể cả thu nhỏ) thì phát âm báo.

## Tải và cài

Bản cài nằm ở mục **Releases** của repo. Repo private nên phải **đăng nhập GitHub** trên trình duyệt mới tải được.

| Máy | File | Cách cài |
|---|---|---|
| **Samsung** | `pomo-…-android.apk` | Mở file vừa tải → máy hỏi "cài app không rõ nguồn" → **Cài đặt** → cho phép nguồn này → **Cài đặt**. Nếu máy bật **Auto Blocker** (Cài đặt → Bảo mật và quyền riêng tư → Auto Blocker) thì tắt tạm khi cài. |
| **Windows** | `pomo-…-windows-x64.zip` | Giải nén vào một thư mục, ví dụ `C:\Apps\Pomo` → chạy `pomo.exe`. Windows báo "Windows protected your PC" vì app chưa ký số → **More info** → **Run anyway**. |
| **iPad** | `pomo-…-ipad-unsigned.ipa` | Build bằng tay (tab **Actions** → **Build iPad** → **Run workflow**), rồi cài từ Windows bằng **Sideloadly** + Apple ID miễn phí. Phải ký lại sau 7 ngày, dữ liệu vẫn còn. Xem [docs/PLAN.md](docs/PLAN.md) mục 6.3. |

Biết máy đang cài bản nào: **Cài đặt** → cuối trang, ví dụ `Phiên bản 0.3.1+20 · a1b2c3d`.

> **Cập nhật trên Samsung:** bản mới chỉ cài đè được bản cũ khi cùng **khoá ký**.
> Chưa có khoá ký chính thức thì mỗi bản build ký bằng một khoá tạm khác nhau: muốn cài bản mới
> phải gỡ bản cũ, và **gỡ app là mất dữ liệu trên máy**. Vì vậy hãy tạo khoá ký chính thức
> trước khi dùng hằng ngày: xem [SECURITY.md](SECURITY.md) mục "Khoá ký Android".
> Lần đầu chuyển sang bản có khoá chính thức vẫn phải gỡ bản cũ một lần.

## Build tự động (GitHub Actions)

| Workflow | Chạy khi | Kết quả |
|---|---|---|
| **CI** | Mỗi lần push | Quét secret, kiểm tra code, test, build APK (mở lần chạy → mục *Artifacts*) |
| **Release** | Bấm tay: tab **Actions** → **Release** → **Run workflow** → gõ phiên bản ghi trong `pubspec.yaml` (bản này: `v0.3.1`). Gõ sai thì workflow dừng và báo số đúng | APK + bản Windows → mục **Releases** |
| **Build iPad** | Bấm tay | File `.ipa` (máy macOS tốn quota gấp ~10 lần nên không chạy tự động) |
| **Create Android release key** | Bấm tay, **chỉ một lần** (các bước ở [SECURITY.md](SECURITY.md)) | Tạo khoá ký Android, lưu vào secret, kèm bản sao lưu mã hoá cho bạn giữ |

## Cấu trúc

| Thư mục | Nội dung |
|---|---|
| `lib/` | Code app (Flutter/Dart): `domain/` luật bộ đếm giờ và gợi ý chia cycle, `data/` database mã hoá, `features/` các màn hình, `services/` thông báo, `theme/` màu và font |
| `test/` | Test chạy trong CI |
| `test_preview/` | Vẽ ảnh chụp màn hình cho `docs/screenshots/` và ảnh gốc của icon |
| `tool/` | Script: tạo icon, kiểm tra quyền Android |
| `android/…/kotlin/` | Thông báo Android: đếm ngược + báo hết giờ (`PomoNotifier.kt`) |
| `ios/Runner/AppDelegate.swift` | Thông báo iPad |
| `android/`, `ios/`, `windows/` | Phần riêng từng nền tảng |
| `docs/` | Kế hoạch, thiết kế, ảnh tham khảo |
| `.github/` | CI, Dependabot |

## Phát triển

Cần Flutter 3.50.1 (cùng bản với CI).

```bash
flutter pub get
```

```bash
flutter test
```

Vẽ lại ảnh chụp màn hình và icon sau khi đổi giao diện:

```bash
flutter test test_preview --update-goldens
```

```bash
python3 tool/make_icons.py
```

Bật quét secret trước mỗi commit (cần cài `gitleaks`):

```bash
git config core.hooksPath .githooks
```

## Ghi công

- Font **Nunito**: SIL Open Font License 1.1 ([assets/fonts/OFL.txt](assets/fonts/OFL.txt)).
- Icon và nhân vật cà chua: tự vẽ bằng code (`lib/features/pile/tomato_art.dart`, `test_preview/icon_painter.dart`).
- Ảnh trong `docs/design/reference/` là ảnh của bên thứ ba, chỉ để tham khảo, không đưa vào app.
