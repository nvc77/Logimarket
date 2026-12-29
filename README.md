# LOGI MARKET – Giai đoạn 1+2 (chi phí 0đ)

## 1. Supabase (gói Free)
1. Tạo project tại supabase.com → SQL Editor → dán toàn bộ `supabase/schema.sql` → Run (chỉ chạy một lần).
2. Authentication → Providers → Email → tắt "Confirm email" khi chạy thử.
3. Settings → API: lấy `Project URL` và `anon key`.

## 2. Chạy app
    cp .env.example .env    # điền URL, anon key, VITE_BANK_ID (MB, VCB...), VITE_BANK_ACC
    npm install
    npm run dev

## 3. Edge Functions (xác minh MST + webhook thanh toán)
    npx supabase login
    npx supabase link --project-ref <project-ref>
    npx supabase functions deploy verify-carrier
    npx supabase functions deploy payment-webhook --no-verify-jwt
    npx supabase secrets set WEBHOOK_SECRET=<chuoi-bi-mat-tu-dat>
Trong dịch vụ nhận biến động số dư (SePay, payOS, Casso... kiểm tra gói miễn phí hiện hành), đặt URL webhook:
`https://<project-ref>.supabase.co/functions/v1/payment-webhook` và header `x-webhook-secret`.
Nếu tên trường khác `content`/`amount`, sửa 1 dòng trong `payment-webhook/index.ts`.

## 4. Kiểm thử luồng
1. Đăng ký chủ hàng (SĐT 0901234567) → đăng đơn.
2. Đăng ký nhà xe (MST 10 số thật, biển 51C-12345) → bấm "Tra cứu MST tự động" → Đã xác minh.
3. Nhà xe chào giá → chủ hàng chọn → nếu online: quét QR (hoặc tự đánh dấu `payments.status='paid'` trong SQL Editor khi thử) → nhà xe Nhận hàng → Xác nhận đã giao → xem công nợ.

## 5. Deploy miễn phí
Cloudflare Pages: build `npm run build`, thư mục `dist`, thêm 4 biến `VITE_*`.
Tạo admin: `update profiles set role='admin' where id='<uuid>';`

## Mô hình phí hybrid
Gói Free: phí sàn 10%, 5 lượt chào/tháng. Gói Pro 99.000đ/30 ngày: 5%, không giới hạn. Tỷ lệ được chốt vào đơn lúc chọn báo giá.

# Giai đoạn 3 (GPS thật, Kho, Quản trị)
1. SQL Editor: chạy toàn bộ `supabase/phase3.sql` (sau schema.sql). Lệnh này cũng bật Realtime cho bảng `gps_points`.
2. `npm install` (thêm thư viện leaflet) rồi `npm run dev`.
3. Tạo admin: đăng ký một tài khoản bình thường, rồi chạy trong SQL Editor:
   `update profiles set role='admin' where id='<uuid trong Authentication > Users>';` Đăng nhập lại để thấy dashboard.
4. Thử GPS: nhà xe vào đơn "Đang giao" bấm "Bật chia sẻ vị trí" (cho phép định vị trên điện thoại, cần HTTPS khi đã deploy);
   chủ hàng mở đơn đó sẽ thấy xe di chuyển trên bản đồ. Trình duyệt chỉ gửi vị trí khi trang còn mở.
5. Kho: tab "Kho" cho cả chủ hàng và nhà xe (tạo kho, thêm SKU, nhập/xuất, cảnh báo dưới mức tối thiểu).
6. Admin: tab Xác minh (duyệt tay ghi đè), Thanh toán (xác nhận tay khi webhook chưa chạy), Công nợ (đối soát), Tổng quan (GMV, phí sàn, doanh thu gói Pro).

# Giai đoạn 4

## A. Kiểm thử RLS (làm ĐẦU TIÊN, trước khi mở cho người dùng thật)
Dán `supabase/tests/rls_test.sql` vào SQL Editor → Run. Thấy `TẤT CẢ RLS TEST ĐẠT` là xong; nếu hỏng, thông báo nêu rõ test nào.
Script chạy trong transaction rồi ROLLBACK nên không để lại dữ liệu.

## B. Thông báo đẩy (Web Push, miễn phí)
1. `npx web-push generate-vapid-keys` → đặt khoá công khai vào `.env` (`VITE_VAPID_PUBLIC`).
2. `npx supabase secrets set VAPID_PUBLIC=... VAPID_PRIVATE=... VAPID_SUBJECT=mailto:ban@email.com WEBHOOK_SECRET=<cùng giá trị cũ>`
3. `npx supabase functions deploy send-push --no-verify-jwt`
4. SQL Editor: chạy `supabase/phase4.sql`.
5. Dashboard > Database > Webhooks > Create: bảng `notifications`, sự kiện INSERT, loại Supabase Edge Functions → `send-push`, thêm header `x-webhook-secret`.
6. Trong app bấm "🔔 Bật thông báo". iPhone chỉ nhận khi đã "Thêm vào Màn hình chính" (iOS 16.4+).

## C. App native + GPS chạy nền (Capacitor)
    npm install && npm run build
    npx cap add android      # và/hoặc: npx cap add ios (cần máy Mac + Xcode)
    npm run cap:sync && npx cap open android     # Android Studio > Run hoặc Build > APK
Android: thêm vào `AndroidManifest.xml` các quyền `ACCESS_COARSE_LOCATION`, `ACCESS_FINE_LOCATION`, `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_LOCATION`, `POST_NOTIFICATIONS` (xem README của plugin background-geolocation để cấu hình đúng phiên bản).
iOS: trong `Info.plist` thêm `NSLocationWhenInUseUsageDescription`, `NSLocationAlwaysAndWhenInUseUsageDescription` và `UIBackgroundModes` = `location`.
Chi phí: cài APK trực tiếp miễn phí; Google Play thu 25 USD một lần; App Store cần tài khoản Apple Developer 99 USD/năm.
Lưu ý: thông báo đẩy trên app native cần thêm FCM/APNs (chưa làm); app native hiện dùng thông báo trong lúc mở app.

## D. Tuyến đường và ETA
Form đặt đơn hiện quãng đường/thời gian thực tế, bản đồ theo dõi có tuyến dự kiến và ETA còn lại, dùng OSRM demo (miễn phí, chỉ cho thử nghiệm).

# Giai đoạn 5

## A. Đánh giá hai chiều
SQL Editor: chạy `supabase/phase5.sql` rồi `supabase/tests/rls_test_phase5.sql` (thấy "RLS PHASE 5 ĐẠT").
Sau khi đơn "Đã giao", chủ hàng và nhà xe đều đánh giá được 1 lần (1-5 sao + nhận xét). Điểm trung bình hiện cạnh tên nhà xe khi chủ hàng xem báo giá.
Nhận xét chỉ hai bên và admin đọc được. Điểm tổng hợp do trigger tính, không ai tự sửa được.

## B. Thông báo đẩy cho app Android (FCM)
1. console.firebase.google.com > tạo project > thêm app Android, package `vn.logimarket.app` > tải `google-services.json` vào `android/app/`.
2. Project settings > Service accounts > Generate new private key (file JSON).
3. `npx supabase secrets set FCM_SERVICE_ACCOUNT="$(cat service-account.json)"` rồi `npx supabase functions deploy send-push --no-verify-jwt`.
4. `npm install && npm run cap:sync`, build lại app. Lần đầu mở app sẽ xin quyền thông báo (Android 13+).
Hàm `send-push` gửi đồng thời Web Push (trình duyệt/PWA) và FCM (app native). FCM miễn phí.
iOS native chưa làm: cần thêm khoá APNs (tài khoản Apple Developer) và Firebase SDK cho iOS. Người dùng iPhone dùng PWA + Web Push.

# Giai đoạn 6: cổng thanh toán + triển khai
Xem `DEPLOY.md` (từng bước triển khai) và `LAUNCH.md` (checklist ra mắt).
SQL: `supabase/phase6.sql` rồi `supabase/tests/rls_test_phase6.sql`. Functions mới: `pay-create`, `pay-webhook`; `payment-webhook` nay gọi chung hàm `gateway_mark_paid`.

# Giai đoạn 7: hoàn tiền và khiếu nại
SQL: `supabase/phase7.sql` rồi `supabase/tests/rls_test_phase7.sql` ("PHASE 7 ĐẠT").
- Chủ hàng huỷ đơn trước khi nhận hàng: đã trả online thì tự tạo yêu cầu hoàn 100%; chưa trả thì xoá khoản chờ (webhook muộn cũng không nhận tiền cho đơn đã huỷ).
- Đang giao hoặc đã giao: hai bên mở khiếu nại, nhắn bằng chứng; đơn đóng băng (nhà xe không cập nhật được) đến khi admin kết luận.
- Admin kết luận: hoàn toàn bộ (đơn bị huỷ), hoàn một phần (chỉ đơn đã giao), hoặc từ chối. Online: tạo yêu cầu hoàn + trừ công nợ nhà xe (phần hoàn × (100% − phí sàn)); COD: trả lại phần phí sàn tương ứng, tiền mặt hai bên tự xử lý.
- Hoàn tiền thực tế do admin chuyển (qua trang quản trị payOS/MoMo hoặc chuyển khoản) rồi bấm "Đã hoàn tiền" ở tab Hoàn tiền. Chưa gọi API hoàn tiền tự động.

# Giai đoạn 8
SQL: `supabase/phase8.sql` rồi `supabase/tests/rls_test_phase8.sql` ("PHASE 8 ĐẠT").
Gồm: thời hạn khiếu nại (mặc định 7 ngày), danh sách tiền về chưa khớp cho admin, giới hạn tốc độ, ghi nhận đồng ý điều khoản, xuất và xoá dữ liệu cá nhân, OSRM tự host, bản nháp điều khoản và chính sách bảo mật.
