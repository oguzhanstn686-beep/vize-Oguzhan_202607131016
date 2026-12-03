# Diyet Önerisi: Prompt Sürümlerinin A/B Karşılaştırması

BLP 105 / BLP 1005 Veritabanı Yönetim Sistemleri, Güz 2026, final projesi (PostgreSQL).

## Problem
Bir sağlık uygulamasının öneri motoru kullanıcılara diyet planı öneriyor. Önerinin açıklama metnini üreten promptun iki sürümü (v1, v2) var. **Ana soru:** v2 promptu, v1'e göre planı tamamlama (uyum) oranında anlamlı bir fark yaratıyor mu?

**Veri:** Kaggle "Diet Recommendations Dataset" (lisans CC0, 1000 satır, 20 sütun). Ham dosya: `data/raw/diet_recommendations_dataset.csv` (değiştirilmedi). Veri kartı: `data/README.md`.
Veride olmayan, **yapay üretilen** alanlar: prompt sürümü (Patient_ID çift ise v2, tek ise v1), öneri tarihi (2026-09-01 + ID mod 61 gün) ve `prompt_versions.params`. Bu nedenle sürüm farkı gerçek bir deney sonucu değildir; proje analiz ve veritabanı becerilerini gösterir.

## Veri Modeli

```mermaid
erDiagram
    prompt_versions ||--o{ recommendations : "uretir"
    patients ||--o{ recommendations : "alir"
    recommendations ||--o| completions : "sonuclanir"

    prompt_versions {
        int id PK
        text version_name UK
        timestamptz created_at
        jsonb params
    }
    patients {
        text patient_id PK
        int age
        text gender
        numeric weight_kg
        int height_cm
        numeric bmi
        text disease_type
        text severity
        text physical_activity_level
        int daily_caloric_intake
        numeric cholesterol_mg_dl
        int blood_pressure_mmhg
        numeric glucose_mg_dl
        text dietary_restrictions
        text allergies
        text preferred_cuisine
        numeric weekly_exercise_hours
    }
    recommendations {
        int id PK
        text patient_id FK
        int prompt_id FK
        text diet_type
        date recommended_at
    }
    completions {
        int id PK
        int recommendation_id FK
        numeric adherence_pct
        boolean is_completed
        numeric nutrient_imbalance_score
    }
```

- Bir prompt sürümü, sıfır veya çok öneri üretir; bir öneri, tam bir prompt sürümü tarafından üretilir (1-N).
- Bir hasta, sıfır veya çok öneri alır; bir öneri, tam bir hastaya aittir (1-N).
- Bir öneri, sıfır veya bir tamamlama kaydına sahiptir; bir tamamlama kaydı, tam bir öneriye aittir (1-1, `recommendation_id` UNIQUE).

### Normalizasyon notu
| Tablo | Neden ayrıldı | Form |
|---|---|---|
| `patients` | Yaş, kilo, hastalık gibi sütunları yalnızca `patient_id` belirler; öneri satırında tekrar ederdi (kısmi bağımlılık). | 2NF |
| `prompt_versions` | `id → prompt_id → version_name, params` zinciri geçişli bağımlılıktır; ayrılınca öneride yalnız `prompt_id` kalır. | 3NF |
| `recommendations` | Her hücre tek değer: `diet_type` tek tür, `recommended_at` tek tarih. Alerji sütununa liste yazılsaydı 1NF bozulurdu. | 1NF |
| `completions` | Tamamlama kaydı her öneride olmayabilir; ayrı tutmak "kayıt yok" ile "tamamlanmadı" farkını korur. | 3NF |

Ham veride `disease_type`, `dietary_restrictions` ve `allergies` sütunlarında "None" metni "yok" anlamındadır; `migrations/002_load_transform.sql` bunları `NULLIF` ile NULL'a çevirir.

## Kurulum (Neon veya yerel PostgreSQL)
SQL dosyalarını sırayla çalıştır (Neon'da SQL Editor'a yapıştır, yerelde `psql -f`):

1. `migrations/001_schema.sql` (tabloları ve kısıtları kurar)
2. `data/seed/diet_raw_1.sql` ... `diet_raw_4.sql` (ham CSV'yi `diet_raw` tablosuna yükler, 4 x 250 satır)
3. `migrations/002_load_transform.sql` (normalize tablolara aktarır; son sorgu 2, 1000, 1000, 1000 döndürmeli)

Yerel psql ile CSV yüklemek istersen `diet_raw_*.sql` yerine: `\copy diet_raw FROM 'data/raw/diet_recommendations_dataset.csv' CSV HEADER`

## Sorgu örnekleri
`sql/analiz.sql` içinde 10 sorgu var (JOIN, gruplama, alt sorgu, CTE). Örnek:

```sql
SELECT pv.version_name, COUNT(*) AS oneri_sayisi,
       ROUND(100.0 * SUM(CASE WHEN c.is_completed THEN 1 ELSE 0 END) / COUNT(*), 1) AS tamamlama_orani
FROM recommendations r
JOIN prompt_versions pv ON pv.id = r.prompt_id
JOIN completions c ON c.recommendation_id = r.id
GROUP BY pv.version_name ORDER BY pv.version_name;
```
Beklenen: v1 için 500 öneri, %58,6; v2 için 500 öneri, %59,8 (fark yapay atama nedeniyle küçüktür).

## Dosya haritası
| Konu | Dosya |
|---|---|
| Şema ve kısıtlar | `migrations/001_schema.sql` |
| Veri yükleme | `data/seed/`, `migrations/002_load_transform.sql` |
| 10 analiz sorgusu | `sql/analiz.sql` |
| İndeks ve EXPLAIN ANALYZE | `sql/indeks.sql` |
| Rol (salt-okunur) | `sql/roller.sql` |
| YZ bileşeni (jsonb) | `sql/yz-jsonb.sql` |
| Genişletme kartı K2 (view ve materialized view) | `genisletme/k2-raporlar.sql` |
| Genişletme kartı K5 (veri kalitesi) | `genisletme/k5-kalite.sql` |
| Rapor | `RAPOR.md` |

## Seçtiğim genişletme kartları
- **K2 Rapor katmanı:** 3 view ve 1 materialized view; view'in hemen, materialized view'in REFRESH sonrası değiştiği gösterildi.
- **K5 Veri kalitesi:** 3 ek kısıt, 5 bozuk satırın reddi ve 3 kalite sorgusu.

## Ne öğrendim
Ham veride boş görünen sütunların aslında “None” metni taşıdığını fark ettim; bunları NULL saymak yerine `NULLIF` ile çevirdim, yoksa hastalıksız hasta sayısını yanlış hesaplayacaktım. K2 demosunda view’in her sorguda güncel olduğunu, materialized view’in ise `REFRESH` yapılana kadar eski değeri tuttuğunu gördüm. Neyi farklı yapardım: prompt sürümünü ve tarihi yapay üretmek yerine gerçek bir A/B deney verisi arardım, çünkü şimdiki sürüm farkı (%58,6 ve %59,8) anlamlı bir sonuç değil, yalnızca analiz becerimi gösteriyor.

## Yapay zeka kullanım beyanı
Claude (Anthropic) şema, migration, sorgu, view, kısıt, jsonb SQL taslakları, ERD, normalizasyon notu ve README taslağı için kullanıldı. Ayrıntı: `AI_BEYAN.md`.
