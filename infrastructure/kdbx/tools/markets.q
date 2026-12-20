/ Изолированная проверка двух графов без файлов данных и соединений.
/ Вызывается после settings.q, schema/catalog.q, graphs/base/base.q и graphs/mtf/mtf.q.
/ В каждом из 42 условных дней 8 часов. Соседние интервалы совпадают по границам.
.market.cal:{[step]
  per:480 div step;
  j:til 42*per;
  dt:2026.01.01+j div per;
  sl:j mod per;
  tm:("p"$dt)+"n"$60000000000*step*sl;
  ([]begin:tm;stop:tm+"n"$60000000000*step;day:dt;session:count[j]#`day;slot:sl)
  };
.market.bars:{[step;c]
  n:count c;
  p:"e"$100+(step*til n+1)%64f;
  a:-1 _ p;
  b:1 _ p;
  v:n#10f*step;
  flip `secid`open`close`high`low`value`volume`begin`end`ingest_priority!(n#`CHECK;a;b;b+1e;a-1e;100f*v;v;c`begin;(c`stop)-1;n#0x01)
  };
/ Только столбцы, которые читает план расчёта.
.market.feeds:{[mk;cals]
  f:cals`m5;
  n:count f;
  tm:f`begin;
  pub:f`stop;
  dt:(cals`d1)`stop;
  hi:flip `source_time`metric`value`systime!(dt;count[dt]#`hhi_volume;count[dt]#2500e;dt);
  if[mk=`stock;
    ts:([]source_time:tm;vol_b:n#6j;vol_s:n#2j;trades:n#4i;pr_vwap:n#102e;systime:pub);
    ob:([]source_time:tm;spread_bbo:n#2e;imbalance_vol_bbo:n#0.5e;vol_b:n#30j;vol_s:n#10j;systime:pub);
    os:([]source_time:tm;put_vol_b:n#9j;put_vol_s:n#3j;cancel_vol_b:n#1j;cancel_vol_s:n#3j;systime:pub);
    :`moex_trade_stats_5m_stock`moex_ob_stats_5m_stock`moex_order_stats_5m_stock`moex_hi2_daily_stock!(ts;ob;os;hi)];
  ts:([]source_time:tm;vol_b:n#6i;vol_s:n#2i;trades:n#4i;pr_vwap:n#102e;systime:pub;oi_open:n#100i;oi_close:n#125i);
  ob:([]source_time:tm;spread_l1:n#4e;vol_b_l1:n#30j;vol_s_l1:n#10j;vol_b_l10:n#100j;vol_s_l10:n#200j;systime:pub);
  pts:asc distinct tm,pub;
  k:count pts;
  oi:([]secid:k#`UNDER;source_time:pts;clgroup:k#"F";sess_id:k#1i;seqnum:"i"$til k;pos:"i"$1+til k;pos_long:"i"$10+til k;pos_short:k#-9i;trade_session_date:"d"$pts;systime:pts);
  `moex_trade_stats_5m_futures`moex_ob_stats_5m_futures`moex_futoi_5m`moex_hi2_daily_futures!(ts;ob;oi;hi)
  };
.market.validate:{[sc;grp;n;d]
  nm:.sch.byScale sc;
  fields:.sch.owned[nm;grp];
  .sch.must[(asc fields)~asc key d;"market output names"];
  types:.sch.defs[nm]`types;
  vv:.sch.cast'[types fields;d fields];
  .sch.must[all n=count each vv;"market output lengths"];
  1b
  };
.market.core:{[bars;cals;asset;sc]
  t:bars sc;
  .sch.validate[.sch.byScale sc;t];
  d:.base.run[sc;t;cals sc;asset];
  .market.validate[sc;`base;count t;d];
  d
  };
.market.link:{[asset;ctx;sc]
  t:ctx[`bars;sc];
  d:.mtf.run[sc;t;ctx[`cals;sc];asset;ctx];
  .market.validate[sc;`mtf;count t;d];
  d
  };
.market.check:{[mk]
  .sch.must[mk in `stock`futures;"market"];
  asset:`market`rub`underlying!(mk;1b;$[mk=`stock;`;`UNDER]);
  steps:1 5 60 240 480;
  cal:.market.cal each steps;
  cals:.sch.scales!cal;
  bars:.sch.scales!.market.bars'[steps;cal];
  bases:.sch.scales!.market.core[bars;cals;asset;] each .sch.scales;
  extra:.market.feeds[mk;cals];
  ctx:`bars`cals`base`extra`stamp!(bars;cals;bases;extra;`begin);
  ctx[`flows]:.mtf.flows[asset;ctx];
  scales:`m5`h1`h4`d1;
  linked:scales!.market.link[asset;ctx;] each scales;
  .sch.must[all 0=linked[`m5;`missing_minute_count];"M1 to M5"];
  .sch.must[all 0.5=linked[`h1;`trade_volume_imbalance];"trade volume"];
  .sch.must[all 0.5=linked[`h4;`mean_best_level_order_book_imbalance];"book volume"];
  .sch.must[all 0.25=linked[`d1;`hhi_volume];"HI2"];
  .sch.must[not null last linked[`d1;`seasonality_adjusted_variance_ratio_5m_4h_20d];"daily window"];
  day:linked`d1;
  $[mk=`stock;
    [.sch.must[all 0.5=day`order_placement_volume_imbalance;"stock orders"];
     .sch.must[all null day`relative_open_interest_change;"stock OI"]];
    [.sch.must[all null day`order_placement_volume_imbalance;"futures orders"];
     .sch.must[all 0.25=day`relative_open_interest_change;"futures OI"];
     .sch.must[all 0<day`relative_individual_net_position_change;"futures FUTOI"]]]
  };
