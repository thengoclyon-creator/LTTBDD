# FleetGo MySQL Backend & Web Map Monitor

Server Node.js (`Express` + `mysql2`) làm cầu nối giữa **app Flutter trên điện thoại tài xế** và **MySQL80 trên laptop**, kèm trang **Web Map Giám sát Realtime** tại `http://localhost:3000`.

## 1. Cấu hình MySQL lần đầu
1. Tạo file `server/.env` (copy từ `server/.env.example`) và điền mật khẩu `root` của `MySQL80`:
   ```env
   PORT=3000
   DB_HOST=127.0.0.1
   DB_PORT=3306
   DB_USER=root
   DB_PASSWORD=mat_khau_mysql_cua_ban
   DB_NAME=fleet_go
   ```
2. Cài thư viện và chạy server:
   ```powershell
   cd "c:\DA WEB\LTTBDD\server"
   npm install
   npm start
   ```
   *(Server tự động tạo database `fleet_go` và 7 bảng MySQL khi khởi động.)*

## 2. Kết nối từ điện thoại thật
- **Cùng Wi-Fi ở nhà:**
  Mở `http://localhost:3000` trên laptop, xem địa chỉ LAN hiện ở khung xanh (ví dụ `http://192.168.0.148:3000`). App Flutter đã cấu hình sẵn địa chỉ này trong `lib/core/constants/app_constants.dart`.
- **Chạy 4G ngoài đường (khác mạng Wi-Fi):**
  Cài `cloudflared` (miễn phí của Cloudflare) rồi chạy trên laptop:
  ```powershell
  cloudflared tunnel --url http://localhost:3000
  ```
  Lấy link `https://xxxx.trycloudflare.com` gắn vào `defaultServerUrl` (hoặc cài đặt trong app).
