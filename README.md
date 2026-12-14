# PingMap — Ứng dụng định vị bạn bè không quảng cáo (Android APK & iOS IPA)

## Các tính năng đã code sẵn
- **Bản đồ OpenStreetMap (0đ, không cần thẻ thanh toán):** hiển thị vị trí GPS thật, tốc độ km/h, khoảng cách đường chim bay và 3 cung đường thực tế qua OSRM.
- **Tìm đường qua Apple Maps / Google Maps:** từ danh sách bạn bè hoặc thẻ trên bản đồ -> bảng hỏi chọn phương tiện (Xe máy / Ô tô / Đi bộ) + mở thẳng **Apple Maps** (`maps://`), **Google Maps** (`comgooglemaps://` / `google.navigation:`), hoặc xem 3 cung đường trong app; hỗ trợ nhớ lựa chọn mặc định.
- **Mỗi tài khoản 1 Profile + 1 Mã QR riêng cố định:** đổi tên, đặt ảnh đại diện từ máy/icon/màu, mã QR tài khoản + nút đổi mã bảo mật, chọn **Chia sẻ toàn thời gian (24/7)** hay **Chỉ khi dùng ứng dụng**, công tắc **Cho phép người khác xem lịch sử hành trình**, công tắc **Chạy ngầm GPS** (Android Foreground Service & iOS Background Location).
- **Lịch sử hành trình 2 kiểu (tối đa 30 ngày):**
  1. **Map vạch xanh + Note điểm dừng** trực tiếp trên bản đồ.
  2. **Danh sách Timeline** ghi rõ ở đâu, giờ nào, ở bao lâu.
  - Chọn quãng thời gian `Hôm nay / 3 ngày / 7 ngày / 30 ngày` hoặc chọn ngày tùy chỉnh.
  - **Xuất Video/Clip Xe Mô Tô chạy theo bản đồ:** tự nén tốc độ xuống tối đa **60 giây (1 phút)** rồi chia sẻ/lưu về máy.
- **Chat trực tiếp & Quét QR camera** (`mobile_scanner`) không quảng cáo.
- **Tiện ích ngoài màn hình iPhone (`ios_widget/PingMapWidget.swift`):** mã SwiftUI WidgetKit 3 kích cỡ (Nhỏ / Vừa / Lớn) đồng bộ qua `home_widget`.

---

## Cách xuất file `.apk` và `.ipa` miễn phí (không cần máy Mac, không cần cài Android Studio)

1. Tạo 1 repository mới trên **GitHub** (Private hay Public đều được).
2. Tải toàn bộ thư mục dự án này lên repo GitHub đó (đảm bảo giữ nguyên thư mục `.github/workflows/build-release.yml`).
3. Vào tab **Actions** trên GitHub -> chọn workflow **Build PingMap APK & Unsigned IPA** -> bấm **Run workflow**.
4. Chờ ~6–8 phút, kéo xuống mục **Artifacts** để tải về 2 file:
   - **`PingMap-Android-APK`** -> giải nén lấy `PingMap-Android.apk` cài trực tiếp lên điện thoại Android.
   - **`PingMap-iOS-Unsigned-IPA`** -> giải nén lấy `PingMap-iOS-Unsigned.ipa`, ký bằng chứng chỉ của bạn (ESign / Feather / Sideloadly / zsign) rồi cài lên iPhone.

---

## Bật đồng bộ đa thiết bị (Realtime giữa nhiều điện thoại) với Supabase (0đ)
1. Tạo 1 project miễn phí tại [supabase.com](https://supabase.com).
2. Vào **SQL Editor** -> dán và chạy file `supabase/schema.sql`.
3. Vào **Authentication -> Providers -> bật Anonymous Sign-Ins** (hoặc cấu hình đăng nhập email).
4. Mở app PingMap -> tab **Hồ sơ** -> chạm biểu tượng đám mây góc trên phải -> dán **Project URL** và **Anon Key** vào là xong (hoặc lưu vào GitHub Repo Secrets: `SUPABASE_URL` và `SUPABASE_ANON_KEY` trước khi bấm build).
