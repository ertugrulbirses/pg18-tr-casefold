# pg18-tr-casefold

**PostgreSQL 18.7 — harf duyarsız metin karşılaştırmalı (Türkçe İ/ı dahil) derleme yaması**

Bazı eski kurumsal uygulamalar, metin karşılaştırmasının büyük/küçük harf ayırmadığı yamalı bir
PostgreSQL 14 derlemesiyle (`IASDB_3.0.0`) dağıtılır. Standart PostgreSQL'e geçildiğinde
`'A' = 'a'` yanlış döner; sorgular eksik sonuç verir, tekillik indeksleri farklı davranır.
Bu yama aynı davranışı **PostgreSQL 18.7** üzerinde yeniden kurar. Böylece veritabanı güncel,
desteklenen bir sürüme taşınabilir.

> Bu proje bağımsızdır; herhangi bir ERP üreticisiyle bağlantısı yoktur. Üreticiye ait hiçbir
> ikili dosya, şema veya kod içermez. Yalnızca PostgreSQL kaynağına uygulanan yamayı, derleme
> betiklerini ve doğrulama testini içerir.

## Bu ne işe yarar?

- PostgreSQL 14'e bağlı kalmış bir uygulama veritabanını **18.7'ye** taşımak.
- Uygulama koduna dokunmadan eski harf duyarsız davranışı korumak.
- Gece yedekleri için **zlib / zstd / lz4** sıkıştırmalı `pg_dump` / `pg_basebackup`.

Üretimde kullanılıyor: 28.11.2026'dan beri bir ERP veritabanı bu derlemeyle
çalışıyor.

## 14'ten 18.7'ye geçince ne kazanılır?

PostgreSQL 14'ün topluluk desteği **Kasım 2026'da bitiyor**; bundan sonra güvenlik ve hata
yaması çıkmıyor. 18'in desteği **Kasım 2030'a** kadar sürüyor. Aradaki dört ana sürümle (15, 16,
17, 18) gelen ve bu derlemede **çalıştığı doğrulanan** başlıca yenilikler aşağıda. "Açmak için"
sütunu boşsa özellik kendiliğinden devrede.

### Yedekleme ve geri dönüş

| Yetenek | Sürüm | Ne sağlar? | Açmak için |
|---|---|---|---|
| **Artırımlı yedek** — `pg_basebackup --incremental` | 17 | Her gece tam yedek yerine yalnız değişen blokları alır; yedek süresi ve diski çok küçülür. | `summarize_wal = on` |
| **`pg_combinebackup`** | 17 | Tam yedek + artırımlıları tek, açılabilir bir yedeğe birleştirir; geri dönüş tek komut. | |
| **`pg_walsummary`** | 17 | Artırımlı zincirin hangi blokları kapsadığını gösterir (denetim için). | |
| **zstd / lz4 sıkıştırmalı `pg_dump`** (`-Z zstd`) | 16 | gzip'ten hem hızlı hem küçük mantıksal yedek; `-j` ile paralel. | |
| **`pg_basebackup --compress=server-zstd`** | 15 | Fiziksel yedek sunucuda sıkıştırılıp çıkar; ağ ve disk tasarrufu. | |
| **`pg_dump --filter`** | 17 | Tablo/şema seçimini dosyadan okur; ör. büyük arşiv tablolarını gece yedeğinden ayırmak. | |
| **WAL sıkıştırma** (`zstd` / `lz4`) | 15 | Daha az WAL, daha küçük arşiv, daha hızlı yedek. | `wal_compression = zstd` |
| **lz4 TOAST sıkıştırma** | 14+ | Büyük metin/XML/JSON kolonlarında pglz'den çok daha hızlı sıkıştırma/açma. | `default_toast_compression = lz4` |
| **Veri sağlama toplamı (checksum) öntanımlı** | 18 | Yeni kümelerde `initdb` disk bozulmasını sessiz bırakmaz, okurken yakalar. | Eski küme: `pg_checksums --enable` (kapalıyken) |
| **`pg_createsubscriber`** | 17 | Fiziksel yedek sunucusunu tek komutla mantıksal kopyaya çevirir; raporlama sunucusu kurmak kolaylaşır. | |
| **Mantıksal çoğaltmada failover slot** | 17 | Yedek sunucuya geçişte mantıksal çoğaltma kopmaz. | |

Artırımlı yedek örneği (Windows):

```powershell
# postgresql.conf:  summarize_wal = on    (pg_ctl reload yeterli)
pg_basebackup -D D:\yedek\tam_pazar --checkpoint=fast
pg_basebackup -D D:\yedek\art_pazartesi --incremental=D:\yedek\tam_pazar\backup_manifest
pg_basebackup -D D:\yedek\art_sali      --incremental=D:\yedek\art_pazartesi\backup_manifest
# Geri dönüş: tam + artırımlıları sırayla birleştir
pg_combinebackup D:\yedek\tam_pazar D:\yedek\art_pazartesi D:\yedek\art_sali -o D:\geri_donus
```

> Artırımlı zincir için düz klasör biçimi (`-Fp`, öntanımlı) kullanın; `pg_combinebackup`
> tar yedekleri doğrudan okumaz.

### Performans

| Yetenek | Sürüm | Ne sağlar? |
|---|---|---|
| **Asenkron G/Ç** (`io_method = worker`) | 18 | Sıralı tarama, VACUUM ve bitmap taramada okumalar paralel; büyük raporlarda belirgin hız. Windows'ta `worker` çalışır, öntanımlı açık. |
| **Akışlı G/Ç** (streaming I/O) | 17 | Sıralı taramalar ve ANALYZE okumaları toplu yapar. |
| **B-tree skip scan** | 18 | Çok kolonlu indeksin ilk kolonu sorguda yoksa da indeks kullanılır (ör. `(a, b)` indeksinde yalnız `b` ile arama). |
| **`IN (...)` listeleri** | 17 | B-tree indekste uzun `IN` listeleri tek taramada çözülür. |
| **Yeni VACUUM bellek yapısı** | 17 | VACUUM çok daha az bellekle, daha az turda biter; büyük tablolarda bakım kısalır. |
| **Paralel hash FULL / RIGHT JOIN** | 16 | Büyük birleştirmeler çok çekirdek kullanır. |
| **Paralel `SELECT DISTINCT`**, hızlı sıralama | 15 | Rapor ve gruplamalarda hız. |
| **Toplu yükleme** (`COPY`) | 16 | Tablo büyütme daha az kilitle; çok bağlantılı yüklemede hız. |
| **Paralel GIN indeks kurma** | 18 | Tam metin / JSON indeksleri daha hızlı kurulur. |
| **`pg_upgrade` istatistikleri korur** | 18 | Sonraki ana sürüm yükseltmesinde ilk saatlerdeki yavaşlık olmaz. (14'ten bu derlemeye geçişte `pg_upgrade` kullanılmaz; 18'den sonrası için geçerli.) |

### İzleme ve bakım

| Yetenek | Sürüm | Ne sağlar? |
|---|---|---|
| **`pg_stat_io`** (+ 18'de WAL ve bağlantı başına G/Ç) | 16 / 18 | Disk okuma/yazmasının kimden geldiğini (sorgu, VACUUM, checkpoint) gösterir. |
| **`pg_stat_checkpointer`**, **`pg_wait_events`** | 17 | Checkpoint yükü ve bekleme olaylarının açıklamaları ayrı görünümde. |
| **`EXPLAIN ANALYZE` öntanımlı BUFFERS** | 18 | Yavaş sorguda disk/önbellek okumaları doğrudan görünür. |
| **VACUUM / ANALYZE süre ve gecikme bilgisi** | 18 | `pg_stat_all_tables`'da bakımın ne kadar sürdüğü görünür (`track_cost_delay_timing`). |
| **`transaction_timeout`** | 17 | Açık kalıp kilit tutan uzun işlemleri sınırlar. |
| **`log_lock_failures`**, **`idle_replication_slot_timeout`** | 18 | Kilit alınamayan durumları loglar; unutulmuş çoğaltma slotunun diski doldurmasını önler. |
| **`pg_maintain` rolü** | 17 | VACUUM / ANALYZE / REINDEX yetkisini süper kullanıcı vermeden tanımlar. |

### SQL

| Yetenek | Sürüm |
|---|---|
| `MERGE` (UPSERT'in standart hâli); `RETURNING` ve `merge_action()` | 15 / 17 |
| `RETURNING` içinde `OLD` / `NEW` (önceki ve sonraki değer tek sorguda) | 18 |
| SQL/JSON: `JSON_TABLE`, `JSON_EXISTS`, `JSON_QUERY`, `JSON_VALUE`, `IS JSON` | 16 / 17 |
| `COPY ... ON_ERROR ignore` ve `REJECT_LIMIT` — hatalı satırı atlayıp yüklemeye devam | 17 / 18 |
| `uuidv7()` — zaman sıralı UUID (indeks dostu), `gen_random_uuid()` | 18 |
| Sanal üretilen kolonlar (`GENERATED ALWAYS AS … VIRTUAL`) | 18 |
| Zamansal kısıtlar: `PRIMARY KEY (…, gecerlilik WITHOUT OVERLAPS)` | 18 |
| `NOT NULL ... NOT VALID` — büyük tabloda kilitlemeden kısıt ekleme | 18 |
| `casefold()`, `any_value()`, `regexp_count/like/substr/instr`, `random(min, max)` | 18 / 16 / 15 / 17 |

### Güvenlik

- Dört yıllık güvenlik ve hata düzeltmeleri; 14'ün desteği bitince yeni açıklar kapanmaz.
- `public` şemasında herkese açık CREATE yetkisi kaldırıldı (15) — yeni veritabanları daha güvenli başlar.
- md5 parolaları için uyarı (18): `scram-sha-256`'ya geçişi hatırlatır.

### Hazır eklentiler (contrib)

Pakette doğrulanmış: `pg_stat_statements` (en pahalı sorgular), `auto_explain`, `amcheck` +
`pg_amcheck` (indeks/tablo bozulma denetimi), `pg_buffercache`, `pg_prewarm` (yeniden başlatma
sonrası önbelleği ısıtma), `pg_trgm`, `unaccent`, `fuzzystrmatch`, `btree_gin`, `tablefunc`,
`postgres_fdw`, `dblink`, `pg_walinspect`, `pg_logicalinspect`, `pg_surgery`.

### Bu derlemede olmayanlar

Derleme ERP sunucusu için sade tutuldu: **SSL/TLS, ICU, OAuth, LDAP, GSSAPI, PL/Perl,
PL/Python, PL/Tcl, `pgcrypto`, `uuid-ossp`, libxslt yok.** Bağlantı şifrelemesi, dış kimlik
doğrulama veya `pgcrypto` gerekiyorsa ilgili seçeneklerle yeniden derlenmelidir
(`build/2_postgresql.bat`, ör. `-Dssl=openssl`). UUID üretimi için `gen_random_uuid()` ve
`uuidv7()` çekirdekte olduğundan `uuid-ossp` gerekmez.

## Davranış

| İfade | Standart PG 18 | Bu derleme |
|---|---|---|
| `'A' = 'a'` | false | **true** |
| `'İ' = 'i'`, `'I' = 'ı'` | false | **true** |
| `'O' = 'Ö'`, `'S' = 'Ş'` | false | false (aksanlar ayrı kalır) |
| `'FLO' LIKE '%flo%'` | false | **true** |
| `'abc' ~ 'ABC'` | false | **true** |
| `'A' COLLATE "C" = 'a' COLLATE "C"` | false | **true** |
| `DISTINCT` / `GROUP BY` / `ORDER BY` (text) | harf duyarlı | harf duyarsız |
| `PRIMARY KEY` / `UNIQUE` (text) | `KESIM1` ve `kesim1` ayrı | **çakışır** |
| `'1'::text = 1`, `'01'::text = 1` | hata | true, false (metinsel karşılaştırma) |
| `name`, `char(n)`, `bytea` | — | **katlanmaz** (değişmedi) |

Katlama kuralı: `fold(c) = (c == U+0130 || c == U+0131) ? U+0069 : unicode_lowercase_simple(c)`

Ayrıntı ve tasarım gerekçesi: [RELEASE_NOTES.md](RELEASE_NOTES.md).

## Hazır paket (Windows x64)

[Releases](../../releases) sayfasında derlenmiş paket var: `pg18.7-tr-casefold-win64.zip`.
Standart PostgreSQL kurulum klasörü gibi kullanılır (`bin`, `lib`, `share`, `include`).
Sunucuda **Visual C++ 2015–2022 Yeniden Dağıtılabilir Paketi (x64)** kurulu olmalı.

**Adım adım kurulum ve taşıma: [KURULUM.md](KURULUM.md)**

| Elinizdeki | Yol |
|---|---|
| Yamalı PostgreSQL 14 (`IASDB_3.0.0`) | `pg_upgrade` + **`reindexdb` zorunlu** (eski küme bozulmaz) |
| Standart PostgreSQL | `pg_dump` / `pg_restore` (önce çift kayıt kontrolü) |
| Yeni kurulum | `initdb` + `pg_ctl register` |

## Kaynaktan derleme

Gerekenler: Visual Studio 2022 Build Tools (MSVC 19.44), Python + `meson` + `ninja` + `pkgconf`,
CMake, Strawberry Perl, WinFlexBison.

```
<kök>\
  pg18-tr-casefold\        (bu depo)
  postgresql-18.7\         (https://ftp.postgresql.org/pub/source/v18.7/postgresql-18.7.tar.bz2)
  libs\src\zlib|zstd|lz4|libxml2
  tools\                   (win_flex.exe, win_bison.exe)
```

```powershell
cd <kök>\postgresql-18.7
git apply ..\pg18-tr-casefold\patches\0001-tr-casefold.patch     # veya: patch -p1 < ...
..\pg18-tr-casefold\build\1_kutuphaneler.bat
..\pg18-tr-casefold\build\2_postgresql.bat setup
..\pg18-tr-casefold\build\2_postgresql.bat build                  # çıktı: <kök>\dist\pg18
```

Yollar `build\ayarlar.bat` içinde.

## Doğrulama

```powershell
psql -X -d <veritabanı> -f test\dogrulama.sql
```

`sonuc` sütunu `beklenen` ile aynı olmalı, son satırda `TAMAM: kesim1 tekillik ihlali verdi` yazmalı.

## Taşıma notları

- **Yamalı PostgreSQL 14'ten (`IASDB_3.0.0`):** `pg_upgrade` kullanılabilir; katlama kuralı
  aynıdır, ama indeks sıralaması farklıdır: geçişten hemen sonra **`reindexdb` zorunlu**,
  ardından `pg_amcheck`. Ayrıntı: KURULUM.md → A5.8.
- **Standart PostgreSQL'den: `pg_upgrade` kullanmayın.** İndeksler harf duyarlı sıralamayla
  kurulmuştur. `pg_dump` → `pg_restore` ile taşıyın; indeksler yeni katlamayla yeniden kurulur.
- Kaynak veritabanında yalnız harf büyüklüğüyle ayrışan, tekil olması gereken değerler varsa
  (`KESIM1` / `KESİM1`) `pg_restore` tekillik hatası verir. Önce bunları temizleyin.
- Katlama her karşılaştırmada bellek ayırır. Metin ağırlıklı sıralama ve birleştirmeler
  standart derlemeden biraz yavaştır.

## Lisans

[PostgreSQL License](LICENSE). Yama, PostgreSQL ile aynı lisansla dağıtılır.
