# Kurulum Kılavuzu

Bu kılavuz, `pg18.7-tr-casefold-win64.zip` paketini bir Windows sunucusuna kurmayı ve mevcut
veritabanını bu derlemeye taşımayı anlatır. Kaynaktan derlemek için README → "Kaynaktan derleme".

Önce hangi yoldan gideceğinizi seçin:

| Şu an elinizde ne var? | Yol | Kesinti |
|---|---|---|
| Yamalı PostgreSQL 14 (`IASDB_3.0.0`) | **A — `pg_upgrade`** (önerilen) | Dakikalar (veri boyutuna bağlı) |
| Standart (yamasız) PostgreSQL, herhangi bir sürüm | **B — `pg_dump` / `pg_restore`** | Saatler (veri boyutuna bağlı) |
| Hiçbir şey, yeni kurulum | **C — Sıfırdan** | — |

> Bu derleme üretimde **A yoluyla** devreye alındı: yamalı PostgreSQL 14'ten `pg_upgrade`
> kopyalama kipiyle, eski küme bozulmadan, yaklaşık 17 dakikalık kesintiyle. O geçişte indeks
> yeniden kurulumu (A5.8) **yapılmamıştı** ve `pg_amcheck` sonradan çok sayıda sıralama hatası
> buldu. Aynı gün `reindexdb --concurrently` ile, uygulama durdurulmadan düzeltildi; tekrar
> çalıştırılan `pg_amcheck` temiz çıktı. A5.8'i atlamayın.

---

## 0. Her yol için ortak hazırlık

1. **Visual C++ 2015–2022 Yeniden Dağıtılabilir Paketi (x64)** kurulu olmalı. `postgres.exe`
   `VCRUNTIME140.dll` ister. Bu dosya pakette yoktur. Kurulu değilse programlar hiç açılmaz.
   Microsoft'un resmî sayfasından `vc_redist.x64.exe` indirilir.
2. Paketin bütünlüğünü doğrulayın:
   ```powershell
   Get-FileHash .\pg18.7-tr-casefold-win64.zip -Algorithm SHA256
   # RELEASE_NOTES.md'deki değerle aynı olmalı
   ```
3. Paketi açın. Zip'in içinde `pg18\` klasörü vardır. Örnekte hedef `C:\pg18`:
   ```powershell
   Expand-Archive .\pg18.7-tr-casefold-win64.zip -DestinationPath C:\
   C:\pg18\bin\postgres.exe --version        # postgres (PostgreSQL) 18.7
   ```
   Bu komut hata verirse 1. maddeye dönün.
4. Bütün işlemleri **yönetici PowerShell** ile yapın (`pg_ctl register` servis kaydı ister).

---

## A. Yamalı PostgreSQL 14'ten geçiş (`pg_upgrade`)

Eşitlik (`=`) iki derlemede aynıdır, ama **indeks sıralaması aynı değildir**: eski derleme
harf büyüklüğünü ve `-` gibi noktalama işaretlerini sıralamada farklı ele alır. `pg_upgrade`
veri dosyalarını hızlıca taşır, fakat **metin kolonlu bütün indeksler geçişten hemen sonra
yeniden kurulmalıdır** (A5.8). Bu adım atlanırsa indeksli aramalar var olan kaydı bulamayabilir
ve tekillik denetimi çalışmayabilir. Örnek yollar:

| | Eski (14) | Yeni (18.7) |
|---|---|---|
| Program | `C:\eski\bin` | `C:\pg18\bin` |
| Veri | `C:\eski\data` | `D:\pg18data` |
| Port | 5432 | geçişte 5433, sonra 5432 |

### A1. Eski kümeden üç bilgiyi okuyun

```sql
SELECT rolname FROM pg_roles WHERE oid = 10;           -- kurulum kullanıcısı
SHOW data_checksums;                                   -- genellikle off
SELECT datname, datcollate, pg_encoding_to_char(encoding)
  FROM pg_database WHERE datname NOT LIKE 'template%'; -- yerel ayar, kodlama
```

`pg_upgrade` bu üçünün yeni kümede **aynı** olmasını ister. En sık yapılan hata, kurulum
kullanıcısı yerine uygulamanın günlük bağlantı kullanıcısıyla kurmaktır. Bu durumda
*"database user … is not the install user"* hatası alınır.

### A2. Yeni kümeyi kurun

```powershell
# <kurucu>: A1'deki oid 10 kullanıcısı.  tr-TR / UTF8: A1'deki değerler.
C:\pg18\bin\initdb.exe -D D:\pg18data -U <kurucu> -W -E UTF8 --locale=tr-TR --no-data-checksums
```

- `--no-data-checksums` **şart**. PostgreSQL 18'de checksum öntanımlı açık geliyor, eski
  kümede genellikle kapalı. İkisi farklıysa `pg_upgrade` durur. İsterseniz geçişten sonra
  `pg_checksums --enable` ile açabilirsiniz (küme kapalıyken).
- Yeni kümenin `postgresql.conf`'unda `port = 5433` yapın.

### A3. Eski ayarları taşıyın

`pg_upgrade` yapılandırma dosyalarını **taşımaz**:

- `pg_hba.conf`: eskisini kopyalayın.
- `postgresql.conf`: en az `max_connections`, `shared_buffers`, `effective_cache_size`,
  `work_mem`, `maintenance_work_mem`, `max_locks_per_transaction`, `listen_addresses` ve
  `logging_collector` / `log_*` değerlerini eskisinden alın. Bilerek değiştirmediğiniz hiçbir
  ayarı yeni öntanımlıya bırakmayın.
- `default_toast_compression = pglz` bırakın. **lz4 ile yazılmış veri 14'te okunamaz**;
  geri dönüş kapısı açık kalsın diye geçiş kesinleşene kadar pglz kalmalı.

### A4. Ön denetim (eski küme çalışırken, kesinti yok)

```powershell
$env:PGHOSTADDR = "127.0.0.1"      # Windows'ta localhost ::1'e gidip bağlantı reddedilebiliyor
$env:PGPASSWORD = "<kurucu parolası>"
mkdir D:\pg18_gecis; cd D:\pg18_gecis   # pg_upgrade günlüklerini bulunduğu klasöre yazar
C:\pg18\bin\pg_upgrade.exe --check `
  --old-bindir C:\eski\bin   --new-bindir C:\pg18\bin `
  --old-datadir C:\eski\data --new-datadir D:\pg18data `
  --username <kurucu> --old-port 5432 --new-port 5433
```

Son satır `*Clusters are compatible*` olmalı. Değilse geçiş gecesine kalmadan şimdi düzeltin.

### A5. Geçiş gecesi

1. Uygulamayı ve uygulama sunucusunu durdurun (açık bağlantı kalmasın).
2. **Taze bir mantıksal yedek alın** (eski programlarla), ayrıca rolleri:
   ```powershell
   C:\eski\bin\pg_dump.exe -U <kurucu> -Fc -f D:\yedek\<veritabanı>.dump <veritabanı>
   C:\eski\bin\pg_dumpall.exe -U <kurucu> -g -f D:\yedek\roller.sql
   ```
3. Eski servisi durdurun.
4. Yükseltme. `--link` **kullanmayın**; kopyalama kipi eski kümeye dokunmaz, geri dönüşü
   tek adım yapar (diskte veri boyutu kadar boş yer gerekir).
   ```powershell
   C:\pg18\bin\pg_upgrade.exe `
     --old-bindir C:\eski\bin   --new-bindir C:\pg18\bin `
     --old-datadir C:\eski\data --new-datadir D:\pg18data `
     --username <kurucu> --old-port 5432 --new-port 5433 --jobs 4
   ```
   `--jobs` için çekirdek sayısını verin.
5. Portları takaslayın: eski kümenin `postgresql.conf`'una `port = 5433`, yeni kümeninkine
   `port = 5432`. Böylece **hiçbir uygulamanın bağlantı ayarı değişmez**.
6. Yeni kümeyi servis yapın ve başlatın. Eski servisi **elle başlatma** kipine alın:
   ```powershell
   C:\pg18\bin\pg_ctl.exe register -N pg18 -D D:\pg18data -S auto
   Start-Service pg18
   Set-Service <eski servis adı> -StartupType Manual
   ```
   > `pg_ctl register`'ı zamanlanmış görev (SYSTEM) içinden çalıştırmayın; orada hata
   > vermeden başarısız olabiliyor. Yönetici oturumunda çalıştırın ve `Get-Service pg18`
   > ile kaydın oluştuğunu görün.
7. İstatistikleri toplayın (`pg_upgrade` 14'ten istatistik taşımaz):
   ```powershell
   C:\pg18\bin\vacuumdb.exe -U <kurucu> --all --analyze-in-stages
   ```
8. **İndeksleri yeniden kurun — ZORUNLU.** Eski derlemenin kurduğu metin indeksleri yeni
   sıralamayla uyuşmaz (üretimde `pg_amcheck` yüzlerce indekste *"item order invariant
   violated"* buldu). Her veritabanı için, tercihen uygulama durmuşken:
   ```powershell
   C:\pg18\bin\reindexdb.exe --host=127.0.0.1 --username=<kurucu> --dbname=<veritabanı> --jobs=4
   ```
   Uygulamayı durduramıyorsanız `--concurrently` ekleyin (daha yavaş, okuma/yazmayı
   kilitlemez). Ardından denetleyin; çıktı **boş** olmalı:
   ```powershell
   C:\pg18\bin\pg_amcheck.exe --host=127.0.0.1 --username=<kurucu> --all --install-missing --jobs=4
   ```
   Seçenekleri `=` ile yazın. Windows derlemesinde boşlukla ayrılmış bir değer veritabanı adı
   sanılabiliyor; bu durumda *"cannot specify a database name with --all"* hatası alınır.
   Yeniden kurulumda tekillik hatası çıkarsa, yalnız harf büyüklüğüyle ayrışan çift kayıt
   vardır; B1'deki sorguyla bulun.
9. `test\dogrulama.sql`'i çalıştırın (aşağıda), uygulamayı başlatıp giriş yapın ve kritik
   ekranları deneyin.
10. `pg_upgrade`'in ürettiği `delete_old_cluster.bat`'ı **çalıştırmayın**. Geri dönüş süresi
    boyunca eski küme yerinde kalmalı.

### A6. Geçişten sonra unutulanlar

- **Yedek betikleri:** `pg_dump` / `pg_restore` çağıran her betikte tam yol yeni programa
  çevrilmeli (`C:\pg18\bin\pg_dump.exe`). 14'ün `pg_dump`'ı 18 sunucusuna bağlanmaz; 14'ün
  `pg_restore`'u 18'in döküm dosyasını okuyamaz. Yol vermeden çağıran betikler PATH'teki eski
  programı bulur, PATH de güncellenmeli.
- Sıkıştırmaya geçerseniz (`pg_dump -Z zstd`), yedek boyutu için bir alt eşik denetimi varsa
  eşiği düşürün; yoksa sağlam yedek "küçük" diye reddedilir.
- İlk gece yedeğinin gerçekten oluştuğunu dosya boyutuyla doğrulayın.

### A7. Geri dönüş

Kopyalama kipi kullanıldığı için eski küme olduğu gibi duruyor:

1. Yeni servisi durdurun (`Stop-Service pg18`, `Set-Service pg18 -StartupType Manual`).
2. Eski `postgresql.conf`'tan `port = 5433` satırını silin.
3. Eski servisi otomatik yapıp başlatın.

Geçişten sonra yeni kümeye yazılan veriler eski kümede **yoktur**. Onları 18'den 14'e ayrıca
taşımak gerekir: düz metin döküm (`pg_dump -Fp`) ile. 14'ün `pg_restore`'u 18 arşivlerini
okumaz. Dökümün başındaki `\restrict` / `SET transaction_timeout` ve sonundaki `\unrestrict`
satırları 14'te hata verir; zararsızdır, silinebilir.

---

## B. Standart PostgreSQL'den geçiş (`pg_dump` / `pg_restore`)

Standart PostgreSQL harf duyarlıdır. Mevcut indeksler bu derlemenin sıralamasıyla uyumsuz
olduğundan **`pg_upgrade` kullanılamaz**; veri döküp yeniden yüklenir ve indeksler yeni
kuralla kurulur.

1. **Önce çakışmaları bulun.** Eski veritabanında yalnız harf büyüklüğüyle ayrışan tekil
   değerler (`KESIM1` / `kesim1` / `KESİM1`) varsa, yeni kümede tekil indeks kurulamaz ve
   `pg_restore` o indekste durur. Her tekil metin indeksi için:
   ```sql
   SELECT lower(translate(kolon, 'İIı', 'iii')) AS anahtar, count(*)
     FROM tablo GROUP BY 1 HAVING count(*) > 1;
   ```
   Bulunanları geçişten önce uygulama tarafında temizleyin.
2. Yeni kümeyi kurun (A2'deki `initdb`; `--no-data-checksums` burada gerekmez).
3. Rolleri ve veriyi taşıyın:
   ```powershell
   C:\pg18\bin\pg_dumpall.exe -h <eski> -U postgres -g -f roller.sql
   C:\pg18\bin\pg_dump.exe   -h <eski> -U postgres -Fd -j 4 -Z zstd -f dokum <veritabanı>
   C:\pg18\bin\psql.exe      -U postgres -f roller.sql
   C:\pg18\bin\createdb.exe  -U postgres -O <sahip> <veritabanı>
   C:\pg18\bin\pg_restore.exe -U postgres -d <veritabanı> -j 4 dokum
   C:\pg18\bin\vacuumdb.exe  -U postgres -d <veritabanı> --analyze-in-stages
   ```
   Dökümü yeni (18.7) `pg_dump`'la almak en sorunsuz yoldur.
4. `pg_restore` hata listesinde `could not create unique index` varsa 1. adıma dönün.

---

## C. Sıfırdan kurulum

```powershell
C:\pg18\bin\initdb.exe -D D:\pg18data -U postgres -W -E UTF8 --locale=tr-TR
C:\pg18\bin\pg_ctl.exe register -N pg18 -D D:\pg18data -S auto
Start-Service pg18
```

Yeni kümede veri sayfası doğrulaması (checksum) açık gelir, açık bırakın. Ağdan erişim için
`postgresql.conf` → `listen_addresses` ve `pg_hba.conf`'a yalnız gereken ağları
`scram-sha-256` ile ekleyin.

---

## Doğrulama (her yolun sonunda)

```powershell
C:\pg18\bin\psql.exe -X -U <kullanıcı> -d <veritabanı> -f test\dogrulama.sql
```

`sonuc` sütunu her satırda `beklenen` ile aynı olmalı ve son satırda
`TAMAM: kesim1 tekillik ihlali verdi` yazmalı. Test yalnız geçici tablo kullanır, veriye
dokunmaz.

## Sorun giderme

| Belirti | Sebep / çözüm |
|---|---|
| `postgres.exe` açılmıyor, `VCRUNTIME140.dll bulunamadı` | Visual C++ 2015–2022 x64 paketini kurun (0.1). |
| `database user "…" is not the install user` | Yeni küme oid 10 kullanıcısıyla kurulmamış. A1 → A2'yi o kullanıcıyla tekrarlayın. |
| `old cluster does not use data checksums but the new one does` | `initdb`'ye `--no-data-checksums` verin. |
| `When checking a live server, the old and new port numbers must be different` | `--old-port` ve `--new-port`'u farklı verin. |
| `pg_upgrade` bağlanamıyor, `::1` / `localhost` hatası | `$env:PGHOSTADDR = "127.0.0.1"`. |
| `pg_ctl register` sonrası servis yok | Yönetici oturumunda yeniden çalıştırın; zamanlanmış görevden değil. |
| `pg_restore: … could not create unique index` (B yolu) | Harf büyüklüğüyle ayrışan çift kayıt var; B1. |
| `this build does not support compression with gzip` | Eski (sıkıştırmasız) bir `pg_dump` çalışıyor; betikteki yolu `C:\pg18\bin` yapın. |
| Gece yedeği oluşmadı veya çok küçük | Betik PATH'teki eski `pg_dump`'ı çağırıyor ya da boyut eşiği sıkıştırmadan önceki değerde. A6. |
| Geçişten sonra ilk saatlerde sorgular yavaş | `vacuumdb --analyze-in-stages` çalıştırılmamış (A5.7). |
