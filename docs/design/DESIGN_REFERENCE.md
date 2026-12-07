# Design reference: FocusPomo (studied for a private Android pomodoro app)

Source: the public App Store listing (iPhone, iPad, Mac and Apple Watch screenshots,
description and user reviews), read on 2026-12-04. Reference images are in `reference/`.
They are Apple-hosted marketing images: keep them only as a private reference and don't ship them in the app.

**Limits of this study.** The listing has screenshots only and **no preview video**, so motion
below is inferred from the developer's own descriptions ("gravity tomato", "press and hold to make it
wobble", "motion response and haptic feedback", "fluid motion"), not watched frame by frame.

---

## 1. Design language in one line

Warm, quiet and cute: a mostly empty cream screen, one big brown timer and one pill button.
The reward is a physical pile of little smiling fruit characters that grows at the bottom of the screen.

| Principle | How it shows up |
|---|---|
| One thing at a time | Timer screen = digits + task name + one button. Nothing else. |
| Reward without gamification | Each finished session drops one character into a pile. There are no points, levels or shop. |
| Warmth | Warm browns instead of black, cream gradient, rounded heavy type, characters with faces. |
| Depth on demand | Stats and calendar are one tap away and dense. The home screen stays empty. |

## 2. Design tokens (sampled from screenshots)

### Color: light theme
| Token | Hex | Use |
|---|---|---|
| `bg/top` | `#FFEFDF` | Timer screen top: peach-cream, fades to white by about 30% of height |
| `bg/base` | `#FFFFFF` | Timer screen lower half |
| `bg/grouped` | `#F1EDEC` | Stats screens background (warm light grey) |
| `surface/card` | `#FFFFFF` | Stat cards |
| `segmented/track` | `#F9F8F6` | D/W/M/Y control track |
| `segmented/selected` | `#F0ECE9` | Selected segment |
| `text/primary` | `#5E534A` (≈ `#615549`) | Timer digits, titles: **warm brown, never black** |
| `button/primary` | `#5D5349` | "Start Focus" pill, with white text |
| `text/secondary` | about `#B5ADA6` | Labels like "Today Focus", "Daily Avg" |
| `delta/up` | `#F08A96` (pink-red) | ▲ 20% |
| `delta/down` | `#C9C3BE` (grey) | ▼ 15% |

### Color: dark theme
| Token | Hex | Use |
|---|---|---|
| `bg/dark` | `#1E1E2A` | Calendar / stats dark background (blue-tinted, not pure black) |
| `surface/dark` | about `#2A2A36` | Cards and chips |
| Watch timer | bg `#251305`, ring track `#4F2B0B`, ring fill `#E77A1F` | Tinted-to-tag dark screens |

### Character (tomato) palette
| Part | Hex |
|---|---|
| Body: completed (happy) | `#FF8F3D` / `#F48639` |
| Body: abandoned (sad) | `#FECF41` |
| Leaf | `#24B124` |
| Face | small dark-brown dots + short curve, hand-drawn line |

### Tag / chart palette (bright, slightly warm)
`#E98D42` orange · `#E8BD4D` gold · `#3FC9C9` teal · `#DFDF27` yellow · `#A7D13F` lime ·
`#029E4D` green · `#00A9AC` cyan · `#D77512` deep orange · `#C846D6` magenta · `#6B5BE0` indigo · `#F06C9B` pink

### Typography
- Everything is a **rounded, heavy** sans (looks like SF Pro Rounded Bold/Heavy).
- Timer: about 96–110sp, Heavy, `text/primary`, tabular digits.
- Screen titles ("Pomodoros", "Focus Trend"): about 28sp Bold.
- Big stat numbers: about 28sp Bold with small 13sp unit letters (`6 h 35 m`), baseline-aligned.
- Android equivalent: **Nunito** (ExtraBold/Black for timer) or **M PLUS Rounded 1c**. Both are free on Google Fonts.

### Shape & spacing
- Primary button: full pill, about 56dp tall, about 160dp wide, dark brown.
- Cards: 24–28dp corner radius, no shadow, separated by about 10dp gaps on the grouped background.
- Circular 44dp icon buttons (back `<`, add `+`) in top corners, with a white fill on the grey background.
- Segmented control: pill track with a pill thumb. Options: `D W M Y All`.
- Tag rows in the picker: tall pill (about 76dp) with a colored dot on the left, name and duration centered.

## 3. Screen inventory

1. **Timer: idle** (`iphone-1-timer.jpg`)
   `25:00` → tag name with chevron (`Reading >`, which opens the tag picker) → the pile of this week's characters
   fills the bottom ~45% → the "Start Focus" pill floats **on top of** the pile.
2. **Timer: running.** Same layout. The button becomes pause/stop (inferred from Watch: pause + stop
   buttons and cycle dots `● ◐ ○ ○` showing the position in the pomodoro cycle).
3. **Session complete** (Watch): "Great job! You've finished reading." → [Take a break] [Skip Break].
4. **Break.** White/neutral ring, "Short Break" label, stop button.
5. **Tag picker** (`iphone-2-tag-picker.jpg`): full-screen dark **frosted-glass overlay over the blurred pile**,
   a vertical list of translucent pill rows (dot, name, default duration). Each tag has its **own duration**.
   On large screens it becomes a 2-column grid with a "New Tag" button.
6. **Pomodoros (insights)** (`iphone-5`): D/W/M/Y/All. Card 1: total focus and daily average with deltas.
   Card 2: completed count 🍅 and abandoned count (yellow) with a grid of characters. Below that, one row per tag with mini characters and a %.
7. **Focus Trend** (`iphone-4`): week stacked bar chart, **fully rounded bar ends**, segments colored by tag,
   value label above each bar, dashed orange daily-average line with a label, empty future days shown as grey circles.
   Below that, one row per tag with a mini sparkbar and a %.
8. **Calendar timeline** (`iphone-3`, `ipad-calendar-week`): dark, hour gutter, rounded colored blocks per session
   (name + duration). Modes: 1 day / 2 days / week. Week chip strip with today highlighted red.
   The `+` button adds a session manually.
9. **App blocker** (`iphone-6`): an orange shield with a "no" symbol over faded app icons.
10. **Widgets / Live Activity** (`widgets-*.jpg`): running-timer widget (tag, `25:00`, play/stop),
    today-total widget (mini bars), stacked week chart widget, a control per tag (character head + "Start").
11. **Settings** (no screenshot; from reviews and description): pomodoro cycle length (number of short breaks before a long one), short/long
    break length, alarm sound, haptics, app blacklist, Health sync, manual add, extend session.

## 4. Motion & interaction (inferred)

| Moment | Behaviour | How to build on Android |
|---|---|---|
| Session completes | A new character **drops from the top with gravity** and settles into the pile with a little bounce and a haptic tick | 2D physics: circles with restitution of about 0.3 and high friction. JBox2D (Compose) or Forge2D (Flutter) |
| Phone tilts | The pile **slides/rolls with the accelerometer** ("motion response") | Feed `Sensor.TYPE_GRAVITY` into the world gravity vector, low-pass filtered |
| Press & hold the pile | Characters **wobble/jiggle**. Holding pushes them away from the finger | Radial impulse at the touch point + squash-and-stretch scale on each body |
| Character idle | Probably static faces. **Our upgrade:** an occasional blink or tiny breathing scale | Random per-character timers |
| Abandon session | A **yellow sad** character is added instead of an orange happy one | Same drop animation, different sprite |
| Weekly reset | Pile = this week's sessions only, so it resets each week | Query by ISO week |
| Tag picker open | Background blurs and the list springs up (the "fluid motion" in their marketing) | `Modifier.blur` (API 31+) or RenderEffect, with spring animations on the list items |
| Timer digits | Tabular digits, presumably no flip animation (calm) | Keep calm. Maybe an animated cross-fade on the minute change only |
| Start button | Pill floating over the pile | Elevation 0, slight press-scale 0.96 |

## 4b. Findings from the user's screen recording (iPad, 83 s, 60 fps)

Studied frame by frame (up to 60 fps). Frames are in `reference/video-frames/`.
The recording is a **fresh install on the free tier**: no tomato pile yet, and stats/calendar show demo data.
So the drop, tilt and wobble physics are **still unseen** (see "Still missing" below).

### Navigation model: a spatial canvas with no tab bar
The timer is "home". Every other screen sits around it, reached by a swipe and returning the same way:

```
                 [ Timer ]  ── swipe left ──▶  [ Calendar ]
   [ Settings ] ◀── swipe right ──┘
                     │ swipe up
                     ▼
                [ Summary ] ──tap card──▶ [ Focus Trend | Pomodoro Details | … ]
```
- **Timer → Summary:** the timer slides up and fades. "Start Focus" stays pinned at the top edge as a small
  pill while the Summary rises from below. About 0.3 s, ease-out, with a small settle at the end.
  Swipe down to return (Summary slides down, timer drops in from the top).
- **Timer → Settings:** Settings slides in from the left while the timer slides right and fades. About 0.3 s.
- **Timer → Calendar:** Calendar slides in from the right. The session blocks fade in slightly after the page.
- **Summary → detail page:** an iOS-style push. The new page is a rounded card sliding in from the right
  over the old page, which stays visible behind it. About 0.4 s.

### Timer screen (idle)
- Peach-to-white vertical gradient. Huge brown digits near the top third. Tag name + `›` under them.
  Dark-brown "Start Focus" pill at about 55% of the height.
- Splash: cream screen with a small tomato + subtitle. It fades into the timer, and the digits
  **fade in from about 30% opacity** (about 0.4 s).

### Tag picker (tap the tag name)
- **Blur crossfade, about 0.3 s:** the timer content blurs and darkens while the tag pills come in from blurred to sharp.
  There's no slide, only a focus pull.
- Backdrop: dark warm-brown frosted glass (`#443935`). Unselected pill about `#625149`.
- Tag = translucent glass pill (1px light border, about 30% white fill): colored dot left, name + duration centered.
  **The selected tag's pill fills solid with its tag color** (Study = lime `#6EAB2C`).
- 2-column grid on a tablet (1 column on a phone). Top-right: "New Tag" pill + "⋯" circle button.
- Tapping a tag: everything blurs out and the timer blurs back in with the new tag and duration.

### Duration ruler (tap the timer digits). Worth copying.
- The digits **fade/morph into the ruler's selected number**, and the background flattens to cream `#EEE5DC`.
- Horizontal scrolling ruler: a tick per minute, taller ticks every 5, a number every 5 minutes.
  The **center number is bigger and red-brown**. The others fade to light grey with distance (a fisheye effect).
- Fixed center indicator: a red (`#C9594D`) vertical bar + small red triangle below it. A tomato sits centered above the ruler.
- Snaps to whole minutes (haptic tick per minute assumed). The red "Done" pill (`#CB564F`) closes it.
- Back on the timer, the **digits roll/morph to the new value** (`30:00 → 80:00`, about 0.25 s per digit,
  like SwiftUI `.contentTransition(.numericText())`).

### Summary dashboard
- Header: `^` collapse button, "Summary" title + "BETA" chip, a date stepper pill in the center (`‹ Dec 4, Today ›`), `+` on the right.
- 3 columns on a tablet: **Focus Trend** card (today/this week, mini stacked bars, tag legend with vertical pill bars),
  **Pomodoro Details** card (today's count + abandoned, a grid of big tomatoes), **All Data** (total pomodoros / total hours)
  + a **More** list (grey rows with icon, title, subtitle, chevron).
- Stat numbers: bold digits with small grey `h`/`m` units. Deltas: pink ▲ and grey ▼.

### Sheets, pickers and dialogs: "Liquid Glass"
- Add/Edit Session = a centered **frosted-glass card** (the colorful content behind shows through, heavily blurred),
  grabber bar on top, grouped rows (Tag • Start from • End at • Duration), a pink-tinted "Delete" row, and a red "Done"/"Add" pill.
- Entry: **slides up from the bottom with a spring** (slight overshoot, about 0.4 s), background dims.
- Date/time picker inside the glass card: a wheel (date · hour · minute) with a highlighted selection band.

### Calendar (week)
- Header: back circle, "December **2026**" (year greyed), week stepper pill (`‹ W49, Nov 30 – Dec 6 ›`), Day/Week segmented control, `+`.
- Day chips row. **Today = solid red chip** (`#E0574C`), the others light grey.
- Session blocks: rounded 10dp, saturated tag colors, white bold title + darker duration.
- **Progressive blur** at the top edge under the header and at the bottom edge while scrolling.
- Tap a block → the Edit Session glass sheet.

### Settings
- A big friendly header ("Welcome ^ ^") + a motivational quote line in grey.
- A red promo banner, then grouped grey cards: Support (Help Center, Suggest a feature),
  App Blocker (Blacklist toggle, Settings), Sync (iCloud, Calendar). Pill toggles.

## 4c. Session flow (user's screenshots, iPad landscape). Frames in `reference/screens-2/`

The animations are the same as in the recording. These screens fill in the running → done → break flow.

### Running focus (`running-timer.jpg`)
- **The screen strips down to almost nothing:** only the digits, now **vertically centered** (they move down from the top third).
  The tag name, Start button and everything else disappear.
- Background becomes a **stronger peach gradient**: `#F9D6BD` (top) → `#F9E7D4` (middle) → `#F9EADC` (bottom).
- Bottom hint "Hold To Stop Focus" in **very faint** text (almost the background color) so it doesn't distract.
- A faint crossed-out icon in the top-right corner (probably an ambient-sound or notification toggle, shown as off).
- **There is no pause button.** This is exactly what reviewers complain about.

### Hold to stop (`hold-to-stop.jpg`)
- Touching and holding shows a **thin progress bar** above the hint (fill `#706963`, track `#E0D3C5`, about 180dp wide, rounded),
  and the hint text darkens to `#7F7770`. Releasing early cancels it. Filling it ends the session (abandoned → sad tomato).
- This protects against accidental stops. **Keep it**, but add a separate pause/interrupt option (section 5).

### Session complete (`session-complete.jpg`)
- Solid peach background `#FFE8D2`.
- Left: an illustration card (hand-drawn "CONGRATULATIONS!!" + a smiling gold trophy `#F2C344` with sparkles),
  inner cream `#F4E9D6`, **thick white border** `#F6F6F6`, about 32dp corners, soft drop shadow.
  (Landscape = side by side. On a phone this will stack vertically.)
- Right: "Good Job!!!" title (brown `#615549`) and two big pills:
  **"Add time"** (light `#EFDAC4`, locked for paid users in their app) and **"Break"** (dark brown `#615549`, white text).

### Break (`break-timer.jpg`)
- Same peach gradient + centered digits as the running focus (counting down 5:00).
- **"Stop Break"** = a normal *tap* pill (beige `#E8D8C9`, grey-brown text). Stopping a break needs no hold, because it isn't risky.

### Flow summary
`Idle (Start Focus)` → `Running (digits only, hold to stop)` → `Complete (Good Job + Add time / Break)` → `Break (Stop Break)` → `Idle`
(the new tomato joins the pile on the idle screen).

### Still not seen
1. ~~The tomato **drop into the pile**~~: seen in the later clips (section 4d). Tilt and press-and-hold
   were never recorded, so that physics is our own design.
2. The abandoned (sad tomato) result screen, if there is one.
3. Phone (portrait) layouts. We'll adapt the iPad layouts.

## 4d. Two short recordings (iPad portrait, dark mode, about 21 s each) and what we built

The first clip shows Start, stopping and changing the duration. The second shows the countdown, the
"good job" screen and a tomato dropping into the pile. Our version (v0.3.0) keeps the ideas and draws its own art:

| Moment | What we do |
|---|---|
| **Start** | The digits glide down to the vertical center while the task name, cycle dots and button fade out. The pile slides down off screen, so a running focus shows only the time. |
| **Countdown** | Plain digits that change in place. Jumps (another task, the end of a break) **roll** digit by digit, left to right, up for a bigger value and down for a smaller one, in 0.36 s. |
| **Done** | A "Làm tốt lắm!" card with our tomato cheering among confetti, then the break buttons. Back on the idle screen the pile rises into view and the new tomato **drops in** after about 0.8 s, once the pile has settled. |
| **Pile** | Our own 2D physics: tomatoes of the week (yellow and worried when stopped early) fall, bump and come to rest, tilt with the device (Samsung, iPad), and can be poked with a finger. A tomato's size grows with the session's length. The pile sleeps (no CPU) when nothing moves. |
| **Real gravity** (v0.3.1) | Gravity follows the world in every direction: the app asks the OS how the screen is turned (`pomo/screen` channel), so a phone held upside down whose screen did not turn pours its tomatoes to the top, and an iPad whose screen turned keeps them at the bottom. All four screen edges are walls; new tomatoes come in from the edge gravity pulls away from. Lying flat = down. |
| **Duration ruler** (v0.3.1) | Tap the idle digits: the pile fades behind a plain background, a ruler slides in under the digits (a tick per minute, a number every 5, numbers grow towards the red center line), snapping to whole minutes with a selection tick. The digits follow it live. **Xong**, a tap outside or Back saves the minutes to the task. |
| **Calendar runs** (v0.3.1) | Back-to-back sessions of one task (gaps ≤ 15 min) are one block: sessions solid, breaks a lighter shade, label "1h15 · 3 phiên". Tapping it lists its sessions to pick one to edit. Spans are Day and Week only. |
| **Navigation** | Timer in the middle: Summary below (swipe up), Calendar right (swipe left), Settings left (swipe right). Disabled while a focus runs. |
| **Interruption pause** (v0.4.0) | Our answer to "pausing gives a sad tomato" (section 5). During focus a quiet **Tạm dừng** pill sits above the hold-to-stop area with "còn 2 lần · tối đa 5 phút" under it. Paused: "Tạm dừng" over the digits, the digits dim to 40 % and stand still, a primary **Tiếp tục** pill and "Tự chạy tiếp sau 04:12". When the pause runs out the timer goes on by itself and rings. The tomato stays happy; the session keeps the count and minutes, shown in the calendar sheets. Hold to stop still works while paused. Not offered in exam mode. Defaults: 2 pauses × 5 minutes per cycle, changeable in Settings. |
| **Auto-continue** (v0.4.0) | Settings toggle, off by default: focus → break → next cycle without a tap. A closed app catches up when opened, each segment at its own time. |
| **Day start hour** (v0.4.0) | "Ngày mới bắt đầu lúc" 0:00–6:00: sessions before that hour count for the previous day in stats, streaks, the calendar (its columns run e.g. 04:00 → 04:00, hour labels wrap) and the week pile. |
| **App blocker** (v0.5.0) | Not their shield art: our own block screen on Samsung, drawn natively in the app's colors (light and dark): our tomato, "TikTok đang bị chặn", the task and cycle, a countdown to the end of the focus ("Đang tạm dừng" while paused), a primary **Quay lại tập trung** and a plain **Về màn hình chính**; Back goes home. On the timer a quiet line under the cycle dots, "⊘ Đang chặn 2 app · nghiêm ngặt", or "Chưa bật quyền chặn app" when the permission is missing. Strict mode turned "Giữ để dừng" into **Giữ 10 giây để dừng** with the same bar; since v1.0.0 every focus needs the 10 s hold on every device, and strict mode locks the list and makes stopping a break a 10 s hold too. Windows sends the blocked window to the taskbar and shows a snackbar "Đã chặn Discord · quay lại tập trung nhé". Settings has a "Chặn app" group (status → a step-by-step setup sheet with live status, block list, block in breaks, strict); the picker lists Đang chọn / Gợi ý / Tất cả app / Luôn cho phép with a search field, and on Windows open programs, suggestions, a field for an `.exe` and title-word chips. |
| **Lock screen** (v0.5.1) | Not their widget: on Samsung the silent "Đếm ngược" notification is public on the lock screen (a chronometer counting down, "Đang tập trung · Cycle 1/4", never the task name); it was promoted to a Live Update chip on Android 16 until v1.0.0 (see v1.1.0 below). On iPad our own Live Activity: a round tomato-orange badge with a system symbol (timer, pause, bell), the title and cycle line, and a large rounded countdown on the right, in the app's cream and dark-plum colors; paused shows the time left standing still, and "Hết giờ tập trung" once it is over. |
| **Interface size** (v0.5.1) | Settings → Giao diện → "Cỡ giao diện": Tự động, 100, 115, 130, 150%. The whole app is laid out on a smaller screen and drawn larger, so text, buttons and spacing grow together. Tự động was about 130% on an iPad until v0.7.0 and is 100% everywhere since; a screen never gets a layout narrower than 360 points. |
| **Notion setup** (v0.6.0) | Settings → Notion → "Notion Schedule": a short intro, four numbered steps in one card (v0.6.1: make a per-device connection in Notion's Developer portal, minimal capabilities, Content access to Schedule only, paste the API token) with a copy-address button, an obscured token field with no suggestions or keyboard learning, **Kiểm tra** → green "Cấu trúc đúng" / "Quyền vừa đủ" rows (or the exact column that is wrong, or a red warning when more than Schedule is visible) → **Kết nối**. Connected: status with a sync button, "Ghi tiến độ vào Notion" switch, the sync log, **Ngắt kết nối** with a confirm. |
| **Hôm nay** (v0.6.0) | A calendar-note button next to the menu (only when Notion is connected) opens a sheet on the grouped background: "Hôm nay" with the date and last sync, goal banners (flag, "còn 18 ngày"), then one white card per session: its blocks as rows (ring / filled check, block name, tag dot with the tag name only when it differs, the time range from Notion) and a split chip on the right ("2×15m" ⌃⌄, a menu of suggestions). The footer totals "2 block · 3 cycle · 45 phút học · ~55 phút cả nghỉ" and a primary **Bắt đầu cả buổi**. Tapping a block runs it alone. Overdue and the next day (when today is empty) are their own sections. |
| **Session runs** (v0.6.0) | Running a session keeps the timer calm: under the digits "Listening · block 1/2 · cycle 1/3", the cycle dots count the whole session, breaks between blocks use the block's break, the next block starts like auto-continue. Mock-test blocks run in exam mode (no pause). Idle between blocks shows "Rời buổi này" instead of "Về cycle 1"; the ruler changes the block's minutes, not the tag's. |
| **Landscape** (v0.7.0) | Turned sideways (Samsung, iPad) the timer cluster (task name, digits, cycle dots, buttons) is sized from the short side of the screen, so it fills the height instead of sitting small in the middle; the rest of the app keeps its size. Interface size "Tự động" is 100% everywhere again (manual 115–150% stays). |
| **Landscape rows** (v1.0.0) | A phone on its side has little height, so in landscape the running screen is stacked from the bottom: the hold band, then one row with the pause pill and its caption side by side ("Tạm dừng" · "còn 2 lần · tối đa 5 phút", or "Tiếp tục" · "Tự chạy tiếp sau 04:12"; "Dừng nghỉ" in breaks), then the details (task · cycle, dots, block note) in what is left under the digits, shrunk a little if they must. Portrait is unchanged. Turning an iPad turns the pile with the screen: every tomato keeps its place and the gravity is right at once. |
| **Landscape, cycle 2+** (v1.1.0) | In landscape the idle screen is stacked like the running one: one row at the bottom with **Bắt đầu** and **Về cycle 1** side by side, the details (task, dots, "Hết giờ nghỉ · sẵn sàng chưa?") in what is left under the digits. Everything but the digits is sized from 75 % of the landscape scale (never larger than portrait), so the digits stay big and the words and pills stay modest. The stage takes the same inset on both sides, so it is centered even when the camera cut-out pads only one side. |
| **Sounds** (v1.1.0) | Our own sounds, synthesized from scratch by `tool/make_sounds.py` (soft marimba and small glass bells, no samples): start (two notes up), pause (down, quieter), resume (up), stop (two low notes, not a reproach), focus done (a bright chime up the major chord), all done (the chord rings together), break start (three notes down, unhurried), break over ("ding, ding"). They play only while Pomo is on screen, through the system / notification volume, silent when the device is; a closed app still gets the system notification. With Pomo on screen the done and pause-over notifications are skipped: the sound and a firm haptic take their place. Settings → **Âm thanh & màn hình**: Âm thanh, Rung nhẹ, **Giữ màn hình sáng** (on while a focus or break runs and Pomo is open). |
| **Countdown notification** (v1.1.0) | Samsung: a custom layout in the system frame: "Đang tập trung" and "Cycle 1/4" on the left in the notification's own text styles, a large bold countdown (tabular figures) on the right; paused hides the countdown. A custom layout cannot become an Android 16 Live Update chip, which we gave up for a readable lock screen. |
| **Smoother motion** (v1.1.0) | The time's-up card no longer zooms in from a blur and the break no longer blurs it away: full-screen blurs cost the most on a 120 Hz phone. What the card covers fades out faster than the card fades in, so the two never show through each other. The parts of the screen are built once per change, not on every frame of a transition, and the next screen's parts are put in place (invisible) on the frame the timer changes. |
| **Calendar plan** (v0.7.0) | How a plan with durations but no times sits on a timeline: like all-day events. A **Kế hoạch** lane (checklist icon in the hour gutter) above the timeline holds one card per Schedule session of that day: title, "1/3" or a check, a segmented bar (one segment per block, solid when done, faint when open), the block names with tag-colored dots (done ones struck through) and "còn 45 phút"; extra cards fold into "+N". In the week view each day gets a compact cell. On the timeline itself, today's open sessions become **dashed "dự kiến" ghost blocks** stacked from now (next 5 minutes, breaks between), behind real sessions; a Due date with a time pins the block there (also on later days). Past days show only what happened. Days ahead (up to 30) open when Notion is connected; the "+" is off there. Tapping a card or ghost opens that day's sheet: weekday + date, "còn 2 ngày", goals and the sessions with their blocks. |
| **Focus Log** (v0.7.0) | Settings → Notion, connected: a "Nhiều máy" group with "Đồng bộ phiên giữa các máy" (switch) and its status ("Focus Log · cà chua, thống kê và lịch giống nhau trên mọi máy", "N phiên chờ gửi", or what to fix in Notion). The setup steps ask for Insert content and Content access to Schedule and Focus Log; the check shows "Focus Log đúng cấu trúc" or the column that is wrong. The sync log reads "Focus Log: nhận 2 phiên, gửi 1 phiên". |

## 5. Pain points from real reviews → ideas for our version

| What users complain about | Our idea |
|---|---|
| Pausing for someone else's interruption gives a sad tomato | **"Interrupted (not my fault)" pause**: pauses without penalty, logs the interruption separately. ✅ v0.4.0 |
| Can't easily change focus length / confusing cycle setting | Duration lives on the tag + plain-language cycle editor ("4 focus sessions, then a long break") |
| Wants white noise / ambient sound | Built-in ambient sounds (rain, café, brown noise) per tag |
| Wants auto-start next session | Toggle: auto-start break / auto-start next focus. ✅ v0.4.0 (one toggle for both) |
| Wants custom colors / other fruits | **Character skins**: the fruit takes the tag's color, or pick fruit per tag (tomato, strawberry, orange…) |
| Wants streak off-days | Streaks with chosen rest days |
| Visual (shrinking) timer wanted | Optional ring/disc view that empties as time passes |

## 6. Android-native equivalents of iOS features

| iOS feature | Android equivalent |
|---|---|
| Live Activity / Dynamic Island | Ongoing foreground-service notification with chronometer + actions (Pause / Stop / Skip) |
| Home & lock-screen widgets | Jetpack Glance widgets (timer, today total, week chart) |
| Control Center widgets | **Quick Settings tile** (start/stop current tag) |
| App blacklist | UsageStats + overlay or AccessibilityService that shows a block screen. Optionally toggle Do Not Disturb |
| StandBy landscape | Landscape "desk clock" mode with keep-screen-on |
| iCloud sync | Local Room database first. Export/import JSON (or Google Drive backup later) |
| Apple Health | Health Connect (optional, later) |

## 7. Keep it ours

To stay a design in the same spirit rather than a copy of their brand:
- Our own app name, icon and **our own character art** (we draw the fruit characters ourselves).
- Reuse the *ideas* (warm palette, gravity pile, tag-colored stats), not their image assets or text.

## 8. Decisions needed before building

1. **Tech stack.** Recommended: **Kotlin + Jetpack Compose** (best for foreground-service timer, Glance widgets,
   Quick Settings tile and app blocking, all of which are Android-native). Alternative: Flutter (if iOS/desktop ever matters).
2. App name + character (tomato-like or our own fruit).
3. Which of the section 5 ideas go into v1.
