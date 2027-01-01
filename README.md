# Spill & Steer: Co-op Delivery ("Giao Hàng Bất Ổn / Đừng Làm Đổ Phở!")

Bản prototype test nhanh tính năng trong **Roblox Studio** cho game giao hàng co-op bất đối xứng 2 người trên một chiếc xe máy Cub cổ điển:
- **Tài xế (ngồi trước):** Lái xe, tăng tốc, phanh, bẻ lái, bấm còi — **không có minimap và không có điểm đánh dấu nhà khách**.
- **Phụ xe (ngồi sau):** Giữ thăng bằng **Tô Phở** chống lại lực quán tính, mở **Điện thoại / Bản đồ** để chỉ đường (nhưng càng mở lâu khay càng dễ nghiêng/đổ), và bấm **4 nút hô nhanh (Quick Callouts)** phát âm thanh + mũi tên nhấp nháy trên màn hình tài xế.
- **Chế độ Test Solo (`SoloModeActive`):** Tự động bật khi chơi 1 người trong Studio *Play Solo* — cho phép 1 người tự thử đồng thời cả hai vai trò và nhấn `Tab` để chuyển góc nhìn (`Solo Kết Hợp` → `Góc Tài Xế (Mù Map)` → `Góc Phụ Xe`).

![Concept Art](Pic/1.png)

## Cách mở & chơi thử trong Roblox Studio

1. Mở trực tiếp file [SpillSteerCoop.rbxlx](SpillSteerCoop.rbxlx) bằng **Roblox Studio**.
2. Nhấn **Play (F5)** để test solo ngay tại **Quán Phở Gia Truyền**:
   - Đi tới/ngồi lên xe máy `DeliveryBike` phía trước vạch xuất phát.
   - Nhấn **`F`** (hoặc bấm nút **`[F] NHẬN ĐƠN PHỞ!`** / `ProximityPrompt`) tại ô xanh **Quán Phở** để bắt đầu đơn.
   - Lái xe qua hẻm (2 góc cua 90°, đoạn chữ S, 4 gờ giảm tốc vàng-đen, ổ gà/vật cản) tới ô vàng **Khách Hàng**.
   - Nhấn **`F`** để giao Phở và xem bảng chấm **1–5 sao** (tính theo **Độ nguyên vẹn 50%**, **Thời gian 25%**, **Nhiệt độ 25%**).
   - Nhấn **`GIAO ĐƠN TIẾP THEO`** để reset xe + làm đầy lại tô Phở và chạy lượt mới.
3. Để test **2 người co-op thật**: trong Studio chọn tab **Test** → **Clients and Servers** → `2 Players` → **Start**.

## Giao diện Menu Chính (`MainMenu.client.luau`)

Khi vào game, màn hình Menu hiện trên nền **camera 3D xoay trực tiếp** quanh xe máy Cub và bảng hiệu **QUÁN PHỞ GIA TRUYỀN**:
- **Chọn vai trò bắt đầu:** `Phụ Xe (Góc 1 • Món+ĐT)`, `Tài Xế (Góc 1 • Mù Map)`, hoặc `Solo Cả 2 (Góc nhìn 3)`.
- **Nút `CHƠI NGAY!`:** Vào thẳng gameplay đúng vai trò và món đã chọn.
- **5 thẻ món giao hàng trực quan:** Hiển thị mô tả vật lý ngắn, số sao độ khó (`★`), và hệ số thưởng (`x1.0`–`x2.0`).
- **Hộp thoại `HƯỚNG DẪN`:** Tóm tắt đầy đủ phím điều khiển cho Tài xế, Phụ xe và chế độ chung.
- **Hộp thoại `CÀI ĐẶT`:**
  - Bật/tắt **Âm thanh hiệu ứng (SFX)** (`SfxMuted`) và **Rung camera va chạm** (`CamShakeEnabled`).
  - **Chất lượng đồ họa & ánh sáng (`GraphicsQuality`):** `Thấp` (tối ưu FPS) / `Trung bình` / `Cao` (mặc định — bóng mềm, phản xạ PBR, tia nắng & mây 3D) / `Rất cao` (siêu nét điện ảnh — bloom, độ sâu trường ảnh & mây dày).
  - **Bầu không khí / thời gian (`TimeOfDayPreset`):** `Chiều vàng` (Golden Hour) / `Ban ngày` / `Buổi tối` (đèn lồng ấm + đèn pha xe sáng mạnh + sao đêm).
- **Thanh `Thưởng • Đơn giao`:** Theo dõi tiền thưởng và số đơn đã hoàn thành trong phiên.
- **Mở lại Menu bất cứ lúc nào:** Nhấn **`P`** hoặc bấm nút **`[P] MENU`** góc trên bên trái.

## Bảng điều khiển

| Phím / Thao tác | Vai trò | Chức năng |
|---|---|---|
| `P` (hoặc nút `[P] MENU`) | Chung | Mở / đóng Menu chính (chọn vai trò, chọn món, hướng dẫn, cài đặt) |
| `W` / `A` / `S` / `D` | Tài xế | Tăng ga, bẻ lái, phanh / lùi xe |
| `Space` | Tài xế | **Phanh tay / Drift:** giữ thẳng để dừng hẳn, kết hợp `A`/`D` khi chạy nhanh để **Drift** (khói lốp + nghiêng xe sâu, không bị bật khỏi yên) |
| `Shift` (`Left`/`Right`) | Tài xế | **Tăng tốc (Boost):** tăng tốc độ tối đa (`x1.5`), lửa pô + FOV động, tiêu hao/tự hồi `BoostFuel` |
| `K` (hoặc nút trên HUD) | Tài xế | **Chân chống 3D:** gạt xuống khi đỗ (`< 8 studs/s`) hoặc gạt lên (tự gạt lên khi nhấn `W` chạy) |
| `B` (hoặc thanh chọn trong Menu / `E` tại Showroom) | Chung | **Đổi xe lái** giữa 5 mẫu (`Dream`, `Wave`, `Vision`, `Vario`, `SH`) kèm đồng hồ & động cơ riêng |
| `H` (hoặc nút `CÒI [H]`) | Tài xế | Bấm còi 3D (`AudioEmitter`) |
| `R` (hoặc nút `DỰNG XE [R]`) | Tài xế / Phụ xe | Dựng lại xe nếu bị lật (không reset Phở/giờ) |
| `F` (hoặc nút trên màn hình) | Chung | Nhận đơn tại Quán Phở / Giao đơn tại Khách Hàng |
| `Q` / `E` / Kéo thanh trượt / Giữ chuột phải rê ngang | Phụ xe | Nghiêng khay chống quán tính giữ thăng bằng Tô Phở |
| `M` (hoặc nút `[M] Điện thoại / Bản đồ`) | Phụ xe | Nâng/hạ **Smartphone 3D trên tay trái** (bản đồ GPS trực tiếp, **tay phải yếu đi và rung!**) |
| `N` (hoặc thanh chọn góc trên phải) | Chung | Đổi giữa **5 món ăn** với độ khó rơi & vật lý riêng biệt |
| `1`–`4` | Phụ xe | Hô nhanh: `"Rẽ trái!"`, `"Rẽ phải!"`, `"Đi chậm lại!"`, `"Sắp đổ rồi!"` |
| `Tab` (hoặc nút góc trên trái) | Solo Test | Chuyển góc nhìn: **`Phụ Xe Góc 1 (Món + ĐT)`** → **`Tài Xế Góc 1 (Mù Map)`** → **`Solo Kết Hợp (Góc 3)`** |

## Dàn 5 Xe Máy Chi Tiết Chạy Thật (`BikeCatalog.luau` + `DashboardFactory.luau`)

Cả 5 mẫu xe máy Việt Nam từ thư mục `Pic/` đều có template 3D chi tiết (`ReplicatedStorage.BikeTemplates`), **bẻ cổ lái qua lại theo tay (`Handlebar` + `FrontWheel` xoay quanh cổ lái)**, **2 bánh lăn thật (`FrontWheel`/`RearWheel` quay theo vận tốc, khóa khi bóp phanh `Space` thẳng)**, **động cơ riêng**, và **màn đồng hồ riêng theo đúng layout thật ngoài đời**:

| Xe | Động cơ | Tốc độ tối đa | Đặc trưng & Màn đồng hồ riêng |
|---|---|---|---|
| **Honda Dream II Nâu** | `100cc 4-thì` | `46` (~`67 km/h`) | Dễ cân phở. Đồng hồ **analog `0–140` cổ điển** nền vàng ấm, kim cam, ODO cơ `048215`, số `N-1-2-3-4`. |
| **Honda Wave Alpha Đỏ** | `110cc SOHC` | `54` (~`78 km/h`) | Cân bằng toàn diện. Đồng hồ **analog `0–160` thể thao đỏ**, vùng đỏ `100+`, số `N-1-2-3-4`. |
| **Honda Vision Trắng** | `110cc eSP` | `58` (~`84 km/h`) | Êm ái (`sloshScale=0.86`). Đồng hồ **hybrid** (kim `0–140` trên + **LCD dưới** `ISS [A]`, `KEY`). |
| **Honda Vario Đen Nhám** | `150cc eSP+` | `68` (~`99 km/h`) | Cực bốc, dễ Drift. Đồng hồ **full LCD âm bản đen-cyan**, `12.6V`, `ABS`, `TRIP 24.6`, thanh RPM. |
| **Honda SH Trắng** | `160i ABS` | `74` (~`107 km/h`) | Nhanh nhất, phanh ABS siêu đầm. Màn **TFT đôi cao cấp**, `HSTC • ABS • 28°C`, `RoadSync`, `12.8V`. |

- **Đổi xe mọi lúc:** nhấn phím **`B`**, chọn ở thanh **`CHỌN XE GIAO HÀNG`** trong Menu chính, hoặc lại gần bất kỳ xe nào trong `Workspace.BikeShowroom` bấm **`E` (`ProximityPrompt`)**.

## 5 Món Giao Hàng & Độ Khó Vật Lý (`DishCatalog.luau`)

| Món ăn | Độ khó | Thưởng | Đặc trưng vật lý |
|---|---|---|---|
| **Tô Phở Nóng** | ★☆☆☆☆ (Dễ) | `x1.0` | Nước lèo vàng sóng sánh 2D, đọng vũng trên đường (`spillThresh=0.75`). |
| **Khay Trà Sữa 8 Ly** | ★★☆☆☆ (Vừa) | `x1.25` | 8 ly rời trượt trên khay, giảm từng ly `8/8 → 0/8` (`damp=0.24`, nguội chậm). |
| **Chồng 6 Hộp Pizza** | ★★★☆☆ (Khó) | `x1.5` | Xếp cao che tầm nhìn, **lắc theo gió** khi chạy nhanh (`windSwayGain=0.85`). |
| **Tháp Bánh Kem 4 Tầng** | ★★★★☆ (Rất Khó) | `x1.75` | Cao dễ đổ, rất sợ gờ giảm tốc (`bumpScale=1.48`), sụp từng tầng `4/4 → 0/4`. |
| **Nồi Lẩu Đang Sôi VIP** | ★★★★★ (Ác Mộng) | `x2.0` | Dễ tràn nhất (`spillThresh=0.54`), nguội nhanh, **tràn gây bỏng giật tay!** |

## Cấu trúc dự án

```text
Spill-Steer-Co-op-Delivery/
├── SpillSteerCoop.rbxlx         # File Place Roblox Studio chạy trực tiếp
├── default.project.json         # Cấu hình Rojo đồng bộ mã nguồn
├── Pic/1.png                    # Ảnh concept nghệ thuật
├── src/
│   ├── ReplicatedStorage/
│   │   ├── Shared/
│   │   │   ├── BikeCatalog.luau       # Thông số động cơ, tốc độ, góc bẻ cổ & đồng hồ của 5 xe Honda
│   │   │   ├── DashboardFactory.luau  # 5 màn đồng hồ riêng hoạt họa trực tiếp (analog/hybrid/LCD/TFT)
│   │   │   ├── DishCatalog.luau       # Cấu hình 5 món ăn, độ khó rơi, hệ số thưởng
│   │   │   ├── GameConfig.luau        # Hằng số vật lý, callouts tiếng Việt, audio IDs miễn phí
│   │   │   ├── NetContract.luau       # RemoteEvents, Attributes, Enum dùng chung
│   │   │   ├── PhoPhysics.luau        # Toán học sóng sánh/đổ nước lèo, nguội nhiệt, phạt mở ĐT
│   │   │   └── RatingCalculator.luau  # Công thức chấm điểm 1–5 sao
│   │   └── Tests/
│   │       └── CoreTests.luau         # Unit tests cho Shared modules
│   ├── ServerScriptService/
│   │   ├── VehicleServer.server.luau       # Xe máy 2 chỗ, DrivePlaneVelocity + SteerAngularVelocity, Còi, Reset
│   │   ├── PhoBalanceServer.server.luau    # Mô phỏng Tô Phở server-authoritative & phát hiện gờ giảm tốc
│   │   ├── CalloutServer.server.luau       # Kiểm tra vai trò & phát sóng 4 Quick Callouts
│   │   └── DeliveryLoopServer.server.luau  # Vòng lặp Nhận đơn -> Giao -> 1–5 sao -> Reset
│   └── StarterPlayer/StarterPlayerScripts/
│       ├── AudioClient.luau                # Audio API hiện đại (AudioPlayer -> Wire -> AudioDeviceOutput)
│       ├── BowlVisuals.client.luau         # Hoạt ảnh nghiêng khay 3D, mực nước lèo, khói nóng, bắn nước
│       ├── DriverHUD.client.luau           # HUD Tài xế (NO minimap/marker) + mũi tên/banner callout nhấp nháy
│       ├── FirstPersonRig.client.luau      # Góc nhìn thứ nhất 2 tay (cầm món + ĐT GPS 3D / tay lái Cub)
│       ├── GraphicsController.client.luau  # Áp dụng 4 mức đồ họa & 3 bầu không khí ánh sáng trực tiếp
│       ├── InputSetup.client.luau          # Input Action System (InputContext/InputAction) + Q/E/Mouse/Tab
│       ├── MainMenu.client.luau            # Menu chính, camera xoay 3D, chọn vai/món, hướng dẫn & cài đặt
│       ├── PassengerHUD.client.luau        # HUD Phụ xe, cân bằng khay, Smartphone Minimap, Modal 1–5 sao
│       └── SoloModeClient.client.luau      # Thanh chuyển góc nhìn, chọn 5 món & nút [P] MENU
└── tests/e2e/                              # Bộ kịch bản test E2E (Tiers 1, 3, 4 & runner)
```

## Kết quả kiểm thử đã xác nhận

- **Unit Tests (`CoreTests`):** `8/8 PASS` (`CalloutsExact`, `NoDisturbStable`, `SpeedBumpSpills`, `CounterInertiaHelps`, `PhoneOpenDrains`, `TempCoolsAndClamps`, `RatingBands`, `RemotesCount`).
- **Live Play Solo Verification (Roblox Studio):**
  - `0` lỗi runtime trong Console Output.
  - Spawn ổn định (`PhoIntegrity = 100%`, `PhoTemperature = 100°C`, `TrayTilt = 0`, `upY = 1.00`).
  - Lái bằng phím **`W`** thực tế chạy thẳng 56 studs (`z = -4.0 → -60.0`), vượt **SpeedBump_1** (`maxY = 2.75`, phát hiện `SpeedBump`, mất nước lèo thực tế), xe vẫn thẳng đứng (`minUpY = 0.998`).
  - Mở **Điện thoại / Bản đồ (`M`)** hiện minimap lộ trình + `Quán Phở` + `Khách Hàng` + mũi tên xe xoay trực tiếp, và làm **nghiêng khay / đổ Phở rõ rệt** (`tilt = 0.93`, `integrity: 100% → 43.4%` sau ~1.8s không giữ khay).
  - Cả 4 **Quick Callouts** phát sóng đúng chữ tiếng Việt (`"Rẽ trái!"`, `"Rẽ phải!"`, `"Đi chậm lại!"`, `"Sắp đổ rồi!"`) + âm thanh + mũi tên nhấp nháy phía Tài xế.
  - Nhấn **`Tab`** chuyển sang **`Góc Tài Xế (Mù Map)`** ẩn hoàn toàn `PassengerHUD` & `PhoneMinimap`.
  - Hoàn tất giao hàng tại **Khách Hàng** mở bảng chấm **1–5 sao** và nút **`GIAO ĐƠN TIẾP THEO`** reset toàn bộ trạng thái về ban đầu.

## Ghi chú kỹ thuật
- Dự án sử dụng **Roblox Audio API mới** (`AudioPlayer`, `Wire`, `AudioEmitter`, `AudioDeviceOutput`) với các asset âm thanh miễn phí từ Creator Store.
- Sử dụng **Input Action System** (`InputContext`, `InputAction`, `InputBinding`) kèm cơ chế tương thích bàn phím để chạy ổn định ngay cả khi chưa bật flag `PlayerScriptsUseInputActionSystem`.
- Phản hồi vật lý xe sử dụng `LinearVelocity` mặt phẳng ngang (`VelocityConstraintMode = Plane`) + `AngularVelocity` trục Y + `AlignOrientation` giữ cân bằng xe, giúp **không bị lật/giật lùi** mà vẫn **nhún thật qua gờ giảm tốc** nhờ giữ tự do trục Y.
