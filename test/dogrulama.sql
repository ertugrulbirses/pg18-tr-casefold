-- tr-casefold dogrulama  |  psql -X -f test/dogrulama.sql
-- Her satirin "beklenen" sutunu "sonuc" ile ayni olmali.
SELECT * FROM (VALUES
  ('''A'' = ''a''',                       ('A' = 'a')::text,                      'true'),
  ('''İ'' = ''i''',                       ('İ' = 'i')::text,                      'true'),
  ('''I'' = ''ı''',                       ('I' = 'ı')::text,                      'true'),
  ('''O'' = ''Ö'' (aksan ayri)',          ('O' = 'Ö')::text,                      'false'),
  ('''S'' = ''Ş'' (aksan ayri)',          ('S' = 'Ş')::text,                      'false'),
  ('COLLATE "C" de katlar',               ('A' COLLATE "C" = 'a' COLLATE "C")::text, 'true'),
  ('''FLO'' LIKE ''%flo%''',              ('FLO' LIKE '%flo%')::text,             'true'),
  ('''abc'' ~ ''ABC'' (regex)',           ('abc' ~ 'ABC')::text,                  'true'),
  ('name katlanmaz',                      ('A'::name = 'a'::name)::text,          'false'),
  ('char(n) katlanmaz',                   ('A'::char(1) = 'a'::char(1))::text,    'false'),
  ('bytea katlanmaz',                     ('A'::bytea = 'a'::bytea)::text,        'false'),
  ('''1'' = 1 (text=int4)',               ('1'::text = 1)::text,                  'true'),
  ('''01'' = 1 (metinsel, sayisal degil)',('01'::text = 1)::text,                 'false'),
  ('DISTINCT A,a -> 1',                   (SELECT count(DISTINCT x) FROM (VALUES ('A'),('a')) v(x))::text, '1')
) t(test, sonuc, beklenen);

-- Tekillik: ayni harf farkli buyukluk ikinci kez eklenemez
CREATE TEMP TABLE t_uniq (k text PRIMARY KEY);
INSERT INTO t_uniq VALUES ('KESIM1');
DO $$ BEGIN
  INSERT INTO t_uniq VALUES ('kesim1');
  RAISE NOTICE 'HATA: kesim1 eklendi (katlama btree''de calismiyor)';
EXCEPTION WHEN unique_violation THEN
  RAISE NOTICE 'TAMAM: kesim1 tekillik ihlali verdi';
END $$;
