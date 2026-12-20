/ Аналитическая проверка контракта типов. Общие функции для проверок таблиц и команд.
/ Шесть строк с переходом через границу месяца в Москве.
.check.call:{[v] -9! -8! .z.pg -9! -8! v};
.check.must:{[ok;msg] if[not ok;'msg];1b};
.check.vector:{[f;c;ts]
  if[f=`secid;:6#`SAMPLE];
  if[f in `source_time`begin;:ts];
  if[f=`end;:ts+0D00:00:59];
  if[f in `systime`ingested_at;:ts+0D00:01];
  if[f=`ingest_priority;:0x0001ff010101];
  if[c="*";:(0#0x00;"";"XX";"XY";0#0x00;"")];
  if[c="c";:"FYFYFY"];
  if[c="d";:6#2026.01.31];
  if[c="s";:6#`Metric];
  c$1+til 6
  };
.check.types:{[nm]
  -1 "KDBX_TABLE ",string nm;
  d:.sch.defs nm;
  cs:d`raw;
  a:$[nm=`moex_futoi_5m;0 0 1 1 2 2;til 6];
  ts:2026.01.31D20:58:00+0D00:01*a;
  t:flip cs!.check.vector[;;ts]'[cs;(d`types)cs];
  s:`SAMPLE;
  .check.call `begin;
  .check.call[(`page;nm;s;-2#t)];
  .check.call[(`page;nm;s;4#t)];
  resp:.check.call `finish;
  .check.must[(`head=resp`mode)&6=resp`changes;"new series loaded in reverse"];
  .check.must[t~.check.call[(`read;nm;s;cs;0Np;0Np)];"typed round trip"];
  .check.must[`unchanged=.check.call[(`put;nm;s;t)]`mode;"repeated page"];
  .check.call[(`erase;nm;s;first ts;1+last ts)];
  .check.must[0=count .check.call[(`read;nm;s;cs;0Np;0Np)];"delete source range"];
  1b
  };
