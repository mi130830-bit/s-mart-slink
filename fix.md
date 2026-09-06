# บันทึกการแก้ไข (Fixes & Modifications Log)

## [2026-09-05] S-Link Driver QR Workflow Refinement, Dynamic PromptPay Split Payment, COD vs Credit Selection & Arrival Dispatch Sync / ปรับปรุงระบบ PromptPay QR คนขับรถ, รองรับจ่ายแยกเงินสด/โอน, ระบบเลือกรับเงินปลายทาง (COD) vs ลูกค้าลงบัญชี และเชื่อมโยงข้อมูลปล่อยรถกับ GPS

**ไทย:**
1. **แก้ปัญหาความสับสนระหว่าง "เก็บปลายทาง (COD)" กับ "ลูกค้าลงบัญชี (Credit)" อย่างสิ้นเชิง (`complete_job_form.dart`, `job.dart`):**
   - **เพิ่ม Smart Getters ใน `Job` Model:** แยกสถานะ `isPaid`, `isUnpaid`, `isWalkIn`, `isCredit`, `isCod` อย่างแม่นยำ
   - **ระบบ SegmentedButton เลือกวิธีชำระเงินหน้าปิดงาน:** หากบิลยังไม่ชำระเงิน (`isUnpaid`) หน้าปิดงานจะแสดงแถบเลือก 2 ตัวเลือกเด่นชัด:
     - `💵 เก็บเงินปลายทาง (COD)`: แสดงช่องกรอกเงินสด, เงินโอน, และปุ่มเปิด Dynamic PromptPay QR พร้อมบันทึกตัดหนี้เข้าระบบ POS ทันที
     - `📝 ลูกค้าลงบัญชี`: ซ่อนช่องกรอกเงินและปุ่ม QR พร้อมแสดงคำเตือนสีส้มให้คนขับขอ "ลายเซ็นลูกค้ารับของ" และไม่ตัดหนี้ในระบบ (หนี้ยังคงอยู่ในบัญชีลูกค้าตามเดิม)
   - **เลือกตัวเลือกเริ่มต้นอัจฉริยะ (Smart Default):** หากเป็นลูกค้าทั่วไป (`isWalkIn`) จะตั้งต้นเป็น COD ทันที แต่ถ้าเป็นลูกค้าที่มีชื่อ/ลูกค้าประจำ จะตั้งต้นเป็น "ลูกค้าลงบัญชี" เพื่อความสะดวกสูงสุด
   - **ส่ง `collectedCod` เข้าระบบ:** ส่งยอด COD ที่เก็บจริงผ่าน `PosApiService().completeJob` เพื่อให้ POS Desktop และระบบแจ้งเตือนบันทึกยอดเงินถูกต้องตรงตามจริง
2. **ปรับปรุงการแสดงผล Badge สถานะเงินในทุกการ์ด (`driver_view.dart`, `pickup_job_card.dart`, `job_detail_items.dart`, `job_status_card.dart`):**
   - **ยกเลิกข้อความสีแดงที่เคยแสดง "ยอดเก็บเงิน (COD)" มั่วในทุกบิล:** ใน `job_detail_items.dart` ปรับเป็น:
     - 🟢 สีเขียว: `ชำระเงินแล้ว (ไม่ต้องเก็บเงิน)`
     - 🔴 สีแดง: `ยอดเก็บเงินปลายทาง (COD): ฿...`
     - 🟡 สีส้ม: `ยอดบิลรอจัดการ: ฿... (เลือก COD หรือ ลงบัญชี ตอนปิดงาน)`
   - **การ์ดงานรับเอง (`pickup_job_card.dart` & `job_status_card.dart`):** แยกหัวข้อ `ลูกค้ารับเอง (ชำระเงินแล้ว)` กับ `ลูกค้ารับเอง (ลงบัญชี)` ชัดเจน และตัดข้อความสรุปรายละเอียดยาวเหยียดที่กินพื้นที่ทิ้ง
   - **การ์ดงานคนขับ (`driver_view.dart`):** แสดงแท็กสถานะ `[จ่ายแล้ว]`, `[COD ฿...]`, หรือ `[ยอด ฿...]` ให้คนขับเห็นภาพรวมก่อนออกรถทันที
3. **ย้ายการแสดง QR รับเงินเข้าสู่หน้าปิดงานจัดส่ง (`CompleteJobForm`):**
   - นำการ์ดเมนู "QR รับเงิน" ออกจากแดชบอร์ดหลัก (`main_dashboard.dart`) เพื่อลดความสับสนของคนขับ
   - เพิ่มปุ่ม "📱 แสดง QR พร้อมเพย์รับเงิน" ในหน้าปิดงาน (`complete_job_form.dart`) กรณีมีเก็บเงินปลายทาง (COD)
4. **แก้ไขระบบ PromptPay Dynamic QR และรองรับการจ่ายแบบแบ่งส่วน (Split Payment):**
   - แก้ไข `driver_qr_screen.dart` ให้ล็อคยอดเงินอัตโนมัติ (Tag 54) ใน QR Code เมื่อมียอดที่ต้องชำระ ลูกค้าสแกนแล้วยอดขึ้นตรง ไม่ต้องกรอกเอง
   - เพิ่มระบบคำนวณและป้อนยอดโอนแยกจากเงินสด ("เงินสดครึ่ง โอนครึ่ง") พร้อมแสดงยอดเงินสดส่วนต่างที่คนขับต้องเก็บเพิ่มอย่างชัดเจน
   - เพิ่มปุ่ม "✅ บันทึกยอดโอนนี้" ส่งค่ายอดโอนกลับมายังหน้าปิดงานอัตโนมัติ
5. **เชื่อมโยงข้อมูลปล่อยรถกับระบบติดตาม GPS (`JobProvider`):**
   - ใน `approveJobDeparture` ส่งข้อมูลงานจัดส่งอย่างละเอียดเข้า API `/gps/update_job` (เลขออเดอร์, ชื่อลูกค้า, เบอร์โทรศัพท์, ที่อยู่, พิกัดปลายทาง, ยอด COD, วิธีการชำระเงิน, รายชื่อคนขับ)
   - ข้อมูลนี้ถูกนำไปใช้ตรวจจับการดับเครื่องถึงที่หมายของรถบรรทุก และส่งการแจ้งเตือน Telegram ทันทีเมื่อรถถึงหน้างาน

**English:**
1. **Resolved Ambiguity Between COD & Credit Deliveries (`complete_job_form.dart`, `job.dart`):**
   - Added smart getters on `Job` model (`isPaid`, `isUnpaid`, `isWalkIn`, `isCredit`, `isCod`).
   - Integrated a 2-way `SegmentedButton` in `CompleteJobForm` for unpaid orders (`💵 รับเงินปลายทาง (COD)` vs `📝 ลูกค้าลงบัญชี`). COD prompts cash/transfer inputs and PromptPay QR, while Credit emphasizes physical signature on receipt and preserves customer ledger debt.
   - Smart defaults: Walk-in customers default to COD; account customers default to Credit.
   - Forwards `collectedCod` to POS Backend `/jobs/complete` ensuring accurate ledger settlements and Telegram notifications.
2. **Unified Clear Payment Badges Across App:**
   - Fixed `job_detail_items.dart` to stop unconditionally showing red COD label on paid/credit orders.
   - Added distinct badges in `driver_view.dart`, `pickup_job_card.dart`, and `job_status_card.dart` distinguishing paid vs credit pickup and delivery jobs.
3. **Moved Driver QR to Job Completion Workflow (`CompleteJobForm`):**
   - Removed stand-alone "QR รับเงิน" card from `main_dashboard.dart`.
   - Added integrated "📱 แสดง QR พร้อมเพย์รับเงิน" button inside `complete_job_form.dart` for COD deliveries.
4. **Dynamic PromptPay Amount Locking & Split Payment Support:**
   - Fixed `driver_qr_screen.dart` to ensure EMVCo Tag 54 amount locking is active whenever an amount is provided.
   - Added interactive split-payment input allowing drivers to split COD between PromptPay transfer and cash, displaying real-time cash balance required.
5. **Dispatch & Departure GPS Association (`JobProvider`):**
   - Enriched `/gps/update_job` during job departure approval with full order metadata for backend arrival detection.

---

## [2026-08-31] Full System Bug Audit, 13 Vulnerabilities Resolved & Safety Backup Architecture / แก้ไขข้อบกพร่องทั้งระบบ 13 จุด พร้อมระบบจุดเซฟและกฎความปลอดภัยสูงสุด

**ไทย:**
1. **เพิ่มกฎเหล็กประจำทีมและความปลอดภัยสูงสุด (Core Safety & Operating Rule):**
   - บัญญัติกฎบังคับทำจุดเซฟ (Save Point / Backup .bak) ทุกครั้งก่อนเริ่มงานที่มีผลต่อระบบโดยรวม ทั้งใน c:\s_link\GEMINI.md และ c:\pos_desktop\GEMINI.md
2. **แก้ไขข้อบกพร่องโมบายล์และระบบ Sync (S-Link Mobile Core Fixes):**
   - 🔴 **Offline Job Proof Upload:** สลับจากการยิงตรงหา Firebase Storage มาใช้ PosApiService().uploadProofImage ใน sync_service.dart ป้องกันคิวออฟไลน์ติดขัด
   - 🔴 **Dynamic .toDouble() Crash:** เพิ่ม _parseDouble(dynamic) ป้องกัน Exception ใน ttendance_model.dart
   - 🟠 **Safe Job Deletion:** ปรับปรุง econcileActiveJobs ใน local_job_repository.dart ไม่ให้ลบงานออฟไลน์เมื่อ Firestore ถูกล้างแคช
   - 🟠 **Missing customerId in sync_queue:** เพิ่มคอลัมน์ customerId ในตาราง sync_queue และเพิ่ม SQLite migration v6 ใน local_db_service.dart รองรับการตัดหนี้ COD แบบออฟไลน์
3. **ความเข้ากันได้กับ Backend Server และ POS Desktop:**
   - รองรับ HR Attendance Override จากเซิร์ฟเวอร์
   - การประมวลผลคำสั่งพิมพ์และเช็คสต็อกแบบไม่ตัดทศนิยม

---
## [2026-08-30] Price Check Real-time Search by Name, Barcode & Product Selection / อัปเกรดระบบเช็คราคาสินค้าหน้าร้าน (ค้นหาชื่อแบบ Real-time, สแกนบาร์โค้ด และเลือกจากรายการ)

**ไทย:** ปรับปรุงหน้าจอเช็คราคาสินค้า (`lib/features/pos/screens/price_check_screen.dart`):
1. **ระบบค้นหาตามชื่อสินค้าแบบ Real-time (Live Debounce Search):** เพิ่มระบบค้นหาอัตโนมัติขณะพิมพ์ (Debounce 300ms) พนักงานสามารถพิมพ์ค้นหาด้วยชื่อสินค้า (เช่น ปูนเสือ, ทราย, ตะปู) โดยไม่ต้องกด Enter
2. **การแสดงผลรายการสินค้าที่ค้นพบ (Multi-Product Selection List):** หากคำค้นหาตรงกับสินค้าหลายรายการ ระบบจะแสดงรายการสินค้าพร้อมชื่อ, บาร์โค้ด, จำนวนสต็อกคงเหลือ และราคาขาย ให้แตะเลือกดูป้ายราคาแบบ Big Card ได้ทันที
3. **ปุ่มควบคุมครบครันและ Lazy-Friendly UX:** เพิ่มปุ่มค้นหา, ปุ่มสแกนบาร์โค้ดผ่านกล้อง, ปุ่มล้างข้อความด่วน, และปุ่มกลับหน้ารายการสินค้า ใช้งานสะดวก รวดเร็ว ลดขั้นตอนการทำงานของพนักงานหน้าร้าน
4. **ระบบย้อนกลับอัจฉริยะ (Smart Back Navigation to Search Results):** รองรับการกดย้อนกลับ (ทั้งปุ่มบนหน้าจอ, ปุ่ม Back ของ Android หรือแถบ AppBar) จากหน้ารายละเอียดราคา ให้กลับมายัง **หน้ารายการผลลัพธ์การค้นหาเดิมทันที** (คำค้นหาและรายการสินค้าไม่หาย) ทำให้พนักงานสามารถแตะดูราคาสินค้าชิ้นถัดไปที่มีชื่อคล้ายกัน (เช่น วงบ่อ 30 ➔ วงบ่อ 40) ได้ต่อเนื่องทันทีโดยไม่ต้องพิมพ์ค้นหาซ้ำ

**English:** Enhanced Price Check Screen with Real-Time Search and Multi-Product Selection (`lib/features/pos/screens/price_check_screen.dart`):
1. **Live Debounce Search:** Integrated real-time debounced searching (300ms) allowing staff to search items by name without requiring manual enter keystrokes.
2. **Multi-Product Selection Cards:** When a query matches multiple items, presents an interactive list with stock status, barcodes, and prices for instant detailed inspection.
3. **Lazy-Friendly Controls:** Added dedicated search, clear, barcode scanner, and navigation buttons for high-efficiency mobile workflows.
4. **Smart Back Navigation:** Added `PopScope` and leading back navigation so pressing Back in the price detail view preserves the search term and returns directly to the search results list, allowing continuous multi-item price checks (e.g. checking adjacent sizes) without re-searching.

---

## [2026-08-26] Stock Check User Attribution & Audit Trail Integration / บันทึกชื่อผู้ตรวจนับสต็อกจริงเข้าสู่ระบบประวัติ POS

**ไทย:** ปรับปรุงระบบบันทึกการตรวจนับและรับเข้าสต็อก (`pos_repository.dart`, `stock_check_screen.dart`):
1. **ส่งชื่อพนักงานผู้ตรวจนับจริง (Logged-in User Attribution):** ปรับปรุง `StockCheckScreen._saveAdjustments` ให้อ่านชื่อพนักงานจาก `AuthenticationProvider` (`user.name` หรือ `user.email`) แล้วส่งผ่านพารามิเตอร์ `user` และ `note` ไปยัง `PosRepository.updateStock`
2. **ประวัติและหมายเหตุที่ชัดเจน (Clear Audit Note):** ทำให้ประวัติในตาราง `stockledger` บน POS Desktop แสดงหมายเหตุเป็น `S-Link Stock Check (by [ชื่อพนักงาน])` ช่วยให้ตรวจสอบย้อนหลังได้ชัดเจนว่าใครเป็นผู้ตรวจนับสินค้าชิ้นนั้น

**English:** Integrated User Attribution & Audit Trail for S-Link Stock Check (`pos_repository.dart`, `stock_check_screen.dart`):
1. **Authenticated User Attribution:** Updated `StockCheckScreen._saveAdjustments` to extract the authenticated user's name from `AuthenticationProvider` and pass it down through `PosRepository.updateStock`.
2. **Audit Logging & Note Context:** Recorded stock ledger adjustments with explicit author notes (`S-Link Stock Check (by [Staff Name])`), ensuring full transparency in POS Desktop audit logs.

---

## [2026-08-25] Role-Aware In-App Update System, Stock Check Photo Capture & Product Search Dropdown

**ไทย:** พัฒนาระบบอัปเดตแอปแยกตามบทบาท และปรับปรุงประสิทธิภาพหน้าจอเช็คสต็อก (`VersionCheckService`, `StockCheckScreen`, `main.dart`, `pubspec.yaml`):
1. **ระบบอัปเดตแอปแยกตามบทบาท (Role-Aware In-App Update):**
   - ยกเลิกการบล็อกหน้าจอตอนเปิดแอปใน `main.dart` เพื่อไม่ให้กระทบคนขับรถหรือหน้าร้าน
   - คนขับรถและหน้าร้าน (`driver`, `requester`, `gas_station`, `hr`): เกณฑ์ขั้นต่ำ build **119** (5.0.1) ไม่ถูกบังคับอัปเดต
   - แอดมิน (`admin`): เกณฑ์ขั้นต่ำ build **120** (5.0.2) เพื่อรับฟีเจอร์ล่าสุด
   - กำหนดเลขเวอร์ชันปัจจุบันเป็น `5.0.2+120`
2. **ระบบถ่ายรูปสินค้าขณะเช็คสต็อก (In-situ Photo Capture & Cross-Platform):**
   - เพิ่มปุ่ม `[📷 ถ่ายรูป]` บนรายการสินค้า ถ่ายรูปจากกล้องมือถือ/เลือกจากอัลบั้ม ย่อขนาดกะทัดรัด (600x600 px, คุณภาพ 70%) แล้วอัปโหลดเข้าเซิร์ฟเวอร์ POS (`POST /api/v1/products/:id/image`)
   - รองรับทั้งมือถือ (`ImagePicker`) และ Windows Desktop (`FilePicker`) ป้องกัน Error `cameraDelegate`
   - แสดงป้าย `[✅ มีรูปแล้ว]` แบบประหยัดทรัพยากร ไม่เปลือง Data
3. **ระบบค้นหาสินค้าแบบ Live Debounce & แก้ไขยอดนับด่วน:**
   - Dropdown ค้นหาสินค้าแบบ Live Debounce (250ms) แสดงชื่อ, บาร์โค้ด, สต็อก, ราคา ป้องกันการเลือกผิดตัว
   - เพิ่มปุ่ม Clear คำค้นหา และสามารถแตะตัวเลขจำนวนนับเพื่อพิมพ์แก้ไขได้โดยตรงผ่าน Dialog

**English:** Role-Aware In-App Update System, Stock Check Photo Capture & Product Search Dropdown:
1. **Role-Aware Threshold Control:** Set minimum build 119 for drivers/requesters and build 120 for admins. Set version to `5.0.2+120`.
2. **In-situ Photo Capture & Desktop Support:** Added camera/gallery photo upload with automatic resizing and cross-platform desktop/mobile support.
3. **Live Search Dropdown & Quick Count Edit:** Added debounced search dropdown and direct quantity editing dialog.

---

## [2026-08-22] GPS Departure Team Fix / แก้ไขการส่งชื่อรถตอนปล่อยรถ

**ไทย:** แก้ไข `JobProvider.approveJobDeparture` ให้ใช้ `deliveryTeam` ที่เพิ่งเลือกจากหน้า Dialog ส่งไปยัง `/gps/update_job` แทนการอ่านจาก `jobToUpdate.deliveryTeam` เดิมที่ยังว่างเปล่า ทำให้ Backend ได้รับชื่อรถที่ถูกต้อง และอัปเดตสถานะงาน "กำลังส่งของ: [ชื่อลูกค้า]" ขึ้นแผนที่แบบ Realtime ทันทีที่กดปล่อยรถ.

**English:** Fixed `JobProvider.approveJobDeparture` to extract the vehicle name from the freshly supplied `deliveryTeam` parameter rather than the stale unassigned job record. This ensures the POS Backend receives the correct canonical vehicle key and immediately updates the live GPS map with "กำลังส่งของ: [Customer Name]".

---

## [2026-08-18] Safe points/coupon checkout / ชำระเงินด้วยแต้มและคูปองอย่างปลอดภัย

**ไทย:** หน้า Payment เพิ่มช่องใช้แต้มและคูปอง LINE OA โดยเลือกได้อย่างใดอย่างหนึ่ง
เท่านั้น และต้องเลือกลูกค้าก่อน กรณีใช้สิทธิ์ แอปส่งเพียง product ID/จำนวน, ลูกค้า,
เงินสดที่รับ และ UUID กันคำสั่งซ้ำ ไปที่ API checkout ใหม่; ไม่ส่งยอดรวม ส่วนลด หรือ VAT
จากมือถือ. ใช้สิทธิ์ได้กับเงินสดเท่านั้นในรอบนี้ เพื่อไม่ให้ยอด QR หรือขายเชื่อคลาดเคลื่อน;
เซิร์ฟเวอร์คืนยอดสุทธิและเงินทอนหลังคำนวณ VAT In/ส่วนลดแล้ว.

**English:** Payment now offers mutually exclusive point redemption and LINE OA
coupon fields, requiring a selected customer. For a benefit sale, the app sends
only product IDs/quantities, customer, cash received, and an idempotency UUID to
the authoritative checkout API—never mobile totals, discounts, or VAT. Benefits
are cash-only for now to avoid QR/credit amount mismatches; the server returns
the final VAT-inclusive total and change.

**เพิ่มเติม / Addendum:** ปุ่ม MAX เรียก quote แบบอ่านอย่างเดียวจาก POS เพื่อแสดง
แต้มคงเหลือและเพดาน 75% ตามยอดสินค้าจริง; quote จะถูกล้างเมื่อรายการหรือลูกค้าเปลี่ยน
และ checkout จะตรวจ/ล็อกข้อมูลเดิมซ้ำเสมอ. The MAX quote is read-only and is
cleared when the cart or customer changes; checkout always revalidates under
transaction locks.

---

## [2026-08-15] Shared stock-count template and protected approval / แบบตรวจนับกลางและการอนุมัติที่ป้องกันซ้ำ

**ไทย:** หน้าคนขับใช้รายการตรวจนับพื้นฐานจากแบบกลางที่แก้ไขได้ (เสาและฝาวง) พร้อม
แคชสำหรับออฟไลน์. หลัง POS ยืนยันปรับสต๊อก ใบจะถูกปิดและไม่สามารถแก้ไขหรือลบจาก
S-Link ได้อีก; การ retry ด้วยข้อมูลเดิมปลอดภัยและไม่สร้างผลปรับสต๊อกซ้ำ.

**English:** The driver screen uses the editable shared stock-count template
(poles and covers) with an offline cache. Once POS approves a stock adjustment,
the sheet is closed and cannot be changed or deleted from S-Link; an identical
network retry is safe and does not create another adjustment.

---

## [2026-08-14] Select supplier before saving a PO draft

**ไทย:** หน้าร่างใบรับสินค้าให้ค้นหาและเลือกผู้ขายจากรายชื่อใน POS ก่อนบันทึก
จะไม่ยอมส่งหากพิมพ์ชื่อเองแต่ยังไม่ได้เลือกรายการ เพื่อป้องกันชื่อผู้ขายซ้ำหรือผิดราย

**English:** The S-Link PO-draft screen now requires selecting a supplier from
the POS list before saving. Free-typed but unselected names are rejected to
avoid duplicate or incorrect supplier records.

---

## [2026-08-08] Attendance queue retries automatically for every active role

**ไทย:** แก้กรณีลงเวลาแบบออฟไลน์แล้วต้องกดรีเฟรชเอง โดยเริ่มตัวติดตาม
เครือข่ายและ retry queue ของ S-Link หลังยืนยันตัวตนสำหรับทุก role ที่เข้าใช้
งานได้ รวมถึง `requester`, `gas_station` และ `gasstation` ไม่ผูกกับ flow งานส่ง
ข้อมูลยังใช้ `sync_id` เดิมและ POS API/MySQL เป็นแหล่งข้อมูลหลัก จึงไม่สร้าง
รายการลงเวลาซ้ำ

**English:** Every active role now starts S-Link's connectivity monitor and
attendance retry queue immediately after authentication, including
`requester`, `gas_station`, and `gasstation`, without depending on delivery
job loading. The existing `sync_id` and POS API/MySQL source-of-truth flow
remain unchanged, preventing duplicate attendance records.

---

## [2026-08-04] Driver Assignment Identity & Attendance Reliability

**ไทย:** แก้หน้าคนขับไม่แสดงงานที่กำลังส่ง เนื่องจากงานเดิมเก็บ
`employee_profile.id` แต่บัญชีล็อกอินใช้ `user.id` โดยเพิ่ม `employeeId`
ใน `UserModel`, ค้นหา assignment ด้วยรหัสทั้งสองแบบ, และบันทึก assignment
ที่ได้รับจาก Firestore ลง SQLite สำหรับใช้ออฟไลน์

**English:** Fixed active driver jobs being hidden by the mismatch between
`employee_profile.id` assignments and the logged-in `user.id`. The app now
keeps both identities, queries both legacy and canonical assignments, and
persists live assignment metadata into the per-user SQLite cache.

**Attendance / ลงเวลา:** ยืนยันว่า S-Link ใช้ Isar เป็น offline cache และ
POS/MySQL เป็น source of truth ผ่าน API; เพิ่มการป้องกันไม่ให้ server รายงาน
sync สำเร็จเมื่อหารหัสพนักงานไม่พบ เพื่อให้รายการคงอยู่สำหรับ retry

## [2026-08-04] Bug Fix: S-Link Attendance Sync (String instead of double)
**เป้าหมาย:** แก้ไขปัญหาพนักงานบางคน (เช่น ทูล) ลงเวลาแล้วในฝั่งเครื่องแม่ (POS) แต่ในมือถือ (S-Link) ไม่แสดงเวลาเข้างาน และให้กดเข้างานใหม่ซ้ำๆ
**สาเหตุ:** 
- ในฟังก์ชัน `fetchTodayLogFromServer` ของไฟล์ `attendance_service.dart` มีการเขียนโค้ด `response['check_in_lat']?.toDouble()`
- ซึ่งค่าที่ส่งกลับมาจาก POS API นั้นคือค่าทศนิยมของ MySQL (`DECIMAL`) ที่แปลงเป็น JSON แล้วจะได้เป็น **String** (`"16.160155"`)
- ภาษา Dart ไม่อนุญาตให้ใช้ `.toDouble()` กับตัวแปรที่เป็น String ได้โดยตรง (จะเกิด `NoSuchMethodError`)
- ส่งผลให้ฟังก์ชันแอบ Crash และข้ามขั้นตอนการอัปเดตลง `Isar Database` (Local Cache) ในมือถือไป ทำให้แอปมือถือไม่เคยได้รับสถานะการลงเวลาของวันนี้เลย
**สิ่งที่ทำไป:**
1. สร้างฟังก์ชัน `parseDouble()` ใน `AttendanceService` เพื่อรองรับข้อมูลทั้งที่เป็น `String`, `int` และ `double` ได้อย่างปลอดภัย
2. แก้ไขการแปลงค่า latitude และ longitude ทั้งหมดเป็น `parseDouble(response['...'])`
3. บิวต์ APK รหัสเวอร์ชัน `3.4.22+106` ใหม่ให้พี่ติ

---

## [2026-08-02] Refactor: Universal Dashboard (แผงควบคุมหลัก)
**เป้าหมาย:** ยุบรวมหน้าจอ Dashboard ของทุก Role (Admin, HR, Requester, Driver) ให้เป็นหน้าจอเดียว (`main_dashboard.dart`) เพื่อให้แก้ไขง่าย เป็นระเบียบ และลดความซ้ำซ้อนของโค้ด

**สิ่งที่ทำไป:**
1. สร้างไฟล์ `lib/features/dashboard/screens/main_dashboard.dart` ซึ่งเป็น Universal Dashboard เช็คสิทธิ์ด้วยค่า `user?.role.name` เพื่อแสดงหรือซ่อนการ์ดเมนูโดยอัตโนมัติ
2. แปลชื่อการ์ดเมนูทั้งหมดให้เป็นภาษาไทย เพื่อความสวยงามและเป็นมาตรฐานเดียวกันทั้งหมด
3. แก้ไข `home_screen.dart` ให้ทำการ Route ผู้ใช้ในกลุ่ม `admin`, `hr`, `requester` และ `driver` มาที่ `MainDashboard()` ทั้งหมด
4. ลบไฟล์เดิมที่ไม่ใช้แล้วทิ้งเพื่อทำความสะอาดโปรเจกต์ (`admin_dashboard.dart`, `hr_dashboard.dart`, `employee_dashboard.dart`)
5. รัน `flutter analyze` ตรวจสอบเรียบร้อย ไม่พบ Error ใดๆ ฟังก์ชันทุกอย่างเรียกใช้งานได้เหมือนเดิม

---

## [2026-08-01] Milestone 2: Offline-First Architecture (SQLite Local Cache)
**เป้าหมาย:** ย้ายการจัดการงานจัดส่งออกจาก Firebase มาเก็บใน SQLite บนมือถือแทน ทำให้คนขับดูข้อมูลได้แม้ไม่มีเน็ต และปิดงานได้แม้สัญญาณหลุด

**ไฟล์ที่สร้างใหม่:**
1. **`lib/core/database/local_db_service.dart`** — SQLite singleton สำหรับจัดการ 2 ตาราง:
   - `local_jobs`: Cache ข้อมูลงาน (บิล, ลูกค้า, สินค้า) ที่ดาวน์โหลดมาจาก API
   - `sync_queue`: คิวสำหรับงานที่ปิดตอนออฟไลน์ รอส่งเมื่อเน็ตกลับมา
2. **`lib/features/jobs/repositories/local_job_repository.dart`** — Repository แปลง SQLite Row ↔ Job Model

**ไฟล์ที่แก้ไข (S-Link):**
1. **`lib/features/pos/services/extensions/pos_api_job_extension.dart`** — เพิ่ม `getActiveJobs()` เรียก `GET /api/v1/jobs/active`
2. **`lib/core/services/sync_service.dart`** — รื้อโครงสร้างใหม่ทั้งหมด:
   - `syncJobsDown()`: ดาวน์โหลดงาน PENDING จาก API → เก็บ SQLite (รองรับ Delta Sync ด้วย `?since=`)
   - `saveOfflineJob()`: บันทึกการปิดงานออฟไลน์ลง SQLite แทน SharedPreferences เดิม
   - `syncPendingJobs()`: Worker ประมวลผล sync_queue ส่งรูป + แจ้ง API + update Firebase signal
   - `_migrateLegacyQueue()`: ย้าย queue เก่าจาก SharedPreferences มาที่ SQLite (ทำครั้งเดียว)
3. **`lib/features/jobs/providers/job_provider.dart`** — ปรับให้อ่านงานจาก Local SQLite เป็นหลัก:
   - `loadLocalJobs()`: โหลดงานจาก Local DB แสดงผลได้ทันทีแม้ไม่มีเน็ต
   - `syncAndRefreshJobs()`: Sync + reload ใน 1 ฟังก์ชัน พร้อม `isSyncingDown` flag
   - `driverAssignedJobs`: Prioritize Local SQLite → Fallback Firebase
   - `completeJob()`: บันทึก Local ก่อน ถ้าออฟไลน์ยัด sync_queue, ถ้าออนไลน์ส่ง API แล้วลบจาก Local
4. **`lib/features/jobs/screens/admin_job_list_screen.dart`** — ปรับ UI:
   - ปุ่ม Sync เปลี่ยนเป็น `cloud_download_outlined` + แสดง Spinner ระหว่าง sync
   - Tab "กำลังดำเนินการ" เพิ่ม `RefreshIndicator` (Pull-to-refresh)
   - อ่านข้อมูลจาก `activeLocalJobs` → Fallback `pendingJobs`

**ไฟล์ที่สร้างใหม่ (POS Desktop Backend):**
1. **`backend/lib/controllers/job_controller.dart`** — เพิ่ม `GET /api/v1/jobs/active`:
   - JOIN ตาราง `delivery_jobs + order + customer + orderitem`
   - รองรับ `?since=` สำหรับ Delta Sync
   - Logging ละเอียดทุกขั้นตอนพร้อม Response Time

---

## [2026-08-01] Milestone 1: Direct Database Job Completion & Bug Fixes
**สิ่งที่ดำเนินการ (POS Desktop & S-Link):**
1. **[S-Link] รื้อโครงสร้างปิดงาน (Direct API First):**
   - แก้ไข `job_provider.dart` สลับให้ยิง API `/jobs/complete` เข้าสู่ POS Backend ทันทีเป็นลำดับแรก 
   - ยกเลิกการอัปโหลดข้อมูลหนักๆ อย่าง `proof_image`, `delivery_team`, `proof_location` ลงใน Firebase (ที่ `job_service.dart`) เพื่อลดขนาดข้อมูลบน Cloud 
   - แก้ไข `sync_service.dart` ให้ส่ง `downloadUrl` ตรงเข้า API และอัปเดตสถานะใน Firebase เพียงแค่เป็น Signal (`status: completed`)
2. **[S-Link] แก้บั๊กรูปหลักฐานไม่ขึ้น:**
   - แก้ไข `Job.fromHistory` ใน `job.dart` ให้รองรับกรณี `billImageUrl` เป็น empty string (`""`) ให้แปลงเป็น `null` ป้องกันการแครช
   - เพิ่มการอ่านค่า `destinationLat` / `destinationLng` ให้แสดงพิกัดนำทางได้ในประวัติ
   - แก้ไข `job_detail_screen.dart` ให้ตัวแปร `isHistory` รองรับ prefix `history_` เพื่อให้ UI แสดงผลเป็นโหมดรายงานย้อนหลังได้ถูกต้อง
   - ใส่ `errorBuilder` ดักรูปเสียใน `_buildProofSection` เพื่อให้แอปไม่เด้งหลุด
3. **[POS Desktop] ป้องกันข้อมูลโดนลบทับ (Safe Overwrite):**
   - แก้คำสั่ง SQL ใน `delivery_history_repository.dart` (`saveArchivedJob`) ให้ใช้ `COALESCE` ป้องกันการดึงค่าจาก Firebase อันเก่า (ที่ไม่มีข้อมูลรูปถ่ายแล้ว) มาเขียนทับรูปถ่ายและพิกัดจริงที่ S-Link เพิ่งยิงผ่าน API มาเมื่อสักครู่
   - ปรับให้ `delivery_cleanup_service.dart` หาฟิลด์ `proof_image` เผื่อแอปเวอร์ชั่นเก่า และทำหน้าที่หลักในการ "ลบ" ตั๋วออกจาก Firebase เมื่อเห็นสัญญาณว่า completed แล้วเท่านั้น

## [2026-07-14] Phase 8: Delivery Proof Image & Offline COD Sync
**สิ่งที่ดำเนินการ (POS Desktop & S-Link):**
1. **Offline COD Payment Sync:**
   - [S-Link] แก้ไข `sync_service.dart` ให้ส่ง `orderId` ไปยัง API `/jobs/complete` และเรียกใช้ `payCodDebt` เพื่อให้ระบบ POS Desktop ตัดยอดหนี้ COD อัตโนมัติแม้คนขับรถจะทำงานแบบ Offline
2. **Delivery Proof Image Sync (รายงานการส่งของมีรูป):**
   - [S-Link] เพิ่มการส่ง `billImageUrl` (ดึงจาก `proof_image` ของ Firebase) เข้าไปใน payload ของ `/jobs/complete` ทั้งแบบ Online (`job_provider.dart`) และ Offline (`sync_service.dart`)
   - [POS Desktop] อัปเดตตรรกะใน `job_controller.dart` เพื่ออ่าน `billImageUrl` และบันทึกลงคอลัมน์ `billImageUrl` ในฐานข้อมูล MySQL (`delivery_history`)
   - [S-Link] เพิ่มการแปลง `billImageUrl` เข้าไปใน `Job.fromHistory()` เพื่อให้แสดงรูปในหน้ารายงานประวัติการส่งของฝั่งคนขับรถได้ (ตามความต้องการที่ระบุว่าใน POS ไม่ต้องแสดงรูป ให้แสดงแค่ S-Link)
3. **การตรวจสอบความเรียบร้อย:**
   - รัน `flutter analyze` ทั้งสองโปรเจกต์ โค้ดผ่านไม่มี syntax error ที่ขัดขวางการทำงาน

## [2026-07-02] Driver QR — ย้ายจาก Settings → Dashboard Card

### 📋 สรุป
ปรับ UX ให้ Driver เข้า QR ได้โดยตรงจาก Dashboard (ง่ายกว่าเข้าผ่าน Settings)
**ผลลัพธ์:** `flutter analyze` ผ่าน ✅ — No issues found!

### 🔀 เปลี่ยนแปลง
| ไฟล์ | รายละเอียด |
|---|---|
| `employee_dashboard.dart` | เพิ่มการ์ด **QR รับเงิน** ใน GridView (Driver เท่านั้น, card ที่ 3) |
| `settings_screen.dart` | ลบ Driver QR tile ออกจาก Settings Section |
| `driver_qr_screen.dart` | รองรับทั้ง Static QR (รูปจาก POS) และ Dynamic QR ผ่าน API, fullscreen mode |
| `pos_api_service.dart` | เปลี่ยน `getPromptPayId()` → `getPaymentConfig()` คืนค่า config ครบ (mode + base64) |

---

## [2026-07-02] Settings Cleanup + Driver QR Screen (Backend)


### 📋 สรุปการเปลี่ยนแปลง (Summary)
ตรวจสอบและทำความสะอาด Settings Screen ทั้งหมด + เพิ่มฟีเจอร์ Driver QR PromptPay
**ผลลัพธ์:** `flutter analyze` ผ่าน ✅ — No issues found!

### ❌ ลบออก (Deleted)
| ไฟล์ | เหตุผล |
|---|---|
| `lib/features/sql/sql_connect_screen.dart` + โฟลเดอร์ | Dead Code — ไม่มีใคร navigate มาเลย Architecture เก่า (Direct MySQL ยกเลิกแล้ว) |
| `lib/features/settings/screens/connection_settings_screen.dart` | MySQL LAN Config Screen — ไม่ใช้แล้วหลังเปลี่ยนไป Single API Tunnel |

### 🔧 แก้ไข (Fixed / Improved)
| ไฟล์ | รายละเอียด |
|---|---|
| `login_screen.dart` | ลบ import + ปุ่ม Settings ที่ navigate ไปหน้า MySQL LAN ที่ถูกลบออกไปแล้ว |
| `account_settings_section.dart` | 1) เปลี่ยน imports ออกจาก cloud_firestore โดยตรง → ใช้ UserService.updateUser() 2) เพิ่ม _roleLabel() รองรับทุก Role ครบ (admin/driver/requester/hr/gasStation/pending/unknown) 3) เพิ่ม auth.refreshCurrentUser() หลัง save ให้ UI อัปเดตทันที |
| `connection_settings_section.dart` | เปลี่ยนจาก StatelessWidget+FutureBuilder เป็น StatefulWidget ที่ถูกต้อง ลบ anti-pattern markNeedsBuild() ซ่อน PromptPay/DeviceID fields จาก Driver role |
| `pos_config_section.dart` | เพิ่ม Printer Settings tile (ก่อนหน้านี้หน้า PrinterSettingsScreen ไม่มีทางเข้า) |
| `auth_provider.dart` | เพิ่ม refreshCurrentUser() — ดึงข้อมูล User ใหม่จาก Firestore หลังแก้ไข profile |

### ✨ เพิ่มใหม่ (New Features)
| ไฟล์ | รายละเอียด |
|---|---|
| `lib/features/settings/screens/driver_qr_screen.dart` | **Driver QR Screen** — หน้าแสดง QR PromptPay แบบ Fullscreen สำหรับเก็บเงินปลายทาง (COD) ดึง ID จาก Server API ก่อน (fallback SharedPreferences), WakeLock, สลับ Static/Dynamic QR พร้อมล็อคยอด COD |
| `pos_api_service.dart` | เพิ่ม getPromptPayId() — GET /api/v1/config/promptpay เพื่อดึง PromptPay ID จาก Server เป็น Single Source of Truth |
| `settings_screen.dart` | เพิ่ม Driver Tools Section (เห็นเฉพาะ Driver) — tile นำไปหน้า Driver QR Screen |

---

## [2026-07-02] Codebase Cleanup — ลบโค้ดซ้ำซ้อน & รวม Logic


### 📋 สรุปการเปลี่ยนแปลง (Summary)
กวาดบ้านครั้งใหญ่ ลบโค้ดที่ไม่ได้ใช้และรวม logic ที่ซ้ำซ้อนให้เป็นที่เดียวกัน
**ผลลัพธ์:** `flutter analyze` ผ่าน ✅ — No issues found!

### ❌ ลบออก (Deleted)
| ไฟล์/Method | เหตุผล |
|---|---|
| `core/services/customer_service.dart` | ไม่มีไฟล์ใดเรียกใช้เลย — ซ้ำกับ `MasterDataProvider` |
| `MasterDataService.getDeliverers()` (Stream) | ถูกแทนที่ด้วย `getDeliverersOnce()` (Future) ตั้งแต่รอบ Cost Optimization |
| `MasterDataService.getAllDeliverersForReport()` | เหมือนกัน 100% กับ `getDeliverersOnce()` — รวมเป็นตัวเดียว |
| `MasterDataService.getCars()` (Stream) | ถูกแทนที่ด้วย `getCarsOnce()` (Future) |
| `MasterDataService.toggleDelivererStatus()` | ไม่มีใครเรียกใช้ |
| `MasterDataService.toggleCarAvailability()` | ไม่มีใครเรียกใช้ |
| `MasterDataProvider.addDeliverer/updateDeliverer/deleteDeliverer()` | ไม่มี UI เรียกตรง — การจัดการพนักงานย้ายไป `UserService` + `DriverListScreen` แล้ว |
| `MasterDataProvider.refreshMasterData()` | แค่ wrapper ซ้อน `loadMasterData()` โดยไม่มีใครเรียก |
| `NotificationService.subscribeToTopic()` | FCM topics ทั้งหมดจัดการใน `UserService` อยู่แล้ว |
| `NotificationService.unsubscribeFromTopic()` | FCM topics ทั้งหมดจัดการใน `UserService` อยู่แล้ว |

### 🔀 รวม/ปรับปรุง (Merged/Improved)
| การเปลี่ยนแปลง | รายละเอียด |
|---|---|
| `AuthProvider.logout()` | รวม FCM unsubscribe จาก hardcode 2 topics ให้เรียก `UserService.unsubscribeAllTopics()` — ป้องกัน miss topics ในอนาคต |
| `export_provider.dart` | แก้ให้เรียก `getDeliverersOnce()` แทน `getAllDeliverersForReport()` |
| `MasterDataProvider.startListeningToMasterData()` | ปรับ comment ให้ถูกต้อง (เป็น Future ไม่ใช่ Stream) |

### ✅ ยืนยัน (Verified)
- `flutter analyze` → **No issues found!**
- `deliverers` collection ยังถูกใช้โดย `job_detail_screen.dart` และ `work_log_history_screen.dart` สำหรับ lookup ชื่อทีมงาน — **ยังเก็บไว้ถูกต้อง**
- `customer.dart` (embedded value object ใน Job) — **ยังเก็บไว้ถูกต้อง** ต่างจาก `customer_master.dart` (standalone Firestore doc)

### วันที่ 24 กรกฎาคม 2026
- **GPS Integration**: ปรับปรุงหน้า ApproveDepartureDialog ให้ส่งชื่อลูกค้า (Job Customer Name) ไปบอกหน้าจอ Dashboard แผนที่บน POS Backend อัตโนมัติเวลาคนขับกดปุ่ม "ปล่อยรถ"

### 2026-07-28: 🔧 Smart Fallback & Auto-Lock COD สำหรับหน้า QR Code
- **ไฟล์ที่แก้ไข:** `lib/features/settings/screens/driver_qr_screen.dart`
- **รายละเอียด:**
  - **Smart Fallback:** ปรับปรุงให้แสดง Static QR (รูปภาพ) ได้ทันทีหากไม่ได้ตั้งค่า PromptPay ID แต่มีการอัปโหลดรูปภาพไว้ แม้ว่าโหมดในระบบจะเป็น `dynamic` ก็ตาม
  - **Auto-Lock COD:** เพิ่มระบบล็อคยอด COD ลงใน QR Code แบบ Dynamic อัตโนมัติ โดยไม่ต้องให้คนขับกดปุ่มบังคับสลับโหมดอีกต่อไป
  - **Error Handling:** ปรับปรุงข้อความแจ้งเตือนกรณีที่ไม่ได้ตั้งค่าการรับเงินให้ชัดเจนขึ้น และรองรับกรณี Offline Fallback โดยใช้ Local ID แทน
  - **UI/UX:** ปรับปรุงปุ่มกดสลับโหมดให้แสดงสถานะและคำแนะนำที่สอดคล้องกับพฤติกรรมจริงมากขึ้น

### 2026-07-28: 🔧 เพิ่มเมนูตั้งค่า API Server (การเชื่อมต่อ)
- **ไฟล์ที่แก้ไข:** `lib/features/settings/screens/widgets/connection_settings_section.dart`
- **รายละเอียด:** เพิ่มเมนู "API Server URL" ให้คนขับหรือแอดมินสามารถเข้าไปแก้ไข/กำหนด URL ของเซิร์ฟเวอร์ (เช่นเปลี่ยนเป็น IP วง LAN หรือ Tunnel ภายนอก) ได้จากหน้าตั้งค่า (Settings) โดยตรง เพื่อแก้ปัญหาแอปเชื่อมต่อไม่ได้แล้วค้างอยู่หน้าจอโชว์ Error

### 2026-07-28: 🔧 ดึงยอด COD อัตโนมัติในหน้า QR รับเงิน (Smart Auto-Detect)
- **ไฟล์ที่แก้ไข:** `lib/features/settings/screens/driver_qr_screen.dart`
- **รายละเอียด:** เพิ่มระบบดึงยอดเงินเก็บปลายทาง (COD) และชื่อลูกค้ามาแสดงในหน้า QR PromptPay โดยอัตโนมัติ 
  - ระบบจะตรวจสอบหา "งานที่กำลังจัดส่ง" (สถานะ shipping และผ่านการปล่อยรถแล้ว) ของคนขับคนนั้น
  - ถ้าระบบเจองานที่ต้องเก็บเงินปลายทาง มันจะล็อคยอดเงินสร้างเป็น QR และแสดงชื่อลูกค้าให้โดยที่พนักงานไม่ต้องพิมพ์ยอดเองเลย


- **[2026-07-29] Fix Driver QR COD Integration:** Automatically fetch COD amount for driver's active job directly in `driver_qr_screen.dart`, removing the need for manual API setup or props.

## [2026-08-01] Milestone 3 Phase 3: Single Source of Truth for Drivers and Vehicles
**เป้าหมาย:** เลิกดึงรายชื่อพนักงานจาก Firestore หันมาดึงจาก POS Desktop API แทน เพื่อให้รหัสพนักงาน (id) ในมือถือตรงกับฐานข้อมูลหลัก MySQL
**ไฟล์ที่แก้ไข (S-Link):**
1. **`lib/features/pos/services/pos_api_service.dart`** — เพิ่มฟังก์ชัน `getRaw` สำหรับดึงข้อมูล GET Request แบบส่ง Custom JWT อัตโนมัติ
2. **`lib/features/auth/services/user_service.dart`** — แก้ไข `getDrivers()` ให้ดึงข้อมูลจาก `GET /employees/drivers` ผ่าน API และแปลงค่ากลับเป็น `UserModel` โดยใช้ `id` ของ MySQL เป็น `uid` หลัก
3. **`lib/features/auth/services/user_service.dart`** — แก้ไข `getDeliveryStaff()` ให้ return ค่าแบบเดียวกับ `getDrivers()` เพื่อให้การ lookup พนักงานเวลาอนุมัติปล่อยรถ (`ApproveDepartureDialog`) ถูกต้องตามรหัส MySQL ID
**ผลลัพธ์:** เมื่อปล่อยรถ รหัส `driverId` ที่ถูกบันทึกลงใน Firestore จะตรงกับ Primary Key ในตาราง `employee_profile` บนเครื่อง POS ทันที

## [2026-08-03] Add manual refresh button to attendance screen
**การแก้ไข:** เพิ่มปุ่ม Refresh มุมขวาบนในหน้าจอลงเวลาเข้างาน (ttendance_screen.dart) เพื่อให้คนขับสามารถกดบังคับซิงค์ดึงข้อมูลเวลาเข้างานล่าสุดได้ด้วยตัวเอง นอกเหนือจากการรออัปเดตอัตโนมัติแบบ Real-time
**เวอร์ชัน:** Bump เป็น 3.4.16+99

- **Phase 9: Mobile UI & Approval Flow Fix** ✅ (Aug 4, 2026)
  - **Root Cause**: The migration to local SQLite caused the \isDepartureApproved\ state to be lost (defaulting to true), which bypassed the Admin Approval screen and sent users straight to the 'Close Job' screen. Additionally, the lack of \items\ in Firestore documents caused the details section to be empty.
  - **Fix**: Restored the \StreamBuilder\ in \JobDetailScreen\ to subscribe to real-time status from Firestore (for \isDepartureApproved\ and \deliveryTeam\), and merged it seamlessly with the local SQLite data (which holds the \items\). Now the UI correctly waits for Admin approval and displays job details without losing offline capabilities.
  - **Delete Job Bug**: Fixed an issue where deleting a job only removed it from Firestore, leaving a 'ghost' entry in the local SQLite database which caused the list screen to display an empty card.
\ n # #   4   A u g u s t   2 0 2 6 \ n -   F i x   Z o m b i e   J o b s   o v e r w r i t e   b u g   i n   L o c a l D b S e r v i c e . \ n -   U p g r a d e   S Q L i t e   S c h e m a   t o   v 2   a d d i n g   d r i v e r I d s ,   v e h i c l e I d s ,   d e l i v e r y T e a m J s o n . \ n -   E n s u r e   O f f l i n e   A s s i g n m e n t   d a t a   i s   p r e s e r v e d   w h e n   d i s c o n n e c t e d . \ n -   F i x   O f f l i n e   S y n c   m i s s i n g   d e l i v e r y T e a m D a t a   ( j o b s )   a n d   l a t / l n g   c o o r d i n a t e s   ( a t t e n d a n c e ) .  
 \ n -   F i x   T a b B a r   t e x t   c o l o r   i n   A d m i n J o b L i s t S c r e e n   ( w a s   w h i t e   o n   l i g h t   b a c k g r o u n d ,   n o w   g r e y ) \ n -   F i x   O f f l i n e   J o b   S y n c   P a y l o a d   m i s s i n g   d r i v e r N a m e   a n d   v e h i c l e P l a t e   f o r   P O S   B a c k e n d \ n -   B u m p   v e r s i o n   t o   3 . 4 . 2 2 + 1 0 5  
 
## 2026-08-04 — HR Override reliability and release 4.0.0+110

**ไทย:** หน้าเข้างานแทนส่งสถานะ `PRESENT_OVERRIDE` ลง local queue ครบถ้วน
และร้องขอผลยืนยันจาก POS server ก่อนแจ้งว่าสำเร็จ หาก server ใช้งานไม่ได้
จะแจ้งชัดว่าบันทึกในเครื่องแล้วและกำลังรอ sync โดยไม่ทำข้อมูลหาย

**English:** HR Override now persists `PRESENT_OVERRIDE` in the local queue
and requires POS-server confirmation before reporting success. When the server
is unavailable, the UI clearly reports that the record is safely queued for
retry instead of showing a false success.
# 2026-08-05 — Allow requester to approve job departure

- Centralized the departure-approval permission in `AuthenticationProvider.canApproveJobDeparture`.
- Allowed both `admin` and `requester` (including POS `CASHIER`, which maps to requester) to see and use the release-vehicle action.
- Removed the unintended HR permission from the departure action; no other roles receive this permission.
# 2026-08-05 — Driver COD Dynamic QR source and PromptPay number

- Fixed S-Link PromptPay mobile encoding to use the required `0066...` representation.
- Accepted `0921223385`, `+66921223385`, and `66921223385` as equivalent settings values.
- Driver QR now reads COD only from active jobs assigned during departure approval; it no longer requires the stale `shipping` status value.
- When a driver has multiple active COD jobs, the QR page now provides a customer/job selector instead of silently using an arbitrary amount.
- The driver can edit the QR amount for split cash/PromptPay payments; the value defaults to the assigned COD amount and cannot exceed it.
- Added focused PromptPay payload tests, including the locked COD amount.
# 2026-08-05 — Requester stock-alert access

- Centralized stock-alert authorization in `AuthenticationProvider.canManageStockAlerts`.
- Both `admin` and `requester` (including POS `CASHIER`) can open the low-stock screen, create alerts, mark items as ordered, and remove completed entries.
- Other roles are explicitly blocked when navigating directly to the screen.
# 2026-08-05 — Release 4.0.1+111

- Bumped S-Link release version from `4.0.0+110` to `4.0.1+111` for the requested Android App Bundle build.
# 2026-08-05 - Attendance uses MySQL as the single source of truth / ใช้ MySQL เป็นข้อมูลลงเวลาชุดเดียว

- TH: เพิ่มการส่งคิวลงเวลาจาก S-Link ไป POS API อัตโนมัติทุก 30 วินาทีและทันทีเมื่ออินเทอร์เน็ตกลับมา โดย Firebase ไม่ได้ใช้ตัดสินสถานะลงเวลา
- EN: Added automatic S-Link attendance queue delivery to the POS API every 30 seconds and immediately after connectivity returns; Firebase does not determine attendance state.
- TH: แสดงสถานะ “รอซิงก์กับ POS” เมื่อข้อมูลยังอยู่เฉพาะในเครื่อง เพื่อไม่ให้ผู้ใช้เข้าใจว่า MySQL ยืนยันแล้ว
- EN: Shows a “waiting to sync with POS” state while an event exists only on-device, avoiding false confirmation before MySQL accepts it.
# 2026-08-05 - Authenticated GPS job status / อัปเดตสถานะงาน GPS พร้อมสิทธิ์

- TH: เปลี่ยนการแจ้งสถานะรถตอนปล่อยรถและปิดงานให้ใช้ PosApiService/JWT แทน HTTP ตรง เพื่อให้ทำงานกับ GPS API ที่ป้องกันสิทธิ์
- EN: Vehicle status updates on departure and completion now use PosApiService/JWT instead of raw HTTP, matching the protected GPS job endpoint.
# 2026-08-05 - Automatic JWT renewal / ต่ออายุ JWT อัตโนมัติ

- TH: S-Link ตรวจ `exp` ก่อนทุก API call, ต่ออายุล่วงหน้า 60 วินาที และ retry คำขอเดิมหนึ่งครั้งเมื่อได้รับ 401/403
- EN: S-Link checks `exp` before API calls, refreshes 60 seconds early, and retries a standard request once after a 401/403 response.
- TH: ใช้คำขอ refresh ร่วมกันเมื่อหลายหน้าซิงก์พร้อมกัน เพื่อป้องกันการยิง refresh ซ้ำและลูปไม่สิ้นสุด
- EN: Concurrent API calls share one in-flight refresh operation, preventing refresh storms and infinite retry loops.

# 2026-08-06 — Driver loading and cached item resilience

- TH: แก้ Auth HTTP client ไม่ให้อ่าน response stream ของ 401/403 ซ้ำเมื่อไม่มี token ใหม่ จึงไม่เกิด `Bad state: Stream has already been listened to`; หน้าปล่อยรถจะแจ้งให้เข้าสู่ระบบ POS ใหม่เมื่อ JWT ไม่มี แทนการแสดงว่าไม่มีพนักงาน
- EN: Fixed the auth client so an unretried 401/403 response stream is not consumed twice; the departure dialog now requests a fresh POS login when JWT is absent rather than claiming no staff exists.
- TH: รองรับค่า qty/price/total ใน `itemsJson` ที่เป็นข้อความจากแคชเก่า เพื่อไม่ให้รายการสินค้าในงานอ่านไม่สำเร็จ
- EN: Made cached `itemsJson` tolerant of string-form qty/price/total values so legacy local jobs remain readable.
- TH: เมื่อ access/refresh token หาย แต่มีข้อมูล offline login เดิม ระบบจะ login POS ใหม่อัตโนมัติก่อนส่ง API เพื่อกู้ session โดยไม่ต้องให้พนักงานออก–เข้าแอป
- EN: When access/refresh tokens are missing but offline-login credentials exist, the client now re-authenticates with POS automatically before protected API calls.

# 2026-08-06 — S-Link release 4.0.2+112

- TH: เพิ่มเวอร์ชัน S-Link เป็น 4.0.2+112 และสร้าง Android App Bundle สำหรับการเผยแพร่
- EN: Bumped S-Link to 4.0.2+112 and produced the Android App Bundle release artifact.
# 2026-08-08 — Shop work-log history consistency / ประวัติงานร้านตรงกับ POS

- TH: หน้า “ประวัติงานร้าน” ดึงชื่อผู้บันทึกจาก POS โดยตรง และไม่เทียบรหัส
  พนักงานกับ Firestore คนละชุดอีกต่อไป จึงไม่แสดง `ID: ...` โดยไม่จำเป็น
  พร้อมเปลี่ยนการเปิดหน้าให้รีเฟรชเฉพาะประวัติงาน ไม่รีเซ็ต listener ของ
  รายการแจ้งเตือนทั้งแอป
- TH: ซิงก์ข้อมูลจาก POS อัปเดตรายการที่ยืนยันแล้วได้ แต่ปกป้องรายการที่ยัง
  รอส่งจากเครื่องไว้ เพื่อไม่ให้การเปิดหน้าประวัติทำให้ข้อมูลออฟไลน์หาย
- EN: Shop work-log history now receives the recorder name from POS, refreshes
  only its own data, and never overwrites unsynced local work logs.

# 2026-08-09 — Shared stock-check template / แบบตรวจนับส่วนกลาง

- TH: โหลดแบบตรวจนับจาก POS API และเก็บสำเนาล่าสุดไว้ใช้งานออฟไลน์; ADMIN/HR
  เปิดหน้าตั้งค่าเพื่อเปิดหรือพักรายการได้ โดยใบงานที่ส่งแล้วคงชื่อและหน่วยเดิม
- EN: Stock-check templates now load from the POS API with a last-good offline
  cache. ADMIN/HR can enable or archive items without changing submitted logs.
- TH: ผู้มีสิทธิ์เพิ่มรายการด้วย UUID, แก้ชื่อ/หน่วย และลากเรียงลำดับได้;
  การปิดรายการเป็น archive ไม่ลบประวัติ
- EN: Authorized users can add UUID-backed items, edit label/unit, and reorder
  them. Disabling archives an item rather than deleting historical data.
- TH: ปรับ `if/else` ในหน้าจอแก้ไขแบบตรวจนับให้ใช้ปีกกาตาม Dart linter
  เพื่อไม่ให้มีคำเตือน `curly_braces_in_flow_control_structures`.
- EN: Wrapped the stock-check editor's `if/else` branches in braces to satisfy
  the Dart flow-control lint.

# 2026-08-10 — Clear stale attendance cache safely / ล้างแคชลงเวลาเก่าอย่างปลอดภัย

- TH: เมื่อ POS ยืนยันว่าไม่มีรายการลงเวลาของผู้ใช้ในวันปัจจุบัน S-Link จะลบ
  เฉพาะแคชที่เคยซิงก์สำเร็จแล้ว; รายการที่ยังรอส่งจะคงอยู่เสมอ เพื่อไม่ให้เวลา
  เข้างานออฟไลน์หาย และป้องกันการแสดงเวลาของพนักงานคนอื่นจากแคชเดิม.
- EN: When POS confirms that a user has no attendance record today, S-Link now
  removes only an already-synced local cache entry. Unsynced attendance remains
  protected, preventing both stale cross-user display and offline data loss.

# 2026-08-21 — Confirmed mobile attendance / ลงเวลามือถือที่ยืนยันแล้ว

- TH: การลงเวลาจาก S-Link จะแสดงสีเขียวต่อเมื่อ POS ตอบรับครบทุกรายการเท่านั้น;
  หากเน็ตมีปัญหาจะคงรายการไว้ในเครื่องพร้อมสถานะรอส่ง ปุ่ม “ส่งอีกครั้ง” เพียงปุ่มเดียว
  และระบบส่งอัตโนมัติเดิมยังทำงานต่อ. GPS และรัศมีร้านเดิมยังเป็นเงื่อนไขเดียวก่อนลงเวลา.
- EN: S-Link shows green attendance only after POS acknowledges every queued
  record. Network failures remain durably pending with one “Retry” action while
  automatic retry continues; the existing GPS-only store-radius gate is unchanged.

- TH: คิวลงเวลาจะส่งเฉพาะของบัญชีที่ล็อกอินอยู่เท่านั้น เพื่อไม่ให้คิวค้างของ
  ผู้ใช้ก่อนหน้าทำให้ POS ปฏิเสธทั้งชุด; คิวของบัญชีอื่นยังเก็บอยู่ในเครื่องและจะ
  รอส่งเมื่อเจ้าของบัญชีนั้นเข้าสู่ระบบอีกครั้ง.
- EN: Attendance sync is now scoped to the active signed-in account. A prior
  user's pending records remain safely stored and wait for that owner to sign
  in, rather than causing POS to reject the current user's batch.

# 2026-08-14 — Multi-item purchase-order drafts / ร่างใบสั่งซื้อหลายรายการ

- TH: เปลี่ยนหน้ารับสินค้าของ S-Link ให้ส่งร่างใบสั่งซื้อหลายรายการไปตรวจต่อใน
  POS แทนการเพิ่มสต็อกทันที รองรับค้นหาสินค้าเดิมหรือพิมพ์ชื่อรายการใหม่ และให้
  จำนวน/ทุนต่อหน่วย/ยอดรวมคำนวณย้อนกลับกันได้; ร่างใช้ผู้ขาย “ไม่ระบุผู้ขาย” และ
  ไม่เปลี่ยนสต็อก ต้นทุน หรือราคาปลีก.
- EN: Changed S-Link receiving into a multi-item purchase-order draft submitted
  for Desktop POS review rather than immediate stock changes. It supports
  existing-product lookup or freeform names with mutually calculated quantity,
  unit cost, and total; drafts use the “Unspecified supplier” and never change
  stock, cost, or retail price.

- TH: เพิ่ม dropdown รายการสินค้าที่พบใต้ช่องค้นหาชื่อสินค้าในหน้าร่างใบรับสินค้า
  ให้ผู้ใช้เลือกสินค้าที่ต้องการก่อนเพิ่มรายการ แทนการเลือกผลการค้นหาแรกเอง.
- EN: Added a product-result dropdown below the draft purchase-order search
  field, allowing users to choose the intended product instead of automatically
  selecting the first name-search result.

# 2026-08-25 — LINE Functions secret hardening / ย้ายความลับ LINE ออกจากโค้ด

- TH: Functions สำหรับส่งข้อความ LINE โดยตรงเปลี่ยนมาอ่าน
  `LINE_CHANNEL_TOKEN` จาก environment เท่านั้น และจะหยุดส่งแบบ fail closed
  พร้อมบันทึกเฉพาะข้อผิดพลาดการตั้งค่าเมื่อไม่ได้กำหนดค่า โดยไม่แสดง token.
- EN: Direct LINE messaging Functions now read `LINE_CHANNEL_TOKEN` only from
  the runtime environment and fail closed with a configuration-only error when
  it is missing, without logging the token.

- TH: การตรวจ `INTERNAL_API_SECRET` เดิมยังคงใช้งานจาก environment ตามเดิม.
  ตั้งค่า `LINE_CHANNEL_TOKEN` และ internal service secret ใน Functions runtime
  แล้ว และ deploy Functions ของโปรเจกต์ `fir-link-a8266` สำเร็จครบทุกฟังก์ชัน
  เมื่อ 2026-08-25 โดยไม่แสดงค่าความลับใน log.
- EN: Existing environment-based `INTERNAL_API_SECRET` handling remains in
  place. `LINE_CHANNEL_TOKEN` and the internal service credential were configured
  in the Functions runtime, and every function in project `fir-link-a8266` was
  deployed successfully on 2026-08-25 without exposing secret values in logs.
