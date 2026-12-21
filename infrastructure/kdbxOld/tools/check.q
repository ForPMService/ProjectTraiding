/ Отдельный аналитический прогон без подключения к рабочей базе и без запросов к бирже.
/ Монтируется пустая временная файловая система. Повторный запуск на существующей базе запрещён.
-1 "KDBX_Q_OK";
\l load.q
-1 "KDBX_LOAD_OK";
.sch.must[(enlist "1")~getenv `KDBX_VERIFY;"check profile required"];
-1 "KDBX_CREATE";
.db.create[];
-1 "KDBX_CREATE_OK";
\l control/ipc.q
\l tools/columns.q
.check.must[963=count .check.call `schema;"schema"];

.check.must[(.check.call `status)`opened;"status"];
.check.must[all {.api.input[x]~.check.call[(`input;x)]} each .sch.names;"input"];
.check.must[`full=(.check.call `rebuild)`mode;"rebuild"];
-1 "KDBX_SCHEMA_OK";
.check.cal:{[step]
  per:480 div step;
  j:til 24*per;
  dt:2026.01.21+j div per;
  sl:j mod per;
  tm:("p"$dt)+"n"$60000000000*step*sl;
  ([]begin:tm;stop:tm+"n"$60000000000*step;day:dt;session:count[j]#`day;slot:sl)
  };
.check.bars:{[c]
  n:count c;
  p:"e"$100+(til n)%100f;
  flip (cols .api.input `moex_candles_1m)!(n#`CHECK;p;p;p+1e;p-1e;n#100f;n#10f;c`begin;(c`stop)-1;n#0x01)
  };
.check.get:{[nm] .api.read[nm;`CHECK;cols .sch.defs[nm]`full;0Np;0Np]};
.check.all:{[] .check.get each .sch.candles};
.check.checkPart:{[want;ref;nm]
  on:.sch.owned[nm;`raw,want];
  off:.sch.owned[nm;.sch.groups except want];
  part:.check.get nm;
  .check.must[.sch.project[part;on]~.sch.project[ref;on];"active graph differs"];
  if[count off;.check.must[all all each null each value flip .sch.project[part;off];"disabled fields"]];
  1b
  };
.check.checkSet:{[refs;mask]
  -1 "KDBX_GRAPH_MASK ",string mask;
  active:.sch.groups where 1=(4#2) vs mask;
  resp:.check.call[(`graphs;active)];
  .check.must[all resp[`jobs;`grp] in active;"unexpected graph execution"];
  all .check.checkPart[active;;]'[refs;.sch.candles]
  };
.check.r2:{[]
  prices:250000f+0.125*til 80;
  r:(.base.reg[20;prices;til 80])1;
  .check.must[all null 19#r;"R2 warmup"];
  .check.must[all 1f=19 _ r;"R2 trend"];
  .check.must[all null (.base.reg[20;80#250000f;til 80])1;"R2 constant"]
  };
.check.exercise:{[]
  -1 "KDBX_R2";
  .check.r2[];
  s:`CHECK;
  nm:.sch.byScale `m1;
  -1 "KDBX_CALENDAR";
  cals:.sch.scales!.check.cal each 1 5 60 240 480;
  .check.call[(`profile;s;`stock;1b;`)];
  .check.call[(`stamp;`begin)];
  j:0;
  do[5;sc:.sch.scales j;.check.call[(`calendar;s;sc;cals sc)];j+:1];
  -1 "KDBX_M1";
  t:.check.bars cals `m1;
  r:.check.call[(`put;nm;s;-20 _ t)];
  .check.must[`head=r`mode;"initial write"];
  r:.check.call[(`put;nm;s;-20#t)];
  .check.must[20=first r[`jobs;`n];"minute continuation"];
  snap:.check.get nm;
  .check.must[`unchanged=.check.call[(`put;nm;s;-20#t)]`mode;"identical repeat"];
  -1 "KDBX_HISTORY";
  .check.call `begin;
  .check.call[(`erase;nm;s;t[`begin]10;t[`begin]40)];
  .check.call[(`page;nm;s;t 20+til 20)];
  .check.call[(`page;nm;s;t 10+til 10)];
  j:1;
  do[4;
    sc:.sch.scales j;
    .check.call[(`page;.sch.byScale sc;s;.check.bars cals sc)];
    j+:1];
  r:.check.call `finish;
  .check.must[`full=r`mode;"global recalculation missing"];
  .check.must[snap~.check.get nm;"history vs live mismatch"];
  -1 "KDBX_ALL_GRAPHS";
  .check.call[(`graphs;.sch.groups)];
  refs:.check.all[];
  .check.must[all .check.checkSet[refs;] each til 16;"graph combinations"];
  -1 "KDBX_GEOMETRY";
  .check.call[(`recalculate;`geometry)];
  .check.must[refs~.check.all[];"independent recalculation"];
  .check.must[`full=(.check.call `rebuild)`mode;"rebuild"];
  .check.must[refs~.check.all[];"rebuild differs"];
  .check.must[not .db.busy;"unfinished operation"];
  1b
  };
.check.exercise[];
-1 "KDBX_FLOW_OK";
exit 0;
