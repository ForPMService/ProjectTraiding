/ Каждый граф владеет только своими столбцами. Данные разных инструментов
/ не находятся в рабочем наборе одновременно. Очередь содержит границы изменений.
.plan.none:(`symbol$())!();
.plan.cache:.plan.none;
.plan.log:([]secid:`symbol$();sc:`symbol$();grp:`symbol$();n:`long$();cells:`long$());
.plan.put:{[s;sc;grp;tm;out;lo]
  tic:.z.p;
  n:.io.publish[s;sc;grp;tm;out;lo];
  .meter.job[sc;grp;count tm;count key out;n;"j"$(.z.p-tic)];
  .plan.log::.plan.log upsert (s;sc;grp;"j"$count tm;"j"$n);
  n
  };
/ Проекция до чтения файлов. В расчёт попадают только нужный рынок и его столбцы.
.plan.marketData:{[s;asset]
  mk:asset`market;
  if[not mk in `stock`futures;:.plan.none];
  fut:mk=`futures;
  hi:$[fut;`moex_hi2_daily_futures;`moex_hi2_daily_stock];
  z:.plan.none;
  z[hi]:.db.range[hi;s;`source_time`metric`value`systime;0Np;0Np];
  if[fut&not null asset`underlying;
    fc:`secid`source_time`clgroup`sess_id`seqnum`pos`pos_long`pos_short`trade_session_date`systime;
    z[`moex_futoi_5m]:.db.range[`moex_futoi_5m;asset`underlying;fc;0Np;0Np]];
  if[.db.stamp=`unknown;:z];
  ts:$[fut;`moex_trade_stats_5m_futures;`moex_trade_stats_5m_stock];
  ob:$[fut;`moex_ob_stats_5m_futures;`moex_ob_stats_5m_stock];
  tf:`source_time`vol_b`vol_s`trades`pr_vwap`systime;
  if[fut;tf:tf,`oi_open`oi_close];
  bf:$[fut;`source_time`spread_l1`vol_b_l1`vol_s_l1`vol_b_l10`vol_s_l10`systime;`source_time`spread_bbo`imbalance_vol_bbo`vol_b`vol_s`systime];
  z[ts]:.db.range[ts;s;tf;0Np;0Np];
  z[ob]:.db.range[ob;s;bf;0Np;0Np];
  if[not fut;
    ords:`moex_order_stats_5m_stock;
    z[ords]:.db.range[ords;s;`source_time`put_vol_b`put_vol_s`cancel_vol_b`cancel_vol_s`systime;0Np;0Np]];
  z
  };
.plan.inputs:{[s;targets;sc]
  fs:$[sc in targets;.plan.cols sc;`begin`close`high`low];
  if[sc in `m1`m5;fs:fs union `open`volume];
  if[sc=`h1;fs:fs union enlist `volume];
  .db.range[.sch.byScale sc;s;fs;0Np;0Np]
  };
.plan.crossWith:{[s;targets;bounds;shapeGroups]
  ctx:.plan.none;
  asset:.db.asset s;
  scs:.sch.scales;
  / При выключенной публикации base минута нужна только существующей M5.
  bars:.plan.none;
  order:`m5`h1`h4`d1`m1;
  j:0;
  do[count order;
    sc:order j;j+:1;
    bars[sc]:$[(sc=`m1)&(not `m1 in targets)&(0=count bars`m5);
      .sch.raw .sch.byScale sc;.plan.inputs[s;targets;sc]]];
  / Расписание M5 требуется для статистики старших свечей и без собственных M5.
  cals:scs!.db.calendar[s;] each scs;
  b:scs!5#enlist ();
  j:0;
  do[count scs;
    sc:scs j;
    t:bars sc;
    if[count t;
      emitBase:(`base in .db.enabled)&sc in targets;
      if[emitBase;
        r:.plan.withLinks[s;sc;t;cals sc;asset];
        .plan.put[s;sc;`base;t`begin;first r;bounds sc];
        b[sc]:last r;
        r:()];
      if[(not emitBase)&sc<>`m1;b[sc]:.base.forLinks[sc;t;cals sc]]];
    j+:1];
  if[not any count each bars .mtf.targets;:1b];
  ctx:`bars`cals`extra`base`stamp!(bars;cals;.plan.marketData[s;asset];b;.db.stamp);
  if[count b`m1;ctx[`minuteFull]:b[`m1;`atr]];
  if[count b`m5;ctx[`atr5]:b[`m5;`atr]];
  if[count b`h4;ctx[`atr4]:b[`h4;`atr]];
  ctx[`flows]:.mtf.flows[asset;ctx];
  j:1;
  do[4;
    sc:scs j;
    t:bars sc;
    if[count t;
      out:.mtf.run[sc;t;cals sc;asset;ctx];
      .plan.put[s;sc;`mtf;t`begin;out;0Np]];
    j+:1];
  / Освободить объёмные связи до обработки дневных и четырёхчасовых фигур.
  if[count shapeGroups;
    ctx:();b:();out:();t:();
    bars:`h4`d1#bars;
    cals:`h4`d1#cals;
    .plan.shapeInputs[s;shapeGroups;bars;cals]];
  1b
  };
.plan.cross:{[s;targets;bounds] .plan.crossWith[s;targets;bounds;`symbol$()]};

/ Полный набор нужен при создании ряда, очистке или явном выборе графа.
.plan.all:{[s;enabled]
  tic:.z.p;
  .db.beginCal s;
  bounds:.sch.scales!5#0Np;
  targets:$[`base in enabled;.sch.scales;`symbol$()];
  shapes:`geometry`patterns inter enabled;
  useMtf:`mtf in enabled;
  if[useMtf;.plan.crossWith[s;targets;bounds;shapes]];
  if[not useMtf;
    if[count targets;.plan.baseOnly[s;;0Np] each targets];
    if[count shapes;.plan.shapes[s;.sch.scales;bounds;enabled]]];
  .db.endCal[];
  .meter.inc[`fullInstrumentNs;"j"$(.z.p-tic)];
  1b
  };
/ Уточнение приоритета и времени приёма само по себе не меняет ни одну формулу.
/ systime участвует в сопоставлении публикаций. Поля конкретных семейств
/ отбирают обработчики графов до чтения их входов.
.plan.relevant:{[fs] 0<count fs except `ingest_priority`ingested_at};
/ В журнал попадает место ошибки расчёта. Ответ вызывающему сохраняет исходную ошибку.
.plan.report:{[s;e;bt]
  .mtf.clearWork[];
  .plan.endLinks[];
  .db.endCal[];
  -1 "KDBX_GRAPH_ERROR ",(string s)," ",e;
  -1 .Q.sbt bt;
  'e
  };
.plan.head:{[s;ev;enabled] .Q.trp[.plan.runHead[s;;enabled];ev;.plan.report[s;;]]};
.plan.runHead:{[s;ev;enabled]
  .db.beginCal s;
  if[`mtf in enabled;.plan.beginLinks[s]];
  local:ev where s=ev`secid;
  bars:local where local[`nm] in .sch.candles;
  if[(`base in enabled)&0<count bars;
    tic:.z.p;
    names:distinct bars`nm;
    j:0;
    do[count names;
      nm:names j;
      .plan.baseHead[s;.sch.scale nm;bars where nm=bars`nm];
      j+:1];
    .meter.inc[`baseHeadNs;"j"$(.z.p-tic)]];
  if[`mtf in enabled;
    tic:.z.p;
    u:(.db.asset s)`underlying;
    x:ev where ((s=ev`secid)&ev[`nm]<>`moex_futoi_5m)|((u=ev`secid)&ev[`nm]=`moex_futoi_5m);
    if[count x;
      if[not .mtf.plan[s;x];
        .meter.inc[`crossFallback;1];
        .plan.cross[s;`symbol$();.sch.scales!5#0Np]]];
    .meter.inc[`mtfHeadNs;"j"$(.z.p-tic)]];
  if[`mtf in enabled;.plan.endLinks[]];
  if[(0<count enabled inter `geometry`patterns)&any bars[`nm] in .sch.byScale `d1`h4;
    tic:.z.p;
    .plan.shapeHead[s;bars;enabled];
    .meter.inc[`shapesHeadNs;"j"$(.z.p-tic)]];
  .db.endCal[];
  1b
  };
.plan.reset:{[groups]
  .mtf.clearWork[];
  .plan.endLinks[];
  if[`base in groups;.plan.cache::.plan.none];
  if[0<count groups inter `geometry`patterns;.plan.resetShapes[]];
  1b
  };
.plan.schedule:{[events;force]
  / Смена приоритета старой свечи без изменения значений не требует
  / полной инвалидизации. Число принятых ключей учитываем по всем событиям.
  x:events;
  if[(not .ctl.initial)&0<count x;x:x where .plan.relevant each x`fields];
  full:force|any x`deep;
  .plan.log::0#.plan.log;
  on:.db.enabled;
  if[full;
    .meter.inc[`globalClear;1];
    .plan.reset .sch.groups;
    .io.startFull[.sch.groups;on];
    if[count on;.plan.all[;on] each .db.instruments[]];
    .io.endFull[]];
  if[(not full)&0<count on;
    x:x where not x[`nm] in `moex_megaalerts_stock`moex_megaalerts_futures;
    todo:distinct x[`secid] where x[`nm] in .sch.candles;
    if[`mtf in on;
      fu:x[`nm]=`moex_futoi_5m;
      u:x[`secid] where fu;
      todo:distinct todo,(x[`secid] where not fu),.db.assets[`secid] where .db.assets[`underlying] in u];
    $[.ctl.initial;.plan.all[;on] each todo;.plan.head[;x;on] each todo]];
  if[0=count .plan.log;.meter.inc[`withoutJobs;1]];
  .db.save[];
  jobs:.plan.log;
  .plan.log::0#jobs;
  `mode`changes`jobs`net!($[full;`full;`head];sum events`n;jobs;sum events`n)
  };
/ При переключении очищаем только поля отключаемого и пересчитываемого графов.
.plan.switch:{[off;run]
  .plan.log::0#.plan.log;
  if[`base in off,run;.plan.cache::.plan.none];
  .plan.switchShapes[off;run];
  .io.startFull[distinct off,run;run];
  if[count run;.plan.all[;run] each .db.instruments[]];
  .io.endFull[];
  .db.save[];
  .db.mark 0b;
  jobs:.plan.log;
  .plan.log::0#jobs;
  `mode`changes`jobs`net!(`graphs;0;jobs;0)
  };
