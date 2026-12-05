# Pomo

App Pomodoro cá nhân cho **Samsung (Android), iPad và Windows**. Repo private, chỉ dành cho bạn.
"Pomo" là tên tạm, đổi lúc nào cũng được.

<p>
  <img src="docs/screenshots/phone-pile.png" width="160" alt="Đồng hồ và đống cà chua của tuần">
  <img src="docs/screenshots/phone-ruler.png" width="160" alt="Thước chỉnh thời gian tập trung">
  <img src="docs/screenshots/phone-focus.png" width="160" alt="Đang tập trung">
  <img src="docs/screenshots/phone-paused.png" width="160" alt="Tạm dừng khi bị gián đoạn">
  <img src="docs/screenshots/phone-summary.png" width="160" alt="Thống kê">
  <img src="docs/screenshots/phone-calendar.png" width="160" alt="Lịch các phiên">
  <img src="docs/screenshots/phone-settings.png" width="160" alt="Cài đặt">
</p>

## Trạng thái

- **Phase 0** ✅ (v0.1.0): khung app, build tự động.
- **Phase 1a** ✅ (v0.2.0): bộ đếm giờ chạy thật, task với cycle, gợi ý chia cycle, giữ để dừng, thông báo, dữ liệu mã hoá.
- **Phase 1b** ✅ (v0.3.0, bản sửa v0.3.1):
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
- **Phase 1c** ✅ (v0.4.0, bản này):
  - **Tạm dừng khi bị gián đoạn**: đang tập trung có nút **Tạm dừng**. Mặc định tối đa 2 lần mỗi cycle, mỗi lần 5 phút;
    hết 5 phút thì đồng hồ tự chạy tiếp và báo cho bạn. Tạm dừng không làm cà chua buồn; phiên ghi lại số lần và số phút
    tạm dừng (xem trong Lịch). Chế độ thi thì không có tạm dừng. Thông báo hiện "tạm dừng", giờ báo hết giờ dời theo.
  - **Tự chạy tiếp** (tắt sẵn): hết tập trung thì vào nghỉ luôn, hết nghỉ thì sang cycle sau, không cần bấm.
  - **Ngày mới bắt đầu lúc** (0:00 sẵn, chọn được đến 6:00): thức khuya thì phiên lúc 1–2 giờ sáng vẫn tính cho hôm trước
    trong Thống kê, Lịch, chuỗi ngày và đống cà chua.
  - Các lựa chọn này nằm trong **Cài đặt** → **Tập trung** và **Ngày & tuần**.
- **Phase 2** (tiếp theo, v0.5): App Blocker, Samsung trước rồi Windows.
- Lộ trình đầy đủ: [docs/PLAN.md](docs/PLAN.md) mục 7. Thiết kế: [docs/design/DESIGN_REFERENCE.md](docs/design/DESIGN_REFERENCE.md).

## Cách dùng nhanh

| Muốn | Làm |
|---|---|
| Chọn, sửa hoặc thêm task | Bấm tên task dưới đồng hồ. Bút chì = sửa, **+ Task mới** = thêm |
| Đổi số phút tập trung | **Chạm vào số giờ** → kéo thước (mỗi vạch 1 phút) → **Xong**. Lưu cho task đang chọn |
| Chia cycle cho một khoảng thời gian | Trong màn sửa task, mục **Gợi ý chia cycle**: gõ `30` hoặc `30-40` rồi bấm một gợi ý |
| Bắt đầu / dừng | **Bắt đầu**. Muốn dừng: **giữ ngón tay trên màn hình** khoảng 1,5 giây. Dừng trước 1 phút thì phiên không được lưu |
| Bị gọi, có người hỏi | Bấm **Tạm dừng**, xong việc bấm **Tiếp tục**. Quên thì sau 5 phút đồng hồ tự chạy tiếp |
| Hết giờ tập trung | **Nghỉ** (ngắn/dài tuỳ cycle), **+5 phút**, hoặc **Bỏ qua nghỉ** để vào cycle tiếp ngay. Bật **Tự chạy tiếp** trong Cài đặt thì khỏi bấm |
| Hay thức khuya | **Cài đặt** → **Ngày mới bắt đầu lúc** → ví dụ `4:00` |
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
| **iPad** | `pomo-…-ipad-unsigned.ipa` | Cài từ Windows bằng **Sideloadly** + Apple ID miễn phí, ký lại mỗi 7 ngày. Xem [Cài trên iPad](#cài-trên-ipad-miễn-phí) ngay dưới. |

Biết máy đang cài bản nào: **Cài đặt** → cuối trang, ví dụ `Phiên bản 0.4.0+20 · a1b2c3d`.

### Cài trên iPad (miễn phí)

Đã chọn **cách A** ([docs/PLAN.md](docs/PLAN.md) mục 6.3): GitHub build file `.ipa` chưa ký, bạn tự ký bằng Apple ID
miễn phí khi cài. Không cần máy Mac, không tốn tiền; đổi lại phải **ký lại mỗi 7 ngày**.

**Chuẩn bị một lần**

1. Trên Windows, cài **iTunes** và **iCloud** bản tải từ trang của Apple, **không dùng bản Microsoft Store**
   (đang có bản Store thì gỡ trước). Sideloadly cần hai bản này để nói chuyện với iPad.
2. Tải **Sideloadly** từ trang chính thức `sideloadly.io` và cài.
3. Nên tạo **một Apple ID riêng** chỉ để ký app (không phải Apple ID chính có ảnh, iCloud, thẻ thanh toán).
   Sideloadly cần đăng nhập Apple ID để xin chứng chỉ; dùng ID phụ thì nếu có gì cũng không ảnh hưởng tài khoản chính.
4. Trên iPad: **Cài đặt** → **Quyền riêng tư & Bảo mật** → **Chế độ nhà phát triển** → bật → iPad khởi động lại → xác nhận **Bật**.
   (Mục này chỉ hiện sau lần cài đầu tiên bằng Sideloadly; nếu chưa thấy thì làm bước dưới trước rồi quay lại.)

**Lấy file `.ipa`**

5. Trên GitHub: tab **Actions** → **Build iPad (unsigned .ipa)** → **Run workflow** (để *Use workflow from* là `main`). Ô *release-tag* gõ `v0.4.0`
   để file được đính luôn vào mục **Releases** của bản đó. Chờ khoảng 15–25 phút.
6. Tải `pomo-0.4.0-…-ipad-unsigned.ipa` ở **Releases** (hoặc trong lần chạy workflow, mục *Artifacts*, giữ 14 ngày).

**Cài**

7. Cắm iPad vào máy Windows bằng cáp, mở khoá iPad, bấm **Tin cậy** máy tính này.
8. Mở Sideloadly: kéo file `.ipa` vào, chọn iPad, gõ Apple ID (ID phụ ở bước 3) → **Start** → nhập mật khẩu và mã 2 bước nếu được hỏi.
9. Lần đầu mở app trên iPad mà bị báo "Nhà phát triển không được tin cậy": **Cài đặt** → **Cài đặt chung** →
   **Quản lý VPN & Thiết bị** → chọn Apple ID của bạn → **Tin cậy**.

**Mỗi 7 ngày**

- Hết 7 ngày app không mở được nữa (dữ liệu vẫn còn). Cắm iPad, làm lại bước 8 với **cùng file `.ipa`** (hoặc bản mới hơn):
  app được ký lại, dữ liệu giữ nguyên. **Đừng xoá app** trên iPad, xoá là mất dữ liệu.
- Bản mới: làm bước 5–6 với tag mới rồi bước 8, dữ liệu cũng giữ nguyên.
- Apple ID miễn phí chỉ ký được tối đa 3 app cùng lúc trên một máy.
- Không cắm được iPad: thử cáp hoặc cổng khác, giữ màn hình iPad sáng, cài lại iTunes/iCloud bản web rồi khởi động lại máy.

> **Cập nhật trên Samsung:** bản mới chỉ cài đè được bản cũ khi cùng **khoá ký**.
> Chưa có khoá ký chính thức thì mỗi bản build ký bằng một khoá tạm khác nhau: muốn cài bản mới
> phải gỡ bản cũ, và **gỡ app là mất dữ liệu trên máy**. Vì vậy hãy tạo khoá ký chính thức
> trước khi dùng hằng ngày: xem [SECURITY.md](SECURITY.md) mục "Khoá ký Android".
> Lần đầu chuyển sang bản có khoá chính thức vẫn phải gỡ bản cũ một lần.

## Build tự động (GitHub Actions)

| Workflow | Chạy khi | Kết quả |
|---|---|---|
| **CI** | Mỗi lần push | Quét secret, kiểm tra code, test, build APK (mở lần chạy → mục *Artifacts*) |
| **Release** | Bấm tay: tab **Actions** → **Release** → **Run workflow** → gõ phiên bản ghi trong `pubspec.yaml` (bản này: `v0.4.0`). Gõ sai thì workflow dừng và báo số đúng | APK + bản Windows → mục **Releases** |
| **Build iPad** | Bấm tay, ô *release-tag* gõ tag cần đính (ví dụ `v0.4.0`) | File `.ipa` (máy macOS tốn quota gấp ~10 lần nên không chạy tự động). Cài: [Cài trên iPad](#cài-trên-ipad-miễn-phí) |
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
