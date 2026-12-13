-- Oturum 6 | Ödev: bir hafta önceyle karşılaştırma
-- Bu dosyayı siz dolduruyorsunuz. Çalıştırma, terminalde depo kökünden:
--   bash oturumlar/06/spark.sh -f spark/kopru_haftalik.sql
-- Dosya kendi başına çalışır: ikinci kez çalıştığında aynı tabloyu verir.

-- Adım 1. lake.gold.kopru_haftalik tablosu
-- Kaynak: lake.gold.kopru_saatlik. Her köprü, gün ve saat için bir satır. Kolonlar:
--   kopru, tarih, saat, ort_arac  kaynak tablodaki gibi
--   gecen_hafta                   aynı köprüde, 7 gün önce, aynı saatteki ort_arac
--   fark                          ort_arac - gecen_hafta, bir ondalıkla
-- 7 gün önceki satırı olmayan satırlar tabloya girmez.
CREATE OR REPLACE TABLE lake.gold.kopru_haftalik
USING iceberg
AS
SELECT b.kopru,
       b.tarih,
       b.saat,
       b.ort_arac,
       o.ort_arac                        AS gecen_hafta,
       round(b.ort_arac - o.ort_arac, 1) AS fark
FROM lake.gold.kopru_saatlik b
JOIN lake.gold.kopru_saatlik o
  ON  o.kopru = b.kopru
  AND o.saat  = b.saat
  AND o.tarih = date_sub(b.tarih, 7);

-- Adım 2. Bakım ekibinin sorusu: gece 03.00'te trafiği haftadan haftaya en çok oynayan köprü
-- Her köprü için saat 3 satırlarında fark'ın mutlak değerinin ortalaması (abs), büyükten küçüğe.
SELECT kopru,
       round(avg(abs(fark)), 1) AS ort_mutlak_fark
FROM lake.gold.kopru_haftalik
WHERE saat = 3
GROUP BY kopru
ORDER BY ort_mutlak_fark DESC;

-- Performans notu. Her sorunun altındaki Cevap satırını doldurun; satırlar -- ile başlar.
-- 1. Spark Adım 1'deki join için hangi stratejiyi seçti? Planın hangi satırında gördünüz, neden bu stratejiyi seçti?
-- Cevap: Broadcast join. EXPLAIN çıktısında "BroadcastHashJoin [kopru, saat, date_sub(tarih, 7)], [kopru, saat, tarih], Inner, BuildRight" satırı ve onun altında "BroadcastExchange" satırı var; Exchange hashpartitioning ve Sort yok, yani shuffle olmadı. Spark bu stratejiyi seçti çünkü kaynak tablo lake.gold.kopru_saatlik yaklaşık 209 KB, varsayılan broadcast eşiği (spark.sql.autoBroadcastJoinThreshold, 10 MB) çok altında; tablonun bir kopyası her göreve gönderildi.
-- 2. lake.gold.kopru_haftalik kaç dosyadan oluşuyor? Bu tabloya partition ekler miydiniz? Neden?
-- Cevap: 1 dosya, 260,5 KB, 37.226 satır. Partition eklemezdim: tablonun tamamı tek bir küçük dosyaya sığıyor; partition ancak her parçada yüzlerce MB veri olduğunda kazandırır. Günlük partition yüzlerce birkaç KB'lık dosya üretirdi; Uygulama 4'te aynı karar ölçüldü (1 dosyaya karşı 343 dosya, Galata saat 3 yıllık sorgusu 0,46 sn'ye karşı 2,11 sn) ve compaction partition sınırını aşamadığı için 0 dosya birleştirdi.
-- 3. Adım 2'nin sonucuna göre bakım ekibi geçen haftanın gece trafiğine hangi köprüde en az güvenebilir?
-- Cevap: Yavuz Sultan Selim Köprüsü. Gece 03.00'te haftadan haftaya ortalama mutlak fark 13,1 araç; ardından Haliç 7,2, 15 Temmuz Şehitler 6,0, Fatih Sultan Mehmet 5,5, Galata 4,5. Galata'nın yaklaşık üç katı oynadığı için geçen haftanın sayısı bu köprüde iyi bir tahmin değil.