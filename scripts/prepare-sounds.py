from pathlib import Path
import zipfile, wave, shutil
root = Path(__file__).resolve().parents[1]
archive = root / "Hokm_sound_assets.zip"
names = ["contact1","contact2","cut","shuffle","shuffleandbridge"]
expected = {f"assets/sounds/{name}.wav" for name in names}
if archive.is_file():
    with zipfile.ZipFile(archive) as z:
        entries = [x.filename for x in z.infolist() if not x.is_dir()]
        if set(entries)!=expected or len(entries)!=5 or sum(x.file_size for x in z.infolist())>10*1024*1024 or z.testzip():
            raise SystemExit("Invalid sound archive")
        for path in expected:
            dest=root/path
            dest.parent.mkdir(parents=True,exist_ok=True)
            with z.open(path) as src, dest.open("wb") as out:
                shutil.copyfileobj(src,out)
elif not any((root/p).is_file() for p in expected):
    print("::warning::Owner sound archive not installed; generated audio remains active.")
    raise SystemExit(0)
for path in expected:
    with wave.open(str(root/path),"rb") as w:
        if w.getnframes()<=0 or w.getnchannels() not in (1,2) or w.getframerate() not in range(8000,96001):
            raise SystemExit("Invalid WAV: "+path)
print("Hokm sounds: five owner WAV files validated")
