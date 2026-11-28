# Sürüm Notları

## v18.7-tr1 — 28.11.2026

İlk yayın. PostgreSQL **18.7** + `0001-tr-casefold.patch`.

PostgreSQL 14'e göre 18.7 ile gelen kazanımlar (artırımlı yedek, asenkron G/Ç, skip scan, zstd yedek, izleme, SQL yenilikleri): README → "14'ten 18.7'ye geçince ne kazanılır?"

### Bu sürümde ne var?

**Harf duyarsız metin (text / varchar)**
- `=`, `<>`, `<`, `>`, `ORDER BY`, `DISTINCT`, `GROUP BY`, btree ve hash indeksleri aynı katlamayı
  kullanır (`varlena.c` → `text_cmp`, `hashfunc.c`). Böylece indeksli arama ile tam tarama
  aynı sonucu verir.
- Türkçe `İ` (U+0130) ve `ı` (U+0131) `i` ile aynı sınıfta; diğer harflerde Unicode basit küçük harf.
- Aksanlı harfler ayrı kalır: `O ≠ Ö`, `S ≠ Ş`, `A ≠ Â`.
- `COLLATE "C"` dahil bütün belirlenimli harmanlamalarda geçerli (eski davranışla aynı).

**LIKE ve düzenli ifadeler**
- `LIKE` / `NOT LIKE` metni ve deseni aynı kuralla katlar (`like.c`).
- Bütün düzenli ifadeler harf duyarsız derlenir (`regexp.c`, `REG_ICASE`). Burada regex motorunun
  kendi katlaması kullanılır, yani `İ` ile `i` regex'te eşleşmez. Eski derleme de böyle davranıyor.
- Planlayıcıya LIKE/regex'in harf duyarsız olduğu bildirilir (`like_support.c`). Bu yapılmazsa
  `text_pattern_ops` indeksi olan kolonlarda sonuç **sessizce eksik** gelirdi.

**text = integer operatörleri**
- `=(text,int4)`, `=(int4,text)`, `<>(text,int4)`, `<>(int4,text)` ve fonksiyonları `textinteq`,
  `inttexteq`, `textintne`, `inttextne` (`system_functions.sql`).
- Karşılaştırma metinseldir: `'1' = 1` doğru, `'01' = 1` yanlış, `'A' = 1` hata değil, yanlış.
- `bigint` / `numeric` için operatör yok (eski derlemede de yok).

**Bilerek dokunulmayanlar**
- `name`, `char(n)` (bpchar) ve `bytea` katlanmaz. Eski derleme de katlamıyor. Ayrıca `name`
  katlansaydı sistem kataloğu indeksleri tutarsızlaşırdı.
- Hızlandırılmış sıralama (strxfrm kısaltılmış anahtar) text için kapalı; katlamayla çelişip
  yanlış `ORDER BY` üretiyordu.

**Derleme**
- MSVC 19.44 (VS 2022), x64, meson/ninja.
- Statik bağlı: zlib 1.3.1, zstd 1.5.7, lz4 1.10.0, libxml2 2.13.8.
- Kapalı: ICU, OpenSSL, LDAP, GSSAPI, NLS, PL/Perl, PL/Python, PL/Tcl, uuid, libxslt.
- `pg_dump -Fc -Z zstd`, `pg_basebackup --compress`, `lz4` TOAST sıkıştırması çalışır.

### Paket

| Dosya | SHA-256 |
|---|---|
| `pg18.7-tr-casefold-win64.zip` | `8476707b772cd8e9908ca2018f273762d70e64f5b7da8d23cccbd22507e1f236` |

Pakette `.pdb` hata ayıklama sembolleri yok, boyutu küçük tutmak için çıkarıldı. Uygulama
üreticisi (IAS) veya bir hata incelemesi için gerekirse **aynı derlemenin `.pdb` dosyalarını
ayrıca gönderebiliriz**; bir issue açmanız yeterli.

### Doğrulama

`test/dogrulama.sql`'in 15 kontrolünün hepsi bu paketle geçti. Paket 28.11.2026'dan beri
bir üretim ERP veritabanında çalışıyor.

### Eski derlemeye göre eksikler

- `ias.maxdate` / `ias.mindate` sunucu ayarları yok. Uygulama bunları okumuyorsa etkisi yok.
- Eski derlemedeki `textinteq` vb. **internal** (C) fonksiyonlardı; burada SQL fonksiyonu.
  Davranış aynı, `pg_proc.prolang` farklı.

### Bilinen sınırlar

- `pg_upgrade` yalnız yamalı PostgreSQL 14'ten (`IASDB_3.0.0`) geçişte kullanılır; üretim
  geçişi bu yolla yapıldı. **Geçişten sonra `reindexdb` zorunludur**: eski derlemenin metin
  indeksleri yeni sıralamayla uyuşmaz. Standart PostgreSQL'den `pg_dump` / `pg_restore` kullanın.
  Adımlar: [KURULUM.md](KURULUM.md).
- Paket Visual C++ 2015–2022 x64 çalışma zamanı ister (`VCRUNTIME140.dll`, pakette yok).
- Her metin karşılaştırması katlanmış bir kopya ayırır, bu da metin ağırlıklı sıralamada
  biraz ek maliyet demek.
- UTF8 dışı kodlamalarda yalnız ASCII harfler katlanır.
