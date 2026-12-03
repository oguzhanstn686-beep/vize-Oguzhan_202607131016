-- sql/yz-jsonb.sql: YZ bileseni, jsonb
-- Secim gerekcesi: prompt surumlerinin ayarlari (ton, uzunluk, sicaklik) surumden surume degisir; her ayar
-- icin sutun acmak yerine jsonb (params) ile esnek saklanir ve SQL ile sorgulanir.

-- 1) Surumlerin ayarlarini oku (->> metin dondurur, ::numeric ile sayiya cevrilir)
SELECT version_name, params->>'tone' AS ton, (params->>'temperature')::numeric AS temperature
FROM prompt_versions
ORDER BY version_name;

-- 2) Icerme sorgusu (@>) ve GIN indeksi
DROP INDEX IF EXISTS idx_prompt_versions_params;
CREATE INDEX idx_prompt_versions_params ON prompt_versions USING GIN (params);
SELECT version_name FROM prompt_versions WHERE params @> '{"tone": "friendly"}';

-- 3) A/B analizi: jsonb alanina gore tamamlama orani
SELECT pv.params->>'tone' AS ton,
       COUNT(*) AS oneri_sayisi,
       ROUND(100.0 * SUM(CASE WHEN c.is_completed THEN 1 ELSE 0 END) / COUNT(*), 1) AS tamamlama_orani
FROM recommendations r
JOIN prompt_versions pv ON pv.id = r.prompt_id
JOIN completions c ON c.recommendation_id = r.id
GROUP BY pv.params->>'tone'
ORDER BY ton;

-- ---- SINIRLAR (denemeler; ciktilari kaydet) ----
-- Sinir A: Olmayan anahtar hata vermez, sessizce NULL doner.
SELECT version_name, params->>'top_p' AS top_p FROM prompt_versions;

-- Sinir B: jsonb icindeki anahtar adlarini kisit kontrol etmez; yazim hatasi sessizce kabul edilir.
-- (Islem ROLLBACK ile geri alinir.)
BEGIN;
UPDATE prompt_versions SET params = params || '{"temprature": 0.9}' WHERE version_name = 'v1';
SELECT params->>'temperature' AS dogru_anahtar, params->>'temprature' AS yazim_hatasi
FROM prompt_versions WHERE version_name = 'v1';
ROLLBACK;

-- Sinir C: Kisit yalniz jsonb'nin turunu kontrol eder (nesne olmali); dizi reddedilir. Tek basina calistir:
-- INSERT INTO prompt_versions (version_name, params) VALUES ('v1', '[]');
-- Beklenen hata: violates check constraint "prompt_versions_params_object" 
