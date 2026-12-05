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
# Tamamen internetsiz: INTERNET iznini birleştirilmiş manifestten kaldır.
if "xmlns:tools" not in s:
    s = s.replace("<manifest ", '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)
rm = '<uses-permission android:name="android.permission.INTERNET" tools:node="remove"/>'
if rm not in s:
    s = s.replace("<application", rm + "\n    <application", 1)
# Sürükle-bırak (super_drag_and_drop) için içerik sağlayıcı
prov = ('<provider android:name="com.superlist.super_native_extensions.DataProvider" '
        'android:authorities="com.qrfile.qrfile.SuperClipboardDataProvider" '
        'android:exported="true" android:grantUriPermissions="true" />')
if "SuperClipboardDataProvider" not in s:
    s = s.replace("</application>", "    " + prov + "\n    </application>", 1)
man.write_text(s, encoding="utf-8")

for name in ("app/build.gradle", "app/build.gradle.kts"):
    f = root / name
    if f.exists():
        t = f.read_text(encoding="utf-8")
        t = re.sub(r"minSdk(Version)?\s*=?\s*flutter\.minSdkVersion", "minSdk = 23", t)
        f.write_text(t, encoding="utf-8")
        print(name, "minSdk 23" if "minSdk = 23" in t else "minSdk NOT patched")

for name in ("settings.gradle", "settings.gradle.kts"):
    f = root / name
    if not f.exists():
        continue
    t = f.read_text(encoding="utf-8")
    t2 = re.sub(
        r'(org\.jetbrains\.kotlin\.android["\']\)?\s+version\s+["\'])([\d.]+)',
        r"\g<1>2.1.21",
        t,
    )
    f.write_text(t2, encoding="utf-8")
    print(name, "kotlin bumped" if t2 != t else "unchanged")

print(man.read_text(encoding="utf-8"))
