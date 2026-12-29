# Checklist trước khi ra mắt (không thay thế tư vấn pháp lý/kế toán)
**Pháp lý & dữ liệu**
- [ ] Điều khoản sử dụng và chính sách bảo mật tiếng Việt; có sự đồng ý rõ ràng khi thu thập vị trí GPS, SĐT, MST, biển số. **Đã có bản nháp** `public/terms.html`, `public/privacy.html` (điền mục [ngoặc vuông], nhờ luật sư rà soát); app đã bắt buộc tick đồng ý và lưu phiên bản + thời điểm.
- [ ] Đối chiếu Nghị định 13/2023/NĐ-CP về bảo vệ dữ liệu cá nhân (đánh giá tác động, thông báo xử lý dữ liệu).
- [ ] Hỏi luật sư xem mô hình sàn có phải thông báo/đăng ký với cơ quan quản lý thương mại điện tử hay không.
- [ ] Rõ ràng trong điều khoản: sàn chỉ kết nối; trách nhiệm hàng hoá, bảo hiểm, bồi thường giữa chủ hàng và nhà xe.
**Tài chính & thuế**
- [ ] Hỏi kế toán về hoá đơn điện tử cho phí sàn, gói Pro, và nghĩa vụ thuế khi sàn giữ tiền cước (đường thanh toán online).
- [ ] Xác định chính sách hoàn tiền/huỷ đơn sau khi đã thanh toán online (hiện chưa có hoàn tiền tự động).
- [ ] Đối soát công nợ định kỳ qua tab Công nợ của admin.
**Kỹ thuật**
- [ ] Chạy đủ 3 bộ test RLS trên project thật; bật backup/PITR nếu nâng cấp gói.
- [ ] Thay OSRM demo bằng bản tự host; giới hạn tốc độ: đã có cho tạo thanh toán và tra cứu MST; webhook công khai được bảo vệ bằng chữ ký/secret. Cân nhắc thêm giới hạn ở tầng Cloudflare.
- [ ] Theo dõi giới hạn gói miễn phí (Supabase, Cloudflare, payOS/MoMo phí giao dịch: kiểm tra biểu phí hiện hành).

**Hoàn tiền & khiếu nại**
- [ ] Soạn chính sách huỷ/hoàn tiền và thời hạn khiếu nại (mặc định 7 ngày sau khi giao, admin đổi bằng `admin_set_setting('dispute_window_days','N')`, từ 1 đến 90) rồi đưa vào điều khoản.
- [ ] Quy trình nội bộ: ai xử lý khiếu nại, trong bao lâu; lưu bằng chứng; chuyển hoàn tiền thủ công rồi đánh dấu "Đã hoàn tiền".
- [ ] Trường hợp hiếm: tiền về cổng sau khi đơn đã huỷ không được ghi nhận tự động nhưng được lưu ở tab "Chưa khớp" của admin; đối chiếu với báo cáo của payOS/MoMo, hoàn thủ công rồi bấm "Đã xử lý".
