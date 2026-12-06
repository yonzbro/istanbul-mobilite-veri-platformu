.pager off
-- Oturum 4 | Uygulama 1: Şubat trafik dosyasını tekrar çalıştırılabilir yüklemek
-- 1. ① ve ② numaralı yorumların altına birer ifade yazın. Kalıp Blok 1 örneklerinin 4. örneğinde.
-- 2. Dosyayı kaydedin: Ctrl+S
-- 3. DuckDB'de iki kez çalıştırın: .read oturumlar/04/u4_1_trafik_subat.sql
-- Sonuç trafik bronze tablosundaki dosyaları, satır ve yükleme sayılarıyla gösterir. İkinci çalıştırmadan sonra Şubat
-- satırını sohbete yazın.
-- Bir ifade hata verirse dosyanın kalanı çalışmaz ve işlem açık kalır. DuckDB'de önce ROLLBACK; yazın, sonra ifadeyi
-- düzeltip dosyayı yeniden çalıştırın.

BEGIN;

-- ① Eski Şubat satırlarını sil
DELETE FROM lake.bronze.trafik
WHERE _kaynak_dosya = 'trafik_2024_02.csv.gz';

-- ② Şubat dosyasını yükle
INSERT INTO lake.bronze.trafik
SELECT * EXCLUDE (filename),
       parse_filename(filename) AS _kaynak_dosya,
       now() AS _yukleme_zamani
FROM read_csv('veri/trafik_2024_02.csv.gz', filename = true);

COMMIT;

-- Kontrol 1: dosya başına satır ve yükleme sayısı
SELECT _kaynak_dosya, count(*) AS satir, count(DISTINCT _yukleme_zamani) AS yukleme
FROM lake.bronze.trafik
GROUP BY ALL
ORDER BY _kaynak_dosya;

-- Kontrol 2: kaynak dosyadaki satır sayısı. Tablodaki Şubat satırlarıyla aynı olmalı.
SELECT count(*) AS kaynak_subat FROM read_csv('veri/trafik_2024_02.csv.gz');

BEGIN;

-- ③ Eski Mart satırlarını sil
DELETE FROM lake.bronze.trafik
WHERE _kaynak_dosya = 'trafik_2024_03.csv.gz';

-- ④ Mart dosyasını yükle
INSERT INTO lake.bronze.trafik
SELECT * EXCLUDE (filename),
       parse_filename(filename) AS _kaynak_dosya,
       now() AS _yukleme_zamani
FROM read_csv('veri/trafik_2024_03.csv.gz', filename = true);

COMMIT;

SELECT count(*) AS kaynak_mart FROM read_csv('veri/trafik_2024_03.csv.gz');
