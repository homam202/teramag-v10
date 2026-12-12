#!/usr/bin/env bash
# Runs in CI after the Android project is generated and before the APK build.
# Everything here is best-effort: the workflow marks this step continue-on-error.
cd "$(dirname "$0")/.." || exit 0

# --- 1) Bluetooth Classic bridge: replace MainActivity ---------------------------
python3 - <<'PY'
import glob, os, re
tmpl = open('tool/MainActivity.kt.tmpl', encoding='utf-8').read()
found = glob.glob('android/app/src/main/kotlin/**/MainActivity.kt', recursive=True)
if found:
    target = found[0]
    pkg = re.search(r'^package\s+([\w.]+)', open(target, encoding='utf-8').read(), re.M)
    pkg = pkg.group(1) if pkg else 'com.terramag.terramag'
else:
    pkg = 'com.terramag.terramag'
    target = 'android/app/src/main/kotlin/' + pkg.replace('.', '/') + '/MainActivity.kt'
    os.makedirs(os.path.dirname(target), exist_ok=True)
    for old in glob.glob('android/app/src/main/java/**/MainActivity.java', recursive=True):
        os.remove(old)
open(target, 'w', encoding='utf-8').write(tmpl.replace('PACKAGE_PLACEHOLDER', pkg))
print('MainActivity (Bluetooth Classic bridge) written to', target, 'package', pkg)
PY

# --- 2) manifest: internet (AI), classic Bluetooth permissions, heap ----------------
python3 - <<'PY'
import re
p = 'android/app/src/main/AndroidManifest.xml'
s = open(p, encoding='utf-8').read()
def add_perm(s, line):
    name = re.search(r'android:name="([^"]+)"', line).group(1)
    if '"%s"' % name in s:   # exact name between quotes (BLUETOOTH is not BLUETOOTH_SCAN)
        return s
    i = s.index('>', s.index('<manifest')) + 1
    return s[:i] + '\n    ' + line + s[i:]
s = add_perm(s, '<uses-permission android:name="android.permission.INTERNET"/>')
s = add_perm(s, '<uses-permission android:name="android.permission.BLUETOOTH" android:maxSdkVersion="30"/>')
s = add_perm(s, '<uses-permission android:name="android.permission.BLUETOOTH_ADMIN" android:maxSdkVersion="30"/>')
s = add_perm(s, '<uses-permission android:name="android.permission.BLUETOOTH_CONNECT"/>')
s = add_perm(s, '<uses-permission android:name="android.permission.BLUETOOTH_SCAN" android:usesPermissionFlags="neverForLocation"/>')
s = add_perm(s, '<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION" android:maxSdkVersion="30"/>')
# the sensor uses classic Bluetooth, so do NOT require Bluetooth LE hardware
s = re.sub(r'\s*<uses-feature[^>]*bluetooth_le[^>]*/>', '', s)
if 'largeHeap' not in s:
    s = s.replace('<application', '<application android:largeHeap="true"', 1)
open(p, 'w', encoding='utf-8').write(s)
print('manifest patched')
PY

# --- 3) launcher icon -----------------------------------------------------------------
# Priority: icon.png in the repository root  >  the icon embedded in the project  >  built-in icon
ICON=""
if [ -n "$GITHUB_WORKSPACE" ] && [ -f "$GITHUB_WORKSPACE/icon.png" ]; then
  ICON="$GITHUB_WORKSPACE/icon.png"
elif [ -f tool/icon.png.b64 ]; then
  base64 -d tool/icon.png.b64 > tool/icon.png && ICON="tool/icon.png"
fi
python3 -c "import PIL" 2>/dev/null || python3 -m pip install --quiet --break-system-packages pillow || python3 -m pip install --quiet pillow
python3 tool/make_icons.py "$ICON"
exit 0
