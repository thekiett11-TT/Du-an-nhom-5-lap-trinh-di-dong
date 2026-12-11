# Ứng dụng Điểm danh Đa lớp Liên kết (Admin • Quản lý • Nhân viên / Công nhân / Học sinh)

Hệ thống chấm công di động Flutter hỗ trợ **QR / Barcode 1D (Code 128) + Khuôn mặt AI (ML Kit + MobileFaceNet TFLite) + Mã 4 số do Quản lý cấp (SHA-256) + Bảng công Ra/Vào theo Ngày/Tháng/Năm + Offline-First**.

---

## 1. Phân quyền & Tài khoản mẫu

| Nhóm quyền | Tài khoản | Mật khẩu | Mã thẻ | Chức năng chính |
| --- | --- | --- | --- | --- |
| **Admin** | `admin` | `123456` | `AD001` | Thêm, sửa thông tin, xóa, **khóa / mở khóa** tất cả các tài khoản |
| **Quản lý** | `quanly` | `123456` | `QL001` | Bảng biểu thời gian làm việc **Ra / Vào theo Ngày / Tháng / Năm**, cảnh báo vấn đề (**dấu chấm than vàng + khung đỏ**), xem & cấp **Mã 4 số** của từng tài khoản |
| **Nhân viên** | `nv005` | `123456` | `NV2026_05` | Hiển thị **QR & Barcode** thẻ cá nhân để quét, xác thực khuôn mặt AI hoặc nhập mã 4 số từ Quản lý |
| **Công nhân** | `cn001` | `123456` | `CN2026_01` | Hiển thị **QR & Barcode** thẻ cá nhân, chấm công Vào/Ra |
| **Học sinh** | `hs001` | `123456` | `HS2026_01` | Hiển thị **QR & Barcode** thẻ cá nhân, chấm công Vào/Ra |
| **Sinh viên** | `sv001` | `123456` | `SV2026001` | Hiển thị **QR & Barcode** thẻ cá nhân, chấm công Vào/Ra |

> **Lưu ý về Mã 4 số**: Mã 4 số của từng tài khoản tự động hiển thị trên tab **Mã 4 số** trong tài khoản **Quản lý** (`quanly`). Nhân viên / Công nhân / Học sinh không quét được khuôn mặt sẽ đến gặp Quản lý để lấy mã 4 số của riêng tài khoản họ.

---

## 2. Chạy kiểm thử & Build

```bash
flutter analyze
flutter test
flutter run
```
