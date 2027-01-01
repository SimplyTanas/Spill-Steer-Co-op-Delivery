# HANDOFF — Spill & Steer: Co-op Delivery ("Giao Hàng Bất Ổn / Đừng Làm Đổ Phở!")

> Cập nhật: `2027-01-02` | Nhánh Git: `main` (`https://github.com/SimplyTanas/Spill-Steer-Co-op-Delivery`)  
> Place Roblox Cloud đang mở: **`Tràn đổ - Lái xe - Hợp tác - Giao hàng`** (`placeId: 87139329323563`, `universeId: 10798624142`, **version `14` đã lưu**, không có thay đổi chưa lưu).  
> *(Lưu ý: file local `SpillSteerCoop.rbxlx` là bản cũ hơn trước khi Studio chuyển sang cloud TeamCreate — muốn xuất bản local thì trong Studio chọn `File → Save to File`.)*

---

## 1. Đã hoàn tất (Tất cả đã kiểm thử & push lên `origin/main`)

| Commit | Nội dung |
|---|---|
| `9a0a6f0` | Prototype chơi được đầu tiên (xe 2 chỗ, vật lý Phở, HUD bất đối xứng Tài xế mù map / Phụ xe có ĐT, 4 Quick Callouts, vòng lặp 1–5 sao). |
| `85384a7` | Nâng cấp vật lý 2D sóng sánh nước lèo, raycast nhún phuộc, trượt lốp / hydroplane qua vũng nước, nghiêng xe, vũng nước phở đọng đường, radar cân bằng `SÓNG 2D`. |
| `ca19368` | Hệ thống **5 món ăn** (`PHO`, `BOBA`, `PIZZA`, `CAKE`, `HOTPOT`) độ khó rơi riêng + **Góc nhìn thứ nhất 2 tay** (`PassengerFP`: tay phải cầm món, tay trái giơ ĐT GPS 3D; `DriverFP`: tay lái không map). |
| `892d597` | **Menu Chính (`MainMenu.client.luau`)**: camera 3D xoay trực tiếp quanh hẻm, chọn vai trò, 5 thẻ món ăn, `HƯỚNG DẪN`, `CÀI ĐẶT`, chip `Thưởng • Đơn giao`, phím `P` / nút `[P] MENU`. |
| `1d76391` | **Ánh sáng chân thật Chiều vàng (`LightingStyle = Realistic`, `PrioritizeLightingQuality = true`)**: Skybox sunset miễn phí (`6681543281`), `Atmosphere`, `Clouds`, `ColorGrading (Default)`, `ColorCorrection`, `Bloom`, `SunRays`, `DOF`, **5 đèn lồng ấm gắn mái & tay đỡ thép**, cộng **chỉnh 4 mức Đồ họa (`Thấp`/`Trung bình`/`Cao`/`Rất cao`) & 3 thời điểm (`Chiều vàng`/`Ban ngày`/`Buổi tối`)** trong `CÀI ĐẶT` (`GraphicsController.client.luau`). |
| `d9483c4` | **Tính năng lái mới:** màn hình LCD tốc độ `KM/H`, **`Space` phanh dừng / kết hợp `A`/`D` để Drift** (đã khóa nhảy khỏi yên khi ngồi `DriverSeat`), **`Shift` tăng tốc (`BoostFuel` + lửa pô + FOV động)**, **chân chống 3D (`K`, tự gạt lên khi nhấn `W`)**, dàn trưng bày 5 xe hàng ngang. *(Đã thêm debounce `0.2s` cho phím `K` trong `InputSetup.client.luau` nhưng chưa re-test bấm `K` lần 2 sau debounce.)* |
| `91bd10f` | **5 xe Honda chạy thật (`BikeCatalog.luau` + `DashboardFactory.luau`)**: động cơ & tốc độ riêng (`Dream 100cc ~67`, `Wave 110cc ~78`, `Vision 110cc ~84`, `Vario 150cc ~99`, `SH 160i ~107 km/h`), **5 mặt đồng hồ riêng `SurfaceGui` `420 px/stud`** (kim analog, N-1-2-3-4, hybrid LCD, full LCD âm bản, TFT đôi), cổ lái bẻ qua lại theo tay (`±28°`), 2 bánh lăn theo tốc độ, đổi xe bằng `B` / thanh chọn trong Menu / `ProximityPrompt [E]` tại Showroom. |
| `26b33a2` | Tạo skill **`honda-oem-blueprint-to-roblox`** ở cả 2 nơi: `.agents/skills/honda-oem-blueprint-to-roblox/SKILL.md` và **Roblox Studio Personal Skill** (tab `Skills → Personal`), ghi nguồn `https://oem-bike-parts.com/en/parts/honda`. |
| `bb468b3` | Tái tạo 5 model `generate_mesh` (`18.000 tris`) theo tỉ lệ kích thước mm thật (`1 m = 3.50 studs`) tại `Workspace.BikeShowroom` (`x = -48.5 .. -29.0, z = 15.0`) và `ReplicatedStorage.BikeTemplates`. **Tất cả đã compile OK & Play Solo Vario `W+A` (`steerDeg=+28.0°`, bánh lăn, `0` lỗi Console).** |

### Đổi tên ảnh trong `Pic/` (chưa commit git để giữ nguyên file ảnh gốc của bạn)
- `Pic/xe_dream_nau.png`, `Pic/xe_wave_do.png`, `Pic/xe_vision_trang.png`, `Pic/xe_vario_den.png`, `Pic/xe_sh_trang.png` (giữ nguyên `Pic/nen.png`).

---

## 2. Việc CẦN LÀM TIẾP THEO (Đang dừng ở bước duyệt `/plan`)

Yêu cầu mới nhất của người dùng:
> **Xóa hết model xe cũ (`generate_mesh` 4 mảnh bị nhòe/mờ kiểu AI) và làm lại từng xe dạng lắp ghép đa chi tiết (`~96–112` part riêng/xe), nhìn theo bản vẽ thật để ghép chuẩn đến khi giống xe ngoài đời.**

Bản kế hoạch chi tiết đã viết sẵn tại Artifact của phiên làm việc:
- `C:\Users\baota\.gemini\antigravity\brain\3f6f3124-40f5-4cbe-bc10-3716248b9b58\multipart_honda_bikes_plan.md`

### 3 quyết định cần người dùng chốt trước khi chạy
1. **Cách dựng:** Lắp ghép trực tiếp bằng **Luau đa part** (`~96–112` part riêng/xe: vành rỗng xuyên thấu, 16 căm thép / mâm 5 chấu kép, đĩa phanh + heo dầu, lò xo phuộc, cổ bô uốn + ốp nhiệt + lỗ pô rỗng, lá tản nhiệt động cơ, kính `Glass` đèn pha + LED `Neon` xi-nhan, gương + tay phanh, cổ lái nghiêng thật `24°–27°`, đồng hồ âm trong ốp đầu) — **hay** cài **Blender** để dựng ngoài rồi import FBX/glTF?
2. **Vị trí dàn 5 xe `Workspace.BikeShowroom`:** Giữ khu đất trống hiện tại (`x = -48.5 .. -29.0, z = 15.0`) hay nới rộng khoảng cách (vd `4.2 studs`/xe)?
3. **Part khối vuông cũ trên `DeliveryBike` (28 part):** Xóa hẳn các part trang trí không dùng (`BodyShell`, `LegShield`, `FrontApron`, `FrontBasket`, `RearRack`, ...) — giữ nguyên 21 part vật lý (`Chassis`, ghế, khay phở, `KickstandArm/Foot`, colliders) — hay giữ ẩn (`Transparency = 1`)?

### Các bước thực hiện sau khi người dùng duyệt kế hoạch
1. Tạo `src/ReplicatedStorage/Shared/BikeBuilder.luau` (helper bánh rỗng 16 căm / 5 chấu kép / 5 chấu chữ Y, lò xo phuộc, ống pô cong, bảng kính/đèn, gương, `rakeAxis` cổ lái `24°–27°`, weld sub-assembly).
2. Tạo 5 blueprint chi tiết:
   - `src/ReplicatedStorage/Shared/BikeBlueprints/DreamBlueprint.luau` (~108 part)
   - `src/ReplicatedStorage/Shared/BikeBlueprints/WaveBlueprint.luau` (~102 part)
   - `src/ReplicatedStorage/Shared/BikeBlueprints/VisionBlueprint.luau` (~96 part, `16"F > 14"R`)
   - `src/ReplicatedStorage/Shared/BikeBlueprints/VarioBlueprint.luau` (~106 part, góc cạnh LED kép)
   - `src/ReplicatedStorage/Shared/BikeBlueprints/SHBlueprint.luau` (~112 part, dài `7.32 studs`, dải LED ngang + baga nhôm sau)
3. Xóa sạch 5 model `generate_mesh` cũ trong `Workspace.BikeShowroom` & `ReplicatedStorage.BikeTemplates`; sinh lại 5 model mới từ `BikeBuilder` + 5 blueprint.
4. Cập nhật `BikeCatalog.luau`, `DashboardFactory.luau` (ốp đồng hồ lồng khít trong đầu xe), `VehicleServer.server.luau` (xoay cổ lái theo trục nghiêng thật `24°–27°`, sáng đèn hậu khi `Space`/`S`, nháy xi-nhan thật 3D trước/sau), `FirstPersonRig.client.luau`.
5. Kiểm tra cấu trúc (đếm `>= 90` part/xe, sai số kích thước mm, 0 hở bánh đất), chụp **4 góc (Trước, Ngang, Sau, 3/4) + Góc lái thứ nhất (`DriverFP`)** cho từng xe so với `Pic/xe_*.png`, sửa tới khi giống thực tế.
6. `save_place` trước Play Solo, test `W+A/D`, `Space` phanh/drift, `Shift` boost, **`K` chân chống sau debounce `0.2s`**, kiểm `0` lỗi Console, tạo `walkthrough.md`, cập nhật `README.md`, commit & push.

---

## 3. Ghi chú kỹ thuật quan trọng cho phiên mới (tránh lặp lỗi)
- **GitHub SSL trên Windows:** luôn chạy `git -c http.sslBackend=openssl push origin main`.
- **PowerShell 5.1:** dùng `; if ($LASTEXITCODE -eq 0) { ... }` thay vì `&&`.
- **Roblox Studio MCP:** gọi `list_roblox_studios` trước để lấy `studio_id` hiện hành; luôn chạy **tuần tự** các lệnh `execute_luau` ghi dữ liệu; **tránh `multi_edit`** (từng fail âm thầm) — dùng `execute_luau` gán `.Source = [==[...]==]` rồi kiểm `loadstring`.
- **TeamCreate cloud place:** phải gọi `save_place` **trước** khi bấm Play Solo để đảm bảo server/client chạy script bản mới nhất.
- **Edit `require()` cache:** luôn clone `ReplicatedStorage.Shared` ra folder tạm trước khi `require()` trong Edit `execute_luau`.
- **Website `https://oem-bike-parts.com/en/parts/honda`:** truy cập tự động bị trả **`403 Forbidden`** — **không vượt chặn**; nếu cần bản vẽ bóc tách cụ thể, nhờ người dùng mở trình duyệt lưu vào `Pic/`.
- **Kiểm thử còn tồn đọng:** `tests/e2e/` chưa chạy toàn bộ suite đa tầng; phím `K` (chân chống) chưa được test lại sau khi thêm debounce `0.2s`.
