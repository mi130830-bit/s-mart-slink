# GEMINI.md: S-Link Project Context (Mobile POS & Logistics App)

## 🛑 กฎเหล็กประจำทีมและความปลอดภัยสูงสุด (Core Safety & Operating Rule)
> [!IMPORTANT]
> **สร้างจุดเซฟ (Save Point / Backup) ทุกครั้งก่อนเริ่มงานที่มีผลต่อการใช้งานโดยรวม**:
> 1. ทุกครั้งก่อนแก้ไขโค้ดสำคัญ เช่น ระบบ Sync คิว, ฐานข้อมูล SQLite/Isar, ระบบคำนวณเงิน/ตัดหนี้ COD, หรือระบบลงเวลา **ต้องสร้างจุดเซฟ/สำรองไฟล์เดิม (`.bak` หรือ checkpoint)** เสมอ
> 2. ห้ามแก้ไขไฟล์สำคัญโดยไม่มีไฟล์สำรองเด็ดขาด เพื่อให้สามารถ Rollback กลับสู่สถานะใช้งานได้ 100% ทันที

## 📱 ภาพรวมโปรเจกต์ (Project Overview)
**S-Link** คือแอปพลิเคชัน Mobile POS & Logistics (Flutter Android) สำหรับพนักงานหน้าร้าน, คนขับรถจัดส่ง (Driver), หัวหน้างาน (Requester), ฝ่ายบุคคล (HR) และผู้ดูแลระบบ (Admin) เชื่อมต่อกับระบบ POS Desktop กลางผ่าน Secure Cloudflare Single Tunnel

---

## 🛠️ สถาปัตยกรรมและเทคโนโลยี (Tech Stack & Architecture)
- **Framework**: Flutter (Dart)
- **Networking**:
  - **Single Secure Tunnel**: สื่อสารผ่าน `https://api.namecheap.work` (Port 8080) เพียงช่องทางเดียว
  - ❌ **No Direct MySQL**: ยกเลิกการต่อฐานข้อมูลตรงเพื่อความปลอดภัยและความเสถียร
  - **Authentication**: JWT Token พร้อม Role-based permissions
- **Offline-First Storage Engine**:
  - **SQLite (`LocalDbService`)**: เก็บแคชงานจัดส่ง (`local_jobs`) และคิวซิงค์ออฟไลน์ (`sync_queue`)
  - **Isar Database (`IsarService`)**: NoSQL ท้องถิ่นความเร็วสูง เก็บแคชการลงเวลาเข้างาน (`AttendanceLogIsar`) และบันทึกผลงาน (`ShopWorkLogIsar`)
- **State Management**: Provider (`JobProvider`, `CartProvider`, `StockProvider`, `AuthenticationProvider`, `MasterDataProvider`)

---

## ✨ ฟีเจอร์หลัก (Core Implemented Features)

### 1. 🔍 ระบบเช็คราคาสินค้าหน้าร้าน (Live Debounced Price Check)
- [x] **Real-time Name & Barcode Search**: ค้นหาด้วยชื่อแบบ Live Debounce (300ms) หรือสแกนบาร์โค้ดผ่านกล้อง
- [x] **Multi-Product Selection Cards**: แสดงรายการสินค้าทางเลือกพร้อมราคาและสต็อก
- [x] **Smart Back Navigation**: กดปุ่ม Back แล้วรักษารายการผลการค้นหาเดิมไว้ สามารถแตะดูสินค้าตัวถัดไปได้ทันที
- [x] **In-situ Photo Capture**: ถ่ายรูปสภาพสินค้าจริงและอัปโหลดเข้าเซิร์ฟเวอร์ POS Desktop

### 2. 🚚 ระบบงานจัดส่งและการจัดการกองรถ (Logistics & Delivery Workflow)
- [x] **Offline-First Delivery**: ดาวน์โหลดงาน PENDING เก็บลง SQLite ท้องถิ่น คนขับสามารถดูข้อมูลลูกค้า พิกัด สินค้า และปิดงานได้แม้เน็ตหลุด
- [x] **Departure Approval Flow**: หัวหน้างาน/Admin กดอนุมัติปล่อยรถ (`canApproveJobDeparture`) ระบุคนขับและเลขทะเบียน
- [x] **Driver QR PromptPay COD**: สร้าง Dynamic QR PromptPay ล็อคยอดเงินเก็บปลายทาง (COD) และชื่อลูกค้าอัตโนมัติ พร้อมสลับเป็น Static QR ได้
- [x] **Proof of Delivery (POD)**: ถ่ายรูปบิล/สถานที่ส่ง บันทึกพิกัดจริง และส่งเข้า API `/jobs/complete`
- [x] **Automated COD Debt Clearance**: ส่งสัญญาณตัดหนี้ปลายทางเข้าระบบ POS อัตโนมัติเมื่อส่งของสำเร็จ
- [x] **Consolidated Driver Stats**: หน้ารายงานสรุปเที่ยววิ่งและสถิติคนขับ จับคู่รถแบบ Bidirectional (6 คันถ้วน)

### 3. 📦 การจัดการสต็อก & รับของเข้า (Inventory & Stock Operations)
- [x] **Stock Check with User Attribution**: บันทึกชื่อพนักงานผู้ตรวจนับจริงลงใน Audit Note (`stockledger`)
- [x] **Safe Mobile Checkout (`/mobile-checkout`)**: ชำระเงินด้วยแต้มและคูปองอย่างปลอดภัย โดยให้เซิร์ฟเวอร์ POS เป็นผู้คำนวณและตรวจสอบแต้ม
- [x] **PO Draft & Supplier Search**: ค้นหาและเลือก Supplier จากรายชื่อกลางของ POS ก่อนบันทึกใบรับสินค้า

### 4. 👥 ระบบเวลาทำงานและฝ่ายบุคคล (HR & Attendance)
- [x] **Geofenced Check-in**: เช็คอินในรัศมี 100 เมตรจากร้าน พร้อมบันทึกพิกัด GPS
- [x] **Dual Sync & Retry Queue**: ซิงค์ขึ้นเซิร์ฟเวอร์ทันทีเมื่อมีเน็ต / เก็บเข้า Isar และส่งย้อนหลังเมื่อต่อเน็ตได้
- [x] **HR Attendance Override**: หน้าจอสำหรับ HR/Admin ในการลงเวลาแทนพนักงาน

### 5. 🎛️ Universal Role-Based Dashboard
- สลับเมนูและการ์ดการทำงานอัตโนมัติตามสิทธิ์ (`admin`, `requester`, `driver`, `hr`, `gas_station`)

---

## 📁 โครงสร้างโฟลเดอร์ (Directory Structure)
```
lib/
├── core/
│   ├── database/ (local_db_service.dart - SQLite)
│   ├── services/ (sync_service.dart, isar_service.dart, connectivity_service.dart)
│   └── theme/
├── features/
│   ├── admin/       (อนุมัติผู้ใช้, วันหยุด, สถิติกองรถ)
│   ├── alerts/      (แจ้งเตือนสินค้าขาดสต็อก)
│   ├── auth/        (Login, User profile, Permissions)
│   ├── dashboard/   (Universal main_dashboard.dart)
│   ├── hr/          (ลงเวลาเข้างาน, HR override, เบิกเงิน, ลาหยุด)
│   ├── jobs/        (Job dashboard, Approval, Navigation, Proof of delivery)
│   ├── pos/         (ขายหน้าร้าน, ตรวจนับสต็อก, เช็คราคา, PO draft)
│   └── settings/    (Driver QR, Connection config, Printer)
```

---

## 🛡️ รายการตรวจสอบและข้อบกพร่องที่แก้ไขแล้ว (Bug Audit & Resolved Items)

| ระดับ | รายการ | ตำแหน่งไฟล์ | สถานะการแก้ไข |
| :--- | :--- | :--- | :--- |
| 🟢 **Fixed** | **Offline Job Sync Uploads to Firebase** | `lib/core/services/sync_service.dart` | ✅ เปลี่ยนเป็น `PosApiService().uploadProofImage` ส่งเข้าเซิร์ฟเวอร์ POS Desktop ตรง ไม่พึ่งพา Firebase |
| 🟢 **Fixed** | **Dynamic `.toDouble()` Crash** | `lib/features/hr/models/attendance_model.dart` | ✅ ใช้ `_parseDouble(dynamic)` ป้องกัน Crash จาก String/Null ในข้อมูลพิกัด GPS |
| 🟢 **Fixed** | **Unsafe Local Job Deletion** | `lib/features/jobs/repositories/local_job_repository.dart` | ✅ เปลี่ยนมาใช้ Delta Sync จาก Active Jobs API ป้องกันลบงานค้างคนขับ |
| 🟢 **Fixed** | **Missing `customerId` in `sync_queue`** | `lib/core/database/local_db_service.dart` | ✅ เพิ่มคอลัมน์ `customerId` ใน SQLite Migration ซิงค์ตัดหนี้ COD ปลายทางสมบูรณ์ |
| 🟢 **Fixed** | **Inactive Products in Search** | Backend API Sync | ✅ กรองเฉพาะ `isActive = 1` และใส่ Relevance Order By |

---

## 🚀 แผนพัฒนาปรับปรุงโครงสร้างโค้ด (Refactoring Plan)
- [ ] **JobDetailScreen Decomposition**: แยก `EditJobDialog`, `ApproveDepartureDialog` และ Sub-components ออกจาก `job_detail_screen.dart` (~1,147 lines)
- [ ] **Settings Screen Modularization**: แยกย่อย `settings_screen.dart` (~812 lines) ออกเป็น Sub-modules
- [ ] **API Service Extensions**: แยก Method ใน `pos_api_service.dart` ด้วย Dart Extension Methods (เช่น `sales_extension`, `stock_extension`)

