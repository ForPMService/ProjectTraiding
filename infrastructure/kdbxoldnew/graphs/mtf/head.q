/ Межтаймфреймовые зависимости для головы. В очереди только календарные
/ позиции выхода. Существование самой свечи проверяется до загрузки контекста.
.mtf.statsHead:`projectedRows`projectedCells`coldLinks`coldM1`skippedM1`dailyPathRows`skippedByTip`reusedLinks!8#0j;
.mtf.statsHead,:`span5Rows`kept5Rows`absentTargets`incompleteMinutes`rvRejected`coldHits`noTargetSlot!7#0j;
.mtf.bump:{.mtf.statsHead[x]+:y;1b};
.mtf.step5:0D00:05:00;
.mtf.empty:([]sc:`symbol$();tm:();ks:());
.mtf.add:{[a;sc;tm;ks]
  if[0=count tm;:a];
  v:(.mtf.owned sc) inter (),ks;
  if[0=count v;:a];
  a upsert (sc;tm;v)};
.mtf.between:{[ts;r] (ts>=r`lo)&ts<r`hi};
/ Для относительных величин используются 20 предыдущих сопоставимых
/ позиций. При запоздалом событии проверяем и 20 последующих выходов.
.mtf.neighbors:{[c;j;step]
  if[0=count j;:j];
  code:.base.classes c;
  k:where code in distinct code j;
  g:k value group code k;
  v:raze {[j;step;g]
    ids:where g in j;
    i:raze ids+\:step*1+til 20;
    g distinct i where i within (0;count[g]-1)}[j;step;] each g;
  asc distinct j,v};
.mtf.follow:{[sc;c;ix;ks;step]
  if[0=count ix;:ix];
  j:ix;
  if[(any ks in .mtf.slotCols)|((sc=`d1)&`relative_open_interest_20 in ks);
    j:.mtf.neighbors[c;ix;step]];
  if[(sc=`h4)&`relative_open_interest_20 in ks;
    k:raze ix+\:step*1+til 20;
    j:asc distinct j,k where k within (0;count[c]-1)];
  j};
/ Один завершённый старший бар сопоставляется по началу или концу
/ младшего. Уровни зависят и от 19 более ранних позиций.
.mtf.lower:{[a;cs;sc;ix;to;at;ks;band]
  if[(0=count ix)|0=count ks;:a];
  c:cs sc;d:cs to;
  if[0=count d;:a];
  jj:$[band;distinct raze ix+\:til 20;ix];
  lo:c[`stop]min ix;
  / За правой границей последнего изменённого старшего интервала
  / младшие свечи уже ссылаются на другую позицию.
  start:(d at) binr lo;
  nxt:1+max jj;
  end:$[nxt<count c;(d at) binr c[`stop]nxt;count d];
  if[end<=start;:a];
  k:start+til end-start;
  j:c[`stop] bin (d at)k;
  .mtf.add[a;to;d[`begin]k where j in jj;ks]};
/ Пересечения календарных M5 с H1, H4 и D1. Собственная M5 при
/ агрегировании статистики может ещё не прийти.
.mtf.contain:{[c;f]
  j:c[`begin]bin f`begin;
  distinct j where (j>=0)&((c`stop)[j]>=f`stop)&(c`day)[j]=f`day};
/ Вклад вариации дня в HAR заканчивается через 21 следующую D1.
/ В сезонной VR до этого надо учесть 20 следующих вхождений заданного
/ пятиминутного слота, в том числе через разрывы торгового расписания.
.mtf.laterPath:{[a;cs;f;j]
  c:cs`d1;
  n:count c;
  if[(count j)=n-min j;:a];
  own:(distinct raze j+\:til 22) except j;
  own:own where own<n;
  a:.mtf.add[a;`d1;c[`begin]own;5 _ .mtf.pathCols];
  if[n=(count j)+(count own)+min j;:a];
  / Закрытие M5 входит и в следующую доходность непрерывного сегмента.
  cal:cs`m5;
  id:cal[`begin]?f`begin;
  k:1+id;
  ok:(f[`stop]=cal[`begin]k)&(f[`day]=cal[`day]k)&f[`session]=cal[`session]k;
  future:.mtf.neighbors[cal;distinct id,k where ok;1];
  days:.mtf.contain[c;cal future];
  if[0=count days;:a];
  extra:(distinct raze days+\:til 20) except j,own;
  extra:extra where extra<n;
  .mtf.add[a;`d1;c[`begin]extra;.mtf.pathCols 10 12]};
.mtf.up:{[a;cs;f;ks]
  if[(0=count f)|0=count ks;:a];
  i:0;
  do[3;
    sc:.mtf.parents i;i+:1;
    c:cs sc;
    if[count c;
      j:.mtf.contain[c;f];
      if[count j;
        direct:ks inter .mtf.owned sc;
        a:.mtf.add[a;sc;c[`begin]j;direct];
        norms:direct inter .mtf.slotCols,enlist `relative_open_interest_20;
        if[count norms;
          later:(.mtf.follow[sc;c;j;norms;1]) except j;
          a:.mtf.add[a;sc;c[`begin]later;norms];
          if[(sc=`d1)&`relative_daily_order_book_depth_20d in norms;
            a:.mtf.lower[a;cs;sc;later;`h1;`begin;last .mtf.bookRefs;0b]]];
        if[(sc=`d1)&any ks in .mtf.pathCols;
          a:.mtf.laterPath[a;cs;f;j]]]]];
  a};
/ Свеча изменяет собственные выходы и только перечисленные связи.
.mtf.barJobs:{[a;cs;r]
  sc:.sch.scale r`nm;f:r`fields;
  if[sc=`m1;
    c:cs`m5;
    start:1+c[`stop] bin r`lo;
    end:c[`begin] binr r`hi;
    j:start+til 0|end-start;
    j:j where (c[`stop]j)=.mtf.step5+c[`begin]j;
    if[1=r`n;
      delta:(r`lo)-c[`begin]j;
      j:j where delta in "n"$60000000000*til 5];
    ks:.mtf.minutes;
    if[r[`kind]=`edit;
      if[not any f in `begin`close;
        ks:`symbol$();
        if[`volume in f;ks,:.mtf.volMinute];
        if[any f in `high`low;
          ks,:.mtf.minutes 0 1 2 3 4 9 11];
        / Минута даёт цену открытия пути только в начале пятиминутки.
        if[(`open in f)&((1<>r`n)|any r[`lo]=c[`begin]j);
          ks,:enlist last .mtf.minutes]]];
    if[0=count j;.mtf.bump[`noTargetSlot;1]];
    :.mtf.add[a;`m5;c[`begin]j;ks]];
  c:cs sc;
  start:c[`begin]binr r`lo;
  end:c[`begin]binr r`hi;
  j:start+til 0|end-start;
  if[0=count j;.mtf.bump[`noTargetSlot;1];:a];
  tm:c[`begin]j;
  fresh:r[`kind] in `add`cut`mix;
  hl:fresh|any f in `high`low;
  price:hl|`close in f;
  vol:fresh|`volume in f;
  if[fresh&not r[`kind]=`cut;a:.mtf.add[a;sc;tm;.mtf.owned sc]];
  if[sc=`m5;
    if[not fresh;
      if[price;
        a:.mtf.add[a;sc;tm;(1 _ .mtf.price5),.mtf.level5];
        a:.mtf.add[a;sc;tm;last .mtf.minutes]];
      if[hl;a:.mtf.add[a;sc;tm;.mtf.minutes 9]];
      if[`open in f;a:.mtf.add[a;sc;tm;.mtf.minutes 0 5 6 11]];
      if[vol;a:.mtf.add[a;sc;tm;.mtf.vRatio]]];
    if[fresh|any f in `open`close;a:.mtf.up[a;cs;c j;.mtf.pathCols]];
    :a];
  if[price&not fresh;
    own:$[sc=`h1;.mtf.price1;sc=`h4;.mtf.price4,.mtf.level4;`symbol$()];
    a:.mtf.add[a;sc;tm;own,enlist `close_distance_from_trade_vwap_atr]];
  if[sc=`h1;
    if[vol;a:.mtf.lower[a;cs;sc;j;`m5;`begin;.mtf.vRatio;0b]];
    if[fresh;a:.mtf.lower[a;cs;sc;j;`m5;`begin;first .mtf.trade5;0b]]];
  if[price;
    fields:$[sc=`h1;.mtf.price5 0 1 3;sc=`h4;.mtf.price5 0 1 2 4;(2#.mtf.price5),last .mtf.trade5];
    a:.mtf.lower[a;cs;sc;j;`m5;`stop;fields;0b]];
  if[hl;a:.mtf.lower[a;cs;sc;j;`m5;`begin;.mtf.levelBy sc;1b]];
  if[sc=`h4;
    if[price;a:.mtf.lower[a;cs;sc;j;`h1;`stop;.mtf.price1;0b]];
    if[fresh;a:.mtf.lower[a;cs;sc;j;`h1;`begin;first .mtf.tradeRefs;0b]]];
  if[sc=`d1;
    if[price;a:.mtf.lower[a;cs;sc;j;`h4;`stop;.mtf.price4;0b]];
    if[hl;a:.mtf.lower[a;cs;sc;j;`h4;`begin;.mtf.level4;1b]];
    if[fresh;
      a:.mtf.lower[a;cs;sc;j;`h1;`begin;(1 _ .mtf.tradeRefs),.mtf.bookRefs;0b];
      a:.mtf.lower[a;cs;sc;j;`h4;`begin;.mtf.oiRefs;0b]]];
  a};
.mtf.fizJobs:{[a;cs;r]
  if[(0<count r`labels)&not `F in r`labels;:a];
  i:0;
  do[3;
    sc:.mtf.parents i;i+:1;
    c:cs sc;
    k:where .mtf.between[c`stop;r];
    j:where .mtf.between[c`begin;r]|.mtf.between[c[`begin]-.mtf.step5;r];
    a:.mtf.add[a;sc;c[`begin]k;.mtf.fizCols];
    a:.mtf.add[a;sc;c[`begin]j;first .mtf.fizCols];
    if[sc=`d1;
      a:.mtf.lower[a;cs;sc;k;`h1;`begin;last .mtf.tradeRefs;0b];
      a:.mtf.lower[a;cs;sc;distinct k,j;`h4;`begin;first .mtf.oiRefs;0b]]];
  a};
.mtf.hiJobs:{[a;cs;r]
  c:cs`d1;
  j:where (c[`stop]>=r`lo)&c[`begin]<r`hi;
  ks:$[count r`labels;.mtf.hhiCols inter r`labels;.mtf.hhiCols];
  a:.mtf.add[a;`d1;c[`begin]j;ks];
  if[any ks in `hhi_agressive_buy`hhi_agressive_sell;
    / pubHI может зависеть от последнего снимка и после его интервала.
    a:.mtf.lower[a;cs;`d1;j;`h1;`begin;.mtf.tradeRefs 2;0b]];
  a};
.mtf.feedJobs:{[a;cs;r;asset]
  mk:asset`market;fut:mk=`futures;
  if[not mk in `stock`futures;:a];
  nm:r`nm;fields:r`fields;
  if[nm=`moex_futoi_5m;
    if[fut&asset[`underlying]=r`secid;:.mtf.fizJobs[a;cs;r]];
    :a];
  if[nm=$[fut;`moex_hi2_daily_futures;`moex_hi2_daily_stock];:.mtf.hiJobs[a;cs;r]];
  if[not .db.stamp in `begin`stop;:a];
  c:cs`m5;
  times:c .db.stamp;
  start:times binr r`lo;
  end:times binr r`hi;
  f:(start;0|end-start) sublist c;
  if[0=count f;:a];
  ks:`symbol$();pub:`systime in fields;
  if[nm=`moex_order_stats_5m_stock;
    if[fut;:a];
    if[any fields in `put_vol_b`put_vol_s;ks,:.mtf.orderCols 0 2];
    if[any fields in `cancel_vol_b`cancel_vol_s;ks,:.mtf.orderCols 1 2]];
  if[nm=$[fut;`moex_trade_stats_5m_futures;`moex_trade_stats_5m_stock];
    vol:any fields in `vol_b`vol_s;
    if[vol;
      a:.mtf.add[a;`m5;f`begin;.mtf.trade5];
      ks,:4#.mtf.tradeCols;
      ks,:.mtf.tradeRefs;
      if[fut;ks,:enlist `volume_to_open_interest_ratio]];
    if[`pr_vwap in fields;ks,:enlist `close_distance_from_trade_vwap_atr];
    if[`trades in fields;ks,:4 _ .mtf.tradeCols];
    if[vol|pub;
      a:.mtf.lower[a;cs;`h1;.mtf.contain[cs`h1;f];`m5;`begin;first .mtf.trade5;0b];
      a:.mtf.lower[a;cs;`h4;.mtf.contain[cs`h4;f];`h1;`begin;first .mtf.tradeRefs;0b];
      a:.mtf.lower[a;cs;`d1;.mtf.contain[cs`d1;f];`h1;`begin;.mtf.tradeRefs 1;0b]];
    if[fut;
      if[`oi_open in fields;ks,:.mtf.oiCols 0 1];
      if[`oi_close in fields;ks,:.mtf.oiCols 0 2];
      if[any fields in `oi_open`oi_close;ks,:enlist last .mtf.oiRefs];
      if[pub|any fields in `oi_open`oi_close;
        a:.mtf.lower[a;cs;`d1;.mtf.contain[cs`d1;f];`h4;`begin;last .mtf.oiRefs;0b]]]];
  if[nm=$[fut;`moex_ob_stats_5m_futures;`moex_ob_stats_5m_stock];
    spr:any fields in `spread_l1`spread_bbo;
    dep:any fields in `vol_b`vol_s`vol_b_l10`vol_s_l10;
    if[any fields in `imbalance_vol_bbo`vol_b_l1`vol_s_l1;ks,:.mtf.bookCols 2 3];
    if[spr;ks,:(2#.mtf.bookCols),first .mtf.bookRefs];
    if[dep;ks,:(4 _ .mtf.bookCols),last .mtf.bookRefs];
    cmp:.mtf.bookRefs where pub|(spr;dep);
    a:.mtf.lower[a;cs;`d1;.mtf.contain[cs`d1;f];`h1;`begin;cmp;0b]];
  .mtf.up[a;cs;f;distinct ks]};
/ Пустые и неполные наборы минут обрабатываются до обращения к ATR
/ и историческим слотам. Закрытие M5 проверяется по календарю.
.mtf.readAt:{[nm;s;colsIn;tm] .db.points[nm;s;colsIn;tm]};
.mtf.minuteBars:{[s;tm;cs]
  times:raze tm+/:"n"$60000000000*til 5;
  .mtf.readAt[.sch.byScale `m1;s;cs;times]};
.mtf.atr1:{[s;tm]
  d:.mtf.links[s;`m1;tm;();enlist `atr];
  d`atr};
.mtf.calcMinutes:{[s;t;c;ks]
  tm:t`begin;j:c[`begin]?tm;
  valid:(c[`stop]j)=tm+.mtf.step5;
  onlyVol:all ks in .mtf.volMinute;
  fs:$[onlyVol;`begin`volume;`begin`open`high`low`close`volume];
  m:.mtf.minuteBars[s;tm;fs];
  ix:m[`begin]?/:tm+/:"n"$60000000000*til 5;
  full:valid&0=sum (count m)=ix;
  .mtf.bump[`incompleteMinutes;sum not full];
  if[onlyVol;:ks#.mtf.volumeShares[m;ix;full]];
  if[not any full;
    z:.mtf.blank[ks;count t];
    if[`missing_minute_count in ks;z[`missing_minute_count]:.mtf.ok[valid;sum (count m)=ix]];
    :z];
  a:(count t)#0n;
  if[any ks in 5#.mtf.minutes;
    at:where full;
    a[at]:.mtf.atr1[s;tm[at]+0D00:04:00]];
  / Только относительная вариация требует двадцати предыдущих окон.
  / Для несогласованного OHLC её результат уже известен и равен NULL.
  if[(last .mtf.minutes) in ks;
    ok:full&.mtf.consistent[t;m;ix];
    .mtf.bump[`rvRejected;sum full&not ok];
    prevTimes:c[`begin] (.mtf.neighbors[c;j where ok;-1] except j);
    if[(0<count prevTimes)&20<(count prevTimes)+count t;
      hist:.mtf.readAt[.sch.byScale `m5;s;`begin`open`high`low`close;prevTimes];
      if[count hist;
        t:(.sch.project[t;cols hist]),hist;
        a,:count[hist]#0n;
        m,:.mtf.minuteBars[s;hist`begin;fs]]]];
  ctx:`bars`minuteAtr!((enlist `m1)!enlist m;a);
  .mtf.pick[ks#.mtf.minute[t;c;ctx];til count tm]};
/ Точные входы берём до преобразования в real. По холодному ряду
/ перечитываем исключительно колонки, от которых зависят эти входы.
/ Для объёма достаточно запрошенных и двадцати предшествующих позиций.
/ Номера дней берём из исходного календаря, иначе скроются пропуски.
.mtf.volumeLink:{[s;sc;tm;c]
  ii:(c`begin)?tm;
  at:distinct ii where ii<count c;
  if[0=count at;:(count tm)#0n];
  ix:.mtf.neighbors[c;at;-1];
  wanted:(c`begin)ix;
  t:.mtf.readAt[.sch.byScale sc;s;`begin`volume;wanted];
  v:(t`volume)(t`begin)?wanted;
  dn:(distinct c`day)?(c`day)ix;
  gs:value group .base.classes c ix;
  z:.base.slotRatio[v;dn;gs;sc=`m5];
  z ix?ii};
.mtf.clearWork:{[]
  .mtf.dayWork::();
  .mtf.workRows::.mtf.empty;
  .mtf.workCal::(`symbol$())!();
  .mtf.cached::(`symbol$())!();
  1b};
.mtf.dayWork:();
.mtf.workRows:.mtf.empty;
.mtf.workCal:(`symbol$())!();
.mtf.cached:(`symbol$())!();
/ При первом промахе собрать нужные именно этому масштабу метки и семейства
/ всей порции. До её окончания храним только проекцию, без ценового префикса.
.mtf.requests:{[s;sc;c;tm;want]
  z:.mtf.workRows;
  hot:.plan.lookupHot[s;sc];
  i:0;
  do[count z;
    r:z i;i+:1;
    if[(sc=`m1)&(r[`sc]=`m5)&any r[`ks] in 5#.mtf.minutes;
      mm:r[`tm]+0D00:04:00;
      if[count hot;mm:mm except hot[`t;`begin]];
      tm,:mm];
    if[(sc<>`m1)&(.mtf.targets?r`sc)<=.mtf.targets?sc;
      bf:.mtf.needBase[r`sc;sc;r`ks];
      if[count bf;
        times:r`tm;
        if[sc<>r`sc;
          cc:.mtf.workCal r`sc;
          end:cc[`stop]cc[`begin]?times;
          if[not `volume in bf;times:0#times];
          if[`price in bf;times,:end];
          times:c[`begin]c[`stop]bin times];
        times:times where not null times;
        if[count hot;times:times except hot[`t;`begin]];
        if[count times;tm,:times;want:want union bf]]]];
  (asc distinct tm;want)};
.mtf.coldLinks:{[s;sc;tm;c;want]
  if[all want in enlist `volume;
    :(enlist `relative_volume_at_time_20d)!enlist .mtf.volumeLink[s;sc;tm;c]];
  if[0=count .mtf.workRows;:.mtf.fromStart[s;sc;tm;c;want]];
  if[sc in key .mtf.cached;
    a:.mtf.cached sc;
    if[all tm in a 0;
      .mtf.bump[`coldHits;1];
      :.mtf.pick[a 1;(a 0)?tm]]];
  req:.mtf.requests[s;sc;c;tm;want];
  allTm:first req;
  d:.mtf.fromStart[s;sc;allTm;c;last req];
  .mtf.cached[sc]:(allTm;d);
  .mtf.pick[d;allTm?tm]};
.mtf.fromStart:{[s;sc;tm;c;want]
  if[sc=`m1;
    .mtf.bump[`coldM1;1];
    m:.db.range[.sch.byScale `m1;s;`begin`high`low`close;0Np;1+max tm];
    :(enlist `atr)!enlist (.base.atr[14;m])m[`begin]?tm];
  .mtf.bump[`coldLinks;1];
  fs:`begin`high`low`close;
  if[`volume in want;fs,:enlist `volume];
  t:.db.range[.sch.byScale sc;s;fs;0Np;1+max tm];
  p:.base.grid[sc;.base.position[t;c]];
  atr:.base.wild[14;.base.validRange[p;t]];
  b:(enlist `atr)!enlist atr;
  if[`price in want;
    v:"f"$t`close;
    b[`close_distance_from_ema_20_atr]:.base.ratio[v-.base.expavg[20;v;p];atr];
    b[`rsi_14]:.base.rsi[14;v;p];
    if[sc=`m5;b[`atr_normalized_log_return_1]:.base.ratio[.base.lret[1;v;p];.base.ratio[atr;abs v]]]];
  if[`volume in want;
    i:t[`begin]?c`begin;
    m:.base.slotRatio[t[`volume]i;(distinct c`day)?c`day;value group .base.classes c;sc=`m5];
    b[`relative_volume_at_time_20d]:m .base.position[t;c]];
  .mtf.pick[b;t[`begin]?tm]};
/ Промах для старой даты не заставляет пересчитывать и свежие связи.
/ Сглаживание для непокрытых дат начинается от начала ряда.
.mtf.links:{[s;sc;tm;c;want]
  if[(0=count tm)|0=count want;:()];
  a:.plan.lookupHot[s;sc];
  if[0=count a;:.mtf.coldLinks[s;sc;tm;c;want]];
  ts:a[`t;`begin];ix:ts?tm;
  miss:where ix=count ts;
  if[(count miss)=count tm;:.mtf.coldLinks[s;sc;tm;c;want]];
  .mtf.bump[`reusedLinks;(count tm)-count miss];
  if[0=count miss;:.mtf.pick[a`links;ix]];
  d:.mtf.coldLinks[s;sc;tm miss;c;want];
  ks:key d;z:.mtf.pick[ks#a`links;ix];
  ks!{y[x]:z;y}[miss;;]'[z ks;d ks]};
/ Согласование биржевых рядов с выбранными слотами календаря M5.
.mtf.tradeName:{[fut] $[fut;`moex_trade_stats_5m_futures;`moex_trade_stats_5m_stock]};
.mtf.readFeed:{[s;nm;fs;tm]
  z:.mtf.readAt[nm;s;(`source_time,fs);tm];
  .mtf.align[z;fs;tm]};
.mtf.headStats:{[s;sc;t;c;data;ks;atr]
  g:data`g;tm:data`tm;fut:data`fut;
  z:(`symbol$())!();
  trade:ks inter .mtf.tradeCols;
  oi:fut&any ks in .mtf.oiCols;
  if[(0<count trade)|oi;
    / Для ссылки младшего масштаба нужны только дисбаланс и время.
    / Открытый интерес и VWAP подключаются своими семействами.
    imbalance:trade~enlist `trade_volume_imbalance;
    fs:`vol_b`vol_s`systime;
    if[(not imbalance)&0<count trade;fs,:`trades`pr_vwap];
    if[oi;fs,:`oi_open`oi_close];
    tr:.mtf.readFeed[s;.mtf.tradeName fut;fs;tm];
    if[0<count trade;
      $[imbalance;
        z[`trade_volume_imbalance]:.mtf.ratioGroup[tr`vol_b;tr`vol_s;g];
        z:z,.mtf.trade[sc;t;c;g;tr;atr]]];
    if[oi;z:z,.mtf.oi[sc;t;c;g;tr]];
    if[not `pubTrade in key z;z[`pubTrade]:.mtf.rev[tr`systime;g]]];
  if[any ks in .mtf.bookCols;
    ob:$[fut;`moex_ob_stats_5m_futures;`moex_ob_stats_5m_stock];
    fs:$[fut;`spread_l1`vol_b_l1`vol_s_l1`vol_b_l10`vol_s_l10`systime;`spread_bbo`imbalance_vol_bbo`vol_b`vol_s`systime];
    z:z,.mtf.book[sc;t;c;g;.mtf.readFeed[s;ob;fs;tm];fut]];
  if[(not fut)&any ks in .mtf.orderCols;
    os:.mtf.readFeed[s;`moex_order_stats_5m_stock;`put_vol_b`put_vol_s`cancel_vol_b`cancel_vol_s;tm];
    z:z,.mtf.order[os;g]];
  z};
.mtf.headPath:{[s;sc;u;c;g;f]
  m:.mtf.readAt[.sch.byScale `m5;s;`begin`open`close;f`begin];
  .mtf.pathStats[sc;u;c;g;f;m]};
/ Среднее требует до 22 D1. Для сезонной VR добавляются ещё 20
/ предыдущих наблюдений каждого слота M5 и предыдущая цена. При
/ пропусках допускается более длинный календарный отрезок.
.mtf.dailyPath:{[s;t;c;f]
  j:c[`begin]?t`begin;
  lo:c[`begin]0|(min j)-21;
  hi:c[`stop]max j;
  ix:where (f[`begin]>=lo)&f[`stop]<=hi;
  if[0=count ix;:(`symbol$())!()];
  at:0|(min .mtf.neighbors[f;ix;-1])-1;
  pos:0|c[`begin] bin f[`begin]at;
  lo:lo&c[`begin]pos;
  f:f where (f[`begin]>=lo)&f[`stop]<=hi;
  d:.db.range[.sch.byScale `d1;s;enlist `begin;lo;hi];
  gi:.mtf.groups[d;c;f];g:gi 1;
  if[0=count g;:(`symbol$())!()];
  u:d gi 0;
  .mtf.bump[`dailyPathRows;count f];
  p:.mtf.headPath[s;`d1;u;c;g;f];
  .mtf.pick[p;u[`begin]?t`begin]};
.mtf.select5:{[d;c;f]
  if[(0=count d)|0=count f;:0#f];
  a:f[`begin] binr d`begin;
  b:1+f[`stop] bin c[`stop]c[`begin]?d`begin;
  n:0|b-a;
  size:sum n;
  .mtf.bump[`span5Rows;0|(last b)-first a];
  .mtf.bump[`kept5Rows;size];
  if[0=size;:0#f];
  if[size=(last b)-first a;:(first a;size) sublist f];
  shift:a-(0,-1 _ sums n);
  f (til size)+raze n#'shift};
.mtf.headAgg:{[s;sc;t;cs;ks;atr]
  c:cs sc;f:cs`m5;
  isPath:any ks in .mtf.pathCols;
  if[(sc=`d1)&isPath;
    z:.mtf.headAgg[s;sc;t;cs;ks except .mtf.pathCols;atr];
    if[count .mtf.dayWork;
      path:.mtf.dayWork 1;
      if[0=count path;:z];
      :z,.mtf.pick[path;(.mtf.dayWork 0)?t`begin]];
    :z,.mtf.dailyPath[s;t;c;f]];
  asset:.db.asset s;
  stats:(asset[`market] in `stock`futures)&.db.stamp in `begin`stop;
  stats:stats&any ks in .mtf.tradeCols,.mtf.oiCols,.mtf.bookCols,.mtf.orderCols;
  if[not isPath|stats;:(`symbol$())!()];
  at:c[`begin]?t`begin;
  pos:.mtf.follow[sc;c;at;ks;-1];
  ids:c[`begin]pos;
  d:$[count[pos]>count at;.mtf.readAt[.sch.byScale sc;s;enlist `begin;ids];([]begin:t`begin)];
  if[stats&any ks in .mtf.tradeCols;
    j:t[`begin]?d`begin;
    d[`close]:$[`close in cols t;t[`close]j;count[d]#0n];
    atr:atr j];
  / Оставляем только слоты M5 реально запрошенных родительских свечей.
  / Одна проекция по всем ключам позволяет открыть каждую часть за один проход.
  f:.mtf.select5[d;c;f];
  if[0=count f;:(`symbol$())!()];
  gi:.mtf.groups[d;c;f];g:gi 1;
  if[0=count g;:(`symbol$())!()];
  u:d gi 0;
  z:(`symbol$())!();
  if[isPath;z:.mtf.headPath[s;sc;u;c;g;f]];
  if[stats;
    data:`g`tm`fut!(g;f .db.stamp;asset[`market]=`futures);
    z:z,.mtf.headStats[s;sc;u;c;data;ks;atr gi 0]];
  .mtf.pick[z;u[`begin]?t`begin]};
.mtf.headFlow:{[s;sc;t;cs;ks;atr]
  c:cs sc;n:count t;
  z:.mtf.blank[.sch.owned[.sch.byScale sc;`mtf];n];
  z:z,(`pubTrade`pubBook`pubFiz`pubHI!4#enlist n#0Np);
  if[(0=n)|0=count ks;:z];
  if[count cs`m5;z:z,.mtf.headAgg[s;sc;t;cs;ks;atr]];
  asset:.db.asset s;mk:asset`market;
  if[not mk in `stock`futures;:z];
  lo:first t`begin;
  hi:1+c[`stop]c[`begin]?last t`begin;
  if[(mk=`futures)&(not null asset`underlying)&any ks in .mtf.fizCols;
    fs:`secid`source_time`clgroup`sess_id`seqnum`pos`pos_long`pos_short`trade_session_date`systime;
    oi:.db.range[`moex_futoi_5m;asset`underlying;fs;lo-.mtf.step5;hi];
    z:z,.mtf.fiz[sc;t;c;oi;asset]];
  if[(sc=`d1)&any ks in .mtf.hhiCols;
    keyHI:$[mk=`futures;`moex_hi2_daily_futures;`moex_hi2_daily_stock];
    hi2:.db.range[keyHI;s;`source_time`metric`value`systime;lo;hi];
    z:z,.mtf.hhi[t;c;hi2]];
  z};
/ Межрядные сопоставления используют показатели до их приведения к real.
.mtf.needFlow:{[sc;parent;ks]
  k:`symbol$();
  if[sc=parent;
    k:ks inter .mtf.families;
    if[any ks in .mtf.tradeRefs;k,:enlist `trade_volume_imbalance];
    if[(first .mtf.bookRefs)in ks;k,:enlist `median_bid_ask_spread_bps];
    if[(last .mtf.bookRefs)in ks;k,:enlist `relative_order_book_depth_at_time_20d];
    if[(first .mtf.oiRefs)in ks;k,:enlist `relative_individual_net_position_change];
    if[(last .mtf.oiRefs)in ks;k,:enlist `relative_open_interest_change];
    :distinct k];
  if[(parent=`h1)&(first .mtf.trade5) in ks;k,:enlist `trade_volume_imbalance];
  if[(parent=`h4)&(first .mtf.tradeRefs) in ks;k,:enlist `trade_volume_imbalance];
  if[parent=`d1;
    if[(.mtf.tradeRefs 1)in ks;k,:enlist `trade_volume_imbalance];
    if[(.mtf.tradeRefs 2)in ks;k,:`hhi_agressive_buy`hhi_agressive_sell];
    if[(.mtf.tradeRefs 3)in ks;k,:enlist `individual_net_position_share];
    if[(first .mtf.bookRefs)in ks;k,:enlist `median_bid_ask_spread_bps];
    if[(last .mtf.bookRefs)in ks;k,:enlist `relative_daily_order_book_depth_20d];
    if[(first .mtf.oiRefs)in ks;k,:enlist `relative_individual_net_position_change];
    if[(last .mtf.oiRefs)in ks;k,:enlist `relative_open_interest_change]];
  k};
/ Направления ценовых связей фиксируются один раз. В частности,
/ разность RSI между H1 и H4 не требует сглаживания дневной истории.
.mtf.priceNeeds:.mtf.targets!(.mtf.price5 1 2 3 4;(.mtf.price5 0 1 3),.mtf.price1;(.mtf.price5 0 1 2 4),.mtf.price1,.mtf.price4;(2#.mtf.price5),.mtf.price4,last .mtf.trade5);
.mtf.needBase:{[sc;p;ks]
  k:`symbol$();
  if[(p in `m5`h1)&(first .mtf.vRatio)in ks;k,:enlist `volume];
  if[any ks in .mtf.priceNeeds p;k,:enlist `price];
  if[(p=sc)&any ks in .mtf.level5,.mtf.level4,enlist `close_distance_from_trade_vwap_atr;k,:enlist `atr];
  k};
.mtf.ctx:{[s;sc;t;cs;ks]
  c:cs sc;b:t`begin;e:c[`stop]c[`begin]?b;
  empty:([]begin:`timestamp$();high:`real$();low:`real$());
  bars:bands:.mtf.targets!4#enlist empty;
  base:flows:.mtf.targets!4#enlist ();
  ids:.mtf.targets where (.mtf.targets?.mtf.targets)>=.mtf.targets?sc;
  i:0;
  do[count ids;
    p:ids i;i+:1;cal:cs p;
    bf:.mtf.needBase[sc;p;ks];
    ff:.mtf.needFlow[sc;p;ks];
    u:empty;
    if[p=sc;u:t];
    if[(p<>sc)&(0<count cal)&0<count bf,ff;
      / Ссылки на статистику и объём привязаны к открытию, ценовые к закрытию.
      times:$[(count ff)|`volume in bf;b;0#b];
      if[`price in bf;times,:e];
      ix:cal[`stop]bin times;
      tm:cal[`begin]asc distinct ix where ix>=0;
      u:.mtf.readAt[.sch.byScale p;s;enlist `begin;tm]];
    bars[p]:u;
    links:.mtf.links[s;p;u`begin;cal;bf];
    base[p]:links;
    if[p<>`m5;
      atr:$[`atr in bf;links`atr;count[u]#0n];
      flows[p]:.mtf.headFlow[s;p;u;cs;ff;atr];
      lev:((sc=`m5)&any ks in .mtf.levelBy p)|((sc=`h4)&any ks in .mtf.level4);
      if[lev&0<count cal;
        j:cal[`stop]bin b;
        if[19<=max j;
          lo:cal[`begin]0|(min j)-19;
          bands[p]:.db.range[.sch.byScale p;s;`begin`high`low;lo;1+last b]]]]];
  `bars`bands`base`flows`cals`want`stamp!(bars;bands;base;flows;cs;ks;.db.stamp)};
.mtf.head5:{[s;t;cs;ks]
  c:cs`m5;tm:t`begin;
  z:(`symbol$())!();
  if[any ks in .mtf.minutes;z:.mtf.calcMinutes[s;t;c;ks inter .mtf.minutes]];
  if[all ks in .mtf.minutes;:z];
  ctx:.mtf.ctx[s;`m5;t;cs;ks];
  if[any ks in .mtf.level5;
    prevTm:c[`begin](c[`begin]?tm)-1;
    p:.mtf.readAt[.sch.byScale `m5;s;`begin`close;prevTm where not null prevTm];
    ctx[`prior]:p[`close]p[`begin]?prevTm;
    ctx[`atr5]:ctx[`base;`m5;`atr];
    z:z,.mtf.m5levels[ctx;t;c]];
  if[any ks in .mtf.trade5,.mtf.price5,.mtf.vRatio;
    asset:.db.asset s;
    ctx[`imb5]:(count t)#0n;
    if[(any ks in .mtf.trade5)&(asset[`market] in `stock`futures)&.db.stamp in `begin`stop;
      ts:.mtf.tradeName asset[`market]=`futures;
      times:(c .db.stamp)c[`begin]?tm;
      ctx[`extra]:(enlist ts)!enlist .mtf.readAt[ts;s;`source_time`vol_b`vol_s;times];
      ctx[`imb5]:.mtf.m5flow[t;c;asset;ctx]];
    z:z,.mtf.m5links[t;c;asset;ctx]];
  ks#z};
.mtf.emit:{[s;sc;cs;tm;ks]
  fs:enlist `begin;
  if[(sc=`m5)&any ks in (.mtf.minutes except .mtf.volMinute),.mtf.level5;fs,:`open`high`low`close];
  if[`close_distance_from_trade_vwap_atr in ks;fs,:enlist `close];
  t:.mtf.readAt[.sch.byScale sc;s;fs;tm];
  .mtf.bump[`absentTargets;(count tm)-count t];
  if[0=count t;:0];
  if[sc=`m5;z:.mtf.head5[s;t;cs;ks]];
  if[sc<>`m5;
    ctx:.mtf.ctx[s;sc;t;cs;ks];
    if[sc=`h4;ctx[`atr4]:$[any ks in .mtf.level4;ctx[`base;sc;`atr];count[t]#0n]];
    z:ks#$[sc=`h1;.mtf.h1[t;cs sc;ctx];sc=`h4;.mtf.h4[t;cs sc;ctx];ctx[`flows;sc]]];
  .mtf.bump[`projectedRows;count t];
  .mtf.bump[`projectedCells;count[t]*count ks];
  .plan.put[s;sc;`mtf;t`begin;z;first t`begin];
  count t};
.mtf.relevant:{[r]
  nm:r`nm;f:r`fields;
  if[nm in .sch.candles;
    sc:.sch.scale nm;
    if[sc in `m1`m5;:any f in `begin`open`high`low`close`volume];
    :(any f in `begin`high`low`close)|((sc=`h1)&`volume in f)];
  if[nm in `moex_trade_stats_5m_stock`moex_trade_stats_5m_futures;:any f in `source_time`vol_b`vol_s`pr_vwap`trades`systime`oi_open`oi_close];
  if[nm in `moex_ob_stats_5m_stock`moex_ob_stats_5m_futures;:any f in `source_time`vol_b`vol_s`spread_l1`spread_bbo`vol_b_l1`vol_s_l1`vol_b_l10`vol_s_l10`imbalance_vol_bbo`systime];
  if[nm=`moex_order_stats_5m_stock;:any f in `source_time`put_vol_b`put_vol_s`cancel_vol_b`cancel_vol_s];
  if[nm=`moex_futoi_5m;:((0=count r`labels)|`F in r`labels)&any f in `source_time`clgroup`sess_id`seqnum`pos`pos_long`pos_short`trade_session_date`systime];
  (nm in `moex_hi2_daily_stock`moex_hi2_daily_futures)&any f in `source_time`metric`value`systime};
/ При нескольких событиях для каждого времени нужен собственный набор полей.
.mtf.emitGroups:{[s;sc;cs;rows]
  tm:asc distinct raze rows`tm;
  if[(1=count rows)|1=count tm;:.mtf.emit[s;sc;cs;tm;distinct raze rows`ks]];
  mask:flip {[u;v] u in v}[tm;] each rows`tm;
  gs:group mask;
  / Несколько групп D1 с разными наборами полей используют один
  / непрерывный путь M5. Отдельно по группам проецируем только выход.
  if[(sc=`d1)&1<count gs;
    paths:where {any x in .mtf.pathCols} each rows`ks;
    if[count paths;
      wanted:asc distinct raze rows[`tm]paths;
      d:.mtf.readAt[.sch.byScale sc;s;enlist `begin;wanted];
      if[count d;.mtf.dayWork::(d`begin;.mtf.dailyPath[s;d;cs`d1;cs`m5])]]];
  j:0;n:0;
  do[count gs;
    ids:(value gs)j;j+:1;
    ks:distinct raze (rows`ks)where mask first ids;
    n+: .mtf.emit[s;sc;cs;tm ids;ks]];
  .mtf.dayWork::();
  n};
.mtf.followMinute:{[s;a;c]
  z:a where `m5=a`sc;
  if[0=count z;:a];
  field:last .mtf.minutes;
  ix:where {x in y}[field;] each z`ks;
  if[0=count ix;:a];
  tm:asc distinct raze z[`tm]ix;
  tip:.db.lastTime[.sch.byScale `m5;s];
  if[(null tip)|tip<=first tm;:a];
  tm:tm where tm<=tip;
  j:c[`begin]?tm;
  if[(count j)=1+(c[`begin]bin tip)-first j;:a];
  k:.mtf.neighbors[c;j;1];
  out:(c[`begin]k) except tm;
  .mtf.add[a;`m5;out where out<=tip;enlist field]};
.mtf.plan:{[s;ev]
  if[any ev[`kind] in `calendar`context;:0b];
  ev:ev where .mtf.relevant each ev;
  if[0=count ev;:1b];
  one:all ev[`nm]=.sch.byScale `m1;
  if[one;
    nm:.sch.byScale `m5;
    tip:.db.lastTime[nm;s];
    start:1+(min ev`lo)-.mtf.step5;
    if[(null tip)|tip<start;
      .mtf.bump[`skippedByTip;count ev];
      .mtf.bump[`skippedM1;count ev];:1b];
    if[tip>=max ev`hi;
      m5:.db.range[nm;s;enlist `begin;start;max ev`hi];
      if[0=count m5;.mtf.bump[`skippedM1;count ev];:1b]]];
  scs:$[one;enlist `m5;.mtf.targets];
  / Исправление объёма M5 или H1 затрагивает только отношение объёмов.
  if[(not one)&(all ev[`nm]in .sch.byScale `m1`m5`h1)&all ev[`kind]=`edit;
    fields:distinct raze ev`fields;
    if[not any fields in `begin`open`close`high`low;scs:`m5`h1]];
  cs:scs!.db.calendar[s;]each scs;
  asset:.db.asset s;
  a:.mtf.empty;i:0;
  do[count ev;
    r:ev i;i+:1;
    a:$[r[`nm]in .sch.candles;.mtf.barJobs[a;cs;r];.mtf.feedJobs[a;cs;r;asset]]];
  / Поздняя минута влияет также на сезонную норму последующих M5.
  / Правого контекста у текущей последней пятиминутки нет.
  a:.mtf.followMinute[s;a;cs`m5];
  targets:distinct a`sc;
  .mtf.workRows::a;
  .mtf.workCal::cs;
  i:0;
  do[count targets;
    sc:targets i;i+:1;
    rows:a where sc=a`sc;
    .mtf.emitGroups[s;sc;cs;rows]];
  .mtf.clearWork[];
  1b};
