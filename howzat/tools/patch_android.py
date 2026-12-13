#!/usr/bin/env python3
"""Adds permissions + app label to the generated AndroidManifest (idempotent)."""
import pathlib, re
p = pathlib.Path("android/app/src/main/AndroidManifest.xml")
t = p.read_text()
perms = ["INTERNET", "ACCESS_NETWORK_STATE", "CAMERA", "RECORD_AUDIO", "VIBRATE"]
add = "".join(f'    <uses-permission android:name="android.permission.{x}"/>\n'
              for x in perms if f"android.permission.{x}" not in t)
if add:
    t = t.replace("<application", add + "    <application", 1)
t = re.sub(r'android:label="[^"]*"', 'android:label="Howzat"', t, count=1)
p.write_text(t)
print("Manifest patched")

# Firebase needs minSdk 23.
for name in ("android/app/build.gradle.kts", "android/app/build.gradle"):
    g = pathlib.Path(name)
    if g.exists():
        s = g.read_text()
        s = s.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")
        s = s.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 23")
        g.write_text(s)
        print("minSdk set in", name)
