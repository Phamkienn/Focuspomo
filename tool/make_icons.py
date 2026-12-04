"""Builds every launcher icon from the two 1024px masters.

Masters are rendered by Flutter from our own TomatoPainter:
    flutter test test_preview --update-goldens
Then run (needs Pillow):
    python3 tool/make_icons.py
"""
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
MASTER = Image.open(ROOT / "tool/icon/icon_master.png").convert("RGBA")
FOREGROUND = Image.open(ROOT / "tool/icon/icon_foreground.png").convert("RGBA")
ANDROID_BG = "#FFE7D2"


def resized(img: Image.Image, px: int) -> Image.Image:
    return img.resize((px, px), Image.LANCZOS)


def android() -> None:
    res = ROOT / "android/app/src/main/res"
    densities = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    for name, k in densities.items():
        folder = res / f"mipmap-{name}"
        folder.mkdir(parents=True, exist_ok=True)
        resized(MASTER, round(48 * k)).save(folder / "ic_launcher.png")
        resized(FOREGROUND, round(108 * k)).save(folder / "ic_launcher_foreground.png")
        # Themed icon (Android 13+): white silhouette, the system tints it.
        alpha = resized(FOREGROUND, round(108 * k)).getchannel("A")
        mono = Image.new("RGBA", alpha.size, (255, 255, 255, 0))
        mono.putalpha(alpha)
        mono.save(folder / "ic_launcher_monochrome.png")
    anydpi = res / "mipmap-anydpi-v26"
    anydpi.mkdir(exist_ok=True)
    (anydpi / "ic_launcher.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
        '    <background android:drawable="@color/ic_launcher_background"/>\n'
        '    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>\n'
        '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome"/>\n'
        "</adaptive-icon>\n"
    )
    values = res / "values"
    (values / "ic_launcher_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
        f'    <color name="ic_launcher_background">{ANDROID_BG}</color>\n'
        "</resources>\n"
    )


def ios() -> None:
    folder = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    opaque = MASTER.convert("RGB")  # iOS icons must not have alpha
    for png in folder.glob("*.png"):
        size = Image.open(png).size[0]
        resized(opaque, size).save(png)


def windows() -> None:
    ico = ROOT / "windows/runner/resources/app_icon.ico"
    sizes = [(s, s) for s in (16, 24, 32, 48, 64, 128, 256)]
    MASTER.save(ico, sizes=sizes)


if __name__ == "__main__":
    android()
    ios()
    windows()
    print("icons written")
