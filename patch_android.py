#!/usr/bin/env python3
"""Adds broadcast/Facebook native resources and dependencies to generated Android files."""
import pathlib
import re
import shutil

source = pathlib.Path("android_template/app/src/main")
destination = pathlib.Path("android/app/src/main")
if source.exists():
    shutil.copytree(source, destination, dirs_exist_ok=True)
    print("Native broadcast bridge and Android resources copied")

manifest = pathlib.Path("android/app/src/main/AndroidManifest.xml")
t = manifest.read_text()
perms = ["INTERNET", "ACCESS_NETWORK_STATE", "CAMERA", "RECORD_AUDIO", "WAKE_LOCK", "VIBRATE"]
add = "".join(
    f'    <uses-permission android:name="android.permission.{x}"/>\n'
    for x in perms if f"android.permission.{x}" not in t
)
if add:
    t = t.replace("<application", add + "    <application", 1)
t = re.sub(r'android:label="[^"]*"', 'android:label="Howzat"', t, count=1)
t = re.sub(r'<application(?![^>]*android:usesCleartextTraffic=)', '<application android:usesCleartextTraffic="true"', t, count=1)
if "com.facebook.sdk.ApplicationId" not in t:
    app_start = t.find("<application")
    app_open_end = t.find(">", app_start)
    metadata = '''
        <meta-data android:name="com.facebook.sdk.ApplicationId" android:value="@string/facebook_app_id" />
        <meta-data android:name="com.facebook.sdk.ClientToken" android:value="@string/facebook_client_token" />'''
    t = t[:app_open_end + 1] + metadata + t[app_open_end + 1:]
if "com.facebook.FacebookActivity" not in t:
    activities = '''
        <activity android:name="com.facebook.FacebookActivity"
            android:configChanges="keyboard|keyboardHidden|screenLayout|screenSize|orientation"
            android:label="Howzat" />
        <activity android:name="com.facebook.CustomTabActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="@string/fb_login_protocol_scheme" />
            </intent-filter>
        </activity>
    '''
    t = t.replace("</application>", activities + "</application>")
if "com.facebook.katana.provider.PlatformProvider" not in t:
    t = t.replace("<application", '''<queries>
        <provider android:authorities="com.facebook.katana.provider.PlatformProvider" />
    </queries>
    <application''', 1)
manifest.write_text(t)
print("Android manifest patched")

# Flutter's generated app Gradle file may not contain a dependencies block.
# Always add RootEncoder, creating the block when needed, so the copied native
# broadcast bridge can resolve com.pedro.* during Kotlin compilation.
for name in ("android/app/build.gradle.kts", "android/app/build.gradle"):
    gradle = pathlib.Path(name)
    if gradle.exists():
        content = gradle.read_text()
        content = content.replace("minSdk = flutter.minSdkVersion", "minSdk = 23")
        content = content.replace("minSdkVersion flutter.minSdkVersion", "minSdkVersion 23")
        dependency_line = '    implementation("com.github.pedroSG94.RootEncoder:library:2.6.4")'
        if "com.github.pedroSG94.RootEncoder:library" not in content:
            match = re.search(r"(?m)^dependencies\s*\{", content)
            if match:
                insert_at = match.end()
                content = content[:insert_at] + "\n" + dependency_line + content[insert_at:]
            else:
                content = content.rstrip() + "\n\ndependencies {\n" + dependency_line + "\n}\n"
        gradle.write_text(content)
        print("Android app configured in", name)

# JitPack must be in the *dependency* repositories (not pluginManagement).
# 1) Project-level: android/build.gradle(.kts) allprojects { repositories { } }
# 2) Fallback: app module's own repositories block (always works for :app).
JITPACK_KTS = '        maven { url = uri("https://jitpack.io") }'
JITPACK_GROOVY = "        maven { url 'https://jitpack.io' }"


def add_jitpack_project(path, line):
    f = pathlib.Path(path)
    if not f.exists():
        return
    c = f.read_text()
    if "jitpack.io" in c:
        return
    m = re.search(r"allprojects\s*\{\s*repositories\s*\{", c)
    if m:
        c = c[: m.end()] + "\n" + line + c[m.end():]
    else:
        c = c.rstrip() + "\n\nallprojects {\n    repositories {\n" + line + "\n    }\n}\n"
    f.write_text(c)
    print("JitPack added to", path)


add_jitpack_project("android/build.gradle.kts", JITPACK_KTS)
add_jitpack_project("android/build.gradle", JITPACK_GROOVY)

for name, line in (("android/app/build.gradle.kts", JITPACK_KTS), ("android/app/build.gradle", JITPACK_GROOVY)):
    f = pathlib.Path(name)
    if f.exists():
        c = f.read_text()
        if "jitpack.io" not in c:
            c = c.rstrip() + "\n\nrepositories {\n" + line + "\n}\n"
            f.write_text(c)
            print("JitPack added to", name)

# Align Java and Kotlin compile tasks across the app and every Android plugin.
# Avoid AGP finalizeDsl: Flutter plugin projects may already have finalized
# their Android DSL before this root script is applied.
root_gradle = pathlib.Path("android/build.gradle.kts")
if root_gradle.exists():
    groovy_config = pathlib.Path("android/jvm-target.gradle")
    groovy_config.write_text("""    import org.gradle.api.tasks.compile.JavaCompile

subprojects {
    tasks.withType(JavaCompile).configureEach {
        sourceCompatibility = '17'
        targetCompatibility = '17'
    }

    // Apply Kotlin target to app and Android library plugin compile tasks.
    tasks.configureEach { task ->
        if (task.name.endsWith('Kotlin') && task.hasProperty('kotlinOptions')) {
            task.kotlinOptions.jvmTarget = '17'
        }
    }
}

// Some plugins (e.g. flutter_facebook_auth 7.x) hardcode an old compileSdk (31)
// while their androidx dependencies need 34+. Raise any library below 35.
subprojects { sp ->
    def raiseCompileSdk = { p ->
        try {
            if (p.hasProperty('android') && p.android.hasProperty('compileSdkVersion')) {
                def cur = p.android.compileSdkVersion
                def digits = (cur == null ? '' : cur.toString()).replaceAll("[^0-9]", "")
                def n = digits ? digits.toInteger() : 0
                if (n < 35) {
                    p.android.compileSdkVersion(35)
                    println "compileSdk raised to 35 for " + p.name
                }
            }
        } catch (Exception e) {
            println "compileSdk override skipped for " + p.name + ": " + e.message
        }
    }
    if (sp.state.executed) {
        raiseCompileSdk(sp)
    } else {
        sp.afterEvaluate { p -> raiseCompileSdk(p) }
    }
}
""")
    marker_line = 'apply(from = "jvm-target.gradle")'
    root_content = root_gradle.read_text()
    root_content = "\n".join(
        line for line in root_content.splitlines()
        if 'apply(from = "jvm-target.gradle")' not in line
    )
    root_gradle.write_text(root_content.rstrip() + "\n\n" + marker_line + "\n")
    print("Java and Kotlin compile tasks aligned to JVM 17 without finalizeDsl")

# Some plugins (e.g. flutter_facebook_auth) compile Java at 11 while Kotlin
# defaults to 17. Downgrade Kotlin's strict JVM-target check to a warning so the
# build proceeds; the mixed bytecode levels are safe for Android (D8 desugars).
props = pathlib.Path("android/gradle.properties")
existing = props.read_text() if props.exists() else ""
if "kotlin.jvm.target.validation.mode" not in existing:
    if existing and not existing.endswith("\n"):
        existing += "\n"
    props.write_text(existing + "kotlin.jvm.target.validation.mode=warning\n")
    print("Kotlin JVM target validation set to warning")

# Sign every build with the same key. Without this each GitHub runner makes its
# own debug key, and Google sign-in only works for keys registered in Firebase.
keystore = pathlib.Path("tools/debug.keystore")
if not keystore.exists():
    raise SystemExit("tools/debug.keystore is missing")
SIGNING_KTS = '''
android {
    signingConfigs {
        getByName("debug") {
            storeFile = file("../../tools/debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
    }
}
'''
SIGNING_GROOVY = SIGNING_KTS.replace('getByName("debug")', "debug").replace(
    'storeFile = file("../../tools/debug.keystore")', 'storeFile file("../../tools/debug.keystore")')
for name, block in (("android/app/build.gradle.kts", SIGNING_KTS), ("android/app/build.gradle", SIGNING_GROOVY)):
    f = pathlib.Path(name)
    if f.exists() and "tools/debug.keystore" not in f.read_text():
        f.write_text(f.read_text().rstrip() + "\n" + block)
        print("Fixed signing key set in", name)
