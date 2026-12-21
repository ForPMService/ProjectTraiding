/ Одинаковая версия свечи, но различие на единицу в последнем разряде оборота.
\l settings.q
\l schema/catalog.q
\l storage/parts.q
\l storage/write.q
.sch.must[(enlist "1")~getenv `KDBX_VERIFY;"check profile required"];
.db.create[];
.probe.exact:{[]
  nm:`moex_candles_1m;
  s:`CHECK;
  a:1e13;
  t:flip (cols .sch.raw nm)!(2#s;2#1e;2#1e;2#1e;2#1e;a,a-1;2#1f;2#2026.01.01D00:00:00;2#2026.01.01D00:00:59;2#0x01);
  .io.write[nm;s;1#t];
  .io.write[nm;s;-1#t];
  .sch.must[0=(first (.db.readRaw[nm;s])`value)-last t`value;"correction lost"];
  .sch.must[0=count .io.write[nm;s;-1#t];"exact repeat"];
  1b
  };
.probe.exact[];
-1 "KDBX_PRECISION_OK";
exit 0;
