-- Adım 1: Tipli görünüm (1 ve 2 Şubat klasörleri)
CREATE OR REPLACE VIEW trafik_api AS
SELECT r.DATE_TIME::TIMESTAMP AS DATE_TIME,
       r.GEOHASH,
       r.LATITUDE::DOUBLE AS LATITUDE,
       r.LONGITUDE::DOUBLE AS LONGITUDE,
       r.MINIMUM_SPEED::BIGINT AS MINIMUM_SPEED,
       r.MAXIMUM_SPEED::BIGINT AS MAXIMUM_SPEED,
       r.AVERAGE_SPEED::BIGINT AS AVERAGE_SPEED,
       r.NUMBER_OF_VEHICLES::BIGINT AS NUMBER_OF_VEHICLES,
       parse_filename(filename) AS _kaynak_dosya,
       strptime(left(parse_filename(filename), 16), '%Y-%m-%dT%H-%M') AS _cekim_zamani
FROM (SELECT unnest(result.records) AS r, filename
      FROM read_json('veri/api/trafik_*_subat/*.json', filename = true));

-- Adım 2: Silver tablosu (yoksa kurulur, asla silinmez)
CREATE TABLE IF NOT EXISTS lake.silver.trafik AS
SELECT * FROM trafik_api WHERE false;

-- Adım 3: Ocak backfill (bronze -> silver, MERGE)
MERGE INTO lake.silver.trafik AS h
USING (SELECT * EXCLUDE (_yukleme_zamani),
              _yukleme_zamani::TIMESTAMP AS _cekim_zamani
       FROM lake.bronze.trafik
       WHERE _kaynak_dosya = 'trafik_2024_01.csv.gz'
       QUALIFY row_number() OVER (PARTITION BY DATE_TIME, GEOHASH
                                  ORDER BY _yukleme_zamani DESC) = 1) AS k
ON h.DATE_TIME = k.DATE_TIME AND h.GEOHASH = k.GEOHASH
WHEN MATCHED AND k._cekim_zamani > h._cekim_zamani THEN UPDATE BY NAME
WHEN NOT MATCHED THEN INSERT BY NAME;

-- Adım 4: API kayıtları (1 ve 2 Şubat)
MERGE INTO lake.silver.trafik AS h
USING (SELECT * FROM trafik_api
       QUALIFY row_number() OVER (PARTITION BY DATE_TIME, GEOHASH
                                  ORDER BY _cekim_zamani DESC) = 1) AS k
ON h.DATE_TIME = k.DATE_TIME AND h.GEOHASH = k.GEOHASH
WHEN MATCHED AND k._cekim_zamani > h._cekim_zamani THEN UPDATE BY NAME
WHEN NOT MATCHED THEN INSERT BY NAME;

-- Adım 5: Kontrol sorguları
SELECT CASE WHEN DATE_TIME < TIMESTAMP '2024-02-01' THEN 'Ocak'
            ELSE day(DATE_TIME) || ' Şubat' END AS donem,
       count(*) AS satir,
       sum(NUMBER_OF_VEHICLES) AS arac
FROM lake.silver.trafik
GROUP BY ALL
ORDER BY min(DATE_TIME);

SELECT count(*) AS snapshot FROM iceberg_snapshots('lake.silver.trafik');

-- 40 çift ölçüm
SELECT DATE_TIME, GEOHASH, count(*) AS kez
FROM trafik_api
GROUP BY ALL
HAVING count(DISTINCT _kaynak_dosya) > 1
   AND count(*) > 1
   AND min(_cekim_zamani) = max(_cekim_zamani);

-- hangi dosyalarda duruyorlar
SELECT _kaynak_dosya, count(*) AS kayit
FROM (SELECT * FROM trafik_api
      QUALIFY count(*) OVER (PARTITION BY DATE_TIME, GEOHASH, _cekim_zamani) > 1)
GROUP BY ALL
ORDER BY 1;