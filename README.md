# Belucar Admin

Ứng dụng Flutter cho nhân viên điều hành Đông Dương. Màn hình chính dùng quyền trong phiên admin để hiện các tác vụ. Phiên trên trình duyệt được xác thực riêng.

## Thao tác

- Giao diện mặc định nền trắng, nút chính xanh đen. Biểu tượng mặt trăng bật chế độ tối tùy chọn. Ứng dụng lưu lựa chọn trên thiết bị.
- **Tổng quan** tải số liệu theo quyền và vùng từ `/api/admin/mobile/workspace`. Chạm vào số liệu để mở danh sách. Kéo xuống để cập nhật. Cảnh báo trong 60 phút chỉ áp dụng cho chuyến chưa có tài xế và chưa qua giờ đón.
- **Chuyến** tìm trên cả hai nguồn được phép, lọc theo ngày đón Việt Nam, tài xế, vùng và trạng thái. Hàng chờ đơn rút gọn lọc theo ngày gửi. Chọn biểu tượng kính lúp để đặt hoặc xóa bộ lọc.
- Khi soạn đơn trong chat, chuyển tab giữ bản nháp trong phiên màn hình. Quay lại khi chưa lưu sẽ hỏi xác nhận. Nội dung tin nhắn gửi lỗi được giữ để kiểm tra trước khi thử lại. Tên khách có thể tìm không dấu. Số điện thoại chỉ xuất hiện khi được cấp quyền.
- Thông báo có đích hợp lệ mở đúng hội thoại, đơn, chuyến hoặc trang rút tiền sau đăng nhập. Bản HTTP cục bộ tắt Firebase. Backend và worker cần migration 036 trước khi sử dụng chức năng này.

- **Đơn tài xế đẩy** có hai mục. Trong **Đơn gửi**, chọn trạng thái chờ duyệt, đã duyệt hoặc đã từ chối. Trong **Chuyến xe**, theo dõi các chuyến chờ tài xế, đã nhận hoặc đang đi. Khi trở về từ chi tiết, app tải lại trang hiện tại. Nếu trang cuối đã trống, app lùi về trang trước.
- **Chờ duyệt** cho phép người có quyền duyệt hoàn thiện thông tin khách hoặc hàng, nhập giờ Việt Nam, chọn điểm đi và đến từ gợi ý rồi xem trước nhóm đăng. Ô **Ghi chú cho tài xế** cho phép nhập tối đa 500 ký tự hoặc để trống. Tài xế thấy ghi chú trong chi tiết chuyến trước khi nhận, nên tránh nhập thông tin liên hệ của khách. Mô tả ban đầu của tài xế được giữ riêng. Sửa thông tin sẽ làm mất kết quả xem trước. Nút **Duyệt đơn đủ thông tin** mở hàng chờ riêng cho đơn từ phiên bản cũ. Nếu chưa rõ kết quả gửi, chọn **Kiểm tra trạng thái** trước khi xử lý tiếp.
- **Chat khách hàng** cho phép tìm theo tên hoặc số điện thoại trong danh sách đã tải. Bộ lọc **Chưa đọc** đếm cuộc trò chuyện. Số trên từng dòng là số tin chưa đọc.
- **Quản trị hệ thống** dành cho Super admin. Chọn trạng thái để mở danh sách chuyến. Trong báo cáo doanh thu, chạm kỳ để chọn ngày, tháng hoặc năm hoặc dùng hai mũi tên để chuyển kỳ. **Lịch sử rút tiền** chỉ hiển thị kết quả. Xử lý yêu cầu rút tiền trên trang quản trị web.

## Kiểm tra local

Dùng Flutter 3.41.5. Sau khi giải quyết các gói phụ thuộc, chạy từ thư mục ứng dụng.

```powershell
flutter test --no-pub
dart analyze lib test
flutter build apk --debug --no-pub --dart-define=API_ORIGIN=http://127.0.0.1:5188
```

Bản debug trên dùng máy chủ thử nghiệm riêng. Địa chỉ loopback trên Android yêu cầu chuyển tiếp cổng tới backend thử nghiệm nếu backend chạy trên máy phát triển. Không dùng bản này để phân phối. Các bài kiểm thử widget dùng dữ liệu giả lập và không gửi quyết định duyệt thật.

Giao diện chung nằm trong `lib/screens/admin_ui.dart`. Các danh sách chuyến, lịch sử rút và hàng chờ đủ thông tin dùng `lib/screens/paged_admin_list.dart`. Hàng chờ rút gọn dùng phân trang theo nút để giữ trang khi xem chi tiết.
