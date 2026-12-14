import os
import re
import shutil

# 1. Replace AndroidManifest.xml with full background GPS, camera & maps queries
src_manifest = os.path.join('native_overlays', 'android', 'AndroidManifest.xml')
dst_manifest = os.path.join('android', 'app', 'src', 'main', 'AndroidManifest.xml')
shutil.copyfile(src_manifest, dst_manifest)
print('Patched:', dst_manifest)

# 2. Ensure minSdk >= 23 in either build.gradle.kts (Flutter 3.29+) or build.gradle
for fname in ('build.gradle.kts', 'build.gradle'):
    path = os.path.join('android', 'app', fname)
    if not os.path.exists(path):
        continue
    with open(path, 'r', encoding='utf-8') as f:
        text = f.read()

    # Replace flutter.minSdkVersion with 23 (required by mobile_scanner / geolocator)
    text = re.sub(r'minSdk\s*=\s*flutter\.minSdkVersion', 'minSdk = 23', text)
    text = re.sub(r'minSdkVersion\s+flutter\.minSdkVersion', 'minSdkVersion 23', text)

    # Set clean applicationId
    text = re.sub(r'applicationId\s*=\s*"[^"]+"', 'applicationId = "com.pingmap.app"', text)
    text = re.sub(r'applicationId\s+"[^"]+"', 'applicationId "com.pingmap.app"', text)

    with open(path, 'w', encoding='utf-8') as f:
        f.write(text)
    print('Patched:', path)
