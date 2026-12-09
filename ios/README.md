# ChiakiRemote — bản port iOS 18+ của chiaki-ng

App iOS (SwiftUI) dùng lại **lõi C `libchiaki`** của chiaki-ng. Phần GUI Qt/Linux/Windows không dùng được trên iOS nên
được viết lại bằng Swift:

| Thành phần | Công nghệ trên iOS |
|---|---|
| Giao thức Remote Play (`lib/`) | biên dịch tĩnh `libchiaki.a` (CMake) |
| Cầu nối C ↔ Swift | `Bridge/ChiakiShim.{h,c}` |
| Giải mã video H.264/H.265 | `AVSampleBufferDisplayLayer` (VideoToolbox phần cứng) |
| Âm thanh Opus | libopus (qua libchiaki) + `AVAudioEngine` |
| Tay cầm | `GameController` (DualSense/DualShock/Xbox/MFi) + tay cầm ảo trên màn hình |
| Giao diện | SwiftUI: danh sách máy, đăng ký (PIN), cài đặt, màn hình stream |

> ⚠️ **Chưa được biên dịch/kiểm thử.** Mã được viết trong môi trường Linux không có Xcode nên chưa thể build thử.
> Bạn nên chuẩn bị sửa vài lỗi nhỏ khi build lần đầu (đặc biệt script dependency và chữ ký Swift↔C).

## Cách build (cần macOS + Xcode 16, hoặc GitHub Actions)

### Cách 1 — GitHub Actions (không cần Mac)
1. Đẩy toàn bộ mã nguồn (gồm thư mục `ios/` và `.github/workflows/ios.yml`) lên repo GitHub **kèm submodule**
   (`nanopb`, `jerasure`, `gf-complete`, `curl` — trong file zip bạn gửi các thư mục này đang trống).
2. Vào tab **Actions → Build iOS IPA (unsigned) → Run workflow**.
3. Tải artifact `ChiakiRemote-ipa`.

### Cách 2 — Trên Mac
```bash
brew install cmake protobuf xcodegen
pip3 install protobuf grpcio-tools
git submodule update --init --recursive
./ios/scripts/build-deps.sh device      # OpenSSL, curl, opus, libevent, json-c, miniupnpc
./ios/scripts/build-libchiaki.sh device # libchiaki.a
./ios/scripts/make-ipa.sh               # build/ipa/ChiakiRemote.ipa (không ký)
```
Hoặc `cd ios && xcodegen generate && open ChiakiRemote.xcodeproj` để debug trong Xcode (chọn Team để ký).

## Cài lên iPhone (iOS 18+)
IPA tạo ra **chưa ký**. Cài bằng một trong các cách:
- **Xcode**: mở project, chọn Apple ID cá nhân làm Team, Run lên máy (hết hạn sau 7 ngày với tài khoản miễn phí).
- **AltStore / SideStore / Sideloadly**: ký bằng Apple ID của bạn.
- **TrollStore** (nếu máy hỗ trợ).
App Store/TestFlight cần tài khoản Apple Developer trả phí.

## Sử dụng
1. **+** → nhập IP của PS4/PS5 (cùng mạng Wi-Fi), chọn dòng máy.
2. **Đăng ký**: trên máy vào *Cài đặt › Hệ thống › Remote Play › Liên kết thiết bị* để lấy PIN 8 số, nhập cùng
   **PSN Account ID (base64, 8 byte)**. Cách lấy ID: xem tài liệu chiaki-ng (mục "PSN Account ID").
3. **Kết nối**. Có tay cầm Bluetooth thì dùng luôn, không thì dùng tay cầm ảo.

## Chưa có / hạn chế
- Chưa có tự dò máy (discovery) và đánh thức máy từ chế độ nghỉ — thêm IP thủ công.
- Chưa hỗ trợ touchpad, gyro, rung/haptic chi tiết, trigger thích ứng của DualSense (rung chỉ là haptic nhẹ trên iPhone).
- Remote Play qua Internet (PSN holepunch) được biên dịch trong lõi nhưng chưa có giao diện.
- Khóa đăng ký lưu dạng JSON trong thư mục app; nên chuyển sang Keychain nếu phát hành.
- Micro (chat) chưa nối.

## Giấy phép
chiaki-ng theo **AGPL-3.0 (kèm ngoại lệ OpenSSL)**. Nếu bạn phân phối IPA, bạn phải công khai mã nguồn của bản port này.
