-- sql/indeks.sql: indeks, gerekce ve EXPLAIN ANALYZE
-- Gerekce: "uyumu cok yuksek (>= 98) onerileri bul" gibi secici sorgular adherence_pct uzerinde filtreler.
-- Indeks olmadan tum completions taranir (Seq Scan); indeks satirlarin kucuk bir kismina dogrudan gider.
-- NOT: Tablo yalniz 1000 satir. PostgreSQL kucuk tabloda indeks olsa bile Seq Scan secebilir; bu normaldir.
-- Plani gormek icin ikinci EXPLAIN'den once SET enable_seqscan = off; calistir (sadece gosterim icin).

-- ADIM 1: Indeksten ONCE. Ciktiyi kaydet (Execution Time ve plan turu).
EXPLAIN ANALYZE
SELECT * FROM completions WHERE adherence_pct >= 98;

-- ADIM 2: Indeks olustur ve istatistikleri guncelle.
DROP INDEX IF EXISTS idx_completions_adherence;
CREATE INDEX idx_completions_adherence ON completions (adherence_pct);
ANALYZE completions;

-- ADIM 3: Indeksten SONRA. Ciktiyi kaydet, plan degisti mi karsilastir.
EXPLAIN ANALYZE
SELECT * FROM completions WHERE adherence_pct >= 98;

-- ADIM 4 (gerekirse): Plan hala Seq Scan ise, indeksin kullanilabildigini gostermek icin:
SET enable_seqscan = off;
EXPLAIN ANALYZE
SELECT * FROM completions WHERE adherence_pct >= 98;
RESET enable_seqscan;
