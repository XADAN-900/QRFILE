"""CI'da `flutter create` sonrası Android projesini QRFILE için ayarlar."""
import pathlib
import re

root = pathlib.Path("android")

man = root / "app/src/main/AndroidManifest.xml"
s = man.read_text(encoding="utf-8")
additions = [
    '<uses-permission android:name="android.permission.CAMERA"/>',
    '<uses-feature android:name="android.hardware.camera" android:required="false"/>',
]
for a in additions:
    if a not in s:
        s = s.replace("<application", a + "\n    <application", 1)
s = re.sub(r'android:label="[^"]*"', 'android:label="QRFILE"', s, count=1)
man.write_text(s, encoding="utf-8")

for name in ("settings.gradle", "settings.gradle.kts"):
    f = root / name
    if not f.exists():
        continue
    t = f.read_text(encoding="utf-8")
    t2 = re.sub(
        r'(org\.jetbrains\.kotlin\.android["\']\)?\s+version\s+["\'])(1\.[0-8]\.\d+)',
        r"\g<1>1.9.24",
        t,
    )
    f.write_text(t2, encoding="utf-8")
    print(name, "kotlin bumped" if t2 != t else "unchanged")

print(man.read_text(encoding="utf-8"))
