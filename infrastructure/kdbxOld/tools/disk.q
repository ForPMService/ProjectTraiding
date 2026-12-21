/ Каждый запуск проверяет одну таблицу в новом каталоге без вызова планировщика.
\l settings.q
\l schema/catalog.q
\l storage/parts.q
\l storage/write.q
\l tools/columns.q
.sch.must[(enlist "1")~getenv `KDBX_VERIFY;"check profile required"];
.db.create[];
.probe.disk:{[nm]
  d:.sch.spec nm;
  cs:d`raw;
  a:$[nm=`moex_futoi_5m;0 0 1 1 2 2;til 6];
  ts:2026.01.31D20:58:00+0D00:01*a;
  t:flip cs!.check.vector[;;ts]'[cs;(d`types)cs];
  s:`SAMPLE;
  j:0;
  do[count t;
    x:t enlist j;
    .sch.must[1=(.io.write[nm;s;x])4;"single append"];
    .sch.must[0=count .io.write[nm;s;x];"repeat"];
    .sch.must[((j+1)#t)~.db.readRaw[nm;s];"single row round trip"];
    j+:1];
  .io.remove[nm;s;first ts;1+last ts];
  .sch.must[(.sch.raw nm)~.db.readRaw[nm;s];"empty retains schema"];
  .io.write[nm;s;t];
  .sch.must[t~.db.readRaw[nm;s];"refill"];
  1b
  };
.probe.disk[`$getenv `KDBX_TABLE];
-1 "KDBX_DISK_OK";
exit 0;
