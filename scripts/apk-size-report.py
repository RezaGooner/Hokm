import sys, zipfile
from pathlib import Path
p=Path(sys.argv[1])
abi=sys.argv[2]
with zipfile.ZipFile(p) as z:
    libs=[x for x in z.infolist() if x.filename.startswith("lib/") and x.filename.endswith(".so")]
    abis={x.filename.split("/")[1] for x in libs}
    assert abis == {abi}, (abi, abis)
    assert any("libgodot" in x.filename for x in libs), "Godot native library absent"
    assert not any("Hokm_card_assets.zip" in x.filename or "Hokm_sound_assets.zip" in x.filename or x.filename.startswith("assets/tests/") for x in z.infolist())
    print(f"Hokm APK {abi}: {p.stat().st_size} bytes, native libs {sum(x.file_size for x in libs)} bytes uncompressed")
    for x in sorted(z.infolist(),key=lambda x:x.file_size,reverse=True)[:12]:
        print(x.filename, x.file_size, x.compress_size)
