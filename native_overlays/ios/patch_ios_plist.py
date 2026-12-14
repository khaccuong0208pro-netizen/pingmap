import os
import plistlib
import re

# 1. Patch ios/Runner/Info.plist cleanly using stdlib plistlib
plist_path = os.path.join('ios', 'Runner', 'Info.plist')
with open(plist_path, 'rb') as f:
    data = plistlib.load(f)

data['CFBundleDisplayName'] = 'PingMap'
data['NSLocationWhenInUseUsageDescription'] = (
    'PingMap cần vị trí của bạn để hiển thị trên bản đồ, đo tốc độ và chỉ đường.'
)
data['NSLocationAlwaysAndWhenInUseUsageDescription'] = (
    'PingMap cần quyền vị trí Luôn luôn để chia sẻ vị trí 24/7 và ghi lịch sử hành trình chạy ngầm.'
)
data['NSLocationAlwaysUsageDescription'] = (
    'PingMap cần định vị chạy ngầm để cập nhật vị trí và lịch sử 30 ngày cho bạn bè.'
)
data['NSCameraUsageDescription'] = (
    'PingMap cần quyền Camera để quét mã QR kết nối bạn bè.'
)
data['NSPhotoLibraryUsageDescription'] = (
    'PingMap cần quyền Thư viện ảnh để chọn ảnh đại diện và lưu hành trình.'
)

bg_modes = list(data.get('UIBackgroundModes', []))
for mode in ('location', 'fetch'):
    if mode not in bg_modes:
        bg_modes.append(mode)
data['UIBackgroundModes'] = bg_modes

# Allow checking & launching Apple Maps / Google Maps from PingMap
schemes = list(data.get('LSApplicationQueriesSchemes', []))
for s in ('comgooglemaps', 'maps', 'https', 'http'):
    if s not in schemes:
        schemes.append(s)
data['LSApplicationQueriesSchemes'] = schemes

with open(plist_path, 'wb') as f:
    plistlib.dump(data, f)
print('Patched:', plist_path)

# 2. Ensure iOS deployment target >= 14.0 in Podfile & project.pbxproj
pbx_path = os.path.join('ios', 'Runner.xcodeproj', 'project.pbxproj')
if os.path.exists(pbx_path):
    with open(pbx_path, 'r', encoding='utf-8') as f:
        pbx = f.read()
    pbx = re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 14.0;', pbx)
    pbx = re.sub(r'PRODUCT_BUNDLE_IDENTIFIER = com\.pingmap\.pingmap;', 'PRODUCT_BUNDLE_IDENTIFIER = com.pingmap.app;', pbx)
    with open(pbx_path, 'w', encoding='utf-8') as f:
        f.write(pbx)
    print('Patched:', pbx_path)

podfile_path = os.path.join('ios', 'Podfile')
if os.path.exists(podfile_path):
    with open(podfile_path, 'r', encoding='utf-8') as f:
        pod = f.read()
    if re.search(r"^\s*#?\s*platform :ios", pod, re.MULTILINE):
        pod = re.sub(r"^\s*#?\s*platform :ios.*$", "platform :ios, '14.0'", pod, count=1, flags=re.MULTILINE)
    else:
        pod = "platform :ios, '14.0'\n" + pod
    with open(podfile_path, 'w', encoding='utf-8') as f:
        f.write(pod)
    print('Patched:', podfile_path)
