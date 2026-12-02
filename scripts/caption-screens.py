from pathlib import Path
from PIL import Image, ImageDraw, ImageFont, features

root = Path("screenshots")
out = root / "store"
out.mkdir(parents=True, exist_ok=True)
captions = {
    "01-intro": "حکم؛ بازی چهار نفره ایرانی",
    "02-menu": "بازی تک‌نفره و چندنفره",
    "03-level": "چهار سطح هوش مصنوعی",
    "04-game": "کارت‌های بادبزنی و میز حکم",
    "05-settings": "کارت‌ها و تم‌های متنوع",
    "06-tutorial": "آموزش قوانین بازی",
    "07-lan": "بازی محلی با دوستان",
}
font_path = Path("assets/fonts/Vazirmatn-Bold.ttf")
assert features.check("raqm"), "Pillow must support Persian shaping (RAQM)"
for key, caption in captions.items():
    img = Image.open(root / "raw" / (key+".png")).convert("RGB")
    assert img.width > 0 and img.height > 0
    w, h = img.size
    band = max(100, round(w*.17))
    canvas = Image.new("RGB", (w, h+band), "#102b23")
    canvas.paste(img, (0, band))
    draw = ImageDraw.Draw(canvas)
    font = ImageFont.truetype(str(font_path), max(24, int(w*.048)))
    draw.text((w/2, band/2), caption, font=font, anchor="mm", direction="rtl", fill="#fff1cd")
    draw.line((w*.1, band-5, w*.9, band-5), fill="#cfad69", width=2)
    canvas.save(out / (key+".png"))
