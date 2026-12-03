-- sql/analiz.sql: 10 analiz sorgusu (JOIN, gruplama, alt sorgu). Her sorgunun ustunde ne sordugu yazar.
-- Not: prompt_id, recommended_at ve params yapay uretilmistir (data/README.md). Surum farki gercek bir
-- deney sonucu degildir; sorgular analiz becerisini gosterir.

-- 1) Prompt surumune gore oneri sayisi ve tamamlama orani (JOIN, GROUP BY, CASE WHEN)
SELECT pv.version_name,
       COUNT(*) AS oneri_sayisi,
       ROUND(100.0 * SUM(CASE WHEN c.is_completed THEN 1 ELSE 0 END) / COUNT(*), 1) AS tamamlama_orani
FROM recommendations r
JOIN prompt_versions pv ON pv.id = r.prompt_id
JOIN completions c ON c.recommendation_id = r.id
GROUP BY pv.version_name
ORDER BY pv.version_name;

-- 2) Tamamlama kaydi olmayan oneriler (LEFT JOIN + IS NULL). Beklenen: 0 satir; kayit eksik olsa
--    "tamamlanmadi" demek yanlis olurdu, bu sorgu o eksigi yakalar.
SELECT r.id, r.patient_id, r.recommended_at
FROM recommendations r
LEFT JOIN completions c ON c.recommendation_id = r.id
WHERE c.id IS NULL;

-- 3) Her surumde en az 50 onerisi olan diyet turleri (GROUP BY, HAVING)
SELECT pv.version_name, r.diet_type, COUNT(*) AS oneri_sayisi
FROM recommendations r
JOIN prompt_versions pv ON pv.id = r.prompt_id
GROUP BY pv.version_name, r.diet_type
HAVING COUNT(*) >= 50
ORDER BY pv.version_name, r.diet_type;

-- 4) Hastalik turune gore ortalama uyum (JOIN, COALESCE ile NULL = "Yok")
SELECT COALESCE(p.disease_type, 'Yok') AS hastalik,
       COUNT(*) AS oneri_sayisi,
       ROUND(AVG(c.adherence_pct), 1) AS ortalama_uyum
FROM patients p
JOIN recommendations r ON r.patient_id = p.patient_id
JOIN completions c ON c.recommendation_id = r.id
GROUP BY COALESCE(p.disease_type, 'Yok')
ORDER BY ortalama_uyum DESC;

-- 5) Genel ortalamanin ustunde uyuma sahip oneri sayisi (skaler alt sorgu)
SELECT COUNT(*) AS ortalama_ustu_oneri
FROM completions
WHERE adherence_pct > (SELECT AVG(adherence_pct) FROM completions);

-- 6) Diyabetli hastalara verilen diyet turlerinin dagilimi (IN alt sorgusu)
SELECT r.diet_type, COUNT(*) AS oneri_sayisi
FROM recommendations r
WHERE r.patient_id IN (SELECT patient_id FROM patients WHERE disease_type = 'Diabetes')
GROUP BY r.diet_type
ORDER BY oneri_sayisi DESC;

-- 7) Egzersiz grubuna (short/medium/long) ve surume gore tamamlama orani (CTE, CASE WHEN, JOIN)
WITH egzersiz AS (
    SELECT patient_id,
           CASE WHEN weekly_exercise_hours < 3 THEN 'short'
                WHEN weekly_exercise_hours < 6 THEN 'medium'
                ELSE 'long' END AS grup
    FROM patients
)
SELECT e.grup, pv.version_name,
       COUNT(*) AS oneri_sayisi,
       ROUND(100.0 * SUM(CASE WHEN c.is_completed THEN 1 ELSE 0 END) / COUNT(*), 1) AS tamamlama_orani
FROM egzersiz e
JOIN recommendations r ON r.patient_id = e.patient_id
JOIN prompt_versions pv ON pv.id = r.prompt_id
JOIN completions c ON c.recommendation_id = r.id
GROUP BY e.grup, pv.version_name
ORDER BY e.grup, pv.version_name;

-- 8) Haftalik tamamlama orani, surume gore ayri (date_trunc, GROUP BY)
SELECT CAST(date_trunc('week', r.recommended_at) AS date) AS hafta,
       pv.version_name,
       COUNT(*) AS oneri_sayisi,
       ROUND(100.0 * SUM(CASE WHEN c.is_completed THEN 1 ELSE 0 END) / COUNT(*), 1) AS tamamlama_orani
FROM recommendations r
JOIN prompt_versions pv ON pv.id = r.prompt_id
JOIN completions c ON c.recommendation_id = r.id
GROUP BY CAST(date_trunc('week', r.recommended_at) AS date), pv.version_name
ORDER BY hafta, pv.version_name;

-- 9) Gluten alerjisi olup en az bir onerisini tamamlamayan hasta sayisi (EXISTS alt sorgusu)
SELECT COUNT(*) AS hasta_sayisi
FROM patients p
WHERE p.allergies = 'Gluten'
  AND EXISTS (SELECT 1
              FROM recommendations r
              JOIN completions c ON c.recommendation_id = r.id
              WHERE r.patient_id = p.patient_id
                AND NOT c.is_completed);

-- 10) Tercih edilen mutfaga gore oneri sayisi ve ortalama uyum (JOIN, GROUP BY, ORDER BY)
SELECT p.preferred_cuisine,
       COUNT(*) AS oneri_sayisi,
       ROUND(AVG(c.adherence_pct), 1) AS ortalama_uyum
FROM patients p
JOIN recommendations r ON r.patient_id = p.patient_id
JOIN completions c ON c.recommendation_id = r.id
GROUP BY p.preferred_cuisine
ORDER BY ortalama_uyum DESC;
