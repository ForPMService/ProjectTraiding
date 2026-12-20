/ Каждый граф владеет только своими столбцами. Данные разных инструментов
/ не находятся в рабочем наборе одновременно. Очередь содержит границы изменений.
.plan.none:(`symbol$())!();
.plan.cache:.plan.none;
.plan.log:([]secid:`symbol$();sc:`symbol$();grp:`symbol$();n:`long$();cells:`long$());
.plan.put:{[s;sc;grp;tm;out;lo]
  n:.io.publish[s;sc;grp;tm;out;lo];
  .plan.log::.plan.log upsert (s;sc;grp;"j"$count tm;"j"$n);
  n
  };
.plan.keepMinute:{[s;t;seed]
  r:.plan.cache;
  r[s]:((neg 20&count t)#t;seed);
  .plan.cache::r;
  1b
  };
.plan.fast:{[s;lo]
  if[(null lo)|not s in key .plan.cache;:0b];
  pair:.plan.cache s;
  old:pair 0;
  seed:pair 1;
  if[(20<>count old)|(null seed)|lo<=last old`begin;:0b];
  nm:.sch.byScale `m1;
  fresh:.db.range[nm;s;.sch.defs[nm]`raw;lo;0Np];
  if[0=count fresh;:0b];
  t:old,fresh;
  if[any null 20 _ .base.range t;:0b];
  cal:.db.calendar[s;`m1];
  hist:.sch.project[fresh;`begin`volume];
  if[count cal;
    d:distinct cal[`day] where cal[`begin]<lo;
    if[count d;
      day0:d 0|count[d]-21;
      if[day0>(cal`day)((cal`begin)?first old`begin);:0b];
      cal:cal where cal[`day]>=day0;
      hist:.db.range[nm;s;`begin`volume;first cal`begin;0Np]]];
  res:.base.nextMinute[t;cal;seed;20;hist];
  .plan.put[s;`m1;`base;fresh`begin;first res;lo];
  .plan.keepMinute[s;t;last res];
  1b
  };
.plan.baseOnly:{[s;sc;lo]
  if[sc=`m1;if[.plan.fast[s;lo];:1b];.plan.cache::(enlist s) _ .plan.cache];
  t:.db.readRaw[.sch.byScale sc;s];
  if[0=count t;:0b];
  cal:.db.calendar[s;sc];
  $[sc=`m1;
    [z:.base.firstMinute[t;cal];.plan.keepMinute[s;t;last z];out:first z];
    out:.base.run[sc;t;cal;.db.asset s]];
  .plan.put[s;sc;`base;t`begin;out;lo];
  1b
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
.plan.cross:{[s;targets;bounds]
  ctx:.plan.none;
  asset:.db.asset s;
  scs:.sch.scales;
  bars:scs!.db.readRaw[;s] each .sch.candles;
  cals:scs!.db.calendar[s;] each scs;
  b:scs!5#enlist ();
  j:0;
  do[count scs;
    sc:scs j;
    t:bars sc;
    if[count t;
      emitBase:(`base in .db.enabled)&sc in targets;
      if[sc<>`m1;
        b[sc]:$[emitBase;.base.run[sc;t;cals sc;asset];.base.forLinks[sc;t;cals sc]]];
      if[emitBase;
        $[sc=`m1;.plan.baseOnly[s;sc;bounds sc];.plan.put[s;sc;`base;t`begin;b sc;bounds sc]]]];
    j+:1];
  ctx:`bars`cals`extra`base`stamp!(bars;cals;.plan.marketData[s;asset];b;.db.stamp);
  ctx[`flows]:.mtf.flows[asset;ctx];
  j:1;
  do[4;
    sc:scs j;
    t:bars sc;
    if[count t;
      out:.mtf.run[sc;t;cals sc;asset;ctx];
      .plan.put[s;sc;`mtf;t`begin;out;0Np]];
    j+:1];
  1b
  };
.plan.shapes:{[s;targets;bounds;enabled]
  pat:`patterns in enabled;
  geo:`geometry in enabled;
  if[not pat|geo;:0b];
  wanted:`d1`h4 inter targets;
  if[0=count wanted;:0b];
  scs:$[pat;`d1`h4;wanted];
  daily:`bars`results`cal!(.sch.raw .sch.byScale `d1;.plan.none;.db.emptyCal);
  j:0;
  do[count scs;
    sc:scs j;
    t:.db.readRaw[.sch.byScale sc;s];
    if[count t;
      c:.db.calendar[s;sc];
      piv:.swing.cover[.swing.run[sc;t];t;c];
      if[(sc=`d1)&0<count c;piv[`atr]:.base.atrOn[14;sc;t;c]];
      if[geo&sc in wanted;
        r:.geo.run[sc;t;c;.db.asset s;piv];
        .plan.put[s;sc;`geometry;t`begin;r;bounds sc]];
      if[pat;
        a:.patterns.run[sc;t;c;.db.asset s;piv;daily];
        if[sc=`d1;daily:`bars`results`cal!(t;a;c)];
        if[(sc in wanted)|(sc=`h4)&`d1 in wanted;
          lo:$[(sc=`h4)&`d1 in wanted;0Np;bounds sc];
          .plan.put[s;sc;`patterns;t`begin;a;lo]]]];
    j+:1];
  1b
  };
.plan.one:{[s;events;full;enabled]
  local:events where s=events`secid;
  affected:distinct (local`nm) inter .sch.candles;
  targets:$[full;.sch.scales;.sch.scale affected];
  bounds:.sch.scales!5#0Np;
  if[not full;
    j:0;
    do[count affected;
      nm:affected j;
      bounds[.sch.scale nm]:min local[`lo] where nm=local`nm;
      j+:1]];
  $[`mtf in enabled;
    .plan.cross[s;$[`base in enabled;targets;0#targets];bounds];
    if[`base in enabled;.plan.baseOnly[s;;]'[targets;bounds targets]]];
  .plan.shapes[s;targets;bounds;enabled];
  1b
  };
.plan.schedule:{[events;force]
  full:force|any events`deep;
  .plan.log::0#.plan.log;
  if[full;.plan.cache::.plan.none;.io.clear .sch.groups];
  ids:$[full;.db.instruments[];`symbol$()];
  needed:distinct events[`secid] where events[`nm] in .sch.candles;
  if[`mtf in .db.enabled;
    x:events where not events[`nm] in `moex_megaalerts_stock`moex_megaalerts_futures;
    u:x[`secid] where x[`nm]=`moex_futoi_5m;
    needed:distinct needed,(x`secid),.db.assets[`secid] where .db.assets[`underlying] in u];
  todo:$[full;ids;needed];
  if[count .db.enabled;.plan.one[;events;full;.db.enabled] each todo];
  .db.save[];
  `mode`changes`jobs!($[full;`full;`head];sum events`n;.plan.log)
  };

/ При включении, отключении или явном пересчёте одного графа другие не переписываем.
.plan.switch:{[ev;off;run]
  .plan.log::0#.plan.log;
  if[`base in off,run;.plan.cache::.plan.none];
  .io.clear distinct off,run;
  if[count run;.plan.one[;ev;1b;run] each .db.instruments[]];
  .db.save[];
  .db.mark 0b;
  `mode`changes`jobs!(`graphs;0;.plan.log)
  };
