# Pomo

App Pomodoro cá nhân cho **Samsung (Android), iPad và Windows**. Repo private, chỉ dành cho bạn.
"Pomo" là tên tạm, đổi lúc nào cũng được.

<p>
  <img src="docs/screenshots/phone-light.png" width="220" alt="Màn hình chính (sáng)">
  <img src="docs/screenshots/phone-dark.png" width="220" alt="Màn hình chính (tối)">
</p>

## Trạng thái

- **Phase 0 (đang làm):** khung app + build tự động. App mới có màn hình chính, chưa đếm giờ.
- Lộ trình đầy đủ: [docs/PLAN.md](docs/PLAN.md) mục 7. Thiết kế: [docs/design/DESIGN_REFERENCE.md](docs/design/DESIGN_REFERENCE.md).

## Tải và cài

Bản cài nằm ở mục **Releases** của repo. Repo private nên phải **đăng nhập GitHub** trên trình duyệt mới tải được.

| Máy | File | Cách cài |
|---|---|---|
| **Samsung** | `pomo-…-android.apk` | Mở file vừa tải → máy hỏi "cài app không rõ nguồn" → **Cài đặt** → cho phép nguồn này → **Cài đặt**. Nếu máy bật **Auto Blocker** (Cài đặt → Bảo mật và quyền riêng tư → Auto Blocker) thì tắt tạm khi cài. |
| **Windows** | `pomo-…-windows-x64.zip` | Giải nén vào một thư mục, ví dụ `C:\Apps\Pomo` → chạy `pomo.exe`. Windows báo "Windows protected your PC" vì app chưa ký số → **More info** → **Run anyway**. |
| **iPad** | `pomo-…-ipad-unsigned.ipa` | Build bằng tay (tab **Actions** → **Build iPad** → **Run workflow**), rồi cài từ Windows bằng **Sideloadly** + Apple ID miễn phí. Phải ký lại sau 7 ngày, dữ liệu vẫn còn. Xem [docs/PLAN.md](docs/PLAN.md) mục 6.3. |

Biết máy đang cài bản nào: dòng chữ nhỏ cuối màn hình, ví dụ `Bản thử Phase 0 · 0.1.0+12 · a1b2c3d`.

> **Cập nhật trên Samsung:** bản mới chỉ cài đè được bản cũ khi cùng khoá ký.
> Hiện CI dùng khoá tạm, nên trước khi dùng hằng ngày (Phase 1) sẽ tạo khoá ký chính thức
> (xem [SECURITY.md](SECURITY.md)). Ở Phase 0 nếu không cài đè được thì gỡ bản cũ rồi cài lại.

## Build tự động (GitHub Actions)

| Workflow | Chạy khi | Kết quả |
|---|---|---|
| **CI** | Mỗi lần push | Quét secret, kiểm tra code, test, build APK (mở lần chạy → mục *Artifacts*) |
| **Release** | Bấm tay: tab **Actions** → **Release** → **Run workflow** → gõ phiên bản, ví dụ `v0.1.0` | APK + bản Windows → mục **Releases** |
| **Build iPad** | Bấm tay | File `.ipa` (máy macOS tốn quota gấp ~10 lần nên không chạy tự động) |

## Cấu trúc

| Thư mục | Nội dung |
|---|---|
| `lib/` | Code app (Flutter/Dart). `theme/` màu và font, `features/home/` màn hình chính và nhân vật cà chua |
| `test/` | Test chạy trong CI |
| `test_preview/` | Vẽ ảnh chụp màn hình cho `docs/screenshots/` và ảnh gốc của icon |
| `tool/` | Script: tạo icon, kiểm tra quyền Android |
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
- Icon và nhân vật cà chua: tự vẽ bằng code (`lib/features/home/tomato_mascot.dart`).
- Ảnh trong `docs/design/reference/` là ảnh của bên thứ ba, chỉ để tham khảo, không đưa vào app.
