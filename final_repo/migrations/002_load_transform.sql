-- migrations/002_load_transform.sql
-- Onkosul: 001_schema.sql ve data/seed/diet_raw_1..4.sql calistirildi (diet_raw'da 1000 satir var).
-- Yapay uretilen alanlar (veri kartinda isaretli): prompt_versions.params, prompt_id (Patient_ID'ye gore
-- cift = v2, tek = v1), recommended_at (2026-09-01 + ID mod 61 gun). is_completed: uyum >= 70 ile turetilir.

INSERT INTO prompt_versions (version_name, params) VALUES
    ('v1', '{"tone": "formal", "max_words": 80, "temperature": 0.2}'),
    ('v2', '{"tone": "friendly", "max_words": 120, "temperature": 0.7}');

-- "None" metni NULL'a cevrilir (NULLIF).
INSERT INTO patients (patient_id, age, gender, weight_kg, height_cm, bmi, disease_type, severity,
                      physical_activity_level, daily_caloric_intake, cholesterol_mg_dl,
                      blood_pressure_mmhg, glucose_mg_dl, dietary_restrictions, allergies,
                      preferred_cuisine, weekly_exercise_hours)
SELECT patient_id, age, gender, weight_kg, height_cm, bmi, NULLIF(disease_type, 'None'), severity,
       physical_activity_level, daily_caloric_intake, cholesterol_mg_dl,
       blood_pressure_mmhg, glucose_mg_dl, NULLIF(dietary_restrictions, 'None'), NULLIF(allergies, 'None'),
       preferred_cuisine, weekly_exercise_hours
FROM diet_raw;

INSERT INTO recommendations (patient_id, prompt_id, diet_type, recommended_at)
SELECT d.patient_id, pv.id, d.diet_recommendation,
       DATE '2026-09-01' + (CAST(substr(d.patient_id, 2) AS integer) % 61)
FROM diet_raw d
JOIN prompt_versions pv
  ON pv.version_name = CASE WHEN CAST(substr(d.patient_id, 2) AS integer) % 2 = 0 THEN 'v2' ELSE 'v1' END
ORDER BY d.patient_id;

INSERT INTO completions (recommendation_id, adherence_pct, nutrient_imbalance_score)
SELECT r.id, d.adherence_to_diet_plan, d.dietary_nutrient_imbalance_score
FROM diet_raw d
JOIN recommendations r ON r.patient_id = d.patient_id;

-- Kontrol: 2, 1000, 1000, 1000 donmeli.
SELECT (SELECT COUNT(*) FROM prompt_versions)  AS prompt_versions,
       (SELECT COUNT(*) FROM patients)         AS patients,
       (SELECT COUNT(*) FROM recommendations)  AS recommendations,
       (SELECT COUNT(*) FROM completions)      AS completions;
