-- genisletme/k5-kalite.sql: K5 Veri kalitesi
-- Talep: "Veri girisinde kimse bozuk kayit atamasin. Zaten bozuk varsa bulalim."
-- Tekrar calistirilabilir: constraint'ler once DROP ... IF EXISTS ile silinip eklenir.

-- ---- 1) Ek kisitlar (3 adet; 001_schema.sql'dekilere ek) ----
ALTER TABLE patients DROP CONSTRAINT IF EXISTS patients_bmi_makul;
ALTER TABLE patients ADD CONSTRAINT patients_bmi_makul CHECK (bmi BETWEEN 10 AND 60);

ALTER TABLE recommendations DROP CONSTRAINT IF EXISTS recommendations_hasta_tarih_uniq;
ALTER TABLE recommendations ADD CONSTRAINT recommendations_hasta_tarih_uniq UNIQUE (patient_id, recommended_at);

ALTER TABLE completions DROP CONSTRAINT IF EXISTS completions_imbalance_aralik;
ALTER TABLE completions ADD CONSTRAINT completions_imbalance_aralik CHECK (nutrient_imbalance_score BETWEEN 0 AND 5);

-- ---- 2) Reddedilmesi gereken 5 bozuk satir ----
-- HER SATIRI TEK TEK CALISTIR, hata mesajini (kisit adi gorunur) kaydet. Hicbiri kaydedilmez.

-- Bozuk 1: BMI 5 -> patients_bmi_makul
INSERT INTO patients (patient_id, age, gender, weight_kg, height_cm, bmi, disease_type, severity,
    physical_activity_level, daily_caloric_intake, cholesterol_mg_dl, blood_pressure_mmhg, glucose_mg_dl,
    dietary_restrictions, allergies, preferred_cuisine, weekly_exercise_hours)
VALUES ('P9001', 30, 'Male', 70.0, 175, 5.0, NULL, 'Mild', 'Moderate', 2000, 180.0, 120, 90.0, NULL, NULL, 'Italian', 3.0);

-- Bozuk 2: ayni hasta ayni gun ikinci oneri -> recommendations_hasta_tarih_uniq (P0001 icin tarih 2026-09-02)
INSERT INTO recommendations (patient_id, prompt_id, diet_type, recommended_at)
VALUES ('P0001', 1, 'Balanced', DATE '2026-09-02');

-- Bozuk 3: dengesizlik skoru 9 -> completions_imbalance_aralik
INSERT INTO completions (recommendation_id, adherence_pct, nutrient_imbalance_score) VALUES (1, 80, 9);

-- Bozuk 4: yas 150 -> patients_age_aralik
INSERT INTO patients (patient_id, age, gender, weight_kg, height_cm, bmi, disease_type, severity,
    physical_activity_level, daily_caloric_intake, cholesterol_mg_dl, blood_pressure_mmhg, glucose_mg_dl,
    dietary_restrictions, allergies, preferred_cuisine, weekly_exercise_hours)
VALUES ('P9002', 150, 'Female', 60.0, 165, 22.0, NULL, 'Mild', 'Active', 2000, 180.0, 120, 90.0, NULL, NULL, 'Indian', 3.0);

-- Bozuk 5: uyum yuzdesi 120 -> completions_adherence_aralik
INSERT INTO completions (recommendation_id, adherence_pct, nutrient_imbalance_score) VALUES (1, 120, 1);

-- ---- 3) Uc kalite sorgusu (her biri en az bir satir dondurur) ----

-- Sorgu A: NULL kontrolu. "Yok" anlamli sutunlarda NULL sayisi (3 satir doner).
SELECT 'disease_type' AS sutun, COUNT(*) AS bos_sayisi FROM patients WHERE disease_type IS NULL
UNION ALL
SELECT 'dietary_restrictions', COUNT(*) FROM patients WHERE dietary_restrictions IS NULL
UNION ALL
SELECT 'allergies', COUNT(*) FROM patients WHERE allergies IS NULL;

-- Sorgu B: yinelenen kayit. Veri temiz oldugu icin once bilerek bir kopya ekle (P9003 = P0001'in kopyasi),
-- sorgu onu bulsun, sonra sil.
INSERT INTO patients (patient_id, age, gender, weight_kg, height_cm, bmi, disease_type, severity,
    physical_activity_level, daily_caloric_intake, cholesterol_mg_dl, blood_pressure_mmhg, glucose_mg_dl,
    dietary_restrictions, allergies, preferred_cuisine, weekly_exercise_hours)
SELECT 'P9003', age, gender, weight_kg, height_cm, bmi, disease_type, severity, physical_activity_level,
       daily_caloric_intake, cholesterol_mg_dl, blood_pressure_mmhg, glucose_mg_dl, dietary_restrictions,
       allergies, preferred_cuisine, weekly_exercise_hours
FROM patients WHERE patient_id = 'P0001';

SELECT age, gender, weight_kg, height_cm, COUNT(*) AS kopya_sayisi
FROM patients
GROUP BY age, gender, weight_kg, height_cm
HAVING COUNT(*) > 1;

DELETE FROM patients WHERE patient_id = 'P9003';

-- Sorgu C: aykiri deger. BMI 16'nin altindaki hastalar (veride gercekten var).
SELECT patient_id, age, weight_kg, height_cm, bmi
FROM patients
WHERE bmi < 16
ORDER BY bmi
LIMIT 10;
