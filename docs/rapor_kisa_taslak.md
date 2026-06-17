# Akıllı Enerji Tüketim Takip Sistemi - Rapor Taslağı

## 1. Giriş
Bu projede AWS üzerinde çalışan IoT tabanlı bir akıllı enerji tüketim takip sistemi geliştirilmiştir. Sistem, IoT cihazından gelen elektrik tüketim verilerini AWS IoT Core ile almakta, AWS Lambda ile işlemekte, DynamoDB üzerinde saklamakta ve web arayüzünde görselleştirmektedir.

## 2. Projenin Amacı
Projenin amacı, enerji tüketim değerlerinin bulut ortamında toplanması, saklanması, analiz edilmesi ve kullanıcıya anlaşılır bir web paneli üzerinden sunulmasıdır.

## 3. Kullanılan Teknolojiler
AWS IoT Core, AWS Lambda, Amazon DynamoDB, Amazon API Gateway, Amazon S3, Python, HTML, CSS ve JavaScript kullanılmıştır.

## 4. Sistem Mimarisi
Veri akışı şu şekildedir: IoT cihaz simülatörü MQTT protokolü ile AWS IoT Core'a veri gönderir. IoT Core topic rule, gelen veriyi Lambda fonksiyonuna iletir. Lambda fonksiyonu veriyi DynamoDB tablosuna kaydeder. Web arayüzü API Gateway üzerinden Lambda'ya bağlanarak verileri çeker ve kullanıcıya gösterir.

## 5. Sonuç
Proje sonunda IoT verisinin bulut ortamında alınması, işlenmesi, saklanması ve görselleştirilmesi sağlanmıştır. Sistem basit tutulmuş ancak IoT Core, Lambda ve bulut tabanlı veri yönetimi gibi temel bulut bilişim kavramlarını içerecek şekilde hazırlanmıştır.
