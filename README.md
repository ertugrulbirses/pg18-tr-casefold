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

```powershell
# 1) Paketi C:\pg18 altına açın, sonra:
C:\pg18\bin\initdb.exe -D D:\pgdata -E UTF8 --locale=tr-TR -U postgres -W
C:\pg18\bin\pg_ctl.exe register -N pg18 -D D:\pgdata
# 2) Eski veritabanını pg_dump / pg_restore ile taşıyın (pg_upgrade DEĞİL, aşağıya bakın)
```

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

- **`pg_upgrade` kullanmayın.** İndeksler eski sıralamayla kurulmuştur. `pg_dump` → `pg_restore`
  ile taşıyın; indeksler yeni katlamayla yeniden kurulur.
- Kaynak veritabanında yalnız harf büyüklüğüyle ayrışan, tekil olması gereken değerler varsa
  (`KESIM1` / `KESİM1`) `pg_restore` tekillik hatası verir. Önce bunları temizleyin.
- Katlama her karşılaştırmada bellek ayırır. Metin ağırlıklı sıralama ve birleştirmeler
  standart derlemeden biraz yavaştır.

## Lisans

[PostgreSQL License](LICENSE). Yama, PostgreSQL ile aynı lisansla dağıtılır.
