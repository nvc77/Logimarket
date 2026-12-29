# Triển khai LOGI MARKET (chi phí 0đ) – từng bước

## 1. Database (Supabase Free)
SQL Editor, chạy lần lượt: `schema.sql` → `phase3.sql` → `phase4.sql` → `phase5.sql` → `phase6.sql` → `phase7.sql` → `phase8.sql`.
Sau đó chạy 4 file test trong `supabase/tests/` (rls_test, rls_test_phase5, rls_test_phase6, rls_test_phase7, rls_test_phase8): phải thấy "ĐẠT" ở cả năm.
Authentication > URL Configuration: đặt Site URL = địa chỉ Cloudflare Pages (bước 3) và thêm vào Redirect URLs.
Production: bật lại "Confirm email" và cấu hình SMTP riêng (SMTP mặc định của Supabase giới hạn rất thấp, chỉ để thử).

## 2. Edge Functions + thanh toán
1. `cp supabase/.env.functions.example supabase/.env.functions` rồi điền (WEBHOOK_SECRET, VAPID, payOS, MoMo, SITE_URL).
2. `npx supabase login && npx supabase link --project-ref <ref>` rồi `bash scripts/deploy-functions.sh`.
3. **payOS**: tạo kênh thanh toán, lấy Client ID/API Key/Checksum Key; ô Webhook URL điền
   `https://<ref>.supabase.co/functions/v1/pay-webhook?p=payos`.
4. **MoMo**: dùng thông tin sandbox để thử; khi chạy thật đổi `MOMO_ENDPOINT` sang `https://payment.momo.vn/v2/gateway/api/create`.
   IPN do hệ thống tự gửi về `.../pay-webhook?p=momo` (đã đặt trong lúc tạo giao dịch).
5. Bật nút trong app: đặt `VITE_PAY_PROVIDERS=vietqr,payos,momo` (chỉ liệt kê cổng bạn đã cấu hình).
6. Chuyển khoản thủ công (SePay/Casso): webhook trỏ về `.../payment-webhook`, header `x-webhook-secret`.
7. Database Webhook cho thông báo: bảng `notifications` INSERT → `send-push` (header `x-webhook-secret`).

## 3. Web (Cloudflare Pages, miễn phí)
Cách A (khuyên dùng): đẩy mã lên GitHub → Cloudflare Dashboard > Workers & Pages > Create > Pages > Connect to Git.
Build command `npm run build`, output `dist`, thêm biến môi trường: `VITE_SUPABASE_URL`, `VITE_SUPABASE_ANON_KEY`, `VITE_BANK_ID`, `VITE_BANK_ACC`, `VITE_VAPID_PUBLIC`, `VITE_PAY_PROVIDERS`.
Cách B (không cần GitHub): `npm run build && npx wrangler pages deploy dist --project-name logi-market`.
Gắn tên miền riêng ở tab Custom domains (tuỳ chọn). Sau khi có URL, quay lại bước 1 và bước 2 để đặt SITE_URL.

## 4. App Android
`npm run cap:sync`, `npx cap open android`, Build > Build APK. Chi tiết GPS nền và FCM: xem README.md (Giai đoạn 4, 5).

## 5. Kiểm thử trước khi mở cho người dùng
1. Hai tài khoản chủ hàng khác nhau không thấy đơn của nhau.
2. Thanh toán thử số tiền nhỏ qua payOS và MoMo sandbox, xem đơn chuyển "Đã thanh toán" sau khi quay về.
3. Gọi webhook với chữ ký sai phải bị từ chối (400).
4. Nhà xe bật GPS trên điện thoại thật, chủ hàng thấy xe di chuyển.
5. Nâng cấp gói Pro, kiểm tra phí sàn giảm còn 5% ở đơn mới.

## 6. Tự host OSRM (khuyên dùng trước khi ra mắt)
Máy chủ OSRM demo chỉ để thử. Cần một máy chủ Linux có Docker, vài GB RAM, và một tên miền trỏ về máy đó.
1. `bash docker/osrm/prepare.sh` (tải bản đồ Việt Nam từ Geofabrik và xử lý, chạy một lần).
2. Sửa tên miền và địa chỉ web trong `docker/osrm/Caddyfile`, rồi `cd docker/osrm && docker compose up -d` (Caddy tự cấp HTTPS và thêm CORS).
3. Đặt `VITE_OSRM_URL=https://osrm.ten-mien-cua-ban.vn` ở Cloudflare Pages và build lại.

## 7. Điều khoản, quyền dữ liệu
- Điền các mục [ngoặc vuông] trong `public/terms.html`, `public/privacy.html`, nhờ luật sư rà soát, rồi mới triển khai.
- Mục **Tài khoản** trong app cho người dùng tải dữ liệu (JSON) và xoá tài khoản (ẩn danh hoá + khoá đăng nhập qua hàm `delete-account`).
