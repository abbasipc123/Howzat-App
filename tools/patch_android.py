#!/usr/bin/env python3
"""Adds app permissions and copies the native RootEncoder bridge into generated Android files."""
import pathlib, re, shutil

# flutter create runs before this script; copy the checked-in bridge into its generated shell.
source = pathlib.Path("android_template/app/src/main/kotlin/com/localcricket/app")
destination = pathlib.Path("android/app/src/main/kotlin/com/localcricket/app")
if source.exists():
    shutil.copytree(source, destination, dirs_exist_ok=True)
    print("Native broadcast bridge copied")

manifest = pathlib.Path("android/app/src/main/AndroidManifest.xml")
t = manifest.read_text()
perms = ["INTERNET", "ACCESS_NETWORK_STATE", "CAMERA", "RECORD_AUDIO", "WAKE_LOCK", "VIBRATE"]
add = "".join(f'    <uses-permission android:name="android.permission.{x}"/>\n'
              for x in perms if f"android.permission.{x}" not in t)
if add:
    t = t.replace("<application", add + "    <application", 1)
t = re.sub(r'android:label="[^"]*"', 'android:label="Howzat"', t, count=1)
t = re.sub(r'<application(?![^>]*android:usesCleartextTraffic=)', '<application android:usesCleartextTraffic="true"', t, count=1)
manifest.write_text(t)
print("Manifest patched")

for name in ("android/app/build.gradle.kts", "android/app/build.gradle"):
    g = pathlib.Path(name)
    if g.exists():
        s = g.read_text()
        s = s.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")
        s = s.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 23")
        if "RootEncoder:library" not in s:
            dep = '\n    implementation("com.github.pedroSG94.RootEncoder:library:2.6.4")\n'
            if "dependencies {" in s:
                s = s.replace("dependencies {", "dependencies {" + dep, 1)
            else:
                s += "\ndependencies {" + dep + "}\n"
        g.write_text(s)
        print("Android app configured in", name)

settings = pathlib.Path("android/settings.gradle.kts")
if settings.exists():
    s = settings.read_text()
    if "jitpack.io" not in s:
        idx = s.rfind("mavenCentral()")
        if idx >= 0:
            s = s[:idx] + 'mavenCentral()\n        maven { url = uri("https://jitpack.io") }' + s[idx + len("mavenCentral()"):]
            settings.write_text(s)
        print("JitPack repository added")
