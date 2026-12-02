#!/usr/bin/env python3
"""Install the owner's normalized card archive before Godot imports resources."""
from pathlib import Path
import zipfile, json, shutil
root = Path(__file__).resolve().parents[1]
archive = root / "Hokm_card_assets.zip"
backs = ["pack1_01","pack1_02","pack2_01","pack2_02","pack2_03","pack2_04","pack2_05","pack2_06","pack4_01","pack4_02","pack4_03","pack4_04"]
expected = {f"assets/cards/pack{p}/{s}{n:02}.webp" for p in range(1,7) for s in "shdc" for n in range(1,14)}
expected |= {f"assets/cards/backs/{x}.webp" for x in backs}
expected |= {f"assets/cards/alternates/pack5/{s}{n:02}.webp" for s in "shdc" for n in (11,12,13)}
expected.add("assets/cards/alternates/pack5/s01.webp")
manifest = "assets/cards/manifest.json"
expected.add(manifest)
# Preserve original archive as the source, but never extract removed artwork.
removed = {p for p in expected if p.startswith(("assets/cards/pack5/","assets/cards/alternates/"))}
removed |= {f"assets/cards/backs/{backs[i]}.webp" for i in [3,5,6,7,10,11]}
retained = expected - removed - {manifest}
# Also remove stale imported inputs from local/incremental builds.
for path in removed | {manifest}:
    for suffix in ("", ".import"):
        (root/(path+suffix)).unlink(missing_ok=True)
if archive.is_file():
    with zipfile.ZipFile(archive) as z:
        names = [x.filename for x in z.infolist() if not x.is_dir()]
        if set(names) != expected or len(names) != len(expected):
            raise SystemExit("Card archive must contain exactly the 337 expected WebP files and manifest.")
        if sum(x.file_size for x in z.infolist()) > 100 * 1024 * 1024:
            raise SystemExit("Uncompressed card archive too large.")
        bad = z.testzip()
        if bad:
            raise SystemExit("Corrupt archive: "+bad)
        data = json.loads(z.read(manifest))
        if len(data.get("faces", [])) != 6 or len(data.get("backs", [])) != 12 or len(data.get("alternates", [])) != 13:
            raise SystemExit("Card manifest counts incorrect.")
        for path in sorted(retained):
            target = root / path
            target.parent.mkdir(parents=True, exist_ok=True)
            with z.open(path) as src, target.open("wb") as out:
                shutil.copyfileobj(src,out)
elif not any((root / p).is_file() for p in retained):
    print("::warning::Original card archive absent. Development build uses temporary cards. Upload Hokm_card_assets.zip to repository root.")
    raise SystemExit(0)
missing = [p for p in sorted(retained) if not (root/p).is_file()]
if missing:
    raise SystemExit("Missing card assets: "+", ".join(missing[:10]))
for path in sorted(retained):
    with (root/path).open("rb") as img:
        head=img.read(12)
        if head[:4]!=b"RIFF" or head[8:12]!=b"WEBP":
            raise SystemExit("Invalid WebP: "+path)
assert len(retained) == 266 and len(removed) == 71
print("Hokm cards: 260 faces, 6 backs; 71 removed images excluded")
