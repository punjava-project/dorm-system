-- =====================================================================
-- ระบบจัดการหอพักนักศึกษา : สคริปต์สร้างฐานข้อมูล MySQL
-- ใช้กับ MySQL 8.0.16 ขึ้นไป (รวม 8.4) ไฟล์นี้บันทึกเป็น UTF-8
-- รันทั้งไฟล์ได้ในครั้งเดียว รันซ้ำได้โดยไม่ลบข้อมูลเดิม
-- ถ้าเคยรันเวอร์ชันก่อนแล้ว ให้เปิดบรรทัด DROP DATABASE ด้านล่างก่อน เพื่อสร้างตาราง payments/repairs ใหม่ที่มีคอลัมน์เพิ่ม
-- ตารางตรงกับแผนภาพ ERD ในเว็บไซต์ (7 ตาราง + 1 view)
-- =====================================================================

SET NAMES utf8mb4;

CREATE DATABASE IF NOT EXISTS dorm_db CHARACTER SET utf8mb4;
USE dorm_db;

-- ถ้าต้องการล้างทั้งหมดแล้วสร้างใหม่ ให้เอาเครื่องหมาย -- หน้าบรรทัดด้านล่างออก (ข้อมูลทั้งหมดจะหาย)
-- DROP DATABASE dorm_db; CREATE DATABASE dorm_db CHARACTER SET utf8mb4; USE dorm_db;


-- 1) อาคาร ------------------------------------------------------------
CREATE TABLE IF NOT EXISTS buildings (
  building_id INT AUTO_INCREMENT PRIMARY KEY,
  name        VARCHAR(100) NOT NULL UNIQUE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='อาคาร';


-- 2) ห้องพัก ----------------------------------------------------------
CREATE TABLE IF NOT EXISTS rooms (
  room_id      INT AUTO_INCREMENT PRIMARY KEY,
  building_id  INT NOT NULL,
  room_no      VARCHAR(10) NOT NULL,
  `floor`      TINYINT UNSIGNED NOT NULL,
  room_type    ENUM('พัดลม','แอร์') NOT NULL,
  monthly_rent DECIMAL(10,2) NOT NULL,
  CONSTRAINT uq_room_in_building UNIQUE (building_id, room_no),
  CONSTRAINT ck_room_rent CHECK (monthly_rent >= 0),
  CONSTRAINT fk_room_building FOREIGN KEY (building_id) REFERENCES buildings (building_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='ห้องพัก';


-- 3) นักศึกษา (ผู้เช่า) -----------------------------------------------
CREATE TABLE IF NOT EXISTS students (
  student_id   INT AUTO_INCREMENT PRIMARY KEY,
  student_code VARCHAR(15)  NOT NULL UNIQUE,
  full_name    VARCHAR(100) NOT NULL,
  faculty      VARCHAR(100) NOT NULL,
  phone        VARCHAR(20)  NOT NULL
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='นักศึกษาและผู้เช่า';


-- 4) สัญญาเช่า (เก็บประวัติการเช่าทั้งหมด) -----------------------------
-- active_room_id / active_student_id ทำให้ 1 ห้องมีผู้เช่าที่ใช้งานได้ 1 สัญญา
-- และนักศึกษา 1 คนมีสัญญาที่ใช้งานได้ 1 สัญญา (สัญญาที่สิ้นสุดแล้วซ้ำได้ไม่จำกัด)
CREATE TABLE IF NOT EXISTS rentals (
  rental_id         INT AUTO_INCREMENT PRIMARY KEY,
  student_id        INT NOT NULL,
  room_id           INT NOT NULL,
  start_date        DATE NOT NULL,
  end_date          DATE NULL,
  status            ENUM('ใช้งาน','สิ้นสุด') NOT NULL DEFAULT 'ใช้งาน',
  active_room_id    INT GENERATED ALWAYS AS (IF(status = 'ใช้งาน', room_id, NULL)) STORED,
  active_student_id INT GENERATED ALWAYS AS (IF(status = 'ใช้งาน', student_id, NULL)) STORED,
  CONSTRAINT uq_one_active_per_room    UNIQUE (active_room_id),
  CONSTRAINT uq_one_active_per_student UNIQUE (active_student_id),
  CONSTRAINT ck_rental_dates CHECK (end_date IS NULL OR end_date >= start_date),
  CONSTRAINT fk_rental_student FOREIGN KEY (student_id) REFERENCES students (student_id),
  CONSTRAINT fk_rental_room    FOREIGN KEY (room_id)    REFERENCES rooms (room_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='สัญญาเช่าและประวัติการเช่า';


-- 5) ค่าเช่ารายเดือน --------------------------------------------------
-- ผู้เช่าชำระผ่าน QR / โอนเงิน แล้วแนบสลิป -> สถานะ 'รอตรวจสอบ' -> ผู้ดูแลอนุมัติเป็น 'ชำระแล้ว'
-- slip_image เก็บที่อยู่ไฟล์รูป (path) ไม่เก็บตัวรูปในตาราง
CREATE TABLE IF NOT EXISTS payments (
  payment_id     INT AUTO_INCREMENT PRIMARY KEY,
  rental_id      INT NOT NULL,
  pay_month      CHAR(7) NOT NULL COMMENT 'รูปแบบ ปปปป-ดด เช่น 2026-11',
  amount         DECIMAL(10,2) NOT NULL,
  method         ENUM('สแกน QR','โอนผ่านธนาคาร','บัตรเครดิต','เงินสด') NULL,
  slip_image     VARCHAR(255) NULL,
  submitted_date DATE NULL,
  status         ENUM('ค้างชำระ','รอตรวจสอบ','ชำระแล้ว') NOT NULL DEFAULT 'ค้างชำระ',
  paid_date      DATE NULL,
  note           VARCHAR(255) NULL,
  CONSTRAINT uq_payment_per_month UNIQUE (rental_id, pay_month),
  CONSTRAINT ck_pay_month  CHECK (pay_month REGEXP '^[0-9]{4}-(0[1-9]|1[0-2])$'),
  CONSTRAINT ck_pay_amount CHECK (amount >= 0),
  CONSTRAINT ck_pay_paid   CHECK ((status = 'ชำระแล้ว' AND paid_date IS NOT NULL)
                               OR (status <> 'ชำระแล้ว' AND paid_date IS NULL)),
  CONSTRAINT fk_payment_rental FOREIGN KEY (rental_id) REFERENCES rentals (rental_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='ค่าเช่า';


-- 6) แจ้งซ่อม (มีรูปก่อนซ่อมและหลังซ่อม) ------------------------------
CREATE TABLE IF NOT EXISTS repairs (
  repair_id     INT AUTO_INCREMENT PRIMARY KEY,
  room_id       INT NOT NULL,
  issue         VARCHAR(255) NOT NULL,
  reported_date DATE NOT NULL,
  photo         VARCHAR(255) NULL COMMENT 'รูปที่ผู้เช่าแนบตอนแจ้ง',
  status        ENUM('รอดำเนินการ','กำลังซ่อม','เสร็จสิ้น') NOT NULL DEFAULT 'รอดำเนินการ',
  done_photo    VARCHAR(255) NULL COMMENT 'รูปหลังซ่อมเสร็จ',
  done_note     VARCHAR(255) NULL,
  done_date     DATE NULL,
  CONSTRAINT fk_repair_room FOREIGN KEY (room_id) REFERENCES rooms (room_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='แจ้งซ่อม';


-- 7) บัญชีผู้ใช้ (ตารางใหม่ท้ายสุด) -----------------------------------
-- password_hash เก็บค่าแฮชเท่านั้น ห้ามเก็บรหัสผ่านจริง
-- (ระบบจริงฝั่งเซิร์ฟเวอร์ควรสร้างแฮชด้วย bcrypt หรือ argon2)
-- role = tenant ต้องมี student_id, role = admin ให้ student_id เป็น NULL
CREATE TABLE IF NOT EXISTS user_accounts (
  account_id    INT AUTO_INCREMENT PRIMARY KEY,
  username      VARCHAR(50)  NOT NULL UNIQUE,
  password_hash VARCHAR(255) NOT NULL,
  full_name     VARCHAR(100) NOT NULL,
  role          ENUM('admin','tenant') NOT NULL,
  student_id    INT NULL UNIQUE,
  created_at    DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT fk_account_student FOREIGN KEY (student_id) REFERENCES students (student_id) ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='บัญชีผู้ใช้ ผู้ดูแลและผู้เช่า';


-- view: ตรวจสถานะห้อง (มีผู้พัก / ซ่อมบำรุง / ว่าง) ----------------------
CREATE OR REPLACE VIEW v_room_status AS
SELECT r.room_id,
       b.name AS building_name,
       r.room_no,
       r.`floor`,
       r.room_type,
       r.monthly_rent,
       CASE
         WHEN EXISTS (SELECT 1 FROM rentals t WHERE t.room_id = r.room_id AND t.status = 'ใช้งาน') THEN 'มีผู้พัก'
         WHEN EXISTS (SELECT 1 FROM repairs p WHERE p.room_id = r.room_id AND p.status <> 'เสร็จสิ้น') THEN 'ซ่อมบำรุง'
         ELSE 'ว่าง'
       END AS room_status
FROM rooms r
JOIN buildings b ON b.building_id = r.building_id;


-- =====================================================================
-- ตัวอย่างคำสั่งใช้งาน (ลบ -- หน้าบรรทัดแล้วเลือกรันทีละคำสั่ง)
-- =====================================================================
-- เพิ่มอาคารและห้อง
-- INSERT INTO buildings (name) VALUES ('อาคาร A (หอหญิง)');
-- INSERT INTO rooms (building_id, room_no, `floor`, room_type, monthly_rent) VALUES (1, 'A101', 1, 'แอร์', 2800);

-- ดูสถานะห้องทั้งหมด
-- SELECT * FROM v_room_status ORDER BY building_name, room_no;

-- รายการค่าเช่าที่ค้างชำระ พร้อมชื่อผู้เช่าและห้อง
-- SELECT s.full_name, rm.room_no, p.pay_month, p.amount
-- FROM payments p
-- JOIN rentals t  ON t.rental_id  = p.rental_id
-- JOIN students s ON s.student_id = t.student_id
-- JOIN rooms rm   ON rm.room_id   = t.room_id
-- WHERE p.status = 'ค้างชำระ'
-- ORDER BY p.pay_month;

-- ประวัติการเช่าของห้องหนึ่ง ๆ
-- SELECT s.full_name, t.start_date, t.end_date, t.status
-- FROM rentals t
-- JOIN students s ON s.student_id = t.student_id
-- JOIN rooms rm   ON rm.room_id   = t.room_id
-- WHERE rm.room_no = 'A101'
-- ORDER BY t.start_date DESC;
