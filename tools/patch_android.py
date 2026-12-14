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

settings = pathlib.Path("android/settings.gradle.kts")
if settings.exists():
    content = settings.read_text()
    if "jitpack.io" not in content:
        index = content.rfind("mavenCentral()")
        if index >= 0:
            content = content[:index] + 'mavenCentral()\n        maven { url = uri("https://jitpack.io") }' + content[index + len("mavenCentral()") :]
            settings.write_text(content)
            print("JitPack repository added")
# Keep Java and Kotlin bytecode targets aligned for every Android module.
# Java compileOptions must be applied after each Android module's DSL has been
# configured, but before AGP creates its compile tasks. androidComponents.finalizeDsl
# provides that lifecycle point; afterEvaluate is deliberately not used.
root_gradle = pathlib.Path("android/build.gradle.kts")
if root_gradle.exists():
    groovy_config = pathlib.Path("android/jvm-target.gradle")
    groovy_config.write_text("""// Applied from android/build.gradle.kts.
import org.gradle.api.JavaVersion
import org.gradle.api.tasks.compile.JavaCompile

subprojects {
    // Supplement the Android DSL setting for any JavaCompile task.
    tasks.withType(JavaCompile).configureEach {
        sourceCompatibility = JavaVersion.VERSION_17.toString()
        targetCompatibility = JavaVersion.VERSION_17.toString()
    }

    // Override compileOptions after the module's Android DSL has been evaluated.
    // This is what controls compileDebugJavaWithJavac's target compatibility.
    ['com.android.application', 'com.android.library'].each { androidPlugin ->
        project.plugins.withId(androidPlugin) {
            def androidComponents = project.extensions.findByName('androidComponents')
            if (androidComponents == null) {
                throw new GradleException(
                    "Android Components extension not found for ${project.path}; " +
                    "cannot enforce Java 17 compatibility."
                )
            }
            // Register through the Android Components DSL block. Calling
            // finalizeDsl directly on the extension bypasses the DSL scope
            // and can fail with "too late to call finalizeDsl".
            project.extensions.configure('androidComponents') {
                finalizeDsl { androidExtension ->
                    androidExtension.compileOptions.sourceCompatibility = JavaVersion.VERSION_17
                    androidExtension.compileOptions.targetCompatibility = JavaVersion.VERSION_17
                }
            }
        }
    }
}
""")
    marker = 'apply(from = "jvm-target.gradle")'
    root_content = root_gradle.read_text()
    if marker not in root_content:
        root_gradle.write_text(root_content.rstrip() + "\n\n" + marker + "\n")
    print("Android compileOptions and JavaCompile tasks configured for JVM 17")
