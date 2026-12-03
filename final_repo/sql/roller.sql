-- sql/roller.sql: en az yetki ilkesi, salt-okunur rol
-- Rol veritabanina degil kumeye aittir; once varsa temizlenir (tekrar calistirilabilir).
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'app_readonly') THEN
        DROP OWNED BY app_readonly;
        DROP ROLE app_readonly;
    END IF;
END $$;

CREATE ROLE app_readonly NOLOGIN;
GRANT USAGE ON SCHEMA public TO app_readonly;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO app_readonly;
-- SET ROLE ile denemek icin mevcut kullaniciya bu rolu ver:
GRANT app_readonly TO CURRENT_USER;

-- ---- Deneme (adim adim, tek tek calistir; ciktilari kaydet) ----
-- SET ROLE app_readonly;
-- SELECT COUNT(*) FROM patients;                       -- calisir (1000)
-- INSERT INTO prompt_versions (version_name) VALUES ('v1');   -- "permission denied for table prompt_versions"
-- RESET ROLE;

-- ---- Temizlik (gerekirse) ----
-- DROP OWNED BY app_readonly;
-- DROP ROLE app_readonly;
