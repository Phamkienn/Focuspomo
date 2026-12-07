# Pomo

App Pomodoro cá nhân cho **Samsung (Android), iPad và Windows**. Repo private, chỉ dành cho bạn.
"Pomo" là tên tạm, đổi lúc nào cũng được.

<p>
  <img src="docs/screenshots/phone-pile.png" width="160" alt="Đồng hồ và đống cà chua của tuần">
  <img src="docs/screenshots/phone-ruler.png" width="160" alt="Thước chỉnh thời gian tập trung">
  <img src="docs/screenshots/phone-focus.png" width="160" alt="Đang tập trung">
  <img src="docs/screenshots/phone-paused.png" width="160" alt="Tạm dừng khi bị gián đoạn">
  <img src="docs/screenshots/phone-blocking.png" width="160" alt="Đang chặn app ở chế độ nghiêm ngặt">
  <img src="docs/screenshots/phone-block-list.png" width="160" alt="Danh sách chặn app">
  <img src="docs/screenshots/phone-today.png" width="160" alt="Hôm nay: các buổi học từ Notion Schedule">
  <img src="docs/screenshots/phone-session.png" width="160" alt="Đang chạy cả buổi học, block 1/2">
  <img src="docs/screenshots/phone-summary.png" width="160" alt="Thống kê">
  <img src="docs/screenshots/phone-calendar-plan.png" width="160" alt="Lịch: kế hoạch từ Notion và các phiên">
  <img src="docs/screenshots/phone-notion-connected.png" width="160" alt="Notion: đồng bộ phiên giữa các máy qua Focus Log">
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
- **Phase 1c** ✅ (v0.4.0):
  - **Tạm dừng khi bị gián đoạn**: đang tập trung có nút **Tạm dừng**. Mặc định tối đa 2 lần mỗi cycle, mỗi lần 5 phút;
    hết 5 phút thì đồng hồ tự chạy tiếp và báo cho bạn. Tạm dừng không làm cà chua buồn; phiên ghi lại số lần và số phút
    tạm dừng (xem trong Lịch). Chế độ thi thì không có tạm dừng. Thông báo hiện "tạm dừng", giờ báo hết giờ dời theo.
  - **Tự chạy tiếp** (tắt sẵn): hết tập trung thì vào nghỉ luôn, hết nghỉ thì sang cycle sau, không cần bấm.
  - **Ngày mới bắt đầu lúc** (0:00 sẵn, chọn được đến 6:00): thức khuya thì phiên lúc 1–2 giờ sáng vẫn tính cho hôm trước
    trong Thống kê, Lịch, chuỗi ngày và đống cà chua.
  - Các lựa chọn này nằm trong **Cài đặt** → **Tập trung** và **Ngày & tuần**.
- **Phase 2** ✅ (v0.5.0): **Chặn app khi tập trung**.
  - **Samsung**: mở app trong danh sách chặn (TikTok, YouTube…) lúc đang tập trung thì Pomo che app đó bằng màn hình chặn:
    cà chua của app, thời gian còn lại, nút **Quay lại tập trung**. Vẫn chặn khi Pomo đang đóng, đến hết phiên.
    Cần bật quyền một lần: xem [Bật chặn app trên Samsung](#bật-chặn-app-trên-samsung).
  - **Windows**: chương trình trong danh sách (Discord, Steam, game…) hoặc cửa sổ có **từ khoá trong tiêu đề**
    (ví dụ tab "YouTube" trong Chrome) bị thu xuống thanh tác vụ, Pomo hiện lên với dòng "Đã chặn …". Chỉ chặn khi Pomo đang mở
    (thu nhỏ cũng được).
  - **iPad**: Apple không cho app chặn app khác. Bấm Bắt đầu thì Pomo nhắc bật **Tập trung (Focus)** của iPad (tắt nhắc được).
  - **Một danh sách chặn cho mỗi máy**, dùng chung cho mọi task; task nào không cần chặn (ví dụ "Thư giãn") thì tắt
    **Chặn app khi tập trung** trong màn sửa task.
  - **Chặn cả lúc nghỉ** (tắt sẵn) và **Nghiêm ngặt** (tắt sẵn): khi đang chặn thì phải **giữ 10 giây** mới dừng được,
    không sửa được danh sách, không tắt được hai công tắc này cho đến hết phiên.
  - Không bao giờ chặn: Điện thoại, Tin nhắn, bàn phím, màn hình chính, Cài đặt, Google Maps, app xác thực 2 bước
    (Samsung); Explorer, Task Manager, màn hình khoá (Windows). App ngân hàng không có trong gợi ý, chỉ bị chặn nếu bạn tự chọn.
- **v0.5.1**:
  - **Đếm giờ trên màn hình khoá**: bật màn hình lên lúc Pomo đang chạy là thấy thời gian còn lại, kể cả khi Pomo đang đóng.
    Samsung: thông báo đếm ngược (im lặng) hiện trên màn hình khoá. iPad (iPadOS 17 trở lên): Hoạt động trực tiếp (Live Activity).
    Xem [Đếm giờ trên màn hình khoá](#đếm-giờ-trên-màn-hình-khoá).
  - Thông báo **không còn ghi tên task** (màn hình khoá thì ai cầm máy cũng đọc được), chỉ ghi "Đang tập trung · Cycle 1/4".
  - **Cỡ giao diện**: **Cài đặt** → **Giao diện** → **Cỡ giao diện**. **Tự động** (sẵn) làm mọi thứ trên iPad to hơn
    20–50% tuỳ cỡ màn hình (iPad thường 130%); chọn tay được 100%, 115%, 130%, 150%, cả trên Windows.
  - Chặn app chắc hơn: dịch vụ chặn tự kiểm tra lại danh sách luôn cho phép (Điện thoại, Tin nhắn…), quên danh sách của phiên
    ngay khi phiên hết; Windows không bị treo theo chương trình bị treo.
  - Cài trên Samsung: Play Protect chặn vì Pomo dùng dịch vụ Trợ năng. Cách cài: [Play Protect chặn cài](#samsung-play-protect-chặn-cài).
- **Phase 3** ✅ (v0.6.0, bản sửa v0.6.1): **Notion Schedule**.
  - Kết nối database **Schedule** trong Notion, mỗi máy một connection riêng: [Kết nối Notion](#kết-nối-notion-schedule).
  - **v0.6.1**: hướng dẫn trong app theo giao diện mới của Notion (Notion đổi "integration" thành **connection**, tạo ở
    **Developer portal**); ô token nhận mọi dạng API token mới (không còn đòi bắt đầu bằng `ntn_`).
  - Nút **Hôm nay** (biểu tượng tờ lịch, góc trên bên trái đồng hồ): các buổi hôm nay, buổi trễ chưa xong, mục tiêu dài ngày
    (còn bao nhiêu ngày). Mỗi buổi tách thành các **block** từ to-do trong trang (ví dụ `Block 1 · Vocabulary (15–20 min)`),
    kèm **gợi ý chia cycle** theo số phút ghi trong block.
  - **Bắt đầu cả buổi**: chạy hết các block liền nhau, nghỉ giữa các block, tự sang block sau. Chạm một block để chạy riêng block đó.
    Tag của block lấy từ cột **Task type** (Pomo tự tạo tag cùng màu); block không khớp thì Pomo hỏi một lần rồi nhớ.
  - **Ghi tiến độ vào Notion** (bật sẵn, tắt được): bắt đầu thì Status thành **In progress**, xong block nào tick to-do đó,
    xong hết thì **Done**. Pomo không bao giờ xoá, đổi tên hay tạo dòng trong Notion.
  - Không có mạng vẫn dùng được: Pomo giữ bản sao gần nhất, các thay đổi chờ và gửi lại theo thứ tự khi có mạng.
    **Nhật ký sync** trong màn Notion.
  - Từ bản này app có quyền **Internet**, nhưng chỉ nói chuyện với `api.notion.com` qua HTTPS, và chỉ sau khi bạn kết nối.
    Chi tiết: [SECURITY.md](SECURITY.md) mục 7.
- **Phase 4** ✅ (v0.7.0): **Đồng bộ giữa các máy** và Notion trong Lịch.
  - **Focus Log**: mỗi phiên tập trung (máy nào cũng vậy) thành một dòng trong database **Focus Log** cạnh Schedule. Samsung,
    iPad và Windows đọc lại các dòng của nhau, nên **cà chua, Thống kê và Lịch giống nhau trên mọi máy**. Sửa hay xoá phiên
    trên máy nào thì các máy khác cũng đổi theo ở lần sync sau. Lần sync đầu, mỗi máy gửi lên cả lịch sử cũ của nó.
    Tắt được: **Cài đặt** → **Notion** → **Đồng bộ phiên giữa các máy**. Cách bật: [Focus Log](#focus-log-đồng-bộ-giữa-các-máy).
  - **Kế hoạch trong Lịch**: dải **Kế hoạch** phía trên dòng thời gian hiện các buổi trong Schedule của ngày đó (tên, số block
    đã xong, thanh màu các block, số phút còn lại), như sự kiện "cả ngày" của lịch thường. Trên dòng thời gian, buổi hôm nay
    hiện thành **khối nét đứt "dự kiến"** xếp nối nhau từ bây giờ (Schedule chỉ có thời lượng, không có giờ); buổi có giờ trong
    Due date (bật Include time) thì nằm đúng giờ đó. Xem trước được **30 ngày tới**; chạm buổi để xem các block.
  - **Xoay ngang** (Samsung, iPad): đồng hồ và các nút quanh nó **to ra theo chiều thấp của màn hình** thay vì phóng to cả
    giao diện. **Cỡ giao diện → Tự động** trở lại 100% trên mọi máy (vẫn chọn tay được 115–150%).
  - Sửa lỗi: buổi được thêm vào Schedule từ trước (ví dụ cả tuần sau) không bao giờ được đọc to-do, nên chỉ hiện một block.
- **v1.0.0** ✅ (bản hoàn chỉnh):
  - **Giữ 10 giây để dừng** trên mọi máy (Samsung, iPad, Windows), có chặn app hay không. Trước đây máy không chặn app
    (iPad) chỉ cần giữ 1,5 giây. **Nghiêm ngặt** giờ là: đang chặn thì không sửa được danh sách, và dừng nghỉ cũng phải giữ 10 giây.
  - **Xoay ngang trên Samsung**: dòng task, chấm cycle, ghi chú chặn app, nút **Tạm dừng** và thanh giữ 10 giây không còn
    chồng lên nhau. Nút Tạm dừng (hay Tiếp tục) và dòng "còn 2 lần · tối đa 5 phút" nằm cạnh nhau trên một hàng riêng, ngay
    trên thanh giữ; chữ phía trên tự thu nhỏ một chút nếu màn hình thấp.
  - **Xoay iPad**: đống cà chua xoay theo màn hình, quả nào nằm đâu vẫn nằm đó, không còn bị dồn vào một góc rồi đổ lại;
    trọng lực đúng hướng ngay khi xoay (trước đây iPad báo hướng màn hình chậm khoảng nửa giây nên cà chua lăn sai hướng).
- **v1.1.0** ✅ (bản này), sửa theo lần dùng thử trên Samsung và iPad:
  - **Xoay ngang**: từ cycle 2 trở đi (có dòng "Hết giờ nghỉ · sẵn sàng chưa?" và nút **Về cycle 1**) các khối không còn
    chồng lên nhau. Khi xoay ngang, **Bắt đầu** và **Về cycle 1** nằm cạnh nhau ở cuối màn hình; lúc nghỉ, nút **Dừng nghỉ**
    cũng vậy. Cả cụm nằm **giữa màn hình** trên Samsung (trước đây lệch sang phải vì phần chừa cho camera chỉ ở một bên).
  - **Chữ nhỏ lại khi xoay ngang**: đồng hồ vẫn to; tên task, chấm cycle, ghi chú và các nút chỉ to vừa phải.
  - **Thông báo đếm ngược** (Samsung): chữ "Đang tập trung" và cycle bên trái, **đồng hồ to bên phải**, không còn dính vào
    tiêu đề.
  - **Giữ màn hình sáng** khi đang tập trung hoặc nghỉ, lúc Pomo đang mở. Tắt được: **Cài đặt** → **Âm thanh & màn hình**.
  - **Âm thanh riêng của Pomo** (tự tạo, không lấy của app khác): bắt đầu, tạm dừng, tiếp tục, dừng, hết giờ tập trung, xong
    cả chuỗi, bắt đầu nghỉ, hết giờ nghỉ. Kêu khi Pomo đang mở; app đóng thì vẫn là thông báo như cũ. Theo âm lượng hệ thống
    và thông báo của máy, máy để im lặng thì không kêu. Tắt: **Cài đặt** → **Âm thanh & màn hình** → **Âm thanh**.
  - **Mượt hơn** khi bấm Bắt đầu, lúc hết giờ và khi bấm Nghỉ: màn hình không dựng lại mọi thứ ở từng khung hình, bỏ hiệu ứng
    nhoè (tốn máy nhất), đồng bộ Notion đợi chuyển cảnh xong mới chạy, thông báo Samsung được tạo ở luồng riêng.
  - Bỏ quyền Live Update của Android 16 (thông báo bố cục mới không dùng được chip trên thanh trạng thái).
- Lộ trình đầy đủ: [docs/PLAN.md](docs/PLAN.md) mục 7. Thiết kế: [docs/design/DESIGN_REFERENCE.md](docs/design/DESIGN_REFERENCE.md).

## Cách dùng nhanh

| Muốn | Làm |
|---|---|
| Chọn, sửa hoặc thêm task | Bấm tên task dưới đồng hồ. Bút chì = sửa, **+ Task mới** = thêm |
| Đổi số phút tập trung | **Chạm vào số giờ** → kéo thước (mỗi vạch 1 phút) → **Xong**. Lưu cho task đang chọn |
| Chia cycle cho một khoảng thời gian | Trong màn sửa task, mục **Gợi ý chia cycle**: gõ `30` hoặc `30-40` rồi bấm một gợi ý |
| Bắt đầu / dừng | **Bắt đầu**. Muốn dừng: **giữ ngón tay trên màn hình 10 giây** (thanh nhỏ đầy là dừng, thả tay sớm thì thôi). Dừng trước 1 phút thì phiên không được lưu |
| Bị gọi, có người hỏi | Bấm **Tạm dừng**, xong việc bấm **Tiếp tục**. Quên thì sau 5 phút đồng hồ tự chạy tiếp |
| Hết giờ tập trung | **Nghỉ** (ngắn/dài tuỳ cycle), **+5 phút**, hoặc **Bỏ qua nghỉ** để vào cycle tiếp ngay. Bật **Tự chạy tiếp** trong Cài đặt thì khỏi bấm |
| Hay thức khuya | **Cài đặt** → **Ngày mới bắt đầu lúc** → ví dụ `4:00` |
| Chặn app khi tập trung | **Cài đặt** → **Chặn app** → **Danh sách chặn** → tích các app. Samsung cần bật quyền một lần (**Quyền chặn app**) |
| Không chặn cho một task | Sửa task → tắt **Chặn app khi tập trung** |
| Không cho mình bỏ cuộc giữa chừng | **Cài đặt** → **Chặn app** → bật **Nghiêm ngặt**: đang chặn thì không sửa được danh sách, dừng nghỉ cũng phải giữ 10 giây |
| Làm lại từ cycle 1 | Ở màn chờ, bấm **Về cycle 1** |
| Xem thống kê | Vuốt **lên** trên đồng hồ (hoặc nút biểu đồ). Vuốt **xuống** hoặc nút ⌄ để quay lại |
| Xem, thêm, sửa phiên | Vuốt **sang trái** (hoặc nút lịch). **+** thêm phiên quên bấm giờ; bấm vào một khối để sửa hoặc xoá (khối gộp nhiều phiên thì chọn phiên trong danh sách) |
| Cài đặt | Vuốt **sang phải** (hoặc nút ☰) |
| Đẩy đống cà chua | Chạm vào đống, hoặc nghiêng/lật máy (Samsung, iPad). Máy nằm phẳng thì cà chua nằm dưới đáy |
| Chữ và nút to hơn | **Cài đặt** → **Giao diện** → **Cỡ giao diện** |
| Tắt hoặc bật âm thanh | **Cài đặt** → **Âm thanh & màn hình** → **Âm thanh** (rung: **Rung nhẹ**) |
| Màn hình không tự tắt khi đang chạy | Sẵn bật. Muốn tắt: **Cài đặt** → **Âm thanh & màn hình** → **Giữ màn hình sáng** |
| Xem giờ mà không mở khoá | Bật màn hình lên: đếm giờ nằm trên màn hình khoá. Không thấy thì xem [mục này](#đếm-giờ-trên-màn-hình-khoá) |
| Kết nối Notion | Tạo connection ở Developer portal trên trình duyệt, rồi **Cài đặt** → **Notion** → **Notion Schedule** → dán API token. Xem [mục này](#kết-nối-notion-schedule) |
| Học theo lịch Notion | Nút **Hôm nay** (tờ lịch, góc trên bên trái) → **Bắt đầu cả buổi**, hoặc chạm một block để chạy riêng |
| Đổi cách chia cycle của block | Trong **Hôm nay**, bấm ô `1×15m` bên phải block → chọn cách chia khác. Pomo nhớ cho lần sau |
| Ra khỏi buổi đang chạy | Dừng (giữ 10 giây), rồi bấm **Rời buổi này**. Chọn task khác cũng rời buổi |

Đang tập trung thì không vuốt sang màn khác được, để khỏi lỡ tay. Nút Back của Samsung luôn đưa về đồng hồ.

### Bật chặn app trên Samsung

Làm một lần. Trong app: **Cài đặt** → **Chặn app** → **Quyền chặn app**, màn hướng dẫn có nút mở thẳng từng chỗ cần vào
và hiện trạng thái **Đã bật** khi xong.

1. **Bật dịch vụ Trợ năng**: bấm **Mở Trợ năng** → **Ứng dụng đã cài đặt** (máy cũ: **Dịch vụ đã cài đặt**) →
   **Pomo: chặn app khi tập trung** → bật → **Cho phép**.
2. Nếu công tắc bị mờ và báo **Cài đặt bị hạn chế** (Android 13 trở lên chặn quyền này với app không cài từ Play Store):
   bấm **Mở thông tin ứng dụng** → nút **⋮** góc trên bên phải → **Cho phép cài đặt bị hạn chế** → xác nhận, rồi làm lại bước 1.
3. **Để Samsung không tắt Pomo**: Thông tin ứng dụng → **Pin** → **Không hạn chế**. Nếu Pomo nằm trong **Ứng dụng ngủ**
   thì bỏ ra, thêm vào **Ứng dụng không bao giờ ngủ** (Chăm sóc thiết bị → Pin → Giới hạn sử dụng nền). Tên mục có thể hơi khác
   tuỳ bản One UI.

Pomo chỉ biết **tên app vừa mở** để so với danh sách: không đọc nội dung màn hình, không lưu lịch sử app, không gửi gì
ra ngoài. Samsung vẫn hiện cảnh báo chung "app này có thể đọc màn hình" cho mọi dịch vụ Trợ năng; Pomo đã khai báo với hệ
thống là **không** lấy nội dung cửa sổ (chi tiết: [SECURITY.md](SECURITY.md)).

**Giới hạn cần biết**

- Blocker giúp chặn phản xạ mở app, không phải nhà tù: tắt dịch vụ Trợ năng, buộc dừng hay gỡ Pomo thì vẫn thoát được.
- App bị chặn mà **đang mở sẵn** lúc bấm Bắt đầu thì chỉ bị che từ lần mở hoặc chuyển app tiếp theo.
- Bật **Tự chạy tiếp** mà Pomo đang đóng: cycle sau tự bắt đầu nhưng chỉ được chặn từ lúc bạn mở lại Pomo.
- Windows: chỉ chặn khi Pomo đang mở; chương trình chạy bằng quyền Administrator thì Windows không cho Pomo thu nhỏ.

Lần đầu bấm **Bắt đầu**, Samsung và iPad hỏi quyền thông báo: chọn **Cho phép** để được báo khi hết giờ lúc app đang đóng.
Windows chưa có thông báo khi app đóng; khi app đang mở (kể cả thu nhỏ) thì phát âm báo.
Khi Pomo đang mở trên màn hình, Samsung và iPad không hiện thông báo hết giờ mà phát âm thanh của Pomo (và rung).

### Đếm giờ trên màn hình khoá

Bấm **Bắt đầu** rồi khoá máy: bật màn hình lên là thấy thời gian còn lại, tự đếm kể cả khi Pomo đang đóng. Đang tạm dừng thì
hiện số phút còn lại đứng yên và giờ tự chạy tiếp. Hết giờ thì hiện "Hết giờ tập trung" cho tới khi bạn mở Pomo.
Chỉ có "Đang tập trung", "Nghỉ ngắn", số cycle và giờ: **không có tên task**.

**Samsung**: cần cho Pomo gửi thông báo (lần đầu bấm Bắt đầu chọn **Cho phép**). Nếu màn hình khoá không hiện:

1. **Cài đặt** → **Màn hình khoá và AOD** (máy cũ: **Màn hình khoá**) → **Thông báo** → bật, kiểu hiển thị chọn **Chi tiết**
   và tắt **Ẩn nội dung**.
2. **Cài đặt** → **Ứng dụng** → **Pomo** → **Thông báo**: bật, và bật mục **Đếm ngược** (mục cũ "Đang chạy" của bản 0.5.0 đã bỏ).

Thông báo có chữ bên trái và đồng hồ đếm ngược to bên phải (từ v1.1.0). Bản này không còn hiện thành chip trên thanh trạng
thái của Android 16.

**iPad** (iPadOS 17 trở lên): Pomo dùng **Hoạt động trực tiếp** (Live Activity), không cần quyền gì thêm. Nếu không hiện:

1. **Cài đặt** iPad → **Pomo** → bật **Hoạt động trực tiếp**.
2. **Cài đặt** → **Touch ID & Mật mã** (hoặc **Face ID & Mật mã**) → mục **Cho phép truy cập khi bị khoá** → bật
   **Hoạt động trực tiếp**.

Không có gì gửi ra ngoài máy: không dùng thông báo đẩy, chỉ Pomo trên iPad cập nhật được dòng này.

### Kết nối Notion Schedule

Notion gọi cái này là **connection** (trước đây là "integration") và tạo ở **Developer portal**. Làm trên **trình duyệt**
(Chrome, Edge, Safari), đừng dùng app Notion. Phải là **chủ workspace** (Workspace Owner); workspace
cá nhân của bạn thì bạn là chủ. Mỗi máy (Samsung, iPad, Windows) một connection riêng: mất máy nào thì chỉ xoá connection của
máy đó. Trong app: **Cài đặt** → **Notion** → **Notion Schedule** có đủ các bước và nút chép địa chỉ.

**Trên máy tính, làm 3 lần (mỗi máy một connection):**

1. Mở Chrome hoặc Edge, đăng nhập Notion, vào `app.notion.com/developers/connections`.
   Tab **Developer connections** → **New connection**. Tên theo máy, ví dụ `Pomo · Samsung`.
   **Authentication method**: chọn **API token** → **Create connection**.
2. Tab **Configuration**, phần capabilities: bật **Read content**, **Update content** và **Insert content** (Insert để ghi
   [Focus Log](#focus-log-đồng-bộ-giữa-các-máy)); tắt các quyền comment; user information chọn **No user information**. Token expiration để mặc định (**No expiration**); nếu chọn có hạn
   thì hết hạn phải dán token mới.
3. Tab **Content access** → **Edit access** → chọn đúng 2 database **Schedule** và **Focus Log**. **Đừng** chọn trang cha chứa
   chúng: connection sẽ thấy cả các trang khác (Pomo kiểm tra và cảnh báo đỏ nếu thấy).

**Trên từng máy:**

4. Mở trình duyệt **của chính máy đó** (Samsung: Chrome hoặc Samsung Internet; iPad: Safari), đăng nhập Notion, vào lại
   `app.notion.com/developers/connections` → chọn connection của máy đó → tab **Configuration** → **API token** → chép.
   Nếu trình duyệt tự nhảy sang app Notion, mở trang bằng chế độ ẩn danh hoặc giữ lâu đường link → mở trong trình duyệt.
5. Pomo → **Cài đặt** → **Notion** → **Notion Schedule** → dán vào ô **API token** → **Kiểm tra**. Thấy **Cấu trúc đúng** và
   **Quyền vừa đủ** → **Kết nối**.

**Đừng dùng Personal access token** (cũng ở Developer portal): loại đó dùng quyền của chính bạn, thấy toàn bộ Notion.
Token chỉ nằm trong kho khoá của máy đó. **Không dán token vào chat, email hay ghi chú**, và không cần gửi cho ai.
Lộ token hoặc mất máy: Developer portal → connection của máy đó → **Refresh** token (hoặc xoá connection), rồi trong Pomo bấm
**Ngắt kết nối** và làm lại bước 4–5.

**Pomo cần database Schedule có các cột** (tên đúng như dưới; cột khác như Assignee thì Pomo không đọc):

| Cột | Kiểu | Pomo dùng để |
|---|---|---|
| `Task name` | Title | Tên buổi |
| `Due date` | Date | Ngày học. Có ngày kết thúc thì là **mục tiêu dài ngày** |
| `Status` | Status, có `In progress` và `Done` | Biết buổi nào xong, và ghi tiến độ |
| `Task type` | Multi-select | Chọn tag (Pomo tạo tag cùng tên, cùng màu) |

Mỗi **to-do** trong trang của buổi là một block. Số phút lấy từ chữ trong to-do: `20 min`, `15–20 phút`, `1h30`, `1 tiếng`…
Không có to-do thì cả trang là một block. Sai cột thì Pomo dừng sync, không ghi gì, và nói cột nào sai.

**Sync**: khi mở Hôm nay, khi quay lại app, và 15 phút một lần lúc app đang mở. Pomo chỉ đọc các buổi từ 14 ngày trước đến
30 ngày tới (cùng các buổi chưa Done), và chỉ đọc lại trang nào vừa đổi trong Notion. To-do của các ngày xa được đọc khi bạn mở
ngày đó trong Lịch.

### Focus Log: đồng bộ giữa các máy

Database **Focus Log** nằm cạnh Schedule, mỗi dòng là một phiên tập trung. Pomo tự ghi; bạn chỉ cần tạo database (một lần) và
cho connection của từng máy quyền vào nó.

1. Tạo database tên **Focus Log** (ví dụ trong cùng trang với Schedule) với đúng các cột:

   | Cột | Kiểu | Chứa |
   |---|---|---|
   | `Session` | Title | Tên tag |
   | `Time` | Date | Giờ bắt đầu → kết thúc |
   | `Focus (min)` | Number | Số phút tập trung |
   | `Planned (min)` | Number | Số phút đặt |
   | `Result` | Select | `Completed`, `Stopped`, `Deleted` |
   | `Color` | Text | Màu tag, dạng `#RRGGBB` |
   | `Cycle` | Text | Dạng `2/4` |
   | `Pauses` | Number | Số lần tạm dừng |
   | `Paused (min)` | Number | Số phút tạm dừng |
   | `Device` | Select | `Android`, `iPad`, `Windows` |
   | `Pomo ID` | Text | Mã phiên trong app |

2. Với **connection của từng máy** (đã tạo ở trên): tab **Configuration** bật thêm **Insert content**; tab **Content access** →
   **Edit access** → thêm **Focus Log**. Không cần dán lại token.
3. Trên từng máy: Pomo → **Cài đặt** → **Notion** → nút **Đồng bộ ngay**. Mục **Nhiều máy** hiện
   "Focus Log · cà chua, thống kê và lịch giống nhau trên mọi máy". Nhật ký ghi "Focus Log: nhận N phiên, gửi M phiên".

Muốn sửa hay xoá phiên: làm **trong Pomo** (Lịch → chạm phiên). Xoá thì dòng chuyển `Result = Deleted` (không xoá hẳn) để các
máy khác cũng xoá theo. Đừng đổi tên cột hay sửa dòng bằng tay trong Notion; lỡ xoá dòng thì lần sync sau Pomo ghi lại.
Thay đổi chưa gửi được (mất mạng) thì chờ và gửi sau; thay đổi trên máy này luôn thắng bản trong Notion.

## Tải và cài

Bản cài nằm ở mục **Releases** của repo. Repo private nên phải **đăng nhập GitHub** trên trình duyệt mới tải được.

| Máy | File | Cách cài |
|---|---|---|
| **Samsung** | `pomo-…-android.apk` | Mở file vừa tải → máy hỏi "cài app không rõ nguồn" → **Cài đặt** → cho phép nguồn này → **Cài đặt**. Nếu máy bật **Auto Blocker** (Cài đặt → Bảo mật và quyền riêng tư → Auto Blocker) thì tắt tạm khi cài. Play Protect chặn thì xem [ngay dưới](#samsung-play-protect-chặn-cài). |
| **Windows** | `pomo-…-windows-x64.zip` | Giải nén vào một thư mục, ví dụ `C:\Apps\Pomo` → chạy `pomo.exe`. Windows báo "Windows protected your PC" vì app chưa ký số → **More info** → **Run anyway**. |
| **iPad** | `pomo-…-ipad-unsigned.ipa` | Cài từ Windows bằng **Sideloadly** + Apple ID miễn phí, ký lại mỗi 7 ngày. Xem [Cài trên iPad](#cài-trên-ipad-miễn-phí) ngay dưới. |

Biết máy đang cài bản nào: **Cài đặt** → cuối trang, ví dụ `Phiên bản 1.0.0+30 · a1b2c3d`.

### Samsung: Play Protect chặn cài

Từ v0.5.0 Pomo có dịch vụ Trợ năng (để chặn app). Google Play Protect ở Việt Nam chặn mọi app **không cài từ Play Store** có
dịch vụ Trợ năng, dù app không làm gì xấu: báo "Đã chặn để bảo vệ bạn" và không cho cài. Cách cài (mỗi lần cài hoặc cập nhật):

1. Mở **Cửa hàng Play** → chạm ảnh đại diện góc trên bên phải → **Play Protect** → biểu tượng ⚙️ góc trên bên phải.
2. Tắt **Quét ứng dụng bằng Play Protect** → **Tắt**.
3. Mở file `.apk` vừa tải và cài như bình thường (bản mới cài đè lên bản cũ, dữ liệu giữ nguyên).
4. **Bật lại ngay** **Quét ứng dụng bằng Play Protect** (bước 1–2, bật công tắc).

Sau này nếu Play Protect báo về Pomo, chọn giữ app (**Bỏ qua** / **Vẫn giữ**), **đừng** chọn Gỡ cài đặt: gỡ là mất dữ liệu.
Chỉ làm vậy với file `.apk` tải từ mục **Releases** của repo này.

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

5. Trên GitHub: tab **Actions** → **Build iPad (unsigned .ipa)** → **Run workflow** (để *Use workflow from* là `main`). Ô *release-tag* gõ `v1.1.0`
   để file được đính luôn vào mục **Releases** của bản đó. Chờ khoảng 15–25 phút.
6. Tải `pomo-1.0.0-…-ipad-unsigned.ipa` ở **Releases** (hoặc trong lần chạy workflow, mục *Artifacts*, giữ 14 ngày).

**Cài**

7. Cắm iPad vào máy Windows bằng cáp, mở khoá iPad, bấm **Tin cậy** máy tính này.
8. Mở Sideloadly: kéo file `.ipa` vào, chọn iPad, gõ Apple ID (ID phụ ở bước 3) → **Start** → nhập mật khẩu và mã 2 bước nếu được hỏi.
9. Lần đầu mở app trên iPad mà bị báo "Nhà phát triển không được tin cậy": **Cài đặt** → **Cài đặt chung** →
   **Quản lý VPN & Thiết bị** → chọn Apple ID của bạn → **Tin cậy**.

**Mỗi 7 ngày**

- Hết 7 ngày app không mở được nữa (dữ liệu vẫn còn). Cắm iPad, làm lại bước 8 với **cùng file `.ipa`** (hoặc bản mới hơn):
  app được ký lại, dữ liệu giữ nguyên. **Đừng xoá app** trên iPad, xoá là mất dữ liệu.
- Bản mới: làm bước 5–6 với tag mới rồi bước 8, dữ liệu cũng giữ nguyên.
- Apple ID miễn phí chỉ ký được tối đa 3 app cùng lúc trên một máy, và tạo tối đa 10 app ID mỗi 7 ngày. Từ v0.5.1 Pomo có thêm
  phần **PomoTimer** (đếm giờ trên màn hình khoá), tính là 2 app ID; ký lại cùng app thì không tốn thêm. Sideloadly báo hết lượt
  thì đợi vài ngày rồi làm lại.
- Không cắm được iPad: thử cáp hoặc cổng khác, giữ màn hình iPad sáng, cài lại iTunes/iCloud bản web rồi khởi động lại máy.

> **Cập nhật trên Samsung:** bản mới chỉ cài đè được bản cũ khi cùng **khoá ký**.
> Chưa có khoá ký chính thức thì mỗi bản build ký bằng một khoá tạm khác nhau: muốn cài bản mới
> phải gỡ bản cũ, và **gỡ app là mất dữ liệu trên máy**. Vì vậy hãy tạo khoá ký chính thức
> trước khi dùng hằng ngày: xem [SECURITY.md](SECURITY.md) mục "Khoá ký Android".
> Lần đầu chuyển sang bản có khoá chính thức vẫn phải gỡ bản cũ một lần.

## Build tự động (GitHub Actions)

| Workflow | Chạy khi | Kết quả |
|---|---|---|
| **CI** | Mỗi lần push | Quét secret, kiểm tra chỉ có đường mạng tới `api.notion.com`, kiểm tra code, test, build APK (mở lần chạy → mục *Artifacts*) |
| **Release** | Bấm tay: tab **Actions** → **Release** → **Run workflow** → gõ phiên bản ghi trong `pubspec.yaml` (bản này: `v1.1.0`). Gõ sai thì workflow dừng và báo số đúng | APK + bản Windows → mục **Releases** |
| **Build iPad** | Bấm tay, ô *release-tag* gõ tag cần đính (ví dụ `v1.1.0`) | File `.ipa` (máy macOS tốn quota gấp ~10 lần nên không chạy tự động). Cài: [Cài trên iPad](#cài-trên-ipad-miễn-phí) |
| **Create Android release key** | Bấm tay, **chỉ một lần** (các bước ở [SECURITY.md](SECURITY.md)) | Tạo khoá ký Android, lưu vào secret, kèm bản sao lưu mã hoá cho bạn giữ |

## Cấu trúc

| Thư mục | Nội dung |
|---|---|
| `lib/` | Code app (Flutter/Dart): `domain/` luật bộ đếm giờ, gợi ý chia cycle và danh sách chặn, `data/` database mã hoá, `features/` các màn hình, `services/` thông báo, bộ chặn app từng máy (`windows_blocker.dart`, `win32_windows_api.dart`) và `notion/` (kết nối Notion: `notion_http.dart` là đường mạng duy nhất của app), `features/notion/` màn Notion, Hôm nay và sync, `theme/` màu và font |
| `test/` | Test chạy trong CI |
| `test_preview/` | Vẽ ảnh chụp màn hình cho `docs/screenshots/` và ảnh gốc của icon |
| `tool/` | Script: tạo icon, kiểm tra quyền Android (`check_android_permissions.sh`), kiểm tra mạng (`check_network.sh`) |
| `android/…/kotlin/` | Thông báo Android: đếm ngược trên màn hình khoá + báo hết giờ (`PomoNotifier.kt`); chặn app: dịch vụ Trợ năng (`PomoBlockerService.kt`), app luôn cho phép (`AlwaysAllowed.kt`), màn chặn (`BlockActivity.kt`), cấu hình ở `res/xml/pomo_blocker.xml` |
| `ios/Runner/` | Thông báo iPad (`AppDelegate.swift`), bật và cập nhật đếm giờ trên màn hình khoá (`LockScreenCountdown.swift`) |
| `ios/PomoTimer/` | Phần mở rộng vẽ đếm giờ trên màn hình khoá iPad (Live Activity) |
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
