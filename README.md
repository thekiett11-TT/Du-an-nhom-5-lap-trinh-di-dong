# Ứng dụng Điểm danh Đa lớp Liên kết (Unified Multi-Factor Attendance Pipeline)

Dự án Flutter xây dựng hệ thống điểm danh thông minh 3 tầng, tích hợp **QR/Barcode + Khuôn mặt AI (ML Kit + MobileFaceNet TFLite) + Mã PIN 4 số (SHA-256) + Lưu trữ Offline-First + Phân quyền Quản lý**.

---

## 1. Tài khoản dùng thử (đã tích hợp sẵn)

| Vai trò | Tên đăng nhập | Mật khẩu | Mã nhân sự | Mã PIN 4 số |
| --- | --- | --- | --- | --- |
| **Quản lý** | `quanly` | `123456` | `QL001` | `2468` |
| **Giảng viên** | `admin` | `123456` | `GV001` | `1111` |
| **Nhân viên** | `nv005` | `123456` | `NV2026_05` | `2026` |
| **Sinh viên** | `sv001` | `123456` | `SV2026001` | `1234` |
| **Sinh viên** | `sv002` | `123456` | `SV2026002` | `1234` |

---

## 2. Kiến trúc 3 tầng & 4 điểm nối kỹ thuật

- **Tầng 1 — Định danh & Kiểm tra bối cảnh**: Kiểm tra ngầm GPS / Wi-Fi văn phòng + mã thiết bị (`ContextService`), quét QR phiên điểm danh hoặc QR/Barcode thẻ NV (`ScannerService`, `QrScannerScreen`).
- **Tầng 2 — Điều phối xác thực danh tính động**:
  - Có dữ liệu vector khuôn mặt (192 chiều MobileFaceNet) → tự mở **Nhánh 1: Khuôn mặt AI** (`FaceVerifyScreen`, `FaceAuthService`).
  - Chưa có dữ liệu khuôn mặt hoặc quét thất bại **3 lần** / quá **5 giây** / camera lỗi → tự động nổi bật & chuyển sang **Nhánh 2: Mã PIN 4 số (SHA-256)** (`PinAuthService`).
  - Hỗ trợ **Bảo mật kép (Face AI + PIN 4 số)** cho từng cá nhân hoặc toàn hệ thống.
- **Tầng 3 — Context Binding & Offline-First**: Đóng gói JSON chuẩn (`employee_id`, `identify_method`, `verify_method`, `confidence_score`, `location_valid`, `timestamp`, `device_id`) và lưu cục bộ trạng thái `pending` khi ngoại tuyến (`SyncService`).

---

## 3. Cấu trúc mã nguồn chính (`lib/`)

```text
lib/
├── models/
│   ├── user_account.dart            # Tài khoản, vai trò, faceSignature, pinHash, requireDualFactor
│   ├── attendance_record.dart       # Gói dữ liệu liên kết 3 tầng (Context Binding + syncStatus)
│   ├── attendance_config.dart       # Cấu hình GPS/Wi-Fi, Bảo mật kép, Offline-First
│   └── qr_session.dart              # Mã hóa/giải mã phiên QR
├── services/
│   ├── auth_storage_service.dart    # Quản lý tài khoản (CRUD + tài khoản Quản lý), hồ sơ, cấu hình
│   ├── scanner_service.dart         # Điểm nối 1: Phân tích QR phiên & QR/Barcode thẻ NV
│   ├── face_recognition_service.dart# MobileFaceNet TFLite (192-d embedding + Cosine Similarity)
│   ├── face_auth_service.dart       # Điểm nối 2a: Xác thực khuôn mặt AI & tính confidence_score
│   ├── pin_auth_service.dart        # Điểm nối 2b: Băm SHA-256 & xác thực mã PIN 4 số
│   ├── context_service.dart         # Tầng 1: Kiểm tra GPS/Wi-Fi, mạng & mã thiết bị
│   └── sync_service.dart            # Điểm nối 4: Hàng đợi Offline-First & phát hiện PIN bất thường
└── screens/
    ├── unified_attendance_screen.dart # Màn hình điều phối 3 tầng thống nhất
    ├── manager_dashboard_screen.dart  # Bảng điều khiển Quản lý (Thống kê, Nhân sự, Cấu hình)
    ├── login_screen.dart
    ├── home_screen.dart
    ├── checkin_tab.dart
    ├── qr_scanner_screen.dart
    ├── qr_generator_screen.dart
    ├── face_verify_screen.dart
    ├── attendance_history_screen.dart
    ├── attendance_success_screen.dart
    ├── attendance_failed_screen.dart
    └── profile_screen.dart
```

## 4. Chạy kiểm thử

```bash
flutter analyze
flutter test
flutter run
```
