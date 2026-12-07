.pager off
-- Uygulama 4: denetçinin sorusu. Aylık rapordaki 20.609.720 hangi tablolardan ve kolonlardan geçerek geldi?
-- Bu dosya OpenLineage olaylarını (dbt/target/openlineage.json) okur ve kolon_kokeni tablosunu kurar: her satırda
-- bir tablonun bir kolonu ve o kolonun geldiği tablo ile kolon durur. Dosya hazır, değiştirilmez.
-- Olayları dbt terminalindeki iki komut üretir: dbt-core build ve python ../lab/lineage.py.

-- Olaylar: dbt'nin her model ve test için yazdığı başlangıç (START) ve bitiş (COMPLETE) olayları
CREATE OR REPLACE VIEW lineage_olay AS
SELECT * FROM read_json('dbt/target/openlineage.json', columns = {
    eventType: 'VARCHAR',
    eventTime: 'TIMESTAMPTZ',
    job: 'STRUCT(namespace VARCHAR, name VARCHAR)',
    inputs: 'STRUCT(namespace VARCHAR, name VARCHAR)[]',
    outputs: 'STRUCT(namespace VARCHAR, name VARCHAR, facets STRUCT(columnLineage STRUCT(fields MAP(VARCHAR, STRUCT(inputFields STRUCT(name VARCHAR, field VARCHAR)[])))))[]'
});

-- kolon_kokeni: bitiş olaylarındaki kolon lineage'ı; her kolon ve kaynağı için bir satır
CREATE OR REPLACE VIEW kolon_kokeni AS
WITH cikti AS (SELECT unnest(outputs) AS c FROM lineage_olay WHERE eventType = 'COMPLETE'),
     kolon AS (SELECT c.name AS tablo, unnest(map_entries(c.facets.columnLineage.fields)) AS k FROM cikti)
SELECT DISTINCT tablo, k.key AS kolon, g.name AS kaynak_tablo, g.field AS kaynak_kolon
FROM kolon, unnest(k.value.inputFields) AS t(g);

-- Örnek: hat boyutunun guzergah kolonu nereden geliyor? Uygulamanın sorgusu bu kalıpla yazılır.
SELECT * FROM kolon_kokeni WHERE tablo = 'lake.gold.dim_hat' AND kolon = 'guzergah';

-- ===== Uygulama 4: geriye doğru, rapordan kaynağa =====
-- 1. halka: rapordaki sayı
SELECT * FROM kolon_kokeni WHERE tablo = 'lake.gold.hat_aylik' AND kolon = 'yolculuk';
-- 2. halka: 1. sorgunun kaynağı
SELECT * FROM kolon_kokeni WHERE tablo = 'lake.gold.fact_hat_gunluk' AND kolon = 'yolculuk';
-- 3. halka: 2. sorgunun kaynağı
SELECT * FROM kolon_kokeni WHERE tablo = 'lake.silver.toplu_ulasim' AND kolon = 'number_of_passage';
-- 4. halka: boş dönmeli; bronze bir source, dbt kurmadığı için olayı yok. Zincirin en altı burası.
SELECT * FROM kolon_kokeni WHERE tablo = 'lake.bronze.toplu_ulasim' AND kolon = 'number_of_passage';

-- Aynı zincir tek sorguda: WITH RECURSIVE her adımda bir önceki sonucun kaynağını arar, kaynak bitince durur
WITH RECURSIVE zincir AS (
    SELECT 1 AS adim, tablo, kolon, kaynak_tablo, kaynak_kolon
    FROM kolon_kokeni WHERE tablo = 'lake.gold.hat_aylik' AND kolon = 'yolculuk'
    UNION ALL
    SELECT z.adim + 1, k.tablo, k.kolon, k.kaynak_tablo, k.kaynak_kolon
    FROM zincir z JOIN kolon_kokeni k ON k.tablo = z.kaynak_tablo AND k.kolon = z.kaynak_kolon
)
SELECT * FROM zincir ORDER BY adim;

-- ===== İleri görev: ileriye doğru, silver'daki yolculuk kolonu değişirse kim etkilenir =====
SELECT tablo, kolon FROM kolon_kokeni
WHERE kaynak_tablo = 'lake.silver.toplu_ulasim' AND kaynak_kolon = 'number_of_passage';

-- Dolaylı etkilenenler de dahil, tek sorguda
WITH RECURSIVE etki AS (
    SELECT 1 AS adim, tablo, kolon FROM kolon_kokeni
    WHERE kaynak_tablo = 'lake.silver.toplu_ulasim' AND kaynak_kolon = 'number_of_passage'
    UNION ALL
    SELECT e.adim + 1, k.tablo, k.kolon
    FROM etki e JOIN kolon_kokeni k ON k.kaynak_tablo = e.tablo AND k.kaynak_kolon = e.kolon
)
SELECT DISTINCT adim, tablo, kolon FROM etki ORDER BY adim, tablo;