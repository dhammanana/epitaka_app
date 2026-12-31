/// Vietnamese UI strings.
///
/// Keys are the English source strings (see `en.dart`). Add a new language
/// by copying `en.dart`, translating the values, and registering the file
/// in `app_strings.dart`.
const Map<String, String> vi = {
  // ── Common ──────────────────────────────────────────────────────────
  'Save': 'Lưu',
  'Saving…': 'Đang lưu…',
  'Cancel': 'Hủy',
  'Delete': 'Xóa',
  'Download': 'Tải về',
  'Retry': 'Thử lại',
  'OK': 'Đồng ý',
  'Yes': 'Có',
  'No': 'Không',
  'Error': 'Lỗi',
  'Confirm': 'Xác nhận',
  'Open': 'Mở',
  'Close': 'Đóng',
  'Done': 'Xong',
  'Add': 'Thêm',
  'Update': 'Cập nhật',
  'Search': 'Tìm kiếm',
  'Clear': 'Xóa',
  'Remove': 'Xóa bỏ',
  'None': 'Không',
  'Back': 'Quay lại',
  'Unknown': 'Không xác định',
  'Untitled': 'Chưa có tiêu đề',
  'Apply': 'Áp dụng',
  'Check': 'Kiểm tra',
  'Rebuild': 'Xây dựng lại',
  "What's New": "Có gì mới",
  'Required': 'Bắt buộc',
  'Installed': 'Đã cài',
  'Not installed': 'Chưa cài',
  'Coming soon': 'Sắp ra mắt',
  'Building…': 'Đang xây dựng…',
  'Not built': 'Chưa xây dựng',
  'Ready': 'Sẵn sàng',
  'sentences': 'câu',
  'results': 'kết quả',
  'Loading…': 'Đang tải…',
  'Manage translation databases: download, update, and delete.':
      'Quản lý cơ sở dữ liệu bản dịch: tải về, cập nhật và xóa.',
  'Pāli': 'Pāli',
  'Drag to reorder enabled translations. The first one is shown when multiple are enabled.':
      'Kéo để sắp xếp các bản dịch đã bật. Bản dịch đầu tiên được hiển thị khi có nhiều bản được bật.',
  'Drag to reorder': 'Kéo để sắp xếp thứ tự',
  'No translations downloaded yet. Download a translation above to reorder it.':
      'Chưa tải bản dịch nào. Tải bản dịch ở trên để sắp xếp.',
  'No translations found or available for download.':
      'Không tìm thấy bản dịch nào hoặc không có bản dịch nào để tải.',
  'Checking for updates…': 'Đang kiểm tra cập nhật…',
  'Check for translation updates from GitHub.':
      'Kiểm tra cập nhật bản dịch từ GitHub.',
  'This will remove the database file from your device.':
      'Thao tác này sẽ xóa tệp cơ sở dữ liệu khỏi thiết bị của bạn.',
  'Deleted ': 'Đã xóa ',
  'Version Info': 'Thông tin phiên bản',
  'Filename': 'Tên tệp',
  'Type': 'Loại',
  'Suffix': 'Hậu tố',
  'Default': 'Mặc định',
  'Size': 'Kích thước',
  'Updated': 'Đã cập nhật',
  'Installed on': 'Cài đặt lúc',
  'Status': 'Trạng thái',
  'Nissaya translations show word-by-word Pāli breakdown with meanings, displayed as pali: meaning | pali: meaning.':
      'Bản dịch Nissaya hiển thị phân tích từng chữ Pāli kèm nghĩa, dạng pali: nghĩa | pali: nghĩa.',
  'Customize the citation format. Use the variables shown below.':
      'Tùy chỉnh định dạng trích dẫn. Sử dụng các biến hiển thị bên dưới.',
  'Quick formats': 'Định dạng nhanh',
  'Long': 'Dài',
  'VRI Short': 'VRI Ngắn',
  'PTS Short': 'PTS Ngắn',
  'Myanmar Short': 'Myanmar Ngắn',
  'Thai Short': 'Thái Ngắn',
  'Available variables: {book_id}, {book_name}, {heading}, {para_id}, {vri_page}, {pts_page}, {thai_page}, {myanmar_page}':
      'Các biến khả dụng: {book_id}, {book_name}, {heading}, {para_id}, {vri_page}, {pts_page}, {thai_page}, {myanmar_page}',
  'Error: ': 'Lỗi: ',
  'Could not load preview: ': 'Không thể tải xem trước: ',
  'Bookmark saved: ': 'Đã lưu đánh dấu: ',
  'Failed to save bookmark: ': 'Không thể lưu đánh dấu: ',

  // ── Annotations (highlights, notes) ─────────────────────────────────
  'Change color': 'Đổi màu',
  'Edit note': 'Sửa ghi chú',
  'Color updated': 'Đã cập nhật màu',
  'More actions': 'Thao tác khác',
  'Search annotations…': 'Tìm trong ghi chú…',
  'Try a different search term.': 'Thử tìm bằng từ khóa khác.',
  'Clear search': 'Xóa tìm kiếm',
  'Filter by book': 'Lọc theo sách',
  'All books': 'Tất cả sách',
  'No annotations in the selected books.':
      'Không có ghi chú nào trong các sách đã chọn.',
  'More colors': 'Thêm màu',
  'Collapse': 'Thu gọn',

  // ── Annotations screen (all books) ──────────────────────────────────
  'All': 'Tất cả',
  'Highlights': 'Đánh dấu màu',
  'Notes': 'Ghi chú',
  'Highlights, notes & bookmarks': 'Đánh dấu màu, ghi chú & đánh dấu trang',
  'No highlights yet.': 'Chưa có đánh dấu màu nào.',
  'No notes yet.': 'Chưa có ghi chú nào.',

  // ── Script Converter screen ──────────────────────────────────────────
  'Script Converter': 'Chuyển đổi chữ viết',
  'Pāli Script Converter': 'Chuyển đổi chữ viết Pāli',
  'Convert Pāli text between any scripts — the same converter the reader uses.':
      'Chuyển đổi văn bản Pāli giữa mọi bộ chữ — cùng bộ chuyển đổi mà trình đọc sử dụng.',
  'From': 'Từ',
  'To': 'Đến',
  'Use result as input': 'Dùng kết quả làm đầu vào',
  'Type or paste Pāli text…': 'Nhập hoặc dán văn bản Pāli…',
  'characters': 'ký tự',
  'Your converted text will appear here.':
      'Văn bản đã chuyển đổi sẽ hiển thị ở đây.',

  // ── Settings ────────────────────────────────────────────────────────
  'Settings': 'Cài đặt',
  'General': 'Chung',
  'Language': 'Ngôn ngữ',
  'Appearance': 'Giao diện',
  'Theme & accent': 'Chủ đề & màu sắc',
  'Data & Content': 'Dữ liệu & Nội dung',
  'Translations & Downloads': 'Bản dịch & Tải về',
  'Reading Preferences': 'Tùy chỉnh đọc',
  'Reading Options': 'Tùy chọn đọc',
  'Layout, numbering & scroll': 'Bố cục, đánh số & cuộn',
  'Text-to-Speech': 'Văn bản thành giọng nói',
  'Voice & speed': 'Giọng & tốc độ',
  'TTS Replacements': 'Thay thế TTS',
  'Regex text replacements': 'Thay thế văn bản bằng regex',
  'Script': 'Chữ viết',
  'Show variant readings': 'Hiển phiên bản văn bản khác',
  'Show variant readings from other textual versions':
      'Hiển thị các phiên bản văn bản từ các bản khác',
  'Library Browser': 'Trình duyệt thư viện',
  'Default expand level': 'Mức mở rộng mặc định',
  'Collapsed': 'Thu gọn',
  'Category': 'Danh mục',
  'Expand': 'Mở rộng',
  'Theme': 'Chủ đề',
  'Dhammatā': 'Dhammatā',
  'Tālapatta': 'Tālapatta',
  'Paññā-āloka': 'Paññā-āloka',
  'Vimutti-rasa': 'Vimutti-rasa',
  'Samādhi': 'Samādhi',
  'Passaddhi': 'Passaddhi',
  'Arañña': 'Arañña',
  'Natural Law / Adaptability': 'Luật tự nhiên / Thích ứng',
  'Preserved Sacred Texts': 'Kinh văn bảo tồn',
  'Illuminating Wisdom': 'Trí tuệ soi sáng',
  'Oceanic Taste of Freedom': 'Vị giác của sự giải thoát',
  'Meditative Stillness': 'Tĩnh lặng thiền định',
  'Profound Tranquility': 'Khinh an sâu lắng',
  'Forest Seclusion': 'Ẩn cư nơi rừng',
  'Expand results by default': 'Mở rộng kết quả mặc định',
  'Rebuild search index': 'Xây dựng lại chỉ mục tìm kiếm',
  'Re-indexes Pāli texts & translations':
      'Lập chỉ mục lại văn bản Pāli & bản dịch',
  'Dictionaries': 'Từ điển',
  'Dictionary Downloads': 'Tải từ điển',
  'Download dictionaries for your languages. A matching dictionary is downloaded automatically with a translation. Downloaded dictionaries appear in the Dictionaries list below.':
      'Tải từ điển cho ngôn ngữ của bạn. Từ điển phù hợp sẽ tự động được tải khi bạn tải bản dịch. Từ điển đã tải sẽ hiện trong danh sách Từ điển bên dưới.',
  'No dictionaries available for download.':
      'Chưa có từ điển nào để tải.',
  'Import': 'Nhập',
  'Dictionary Settings': 'Cài đặt từ điển',
  'Enable, disable & reorder': 'Bật, tắt & sắp xếp',
  'Account': 'Tài khoản',
  'Profile': 'Hồ sơ',
  'System': 'Hệ thống',
  'Usage statistics': 'Thống kê sử dụng',
  'Anonymous, helps improve the app': 'Ẩn danh, giúp cải thiện ứng dụng',
  'Crash reports': 'Báo cáo sự cố',
  'Sends error reports to fix bugs faster': 'Gửi báo cáo lỗi để sửa nhanh hơn',
  'About ePitaka': 'Giới thiệu ePitaka',
  'Help': 'Trợ giúp',
  'Keyboard Shortcuts': 'Phím tắt',
  'Search within the book': 'Tìm trong sách',
  'Search books…': 'Tìm sách…',
  'Open global search': 'Mở tìm kiếm toàn cục',
  'Close the focus tab': 'Đóng thẻ đang chọn',
  'Close all tabs': 'Đóng tất cả thẻ',
  'Open dictionary': 'Mở từ điển',
  'Open library': 'Mở thư viện',
  'Open settings': 'Mở cài đặt',
  'Increase font size': 'Tăng cỡ chữ',
  'Decrease font size': 'Giảm cỡ chữ',
  'English': 'Tiếng Anh',
  'Vietnamese': 'Tiếng Việt',
  'AI Q&A': 'AI Q&A',
  'AI Q&A Settings': 'Cài đặt AI Q&A',
  'API key, models, etc.': 'Khóa API, mô hình, v.v.',
  'No download URL available for AI search assets':
      'Không có URL tải xuống cho tài nguyên tìm kiếm AI',

  // ── Appearance ──────────────────────────────────────────────────────
  'Accent Color': 'Màu nhấn',
  'Accent Pair Preview': 'Xem trước cặp màu nhấn',
  'Light mode': 'Chế độ sáng',
  'Dark mode': 'Chế độ tối',
  'Button': 'Nút',

  // ── Reading Options ─────────────────────────────────────────────────
  'Page Numbering': 'Đánh số trang',
  'Layout': 'Bố cục',
  'Side-by-Side View': 'Xem song song',
  'Show Pāli and translation side by side':
      'Hiển thị Pāli và bản dịch song song',
  'Copy / Clipboard': 'Sao chép',
  'Quote Format': 'Định dạng trích dẫn',
  'Default Copy Scope': 'Phạm vi sao chép mặc định',
  'Auto-Scroll Speed': 'Tốc độ tự động cuộn',
  'Display': 'Hiển thị',
  'Keep Screen On': 'Giữ màn hình sáng',
  'Prevent screen from dimming while reading': 'Không cho màn hình tối khi đọc',
  'Show Inline Commentaries': 'Hiện liên kết sách',
  'Show links to inlined commentaries & connected books':
      'Hiện liên kết đến chú giải chèn trong văn bản và sách liên kết',
  'Book ID': 'Mã sách',
  'Book Name': 'Tên sách',
  'Full Citation': 'Trích dẫn đầy đủ',
  'Pāli Only': 'Chỉ Pāli',
  'Translation Only': 'Chỉ bản dịch',
  'Both': 'Cả hai',
  'Slow': 'Chậm',
  'Fast': 'Nhanh',
  'Template': 'Mẫu',
  'Page System': 'Hệ thống trang',
  'No translation': 'Không có bản dịch',
  'Hide all translations': 'Ẩn tất cả bản dịch',
  'Line by line': 'Từng dòng',
  'Pāli above translation': 'Pāli trên bản dịch',
  'Side by side': 'Song song',
  'Pāli beside translation': 'Pāli cạnh bản dịch',
  'Only translation': 'Chỉ bản dịch',
  'Show only the translation': 'Chỉ hiển thị bản dịch',
  'Translations': 'Bản dịch',
  'Any': 'Bất kỳ',

  // ── Gavesana (AI search) ────────────────────────────────────────────
  'Gavesana (AI Search)': 'Gavesana (Tìm kiếm AI)',

  'Open Gavesana': 'Mở Gavesana',

  // ── Translation Settings ────────────────────────────────────────────
  'Display Mode': 'Chế độ hiển thị',
  'Pāli Text': 'Văn bản Pāli',
  'Translation Text': 'Văn bản dịch',
  'Translation Databases': 'Cơ sở dữ liệu bản dịch',
  'Check for Updates': 'Kiểm tra cập nhật',
  'All translations are up to date.': 'Tất cả bản dịch đã được cập nhật.',
  'Active Version': 'Phiên bản đang dùng',
  'Select this version': 'Chọn phiên bản này',
  'Nissaya (word-by-word)': 'Nissaya (từng chữ)',
  'Standard translation': 'Bản dịch tiêu chuẩn',
  'Install first': 'Cài đặt trước',
  'Font Family': 'Phông chữ',
  'Font Size': 'Cỡ chữ',
  'Style': 'Kiểu',
  'Color': 'Màu sắc',
  'Use for Reading': 'Sử dụng để đọc',
  'Active': 'Đang dùng',
  'Nissaya': 'Nissaya',
  'Enabled': 'Đã bật',
  'Disabled': 'Đã tắt',
  'Delete Translation?': 'Xóa bản dịch?',
  'Delete Translation': 'Xóa bản dịch',
  'Delete translation': 'Xóa bản dịch',
  'Translation Order': 'Thứ tự bản dịch',
  'Pick Color': 'Chọn màu',
  'Hide Translation': 'Ẩn bản dịch',
  'Show only Pāli text, joined as paragraphs':
      'Chỉ hiển thị văn bản Pāli, ghép thành đoạn',
  'Line by Line': 'Từng dòng',
  'Show Pāli followed by its translation': 'Hiển thị Pāli kèm bản dịch',
  'Side by Side': 'Song song',
  'Show Pāli and translation in two columns':
      'Hiển thị Pāli và bản dịch trong hai cột',
  'Update check complete.': 'Kiểm tra cập nhật hoàn tất.',

  // ── TTS Settings ────────────────────────────────────────────────────
  'Speed': 'Tốc độ',
  'Pitch': 'Cao độ',
  'Speaking Rate': 'Tốc độ nói',
  'Low': 'Thấp',
  'High': 'Cao',
  'Preview': 'Xem trước',
  'Test Speech': 'Thử giọng nói',
  'Hear a sample of the current voice & settings':
      'Nghe thử giọng nói & cài đặt hiện tại',
  'Playing…': 'Đang phát…',
  'Tap pause or stop to control playback':
      'Chạm tạm dừng hoặc dừng để điều khiển',
  'Paused': 'Đã tạm dừng',
  'Tap resume to continue': 'Chạm tiếp tục để phát lại',
  'Preparing audio…': 'Đang chuẩn bị âm thanh…',
  'System Default': 'Mặc định hệ thống',
  'Config': 'Cấu hình',

  // ── TTS Replacements ────────────────────────────────────────────────
  'Replace text patterns before TTS reads them aloud.':
      'Thay thế mẫu văn bản trước khi TTS đọc to.',
  'Add Replacement': 'Thêm thay thế',
  'No replacement rules yet.\nTap "Add Replacement" to create one.':
      'Chưa có quy tắc thay thế nào.\nChạm "Thêm thay thế" để tạo.',
  'Delete Replacement Rule?': 'Xóa quy tắc thay thế?',
  'Use Regex': 'Dùng Regex',
  'Find:': 'Tìm:',
  'Replace with:': 'Thay thế bằng:',
  'Regex uses Dart RegExp syntax.': 'Regex sử dụng cú pháp Dart RegExp.',
  'Edit Replacement': 'Sửa thay thế',
  'Are you sure you want to delete this rule?':
      'Bạn có chắc muốn xóa quy tắc này?',

  // ── Reading Colors ──────────────────────────────────────────────────
  'Reading Colors': 'Màu đọc',
  'Pāli Text Color': 'Màu văn bản Pāli',
  'Translation Text Color': 'Màu văn bản dịch',
  'Dark mode (auto)': 'Chế độ tối (tự động)',
  'Dark Mode Preview': 'Xem trước chế độ tối',
  'Light Mode Preview': 'Xem trước chế độ sáng',
  'Pick a color': 'Chọn màu',

  // ── Typography ──────────────────────────────────────────────────────
  'Typography & Font Size': 'Kiểu chữ & Cỡ chữ',
  'No translation databases found.': 'Không tìm thấy cơ sở dữ liệu bản dịch.',
  'Download translations in Settings → Translations & Downloads.':
      'Tải bản dịch trong Cài đặt → Bản dịch & Tải về.',
  'Could not load translations:': 'Không thể tải bản dịch:',

  // ── Dictionary Settings ─────────────────────────────────────────────
  'Enable, disable, and reorder dictionaries.\n'
          'Dictionaries appear in this order in the dictionary panel.':
      'Bật, tắt và sắp xếp từ điển.\n'
      'Từ điển xuất hiện theo thứ tự này trong bảng từ điển.',
  'Enabled Dictionaries': 'Từ điển đã bật',
  'Disabled Dictionaries': 'Từ điển đã tắt',
  'No dictionaries enabled. Tap a dictionary below to enable it.':
      'Chưa bật từ điển nào. Chạm vào từ điển bên dưới để bật.',
  'Error loading dictionaries:': 'Lỗi tải từ điển:',

  // ── Dictionary Sheet ────────────────────────────────────────────────
  'Dictionary': 'Từ điển',
  'Search Pāḷi…': 'Tìm Pāḷi…',
  'Search for a Pāḷi word to see\ndefinitions across multiple dictionaries':
      'Tìm từ Pāḷi để xem định nghĩa từ nhiều từ điển',
  'Show full details': 'Xem chi tiết đầy đủ',
  'Search results for': 'Kết quả tìm kiếm cho',
  'No direct matches found for': 'Không tìm thấy kết quả trực tiếp cho',

  // ── Library ─────────────────────────────────────────────────────────
  'Browse': 'Duyệt',
  'Reading': 'Đang đọc',
  'Bookmarks': 'Đánh dấu',
  'Open Tabs': 'Các tab đang mở',
  'books': 'sách',
  'No books open yet.\nBrowse and open a book to start reading.':
      'Chưa mở sách nào.\nDuyệt và mở sách để bắt đầu đọc.',
  'No books open yet.': 'Chưa mở sách nào.',
  'History': 'Lịch sử',
  'Reading History': 'Lịch sử đọc',
  'No bookmarks yet.\nSave your reading position from the reader.':
      'Chưa có đánh dấu nào.\nLưu vị trí đọc từ trình đọc.',
  'No bookmarks yet.': 'Chưa có đánh dấu nào.',
  'No reading history yet.': 'Chưa có lịch sử đọc.',
  'Listening': 'Nghe',
  'No listening history yet.': 'Chưa có lịch sử nghe.',
  'Remove Bookmark?': 'Xóa đánh dấu?',
  'Remove History Entry?': 'Xóa mục lịch sử?',
  'Just now': 'Vừa xong',
  'm ago': 'ph trước',
  'h ago': 'g trước',
  'd ago': 'n trước',
  'Error loading bookmarks:': 'Lỗi tải đánh dấu:',
  'Error loading history:': 'Lỗi tải lịch sử:',
  'No books in this Piṭaka yet.': 'Chưa có sách trong Piṭaka này.',
  'Could not load the Tipitaka library.': 'Không thể tải thư viện Tipitaka.',
  'Delete bookmark': 'Xóa đánh dấu',
  'Delete history entry for': 'Xóa mục lịch sử cho',
  'Removed: ': 'Đã xóa: ',
  'Search Index': 'Chỉ mục tìm kiếm',

  // ── Search ──────────────────────────────────────────────────────────
  'Search Pāli texts…': 'Tìm văn bản Pāli…',
  'Fuzzy': 'Mờ',
  'Exact': 'Chính xác',
  'Word distance': 'Khoảng cách từ',
  'Any distance': 'Mọi khoảng cách',
  'Within': 'Trong vòng',
  'Dist': 'KC',
  'Search the Pāli Tipiṭaka': 'Tìm Tipiṭaka Pāli',
  'Search across both Pāli text and translations.\n'
          'Enable fuzzy mode to match diacritic variations (ā=a, ñ=n, ṭ=t …).':
      'Tìm kiếm trong cả văn bản Pāli và bản dịch.\n'
      'Bật chế độ mờ để khớp các biến thể dấu phụ (ā=a, ñ=n, ṭ=t …).',
  'Building Search Index': 'Đang xây dựng chỉ mục tìm kiếm',
  'complete': 'hoàn thành',
  'Starting…': 'Đang bắt đầu…',
  'No results for': 'Không có kết quả cho',
  'Try enabling fuzzy search or using different terms.':
      'Hãy thử bật tìm kiếm mờ hoặc dùng từ khác.',
  'Show more': 'Hiển thị thêm',
  'remaining': 'còn lại',
  'Search failed:': 'Tìm kiếm thất bại:',
  'Type a word or phrase to search\nacross all Pāli texts':
      'Nhập từ hoặc cụm từ để tìm\ntrong tất cả văn bản Pāli',
  'Open in Reader': 'Mở trong trình đọc',
  'No heading found for this result': 'Không tìm thấy tiêu đề cho kết quả này',
  'Failed to load preview:': 'Không thể tải xem trước:',

  // ── Reader ──────────────────────────────────────────────────────────
  'Find in book…': 'Tìm trong sách…',
  'Close search': 'Đóng tìm kiếm',
  'Previous match': 'Kết quả trước',
  'Next match': 'Kết quả sau',
  'Search entire Tipiṭaka': 'Tìm toàn bộ Tipiṭaka',
  'No content found.': 'Không tìm thấy nội dung.',
  'Error loading text:': 'Lỗi tải văn bản:',
  'Copy with Style': 'Sao chép có kiểu',
  'Select All': 'Chọn tất cả',
  'Copy with Quote': 'Sao chép có trích dẫn',
  'Follow': 'Theo dõi',
  'TTS Controls': 'Điều khiển TTS',
  'Follow TTS Position': 'Theo dõi vị trí TTS',
  'Add Bookmark': 'Thêm đánh dấu',
  'Bookmark name': 'Tên đánh dấu',
  'Bookmark saved:': 'Đã lưu đánh dấu:',
  'Failed to save bookmark:': 'Không thể lưu đánh dấu:',
  'Connected Books': 'Sách liên kết',
  'Jump to Page': 'Đến trang',
  'Page Numbering System': 'Hệ thống đánh số trang',
  'Page Number': 'Số trang',
  'e.g. 10 or 1.10': 'vd. 10 hoặc 1.10',
  'Tip: If pages are numbered like "1.3", you can type just "3" to jump to page 1.3.':
      'Mẹo: Nếu trang được đánh số như "1.3", bạn có thể gõ "3" để đến trang 1.3.',
  'not found in this book.': 'không tìm thấy trong sách này.',
  'No connected books found for this section.':
      'Không tìm thấy sách liên kết cho phần này.',
  'Error loading connected books.': 'Lỗi tải sách liên kết.',
  'Section': 'Phần',
  'Linked from': 'Liên kết từ',
  'No content available.': 'Không có nội dung.',
  'Could not load linked content.': 'Không thể tải nội dung liên kết.',
  'Linked paragraph not found.': 'Không tìm thấy đoạn liên kết.',
  'Open Library': 'Mở thư viện',
  'Close panel': 'Đóng bảng điều khiển',

  // ── Contents ────────────────────────────────────────────────────────
  'Contents': 'Mục lục',
  'Search contents…': 'Tìm mục lục…',
  'No matching sections': 'Không có mục nào phù hợp',
  'No contents available': 'Không có mục lục',

  // ── AI Assistant ────────────────────────────────────────────────────
  'Paññā': 'Paññā',
  'AI Research Assistant': 'Trợ lý nghiên cứu AI',
  '💬 Answer': '💬 Trả lời',
  'Q&A': 'Hỏi & Đáp',
  '📖 Literal Review': '📖 Nghiên cứu văn bản',
  'Deep research': 'Nghiên cứu sâu',
  'Ask a Question': 'Đặt câu hỏi',
  'Literal Review': 'Nghiên cứu văn bản',
  'Ask any question about the Tipitaka. The Assistant will search the Pāli Canon and provide a grounded answer with sources.':
      'Hỏi bất kỳ câu hỏi nào về Tipitaka. Trợ lý sẽ tìm trong Kinh điển Pāli và cung cấp câu trả lời có nguồn.',
  'Enter a research topic to search the Tipitaka and receive a structured literal review with Pāli quotes and citations.':
      'Nhập chủ đề nghiên cứu để tìm trong Tipitaka và nhận bài nghiên cứu có cấu trúc với trích dẫn Pāli.',
  'API key required': 'Cần khóa API',
  'Configure API Key': 'Cấu hình khóa API',
  'Start a conversation': 'Bắt đầu trò chuyện',
  'Enter a research topic…': 'Nhập chủ đề nghiên cứu…',
  'Ask a question about the Tipitaka…': 'Hỏi về Tipitaka…',
  'AI Settings': 'Cài đặt AI',
  'Sources': 'Nguồn',
  'cited': 'đã trích dẫn',
  'Failed to load text': 'Không thể tải văn bản',
  'Line-by-line': 'Từng dòng',
  'Start asking': 'Bắt đầu hỏi',
  'Build': 'Xây dựng',
  'Delete conversation?': 'Xóa cuộc trò chuyện?',
  'Copied!': 'Đã sao chép!',
  'Copy message': 'Sao chép tin nhắn',
  'Thinking...': 'Đang suy nghĩ...',
  'Researching...': 'Đang nghiên cứu...',
  'Generating answer...': 'Đang tạo câu trả lời...',
  'Passage not found in the database':
      'Không tìm thấy đoạn văn trong cơ sở dữ liệu',

  // ── AI Settings Sheet ───────────────────────────────────────────────
  'AI Assistant Settings': 'Cài đặt Trợ lý AI',
  'API key is configured': 'Khóa API đã được cấu hình',
  'API key required — enter your Gemini key below':
      'Cần khóa API — nhập khóa Gemini bên dưới',
  'Gemini API Key': 'Khóa API Gemini',
  'AIza...': 'AIza...',
  'Get your free Gemini API key at makersuite.google.com':
      'Lấy khóa API Gemini miễn phí tại makersuite.google.com',
  'Render Model (for generating answers)':
      'Mô hình kết xuất (để tạo câu trả lời)',
  'Used for the main answer generation. Needs strong reasoning.':
      'Được dùng để tạo câu trả lời chính. Cần khả năng suy luận mạnh.',
  'Lite Model (for filtering & search)': 'Mô hình nhẹ (để lọc & tìm kiếm)',
  'Fast model for re-ranking results and query expansion.':
      'Mô hình nhanh để sắp xếp lại kết quả và mở rộng truy vấn.',
  'Save Settings': 'Lưu cài đặt',
  'AI settings saved': 'Đã lưu cài đặt AI',
  'AI Q&A settings saved': 'Đã lưu cài đặt AI Q&A',
  'Failed to save: ': 'Không thể lưu: ',
  'Could not open the link': 'Không thể mở liên kết',
  'Could not open: ': 'Không thể mở: ',
  'AI Provider': 'Nhà cung cấp AI',
  'API Key': 'Khóa API',
  'Base URL': 'URL cơ sở',
  'Check key & load models': 'Kiểm tra khóa & tải mô hình',
  'Checking key & loading models...': 'Đang kiểm tra khóa & tải mô hình...',
  'Tool Model (for search & function calling)':
      'Mô hình công cụ (để tìm kiếm & gọi hàm)',
  'Answer Model (for final answer generation)':
      'Mô hình trả lời (để tạo câu trả lời cuối)',
  'Max chars per tool result': 'Số ký tự tối đa mỗi kết quả công cụ',
  '0 = no truncation': '0 = không cắt bớt',
  'Answer max output tokens': 'Token đầu ra tối đa của câu trả lời',
  'Max queries per chat': 'Số truy vấn tối đa mỗi cuộc trò chuyện',
  'Custom System Prompt (optional)': 'Lời nhắc hệ thống tùy chỉnh (tùy chọn)',
  'Suggestion Index': 'Chỉ mục gợi ý',
  'Rebuild Suggestion Index': 'Xây dựng lại chỉ mục gợi ý',
  'Get a free Gemini API key': 'Lấy khóa API Gemini miễn phí',
  'Gemini is free for everyone — just 4 easy steps:':
      'Gemini miễn phí cho mọi người — chỉ 4 bước đơn giản:',
  'Tap "Get free Gemini API key" below.':
      'Chạm "Lấy khóa API Gemini miễn phí" bên dưới.',
  'Sign in with your Google account (free, no credit card).':
      'Đăng nhập bằng tài khoản Google của bạn (miễn phí, không cần thẻ tín dụng).',
  'Sign in failed. Please try again.': 'Đăng nhập thất bại. Vui lòng thử lại.',
  'Tap "Create API key" and copy it (it starts with AIza).':
      'Chạm "Tạo khóa API" và sao chép nó (bắt đầu bằng AIza).',
  'Paste it in the API Key field above — it is checked automatically.':
      'Dán vào trường Khóa API ở trên — khóa sẽ được kiểm tra tự động.',
  'No credit card needed. The free tier includes generous daily limits for Gemini Flash models.':
      'Không cần thẻ tín dụng. Gói miễn phí bao gồm giới hạn hàng ngày hào phóng cho mô hình Gemini Flash.',
  'Get a free OpenRouter API key': 'Lấy khóa API OpenRouter miễn phí',
  'OpenRouter is free to join — just 4 easy steps:':
      'OpenRouter miễn phí để tham gia — chỉ 4 bước đơn giản:',
  'Tap "Get free OpenRouter API key" below.':
      'Chạm "Lấy khóa API OpenRouter miễn phí" bên dưới.',
  'Sign in with Google or GitHub (free, no credit card).':
      'Đăng nhập bằng Google hoặc GitHub (miễn phí, không cần thẻ tín dụng).',
  'Tap "Create API key" and copy it (it starts with sk-or-).':
      'Chạm "Tạo khóa API" và sao chép nó (bắt đầu bằng sk-or-).',
  'No credit card needed. Free models (marked :free) are selected automatically.':
      'Không cần thẻ tín dụng. Các mô hình miễn phí (có nhãn :free) sẽ được tự động chọn.',
  'API key required — get your free OpenRouter key below':
      'Cần khóa API — lấy khóa OpenRouter miễn phí bên dưới',
  'API key rejected — see the error below':
      'Khóa API bị từ chối — xem lỗi bên dưới',
  'Key entered — press Enter or "Check key" to verify':
      'Đã nhập khóa — nhấn Enter hoặc "Kiểm tra khóa" để xác minh',
  'Checking API key...': 'Đang kiểm tra khóa API...',
  'API key valid': 'Khóa API hợp lệ',
  'API key required — enter your key below':
      'Cần khóa API — nhập khóa của bạn bên dưới',
  'API key required — get your free Gemini key below':
      'Cần khóa API — lấy khóa Gemini miễn phí bên dưới',
  'models available': 'mô hình khả dụng',
  'Examples: https://openrouter.ai/api/v1, https://api.deepseek.com/v1':
      'Ví dụ: https://openrouter.ai/api/v1, https://api.deepseek.com/v1',
  'Fast/cheap model for tool orchestration (e.g. gemini-flash-lite-latest)':
      'Mô hình nhanh/rẻ để điều phối công cụ (vd: gemini-flash-lite-latest)',
  'Capable model for final answers (e.g. gemini-2.0-flash, gemini-2.5-flash)':
      'Mô hình mạnh cho câu trả lời cuối (vd: gemini-2.0-flash, '
      'gemini-2.5-flash)',
  'Max characters per tool result sent to the model. Set to 0 for no truncation (full content). Large values may increase API usage.':
      'Số ký tự tối đa của mỗi kết quả công cụ gửi cho mô hình. Đặt 0 để '
      'không cắt bớt (nội dung đầy đủ). Giá trị lớn có thể tăng mức sử '
      'dụng API.',
  'Max output tokens for the answer model. Higher values allow longer answers. (Default: 64000)':
      'Số token tối đa cho mô hình trả lời. Giá trị cao hơn cho phép câu '
      'trả lời dài hơn. (Mặc định: 64000)',
  'Max user queries (messages) allowed per chat thread before starting a new one. (Default: 8, min: 1)':
      'Số lượt hỏi (tin nhắn) tối đa cho mỗi cuộc trò chuyện trước khi phải '
      'bắt đầu cuộc mới. (Mặc định: 8, tối thiểu: 1)',
  'Leave empty to use the default system prompt.\n\nCustomize how the AI behaves, what tools to use,\nand how to format answers.':
      'Để trống để dùng lời nhắc hệ thống mặc định.\n\n'
      'Tùy chỉnh cách AI hành xử, dùng công cụ nào,\n'
      'và cách định dạng câu trả lời.',
  'Reset the @ mention suggestion index to pick up any new or updated books/headings.':
      'Đặt lại chỉ mục gợi ý @ để cập nhật các sách/tiêu đề mới hoặc đã '
      'thay đổi.',
  'Attached headings': 'Tiêu đề đã đính kèm',
  'Clear all': 'Xóa tất cả',

  // ── Gavesana Screen ─────────────────────────────────────────────────
  'Ask about the Tipitaka…': 'Hỏi về Tipitaka…',

  'Search semantically across the Tipitaka':
      'Tìm kiếm ngữ nghĩa trong Tipitaka',
  "Gavesana uses AI to find passages related to your\nquery, even if they don't share exact words.":
      'Gavesana sử dụng AI để tìm các đoạn liên quan đến\ntruy vấn của bạn, ngay cả khi không có từ chính xác.',

  'Semantic search': 'Tìm kiếm ngữ nghĩa',
  'Investigation & exploration': 'Điều tra & khám phá',
  'Tipiṭaka': 'Tipitaka',
  'Feedback': 'Phản hồi',
  'Pāli Tipiṭaka Reader': 'Trình đọc Pāli Tipiṭaka',
  'Vīmaṃsā': 'Vīmaṃsā',

  // ── Gavesana FTS Build Dialog ───────────────────────────────────────

  // ── Indexing ────────────────────────────────────────────────────────
  'Available Translations': 'Bản dịch khả dụng',
  'No translations available.\nPlease download a translation first.':
      'Không có bản dịch nào.\nVui lòng tải bản dịch trước.',
  'Build Index': 'Xây dựng chỉ mục',
  'Select a Translation': 'Chọn bản dịch',
  'Build Failed': 'Xây dựng thất bại',
  'Index Built!': 'Đã xây chỉ mục!',
  'Index Built': 'Đã xây chỉ mục',
  'Preparing…': 'Đang chuẩn bị…',
  'Installing…': 'Đang cài đặt…',
  'Ready to index': 'Sẵn sàng lập chỉ mục',
  'Download cancelled': 'Đã hủy tải',
  'Download failed': 'Tải thất bại',
  'Checking search index…': 'Đang kiểm tra chỉ mục tìm kiếm…',
  'Welcome to ePitaka': 'Chào mừng đến với ePitaka',
  'To enable full-text search, we need to build a search index for the Pāli texts and translations.':
      'Để bật tìm kiếm toàn văn, chúng tôi cần xây dựng chỉ mục tìm kiếm cho văn bản Pāli và bản dịch.',
  'The indexing only needs to happen once.\nYou can rebuild later from Settings.':
      'Việc lập chỉ mục chỉ cần thực hiện một lần.\nBạn có thể xây dựng lại sau từ Cài đặt.',
  'No translations available for download.': 'Không có bản dịch nào để tải.',
  'Download a translation to get started:': 'Tải bản dịch để bắt đầu:',
  'Choose a translation to index:': 'Chọn bản dịch để lập chỉ mục:',
  'Build Index (Pāli)': 'Xây chỉ mục (Pāli)',
  'Something went wrong': 'Đã xảy ra sự cố',
  'Unknown error': 'Lỗi không xác định',
  'Download the required databases to get started.':
      'Tải các cơ sở dữ liệu bắt buộc để bắt đầu.',
  'You can add more translations later.': 'Bạn có thể thêm bản dịch khác sau.',
  'Required Databases': 'Cơ sở dữ liệu bắt buộc',
  'These are needed for the app to function.':
      'Chúng cần thiết để ứng dụng hoạt động.',
  'Required Translations': 'Bản dịch bắt buộc',
  'An English translation is needed for AI search features.':
      'Cần bản dịch tiếng Anh cho các tính năng tìm kiếm AI.',
  'Optional Translations': 'Bản dịch tùy chọn',
  'Text Colors': 'Màu văn bản',
  'Pick Pāli Text Color': 'Chọn màu văn bản Pāli',
  'Pick Translation Text Color': 'Chọn màu văn bản dịch',
  'Download required items first': 'Tải các mục bắt buộc trước',
  'Loading available translations…': 'Đang tải các bản dịch khả dụng…',
  'Building Heading Index…': 'Đang xây dựng chỉ mục tiêu đề…',
  'This will delete and rebuild the full-text search index from scratch. '
          'It may take a few seconds on slower devices. '
          'You can continue using the app while indexing runs in the background.':
      'Thao tác này sẽ xóa và xây dựng lại chỉ mục tìm kiếm toàn văn từ đầu. '
      'Có thể mất vài giây trên thiết bị chậm. '
      'Bạn có thể tiếp tục sử dụng ứng dụng trong khi lập chỉ mục chạy nền.',
  'This will clear the current search index and rebuild it from '
          'scratch. Previously indexed data will be lost until the rebuild '
          'completes.':
      'Thao tác này sẽ xóa chỉ mục tìm kiếm hiện tại và xây dựng lại từ '
      'đầu. Dữ liệu đã lập chỉ mục trước đó sẽ bị mất cho đến khi '
      'việc xây dựng lại hoàn tất.',

  // ── Index Build Dialog ──────────────────────────────────────────────
  'Build Search Index': 'Xây dựng chỉ mục tìm kiếm',
  'Choose a translation to include in the search index.':
      'Chọn bản dịch để đưa vào chỉ mục tìm kiếm.',
  'Rebuild Search Index?': 'Xây dựng lại chỉ mục tìm kiếm?',
  'Resetting & Rebuilding': 'Đặt lại & xây dựng lại',
  'Rebuilding Index': 'Đang xây dựng lại chỉ mục',
  'Reset & Rebuild': 'Đặt lại & xây dựng lại',
  'Reset & Rebuild?': 'Đặt lại & xây dựng lại?',
  'Clear bookmarks, history & rebuild search index':
      'Xóa đánh dấu, lịch sử & xây dựng lại chỉ mục tìm kiếm',
  'This will permanently delete all bookmarks and reading history, then rebuild the search index from scratch.':
      'Thao tác này sẽ xóa vĩnh viễn tất cả đánh dấu và lịch sử đọc, sau đó xây dựng lại chỉ mục tìm kiếm từ đầu.',
  'Database location:': 'Vị trí cơ sở dữ liệu:',
  'Tip: Export your bookmarks and reading history as a JSON file before resetting. Online backup will be supported in a future update.':
      'Mẹo: Xuất đánh dấu và lịch sử đọc dưới dạng tệp JSON trước khi đặt lại. Sao lưu trực tuyến sẽ được hỗ trợ trong bản cập nhật tương lai.',
  'Export Backups': 'Xuất sao lưu',
  'Reset Now': 'Đặt lại ngay',
  'Backup saved to: ': 'Sao lưu đã lưu vào: ',
  'Failed to export data: ': 'Không thể xuất dữ liệu: ',

  // ── Feedback ────────────────────────────────────────────────────────
  'Send Feedback': 'Gửi phản hồi',

  // ── Page systems ────────────────────────────────────────────────────
  'Thai': 'Thái Lan',
  'Myanmar': 'Myanmar',

  // ── Mention overlay ─────────────────────────────────────────────────
  'Attach: ': 'Đính kèm: ',
  'Type a sutta or heading name': 'Nhập tên sutta hoặc tiêu đề',
  'Start typing a sutta or heading name': 'Bắt đầu nhập tên sutta hoặc tiêu đề',
  'Tip: Try @cankisutta, @dn1, or a heading title':
      'Mẹo: Thử @cankisutta, @dn1, hoặc tên tiêu đề',
  'Select': 'Chọn',
  'Navigate': 'Điều hướng',
  'Esc': 'Esc',
  'Rebuild suggestion index': 'Xây dựng lại chỉ mục gợi ý',

  // ── Search panel / search screen ───────────────────────────────────
  'Search Pāli…': 'Tìm Pāli…',
  'Toggle filters': 'Bật/tắt bộ lọc',
  'Layer': 'Tầng',
  'Nikāya': 'Nikāya',
  'No matches for': 'Không có kết quả cho',
  'No matches found for': 'Không tìm thấy kết quả cho',
  'Did you mean…': 'Ý bạn là…',
  'No results': 'Không có kết quả',
  'Font size': 'Cỡ chữ',
  'words': 'từ',
  'Show': 'Hiển thị',
  'more': 'thêm',
  'result': 'kết quả',

  // ── Dictionary panel / sheet ────────────────────────────────────────
  'DPD Dictionary': 'Từ điển DPD',
  'Compound breakdown': 'Phân tích từ ghép',
  'Pin to side panel': 'Ghim vào bảng bên',
  'Unpin from side panel': 'Bỏ ghim khỏi bảng bên',

  // ── Reader toolbar / paragraphs ─────────────────────────────────────
  'Jump': 'Đến trang',
  'Hide': 'Ẩn',
  'Line/L': 'Dòng/L',
  'Side/S': 'Bên/S',
  'Stop': 'Dừng',
  'Less': 'Ít hơn',
  'Library': 'Thư viện',
  'Reset layout': 'Đặt lại bố cục',

  // ── Gavesana ────────────────────────────────────────────────────────
  'Gavesanā': 'Gavesana',
  'Gavesana AI Search': 'Tìm kiếm AI Gavesana',
  'AI-powered semantic search across the Tipiṭaka.\n\nOpen the full Gavesana panel for detailed results.':
      'Tìm kiếm ngữ nghĩa bằng AI trên toàn bộ Tipiṭaka.\n\nMở bảng Gavesana đầy đủ để xem kết quả chi tiết.',

  // ── AI Q&A (Vīmaṃsā) ────────────────────────────────────────────────
  'Navigation menu': 'Menu điều hướng',
  'Chat history': 'Lịch sử trò chuyện',
  'New chat': 'Trò chuyện mới',
  'Clear chat': 'Xóa trò chuyện',
  'Vīmaṃsā Settings': 'Cài đặt Vīmaṃsā',
  'Building heading index…': 'Đang xây dựng chỉ mục tiêu đề…',
  'Heading index needed for @ — build now?':
      'Cần chỉ mục tiêu đề cho @ — xây dựng ngay?',
  'Ask about the Tipitaka': 'Hỏi về Tipitaka',
  'Vīmaṃsā — investigation through questioning.\n'
          'The AI searches the Tipitaka using tools, gathers relevant passages,\n'
          'and provides detailed answers with clickable citations.\n'
          'Each chat thread is saved — you can continue later.':
      'Vīmaṃsā — khảo sát thông qua đặt câu hỏi.\n'
      'AI tìm kiếm Tipitaka bằng công cụ, thu thập các đoạn kinh liên quan,\n'
      'và đưa ra câu trả lời chi tiết kèm trích dẫn có thể nhấp.\n'
      'Mỗi cuộc trò chuyện đều được lưu lại — bạn có thể tiếp tục sau.',
  'View past conversations': 'Xem các cuộc trò chuyện trước',
  'Orthodox': 'Chính thống',
  'Answers use only the passages found in the Tipitaka.':
      'Câu trả lời chỉ sử dụng các đoạn kinh tìm thấy trong Tipitaka.',
  'The AI may also use its own knowledge alongside the found passages.':
      'AI cũng có thể dùng kiến thức riêng của nó cùng với các đoạn kinh tìm thấy.',
  'Type @ to attach a heading': 'Gõ @ để đính kèm tiêu đề',
  'Thread is full — start a new chat':
      'Cuộc trò chuyện đã đầy — hãy bắt đầu cuộc trò chuyện mới',
  'Ask about the Tipitaka, or type @ to attach a heading…':
      'Hỏi về Tipitaka, hoặc gõ @ để đính kèm tiêu đề…',
  'Chat History': 'Lịch sử trò chuyện',
  'New Chat': 'Trò chuyện mới',
  'No conversations yet': 'Chưa có cuộc trò chuyện nào',
  'Start a new chat to begin': 'Bắt đầu một cuộc trò chuyện mới',
  'and all its messages?': 'và tất cả tin nhắn của nó?',
  'query': 'lượt hỏi',
  'queries': 'lượt hỏi',
  'remaining in this thread': 'còn lại trong cuộc trò chuyện này',
  'Translation': 'Bản dịch',

  // ── Context Menu ────────────────────────────────────────────────────
  'Context Menu': 'Menu ngữ cảnh',
  'Customize the selection toolbar': 'Tùy chỉnh thanh công cụ chọn văn bản',
  'Customize the actions shown when you select text in the reader. Drag to reorder, toggle to hide, and add apps or AI prompts.':
      'Tùy chỉnh các thao tác hiển thị khi bạn chọn văn bản trong trình đọc. Kéo để sắp xếp lại, gạt để ẩn, và thêm ứng dụng hoặc lời nhắc AI.',
  'Add Prompt': 'Thêm lời nhắc',
  'Add App': 'Thêm ứng dụng',
  'Prompt Name': 'Tên lời nhắc',
  'Prompt': 'Lời nhắc',
  'Use {selectedText} as a placeholder for the selected text.':
      'Dùng {selectedText} làm chỗ chứa văn bản đã chọn.',
  'Edit Prompt': 'Sửa lời nhắc',
  'Installed Apps': 'Ứng dụng đã cài',
  'No context menu actions yet. Add apps or prompts below.':
      'Chưa có thao tác menu ngữ cảnh nào. Thêm ứng dụng hoặc lời nhắc bên dưới.',
  'External app': 'Ứng dụng ngoài',
  'Copy': 'Sao chép',
  'Copy the selected text': 'Sao chép văn bản đã chọn',
  'Excerpt': 'Trích đoạn',
  'Copy with citation': 'Sao chép kèm trích dẫn',
  'Copy Link': 'Sao chép liên kết',
  'Copy a link to this passage': 'Sao chép liên kết đến đoạn này',
  'Explain': 'Giải thích',
  'Explain the selected text with AI': 'Giải thích văn bản đã chọn bằng AI',
  'Summarize Ch.': 'Tóm tắt chương',
  'Summarize the current chapter with AI': 'Tóm tắt chương hiện tại bằng AI',
  'Share': 'Chia sẻ',
  'Share the selected text': 'Chia sẻ văn bản đã chọn',
  'Look up the selected word': 'Tra từ đã chọn',
  'Look Up': 'Tra cứu',
  'Look up in device dictionary (iOS/macOS)':
      'Tra cứu trong từ điển thiết bị (iOS/macOS)',
  'Speak': 'Đọc',
  'Speak the selected text (iOS/macOS)': 'Đọc văn bản đã chọn (iOS/macOS)',
  'Reset to default': 'Khôi phục mặc định',
  'Reset context menu actions and order to default?':
      'Khôi phục danh sách và thứ tự menu ngữ cảnh về mặc định?',

  // ── Feature Guide ──────────────────────────────────────────────────
  'Feature Guide': 'Hướng dẫn tính năng',
  'Learn what ePitaka can do': 'Tìm hiểu những gì ePitaka có thể làm',
  'Step-by-step instructions for the reader toolbar, text selection, settings and the AI assistant.':
      'Hướng dẫn từng bước cho thanh công cụ trình đọc, chọn văn bản, cài đặt và trợ lý AI.',
  'Take a quick tour of the main features — you can reopen this guide anytime from the menu.':
      'Xem nhanh các tính năng chính — bạn có thể mở lại hướng dẫn này bất cứ lúc nào từ menu.',
  'Explore features': 'Khám phá tính năng',
  'Got it': 'Đã hiểu',
  'While you wait…': 'Trong lúc chờ…',
  'While you wait, here is a quick tour of what you can do with ePitaka.':
      'Trong lúc chờ, đây là một vòng tham quan nhanh những gì bạn có thể làm với ePitaka.',

  // ── Feature Guide: Reader Toolbar ─────────────────────────────────
  'Reader Toolbar': 'Thanh công cụ đọc',
  'The floating toolbar at the bottom of the reader puts every action one tap away.':
      'Thanh công cụ nổi ở cuối màn hình đọc đưa mọi thao tác chỉ cách một chạm.',
  'Contents — jump between sections from the table of contents.':
      'Mục lục — nhảy giữa các phần từ bảng mục lục.',
  'Search — find a word or phrase inside the current book.':
      'Tìm kiếm — tìm từ hoặc cụm từ trong sách hiện tại.',
  'Dictionary — look up any Pāli word instantly.':
      'Từ điển — tra bất kỳ từ Pāli nào ngay lập tức.',
  'Jump — go to a page number or a connected book.':
      'Nhảy tới — đến một số trang hoặc sách liên kết.',
  'Display layout — choose how the Pāli and the translation appear: only Pāli, line by line, side by side, or only the translation.':
      'Bố cục hiển thị — chọn cách hiển thị Pāli và bản dịch: chỉ Pāli, '
      'từng dòng, song song, hoặc chỉ bản dịch.',
  'Listen — read the passage aloud with text-to-speech; tap again to stop.':
      'Nghe — đọc to đoạn văn bằng giọng nói; chạm lần nữa để dừng.',
  'Bookmark — save your place and return to it later from the Library.':
      'Đánh dấu — lưu vị trí đọc và quay lại sau từ Thư viện.',
  'Outline — see every section of the book listed out, with its study guide.':
      'Dàn ý — xem mọi phần của sách được liệt kê, kèm hướng dẫn học tập.',
  'Commentaries — show the matching commentary or sub-commentary beside the book, or in a new tab.':
      'Chú giải — xem chú giải hoặc phụ chú giải tương ứng cạnh sách, '
      'hoặc trong thẻ mới.',
  'Ask AI — chat about the section you are reading; one tap can summarize it, explain it, analyse the grammar or draw a mindmap.':
      'Hỏi AI — trò chuyện về phần đang đọc; một chạm có thể tóm tắt, '
      'giải thích, phân tích ngữ pháp hoặc vẽ sơ đồ tư duy.',
  'Tabs — open more than one book at the same time; each tab remembers where you were.':
      'Thẻ — mở nhiều sách cùng lúc; mỗi thẻ ghi nhớ vị trí của bạn.',

  // ── Feature Guide: Context Menu ───────────────────────────────────
  'Select any text in the reader and a toolbar of smart actions appears above it.':
      'Chọn bất kỳ văn bản nào trong trình đọc và một thanh công cụ thao tác thông minh sẽ hiện ra phía trên.',
  'Select text — tap and drag, or double-tap a word.':
      'Chọn văn bản — chạm và kéo, hoặc chạm hai lần vào một từ.',
  'Highlight — mark the passage in a colour you choose.':
      'Tô màu — đánh dấu đoạn văn bằng màu bạn chọn.',
  'Note — attach your own note to the passage.':
      'Ghi chú — đính kèm ghi chú của bạn vào đoạn văn.',
  'Speak — hear the selected text, or start reading aloud from there.':
      'Đọc to — nghe phần được chọn, hoặc bắt đầu đọc to từ đó.',
  'Copy — copy the selection as plain text.':
      'Sao chép — sao chép vùng chọn dạng văn bản thường.',
  'Excerpt — copy with a formatted citation.':
      'Trích đoạn — sao chép kèm trích dẫn có định dạng.',
  'Copy Link — copy a shareable link to this exact passage.':
      'Sao chép liên kết — sao chép liên kết chia sẻ đến đúng đoạn này.',
  'Dictionary — look up the selected word.': 'Từ điển — tra từ đã chọn.',
  'Explain — ask Vīmaṃsā AI to explain the selection.':
      'Giải thích — nhờ AI Vīmaṃsā giải thích vùng chọn.',
  'Summarize Ch. — summarize the current chapter with AI.':
      'Tóm tắt chương — tóm tắt chương hiện tại bằng AI.',
  'Share — share the selection via the system share sheet.':
      'Chia sẻ — chia sẻ vùng chọn qua bảng chia sẻ hệ thống.',
  'Customize — Settings → Context Menu lets you reorder, hide, or add apps and AI prompts.':
      'Tùy chỉnh — Cài đặt → Menu ngữ cảnh cho phép sắp xếp lại, ẩn, hoặc thêm ứng dụng và lời nhắc AI.',

  // ── Feature Guide: Settings ───────────────────────────────────────
  'Everything you need to personalize ePitaka.':
      'Mọi thứ bạn cần để cá nhân hóa ePitaka.',
  'Language & script — choose the UI language and the Pāli script (Roman, Devanagari, Sinhala, Myanmar, Thai…).':
      'Ngôn ngữ & chữ viết — chọn ngôn ngữ giao diện và chữ viết Pāli (Latin, Devanagari, Sinhala, Myanmar, Thái…).',
  'Appearance — themes, accent color and reading colors.':
      'Giao diện — chủ đề, màu nhấn và màu đọc.',
  'Translations & Downloads — download, update and reorder translation databases.':
      'Bản dịch & Tải về — tải, cập nhật và sắp xếp cơ sở dữ liệu bản dịch.',
  'Reading Options — layout, page numbering, quote format and auto-scroll.':
      'Tùy chọn đọc — bố cục, đánh số trang, định dạng trích dẫn và tự cuộn.',
  'Text-to-Speech — voice, speed, pitch and word replacements.':
      'Văn bản thành giọng nói — giọng đọc, tốc độ, cao độ và thay thế từ.',
  'Dictionaries — enable, disable and reorder dictionaries.':
      'Từ điển — bật, tắt và sắp xếp từ điển.',
  'Toolbar — choose which buttons appear in the reader toolbar and drag them into the order you like.':
      'Thanh công cụ — chọn nút nào xuất hiện trên thanh công cụ đọc và '
      'kéo thả theo thứ tự bạn thích.',
  'AI Q&A — enter your API key and pick models for Vīmaṃsā.':
      'AI Q&A — nhập khóa API và chọn mô hình cho Vīmaṃsā.',

  // ── Feature Guide: AI (Vīmaṃsā) ───────────────────────────────────
  'AI — Vīmaṃsā': 'AI — Vīmaṃsā',
  'Ask the AI about the Tipiṭaka. It searches the Canon and answers with citations.':
      'Hỏi AI về Tipiṭaka. AI tìm kiếm trong Kinh điển và trả lời kèm trích dẫn.',
  'Ask a question — open Vīmaṃsā from the menu and ask anything.':
      'Đặt câu hỏi — mở Vīmaṃsā từ menu và hỏi bất cứ điều gì.',
  'Explain — select text in the reader and tap Explain for a commentary-grounded explanation.':
      'Giải thích — chọn văn bản trong trình đọc và chạm Giải thích để có lời giải thích dựa trên chú giải.',
  'Summarize — tap Summarize Ch. to get an overview of the current chapter.':
      'Tóm tắt — chạm Tóm tắt chương để có tổng quan về chương hiện tại.',
  'Attach a passage — type @ to attach a sutta or heading to your question.':
      'Đính kèm đoạn — gõ @ để đính kèm một bài kinh hoặc tiêu đề vào câu hỏi.',
  'Chat history — your conversations are saved; continue them anytime.':
      'Lịch sử trò chuyện — cuộc trò chuyện được lưu lại; tiếp tục bất cứ lúc nào.',
  'Custom prompts — add your own AI prompts in Settings → Context Menu; use {selectedText} as a placeholder.':
      'Lời nhắc tùy chỉnh — thêm lời nhắc AI của riêng bạn trong Cài đặt → Menu ngữ cảnh; dùng {selectedText} làm chỗ chứa.',

  // ── Feature Guide: Find Anything ──────────────────────────────────
  'Find Anything': 'Tìm kiếm mọi thứ',
  'Search the whole Tipiṭaka, jump straight to a sutta, or bring text in from other apps.':
      'Tìm kiếm trong toàn bộ Tipiṭaka, nhảy thẳng tới một bài kinh, '
      'hoặc đưa văn bản từ ứng dụng khác vào.',
  'Search — look for any word or phrase in the whole Tipiṭaka; your recent searches are kept, and you can narrow the search to parts of the Canon.':
      'Tìm kiếm — tìm bất kỳ từ hoặc cụm từ nào trong toàn bộ Tipiṭaka; '
      'các tìm kiếm gần đây được lưu lại, và bạn có thể thu hẹp phạm vi '
      'tìm kiếm theo từng phần Kinh điển.',
  'Go to sutta — type a sutta code like mn10 and land right on it.':
      'Đi tới kinh — gõ mã kinh như mn10 và đến ngay tại đó.',
  'Share into ePitaka — select text in any app, share it, and ePitaka searches for it.':
      'Chia sẻ vào ePitaka — chọn văn bản trong ứng dụng bất kỳ, chia sẻ, '
      'và ePitaka sẽ tìm kiếm nó.',
  'Open links — a passage link copied from ePitaka opens here at the exact spot.':
      'Mở liên kết — một liên kết đoạn văn được sao chép từ ePitaka sẽ '
      'mở tại đúng vị trí đó.',

  // ── Feature Guide: Highlights & Notes ─────────────────────────────
  'Highlights & Notes': 'Đánh dấu & Ghi chú',
  'Mark up the texts and find your marks again anytime.':
      'Đánh dấu văn bản và tìm lại các dấu hiệu của bạn bất cứ lúc nào.',
  'All in one place — every highlight, note and bookmark listed together, searchable and grouped by book.':
      'Gom về một nơi — mọi phần tô màu, ghi chú và đánh dấu được liệt kê '
      'chung, có thể tìm kiếm và nhóm theo sách.',
  'Colours — change the colour of a highlight whenever you like.':
      'Màu sắc — đổi màu của phần tô màu bất cứ lúc nào bạn muốn.',
  'Sync — sign in with your Google account and your marks follow you to your other devices.':
      'Đồng bộ — đăng nhập bằng tài khoản Google và các dấu hiệu của bạn '
      'sẽ theo bạn sang thiết bị khác.',

  // ── Feature Guide: Gavesanā (AI search) ───────────────────────────
  'Gavesanā — AI Search': 'Gavesanā — Tìm kiếm AI',
  'Describe what you are looking for and the AI hunts down the passages.':
      'Mô tả điều bạn đang tìm và AI sẽ tìm ra các đoạn kinh.',
  'Describe it — type what you want to find in your own words; Gavesanā searches the Canon and shows the passages.':
      'Mô tả — gõ điều bạn muốn tìm bằng lời của bạn; Gavesanā tìm kiếm '
      'Kinh điển và hiển thị các đoạn kinh.',
  'Saved searches — runs you did before are kept; tap one to see its results again.':
      'Tìm kiếm đã lưu — các lần tìm trước được lưu lại; chạm vào một lần '
      'để xem lại kết quả.',

  // ── Feature Guide: More Tools ─────────────────────────────────────
  'More Tools': 'Công cụ khác',
  'A few extras you may find handy.': 'Vài tiện ích bạn có thể thấy hữu ích.',
  'Dictionary — a full dictionary screen with suggestions, your lookup history, and extra dictionaries you can add.':
      'Từ điển — màn hình từ điển đầy đủ với gợi ý, lịch sử tra cứu và '
      'từ điển bổ sung bạn có thể thêm.',
  'Script converter — turn Pāli text into any of 19 scripts; paste, convert, copy.':
      'Chuyển đổi chữ viết — chuyển văn bản Pāli sang bất kỳ chữ viết nào '
      'trong 19 loại; dán, chuyển, sao chép.',
  'Map — the places of the texts on a map; search for a place, person, deity or animal and zoom to it.':
      'Bản đồ — các địa danh trong kinh điển trên bản đồ; tìm địa danh, '
      'nhân vật, vị thần hoặc con vật và phóng tới.',
  'Names — every name in the texts — places, people, deities, animals — with how often each appears.':
      'Tên gọi — mọi tên trong kinh điển — địa danh, nhân vật, vị thần, '
      'con vật — với tần suất xuất hiện của mỗi tên.',
  'Translation Builder — translate whole books into your language on your device, using your AI key.':
      'Trình dựng bản dịch — dịch cả sách sang ngôn ngữ của bạn ngay trên '
      'thiết bị, bằng khóa AI của bạn.',

  // ── Feature Guide: On a Computer ──────────────────────────────────
  'On a Computer': 'Trên máy tính',
  'ePitaka works like a study desk on a big screen.':
      'ePitaka hoạt động như một bàn học trên màn hình lớn.',
  'Side panels — the icon rail on the left opens the library, contents, outline, your notes, search, dictionary and more; drag the divider to resize.':
      'Bảng bên — thanh biểu tượng bên trái mở thư viện, mục lục, dàn ý, '
      'ghi chú của bạn, tìm kiếm, từ điển và hơn nữa; kéo vách ngăn để '
      'đổi kích thước.',
  'Keyboard shortcuts — every action has one; see and change them in Settings → Keyboard Shortcuts.':
      'Phím tắt — mọi thao tác đều có phím tắt; xem và thay đổi trong '
      'Cài đặt → Phím tắt.',
  'Updates — ePitaka checks for new versions and offers to download them.':
      'Cập nhật — ePitaka kiểm tra phiên bản mới và đề nghị tải về.',

  // ── App shell ───────────────────────────────────────────────────────
  'Listen': 'Nghe',

  // ── AI error card ───────────────────────────────────────────────────
  'Search Google': 'Tìm trên Google',
  'Show full error': 'Hiện lỗi đầy đủ',
  'Hide full error': 'Ẩn lỗi đầy đủ',
  // ── mūla / aṭṭhakathā / ṭīkā columns ─────────────────────────────
  'Show beside': 'Hiện bên cạnh',
  'Scroll these columns together': 'Cuộn các cột này cùng nhau',
  'Scroll these columns separately': 'Cuộn các cột này riêng',
  'This book': 'Sách này',
  'No book at this level': 'Không có sách ở cấp này',
  'mūla, aṭṭhakathā, ṭīkā': 'mūla, aṭṭhakathā, ṭīkā',
  'Show the matching mūla, aṭṭhakathā or ṭīkā as a column, or in a new tab where columns do not fit':
      'Hiện mūla, aṭṭhakathā hoặc ṭīkā tương ứng thành một cột, hoặc trong thẻ mới khi màn hình hẹp',
  'Open mūla / aṭṭhakathā / ṭīkā': 'Mở mūla / aṭṭhakathā / ṭīkā',
  'Open in a tab': 'Mở trong thẻ mới',

  // ── Map of places ───────────────────────────────────────────────────
  'Map': 'Bản đồ',
  'Places of the texts': 'Những địa điểm trong kinh văn',
  'Places': 'Địa điểm',
  'Place': 'Địa điểm',
  'People': 'Những người',
  'Person': 'Người',
  'Deity': 'Vị thần',
  'Animals': 'Động vật',
  'Animal': 'Động vật',
  'Search names': 'Tìm tên',
  'No names found': 'Không tìm thấy tên',
  'People and clans': 'Người và thị tộc',
  'Search places': 'Tìm địa điểm',
  'No places found': 'Không tìm thấy địa điểm',
  'Loading the map…': 'Đang tải bản đồ…',
  'The map could not be loaded.': 'Không thể tải bản đồ.',
  'Sources of the map': 'Nguồn của bản đồ',
  'Zoom in': 'Phóng to',
  'Zoom out': 'Thu nhỏ',
  'Show the whole map': 'Hiện toàn bộ bản đồ',
  'This name is not on the map.': 'Không có tên này trên bản đồ.',
  'Overview': 'Tổng quan',
  'Details': 'Chi tiết',
  'Occurrences': 'Lần xuất hiện',
  'Family': 'Dòng dõi',
  'Coordinates': 'Tọa độ',
  'Accuracy': 'Độ chính xác',
  'Exact location': 'Vị trí chính xác',
  'Approximate location': 'Vị trí gần đúng',
  'Approximate position': 'Vị trí ước chừng',
  'In or near another place': 'Ở trong hoặc gần một địa điểm khác',
  'Texts that name it': 'Kinh văn nhắc đến tên này',
  'Mentions': 'Số lần nhắc',
  'Scanning the texts…': 'Đang tìm trong kinh văn…',
  'Reading the text index…': 'Đang đọc chỉ mục văn bản…',
  'The texts could not be searched.': 'Không thể tìm trong kinh văn.',
  'This name was not found in the Pāli text.':
      'Không tìm thấy tên này trong văn bản Pāli.',
  'This name has no word forms to search for.':
      'Tên này không có dạng từ nào để tìm.',
  'Open in dictionary': 'Mở trong từ điển',
  'Open the map': 'Mở bản đồ',
  'book': 'sách',
  'paragraph': 'đoạn',
  'paragraphs': 'đoạn',

  // ── TTS settings ────────────────────────────────────────────────
  'Could not check the GenAI voice on this phone.': 'Không thể kiểm tra giọng GenAI trên điện thoại này.',
  'Google GenAI voice': 'Giọng Google GenAI',
  'Natural on-device voice from Google ML Kit. Android only, and only on supported Pixel/Galaxy devices and languages — otherwise the device voice is used automatically.': 'Giọng tự nhiên trên thiết bị từ Google ML Kit. Chỉ có trên Android và chỉ trên các thiết bị Pixel/Galaxy và ngôn ngữ được hỗ trợ — nếu không, giọng của thiết bị sẽ tự động được dùng.',
  'The voice is not downloaded yet — tap to download it (about 100 MB).': 'Giọng chưa được tải xuống — nhấn để tải (khoảng 100 MB).',
  'Downloading the GenAI voice… the device voice is used until it is ready.': 'Đang tải giọng GenAI… giọng của thiết bị được dùng cho đến khi sẵn sàng.',
  'Word highlighting is not available with this engine.': 'Công cụ này không hỗ trợ tô sáng từ.',
  'Voice engine': 'Công cụ giọng nói',
  'Device voice': 'Giọng của thiết bị',
  "Your device's installed Text-to-Speech engine. Works offline in every language that has a voice installed.": 'Công cụ chuyển văn bản thành giọng nói đã cài trên thiết bị. Hoạt động ngoại tuyến ở mọi ngôn ngữ đã cài giọng.',
  'Google Translate voice': 'Giọng Google Dịch',
  'Online voice from Google Translate. Works for Sinhala, Myanmar and other languages without an installed voice, but needs internet.': 'Giọng trực tuyến từ Google Dịch. Dùng được cho tiếng Sinhala, Miến Điện và các ngôn ngữ chưa cài giọng, nhưng cần internet.',
  'Not supported on this device': 'Không được hỗ trợ trên thiết bị này',
  'The GenAI voice does not speak this language — the device voice will be used.': 'Giọng GenAI không đọc được ngôn ngữ này — giọng của thiết bị sẽ được dùng.',
  'This phone model does not support the GenAI voice — the device voice will be used.': 'Mẫu điện thoại này không hỗ trợ giọng GenAI — giọng của thiết bị sẽ được dùng.',
  'Install voice': 'Cài giọng',
  'Open your device Text-to-speech settings to install voices (Sinhala/Hindi for Pāli)': 'Mở cài đặt chuyển văn bản thành giọng nói của thiết bị để cài giọng (Sinhala/Hindi cho tiếng Pāli)',
  'Pāli speed': 'Tốc độ Pāli',
  'Pāli voice': 'Giọng Pāli',
  'Pāli TTS Script': 'Chữ viết Pāli cho TTS',
  'Translation + Pāli': 'Bản dịch + Pāli',
  'Reads the Pāli first, then its translation': 'Đọc phần Pāli trước, rồi đến bản dịch',
  'Reads the Pāli aloud, written in Devanagari (Hindi) for the best pronunciation': 'Đọc to phần Pāli, viết bằng chữ Devanagari (Hindi) để phát âm tốt nhất',
  'Reads the translation aloud': 'Đọc to bản dịch',
  'Trans. speed': 'Tốc độ bản dịch',
  'Translation voice': 'Giọng bản dịch',

  // ── AI (Vīmaṃsā) screen ─────────────────────────────────────────
  'fallback': 'dự phòng',
  'If the primary answer model fails (e.g. unknown version or quota), Vīmaṃsā retries with fallback 1 (same Flash, lower version) then fallback 2 (Flash-Lite). Saved automatically when you tap Save.': 'Nếu mô hình trả lời chính thất bại (ví dụ phiên bản không xác định hoặc hết hạn mức), Vīmaṃsā thử lại với dự phòng 1 (cùng Flash, phiên bản thấp hơn) rồi dự phòng 2 (Flash-Lite). Tự động lưu khi bạn nhấn Lưu.',
  'Enter an answer model to preview fallbacks.': 'Nhập một mô hình trả lời để xem trước các dự phòng.',
  'primary': 'chính',
  'Answer fallback chain (tried in order)': 'Chuỗi dự phòng của câu trả lời (thử theo thứ tự)',
  'Edit': 'Sửa',
  'No results found': 'Không tìm thấy kết quả',
  'Pin thread': 'Ghim cuộc trò chuyện',
  'Search history…': 'Lịch sử tìm kiếm…',
  'Search in thread…': 'Tìm trong cuộc trò chuyện…',
  'Strict': 'Nghiêm ngặt',
  'Unpin thread': 'Bỏ ghim cuộc trò chuyện',

  'Citations': 'Trích dẫn',
  'models found': 'mô hình được tìm thấy',

  'User': 'Người dùng',
  'Assistant': 'Trợ lý',

  // Community: suggestions and chat
  'Suggest correction': 'Đề xuất sửa',
  'Send a better translation to the reviewers':
      'Gửi bản dịch tốt hơn cho người duyệt',
  'Your translation': 'Bản dịch của bạn',
  'Wrong meaning': 'Sai nghĩa',
  'Better term': 'Từ hay hơn',
  'Typo or grammar': 'Lỗi chính tả, ngữ pháp',
  'Missing text': 'Thiếu chữ',
  'Note for the reviewer (optional)':
      'Ghi chú cho người duyệt (không bắt buộc)',
  'Sign in to send it. Your name is shown to the reviewers.':
      'Đăng nhập để gửi. Người duyệt sẽ thấy tên của bạn.',
  'Thank you! Your suggestion was sent.':
      'Cảm ơn bạn! Đề xuất đã được gửi.',
  'No connection. Your suggestion will be sent later.':
      'Không có mạng. Đề xuất sẽ được gửi sau.',
  'Please sign in again.': 'Vui lòng đăng nhập lại.',
  'The suggestion could not be sent.': 'Không gửi được đề xuất.',
  'This line has no translation.': 'Dòng này chưa có bản dịch.',
  'Send': 'Gửi',
  'Community chat': 'Trò chuyện cộng đồng',
  'Talk about translation and practice': 'Bàn về dịch thuật và tu tập',
  'Choose a group': 'Chọn một nhóm',
  'No messages yet': 'Chưa có tin nhắn',
  'Write a message': 'Viết tin nhắn',
  'Reply': 'Trả lời',
  'Edit message': 'Sửa tin nhắn',
  'edited': 'đã sửa',
  'Delete this message?': 'Xóa tin nhắn này?',
  'Report': 'Báo cáo',
  'What is wrong with this message?': 'Tin nhắn này có vấn đề gì?',
  'Thank you. A moderator will look at it.':
      'Cảm ơn. Người điều hành sẽ xem xét.',
  'Block this person': 'Chặn người này',
  'Blocked. You can undo this in the chat settings.':
      'Đã chặn. Bạn có thể bỏ chặn trong cài đặt trò chuyện.',
  'Blocked people': 'Người bị chặn',
  'Unblock': 'Bỏ chặn',
  'Chat settings': 'Cài đặt trò chuyện',
  'Name shown in the chat': 'Tên hiển thị khi trò chuyện',
  'Sign in to write. Please be kind: no spam and nothing offensive.':
      'Đăng nhập để viết. Xin hãy tử tế: không spam, không xúc phạm.',
  'Only moderators can write here.':
      'Chỉ người điều hành được viết ở đây.',
  'Hidden until a moderator has looked at it':
      'Đã ẩn cho đến khi người điều hành xem xét',
  'Message removed': 'Tin nhắn đã bị xóa',
  'The chat cannot be reached right now.':
      'Hiện không thể kết nối trò chuyện.',
  'Delete account': 'Xóa tài khoản',
  'Delete account?': 'Xóa tài khoản?',
  'Your account, your synced notes and your chat messages will be deleted for good. Notes on this device stay.':
      'Tài khoản, ghi chú đã đồng bộ và tin nhắn của bạn sẽ bị xóa vĩnh viễn. Ghi chú trên thiết bị này vẫn còn.',
  'Your account was deleted.': 'Tài khoản của bạn đã được xóa.',
  'The account could not be deleted. Please try again.':
      'Không xóa được tài khoản. Vui lòng thử lại.',
  'Other': 'Khác',
  'Try again': 'Thử lại',
};
