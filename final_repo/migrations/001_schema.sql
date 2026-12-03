-- migrations/001_schema.sql
-- Sema: 4 normalize tablo + staging tablosu (diet_raw).
-- Dikkat: Dosya basinda tablolari siler, tekrar calistirilabilir. Sonra seed ve 002'yi yeniden yukle.

DROP MATERIALIZED VIEW IF EXISTS mv_surum_ozet;
DROP VIEW IF EXISTS v_tamamlama_ozet, v_hasta_oneri_detay, v_haftalik_trend;
DROP TABLE IF EXISTS completions, recommendations, patients, prompt_versions, diet_raw CASCADE;

-- Staging: ham CSV'nin birebir kopyasi (data/raw/diet_recommendations_dataset.csv).
-- Bos deger yerine "None" metni kullanilan sutunlar burada metin olarak kalir.
CREATE TABLE diet_raw (
    patient_id text, age integer, gender text, weight_kg numeric, height_cm integer, bmi numeric,
    disease_type text, severity text, physical_activity_level text,
    daily_caloric_intake integer, cholesterol_mg_dl numeric, blood_pressure_mmhg integer,
    glucose_mg_dl numeric, dietary_restrictions text, allergies text, preferred_cuisine text,
    weekly_exercise_hours numeric, adherence_to_diet_plan numeric,
    dietary_nutrient_imbalance_score numeric, diet_recommendation text
);

-- Prompt surumleri. params (jsonb): surume ait ayarlar (YZ bileseni).
CREATE TABLE prompt_versions (
    id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    version_name text NOT NULL,
    created_at timestamptz NOT NULL DEFAULT now(),
    params jsonb NOT NULL DEFAULT '{}'::jsonb,
    CONSTRAINT prompt_versions_name_uniq UNIQUE (version_name),
    CONSTRAINT prompt_versions_name_check CHECK (version_name IN ('v1', 'v2')),
    CONSTRAINT prompt_versions_params_object CHECK (jsonb_typeof(params) = 'object')
);

-- Hastalar: her ozellik patient_id tarafindan belirlenir.
CREATE TABLE patients (
    patient_id text PRIMARY KEY,
    age integer NOT NULL,
    gender text NOT NULL,
    weight_kg numeric(5,1) NOT NULL,
    height_cm integer NOT NULL,
    bmi numeric(4,1) NOT NULL,
    disease_type text,                 -- NULL = hastalik yok (ham veride "None" yaziyordu)
    severity text NOT NULL,
    physical_activity_level text NOT NULL,
    daily_caloric_intake integer NOT NULL,
    cholesterol_mg_dl numeric(5,1) NOT NULL,
    blood_pressure_mmhg integer NOT NULL,
    glucose_mg_dl numeric(5,1) NOT NULL,
    dietary_restrictions text,         -- NULL = kisit yok
    allergies text,                    -- NULL = alerji yok
    preferred_cuisine text NOT NULL,
    weekly_exercise_hours numeric(3,1) NOT NULL,
    CONSTRAINT patients_id_format CHECK (patient_id ~ '^P[0-9]{4}$'),
    CONSTRAINT patients_age_aralik CHECK (age BETWEEN 0 AND 120),
    CONSTRAINT patients_gender_check CHECK (gender IN ('Male', 'Female')),
    CONSTRAINT patients_weight_pozitif CHECK (weight_kg > 0),
    CONSTRAINT patients_height_pozitif CHECK (height_cm > 0),
    CONSTRAINT patients_exercise_check CHECK (weekly_exercise_hours >= 0)
);

-- Oneriler: hangi hastaya, hangi prompt surumuyle, ne zaman, hangi diyet.
CREATE TABLE recommendations (
    id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    patient_id text NOT NULL REFERENCES patients (patient_id) ON DELETE RESTRICT,
    prompt_id integer NOT NULL REFERENCES prompt_versions (id) ON DELETE RESTRICT,
    diet_type text NOT NULL,
    recommended_at date NOT NULL,
    CONSTRAINT recommendations_diet_check CHECK (diet_type IN ('Balanced', 'Low_Sodium', 'Low_Carb'))
);

-- Tamamlama kayitlari: bir onerinin en fazla bir kaydi olur (UNIQUE), kayit olmayabilir.
CREATE TABLE completions (
    id integer GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    recommendation_id integer NOT NULL UNIQUE REFERENCES recommendations (id) ON DELETE CASCADE,
    adherence_pct numeric(5,1) NOT NULL,
    is_completed boolean GENERATED ALWAYS AS (adherence_pct >= 70) STORED,
    nutrient_imbalance_score numeric(3,1) NOT NULL,
    CONSTRAINT completions_adherence_aralik CHECK (adherence_pct BETWEEN 0 AND 100)
);
