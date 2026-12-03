-- genisletme/k2-raporlar.sql: K2 Rapor katmani
-- Talep: "Yonetim her sabah ayni raporu istiyor, ama sorguyu her seferinde yazmayalim."
-- 3 view (biri JOIN, biri GROUP BY iceriyor) + 1 materialized view + canli/yenilemeli fark gosterimi.
-- Tekrar calistirilabilir: once demo satirini temizler.

DELETE FROM recommendations WHERE recommended_at = DATE '2099-01-01';

-- View 1 (JOIN): her onerinin hasta, surum ve uyum bilgisiyle detayi. Analist detay tablosu olarak kullanir.
CREATE OR REPLACE VIEW v_hasta_oneri_detay AS
SELECT r.id AS oneri_id, p.patient_id, p.age, p.disease_type, r.diet_type,
       pv.version_name, r.recommended_at, c.adherence_pct, c.is_completed
FROM recommendations r
JOIN patients p ON p.patient_id = r.patient_id
JOIN prompt_versions pv ON pv.id = r.prompt_id
JOIN completions c ON c.recommendation_id = r.id;

-- View 2 (GROUP BY): surum ve diyet turu bazinda ozet. Sabah raporunun ana tablosu.
CREATE OR REPLACE VIEW v_tamamlama_ozet AS
SELECT pv.version_name, r.diet_type,
       COUNT(*) AS oneri_sayisi,
       ROUND(AVG(c.adherence_pct), 1) AS ortalama_uyum,
       ROUND(100.0 * SUM(CASE WHEN c.is_completed THEN 1 ELSE 0 END) / COUNT(*), 1) AS tamamlama_orani
FROM recommendations r
JOIN prompt_versions pv ON pv.id = r.prompt_id
JOIN completions c ON c.recommendation_id = r.id
GROUP BY pv.version_name, r.diet_type;

-- View 3 (GROUP BY, date_trunc): haftalik trend, surume gore ayri.
CREATE OR REPLACE VIEW v_haftalik_trend AS
SELECT CAST(date_trunc('week', r.recommended_at) AS date) AS hafta, pv.version_name,
       COUNT(*) AS oneri_sayisi,
       ROUND(100.0 * SUM(CASE WHEN c.is_completed THEN 1 ELSE 0 END) / COUNT(*), 1) AS tamamlama_orani
FROM recommendations r
JOIN prompt_versions pv ON pv.id = r.prompt_id
JOIN completions c ON c.recommendation_id = r.id
GROUP BY CAST(date_trunc('week', r.recommended_at) AS date), pv.version_name;

-- Materialized view: surum bazinda tek satirlik ozet. Veriyi saklar, REFRESH ile yenilenir.
DROP MATERIALIZED VIEW IF EXISTS mv_surum_ozet;
CREATE MATERIALIZED VIEW mv_surum_ozet AS
SELECT pv.version_name,
       COUNT(*) AS oneri_sayisi,
       ROUND(100.0 * SUM(CASE WHEN c.is_completed THEN 1 ELSE 0 END) / COUNT(*), 1) AS tamamlama_orani
FROM recommendations r
JOIN prompt_versions pv ON pv.id = r.prompt_id
JOIN completions c ON c.recommendation_id = r.id
GROUP BY pv.version_name;

-- ---- Gosterim: view hemen degisir, materialized view REFRESH'ten sonra degisir ----
-- ADIM 1: Once degerler (v2 icin oneri_sayisi 500 gorunmeli). Ciktilari kaydet.
SELECT 'view' AS kaynak, SUM(oneri_sayisi) AS v2_oneri FROM v_tamamlama_ozet WHERE version_name = 'v2'
UNION ALL
SELECT 'mat_view', oneri_sayisi FROM mv_surum_ozet WHERE version_name = 'v2';

-- ADIM 2: Demo kaydi ekle (2099 tarihi isaretleyicidir).
INSERT INTO recommendations (patient_id, prompt_id, diet_type, recommended_at)
SELECT 'P0001', id, 'Balanced', DATE '2099-01-01' FROM prompt_versions WHERE version_name = 'v2';
INSERT INTO completions (recommendation_id, adherence_pct, nutrient_imbalance_score)
SELECT id, 100, 0 FROM recommendations WHERE recommended_at = DATE '2099-01-01';

-- ADIM 3: View 501'e cikti, materialized view hala 500 (yenilenmedi).
SELECT 'view' AS kaynak, SUM(oneri_sayisi) AS v2_oneri FROM v_tamamlama_ozet WHERE version_name = 'v2'
UNION ALL
SELECT 'mat_view', oneri_sayisi FROM mv_surum_ozet WHERE version_name = 'v2';

-- ADIM 4: Yenile, materialized view da 501 olur.
REFRESH MATERIALIZED VIEW mv_surum_ozet;
SELECT 'mat_view (yenilendi)' AS kaynak, oneri_sayisi FROM mv_surum_ozet WHERE version_name = 'v2';

-- ADIM 5: Temizlik (demo satiri sil, completions ON DELETE CASCADE ile silinir; yeniden yenile).
DELETE FROM recommendations WHERE recommended_at = DATE '2099-01-01';
REFRESH MATERIALIZED VIEW mv_surum_ozet;
