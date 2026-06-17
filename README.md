# Akıllı Enerji Tüketim Takip Sistemi

Bu proje Bulut Bilişim dersi **Proje 7: IoT ve Akıllı Şehir Uygulaması** için hazırlanmıştır.
Amaç, IoT cihazından gelen enerji tüketim verilerini AWS IoT Core üzerinden alıp Lambda ile işlemek, DynamoDB'ye kaydetmek ve S3 üzerinde yayınlanan basit web arayüzünde göstermektir.

## Kullanılan AWS servisleri

- **AWS IoT Core:** MQTT topic üzerinden cihaz verisi alma
- **AWS Lambda:** IoT verisini işleme ve API isteğine cevap verme
- **Amazon DynamoDB:** Ölçüm verilerini saklama
- **Amazon API Gateway:** Web sitesinin Lambda'dan veri çekmesi
- **Amazon S3 Static Website:** Frontend dosyalarını yayınlama

EC2 kullanılmaz. Proje, hocanın verdiği Proje 7 başlığındaki IoT Core ve Lambda yapısına göre düzenlenmiştir.

## Proje klasörleri

```text
backend/lambda_function.py       Lambda kodu
frontend/index.html              Web arayüzü
frontend/style.css               Arayüz tasarımı
frontend/app.js                  API'den veri çekme ve grafik çizme
frontend/config.js               API adresi
aimulator/device_simulator.py    IoT cihaz simülatörü
scripts/deploy.sh                AWS kurulum scripti
```

Not: Klasör adı `simulator`dır. Yukarıdaki listede yalnızca cihaz simülatörü anlatılmıştır.

## Kurulum öncesi gerekenler

Bilgisayarda şunlar kurulu olmalı:

1. AWS CLI
2. Python 3.10 veya üstü
3. Git Bash veya Linux/Mac terminali
4. AWS hesabında yetkili kullanıcı

AWS CLI ayarı:

```bash
aws configure
```

Bölge olarak örnek:

```bash
eu-central-1
```

## AWS'ye yükleme

Ana klasördeyken:

```bash
chmod +x scripts/deploy.sh
./scripts/deploy.sh
```

Script şunları otomatik oluşturur:

- DynamoDB tablosu
- Lambda fonksiyonu
- API Gateway endpointleri
- IoT Core topic rule
- IoT Thing, sertifika ve policy
- S3 statik web sitesi

Kurulum sonunda `DEPLOY_OUTPUT.txt` oluşur. İçinde site linki, API linki ve IoT endpoint bilgisi bulunur.

## IoT cihaz simülatörünü çalıştırma

Önce gerekli Python paketini kur:

```bash
pip install -r simulator/requirements.txt
```

Sonra `DEPLOY_OUTPUT.txt` içindeki IoT endpoint değerini kullanarak çalıştır:

```bash
python simulator/device_simulator.py \
  --endpoint IOT_ENDPOINT_BURAYA \
  --cert certs/device.pem.crt \
  --key certs/private.pem.key \
  --root-ca certs/AmazonRootCA1.pem \
  --device-id energy-device-01 \
  --count 30 \
  --interval 5
```

Simülatör her 5 saniyede bir MQTT mesajı gönderir. Veri akışı şöyledir:

```text
Python IoT Simülatörü -> AWS IoT Core -> IoT Rule -> Lambda -> DynamoDB -> API Gateway -> S3 Web Sitesi
```

## API endpointleri

```text
GET /readings
```

Son IoT ölçümlerini getirir.

```text
GET /stats
```

Toplam kayıt, toplam tüketim, ortalama güç ve son durum bilgisini getirir.

## Video çekerken anlatılacak kısa akış

1. Proje 7 başlığının IoT ve Akıllı Şehir uygulaması olduğunu söyle.
2. Bu projede enerji tüketim takip sistemi yapıldığını anlat.
3. AWS servislerini sırayla göster: IoT Core, Lambda, DynamoDB, API Gateway, S3.
4. Simülatörü çalıştır ve MQTT ile veri gönderildiğini göster.
5. DynamoDB tablosunda verinin oluştuğunu göster.
6. Web sitesinde grafik ve tabloya verilerin geldiğini göster.
7. Kodları kısaca gez: Lambda, frontend, simülatör.

## Önemli not

Bu proje gerçek fiziksel sayaç yerine Python ile yazılmış IoT cihaz simülatörü kullanır. Hocanın dosyasında “verilerinizi internet ortamından bulabilirsiniz” ve çalışmanın basit olabileceği belirtildiği için simülasyon kullanımı uygundur. Gerçek cihaz olsaydı aynı MQTT topic yapısı ile AWS IoT Core'a veri gönderecekti.
