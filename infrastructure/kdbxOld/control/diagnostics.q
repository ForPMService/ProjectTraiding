/ Диагностика MTF выполняется только по отдельному запросу и ничего не записывает.
/ Счётчики относятся к текущему инструменту. Условные проверки могут пересекаться.
/ checked — проверено, n — удовлетворили условию, rejected — остальные.
/ sample1..3 — первые отклонённые ключи UTC. Для двух строк *Output в n и
/ образцах показаны сами ошибки. Ключи *Slots — начала интервалов M5.
.diag.empty:([]secid:`symbol$();sc:`symbol$();field:`symbol$();reason:`symbol$();n:`long$();checked:`long$();rejected:`long$();sample1:`timestamp$();sample2:`timestamp$();sample3:`timestamp$());
.diag.minuteField:`relative_realized_variance_at_time_1m_20d;
.diag.tradeFields:`trade_volume_imbalance`buy_dominant_interval_share`close_distance_from_trade_vwap_atr`trade_volume_imbalance_change`relative_daily_trade_count_20d;
.diag.bookField:`relative_daily_order_book_depth_20d;
.diag.oiFields:`relative_open_interest_change`volume_to_open_interest_ratio`relative_open_interest_20;
.diag.fizFields:`individual_net_position_share`relative_individual_net_position_change;
.diag.dailyFields:.diag.tradeFields,.diag.bookField,.diag.oiFields,.diag.fizFields;
.diag.hourFields:`mtf_log_relative_order_book_depth_ratio_1h_1d`mtf_trade_volume_imbalance_gap_1h_1d`mtf_trade_volume_imbalance_vs_1d_individual_net_position;
.diag.checks:{[k;tm;labels;masks]
  a:.diag.empty;
  j:0;
  do[count labels;
    r:labels j;
    ok:masks j;
    .sch.must[(count ok)=count tm;"diagnostics length"];
    n:"j"$sum ok;
    bad:$[r in `missingOutput`unexpectedOutput;ok;not ok];
    ix:3 sublist where bad;
    ex:3#(tm ix),3#0Np;
    a:a upsert (k 0;k 1;k 2;r;n;"j"$count tm;"j"$(count tm)-n;ex 0;ex 1;ex 2);
    j+:1];
  a};
.diag.summary:{[k;t;c;v]
  tm:t`begin;
  known:tm in c`begin;
  ok:known&not null v;
  got:not null t k 2;
  .diag.checks[k;tm;`total`calendar`eligible`filled`missingOutput`unexpectedOutput;((count tm)#1b;known;ok;got;ok&not got;got&not ok)]};
.diag.read:{[s;sc;fields] .db.range[.sch.byScale sc;s;fields;0Np;0Np]};
/ Эталон проверки доступности окна. Сопоставляем предыдущие позиции
/ календаря напрямую, независимо от алгоритма скользящей нормы графа.
/ Пропуск любой из двадцати позиций сохраняет NULL. Текущая не входит.
.diag.prior:{[t;c;v]
  if[0=count c;:(count t)#0n];
  g:value group flip `ss`nn`len!(c`session;c`slot;c[`stop]-c`begin);
  orderBy:raze g;
  i:where 20<=raze til each count each g;
  x:v t[`begin]?c[`begin]orderBy;
  out:(count c)#0n;
  k:0;
  while[k<count i;
    j:(k;1024) sublist i;
    prev20:x flip j-/:1+til 20;
    ok:where all each not null each prev20;
    if[count ok;out[orderBy j ok]:med each prev20 ok];
    k+:1024];
  out c[`begin]?t`begin};
/ M5. Совпадения цен считаем независимо на полных путях с допустимыми доходностями.
.diag.minutes:{[s;c]
  k:s,`m5,.diag.minuteField;
  cs:`begin`open`high`low`close;
  t:.diag.read[s;`m5;cs,.diag.minuteField];
  b:t`begin;
  if[0=count t;:.diag.summary[k;t;c;0#0n]];
  m:.diag.read[s;`m1;cs];
  valid:(c[`stop]c[`begin]?b)=b+0D00:05:00;
  ix:m[`begin]?/:b+/:"n"$60000000000*til 5;
  full:valid&0=sum (count m)=ix;
  cc:"f"$m[`close]ix;
  rr:.mtf.lr'[cc;(enlist "f"$t`open),(-1 _ cc)];
  rv:sum rr*rr;
  path:full&all not null each rr;
  hasHL:(all not null each m[`high]ix)&all not null each m[`low]ix;
  prices:((t[`open]=m[`open]first ix);(t[`close]=m[`close]last ix);(t[`high]=max m[`high]ix);(t[`low]=min m[`low]ix));
  good:path&hasHL&all prices;
  x:.mtf.ok[good;rv];
  base:.diag.prior[t;c;x];
  a:.diag.summary[k;t;c;?[good&base>0;1f;0n]];
  a,:.diag.checks[k;b;`fiveMinuteSlot`fiveBars`validReturns`matchingOHLC;(valid;full;path;good)];
  i:where path;
  a,:.diag.checks[k;b i;`matchOpen`matchClose`matchHigh`matchLow`minuteExtremes;(prices,enlist hasHL)[;i]];
  i:where good;
  a,.diag.checks[k;b i;`prior20`positiveMedian;((not null base)i;(base>0)i)]};
/ Точное выравнивание на метки календаря. Для диагностики сохраняем также
/ попадание на противоположную границу, не подменяя ею правило расчёта.
.diag.sources:{[s;asset;f]
  fut:asset[`market]=`futures;
  ts:$[fut;`moex_trade_stats_5m_futures;`moex_trade_stats_5m_stock];
  ob:$[fut;`moex_ob_stats_5m_futures;`moex_ob_stats_5m_stock];
  tf:`source_time`vol_b`vol_s`trades`pr_vwap`systime;
  if[fut;tf:tf,`oi_open`oi_close];
  bf:$[fut;`source_time`spread_l1`vol_b_l10`vol_s_l10`systime;`source_time`spread_bbo`vol_b`vol_s`systime];
  a:.db.range[ts;s;tf;0Np;0Np];
  b:.db.range[ob;s;bf;0Np;0Np];
  ix:f .db.stamp;
  alt:f $[.db.stamp=`begin;`stop;`begin];
  `trade`book`future`tradeOther`bookOther!(.mtf.align[a;tf;ix];.mtf.align[b;bf;ix];fut;alt in a`source_time;alt in b`source_time)};
.diag.rollChecks:{[k;t;c;v]
  med20:.diag.prior[t;c;v];
  (.mtf.ok[med20>0;v];.diag.checks[k;t`begin;`current`prior20`positiveMedian;(not null v;not null med20;med20>0)])};
.diag.tradeChecks:{[s;t;c;g;f;env;atr]
  b:t`begin;
  ts:env`trade;
  qty:("j"$ts`vol_b)+"j"$ts`vol_s;
  ok:not null ts`source_time;
  val:(qty=0)|not null ts`pr_vwap;
  i:raze g;
  k:s,`d1`trade_volume_imbalance;
  a:.diag.checks[k;f[`begin]i;`stampSlots`otherStampSlots`volumeSlots`vwapSlots`countSlots`publicationSlots;(ok i;env[`tradeOther]i;(not null qty)i;(val&not null qty)i;(not null ts`trades)i;(not null ts`systime)i)];
  valid:.mtf.done[qty;g];
  pos:.mtf.longsum[qty;g]>0;
  a,:.diag.checks[k;b;`allStamps`allVolumes`positiveVolume`allPublicationTimes;(all each ok g;valid;pos;.mtf.done[ts`systime;g])];
  a,:.diag.checks[s,`d1`buy_dominant_interval_share;b;`allVolumes`positiveVolume;(valid;pos)];
  a,:.diag.checks[s,`d1`close_distance_from_trade_vwap_atr;b;`allVolumes`positiveVolume`allVwap`positiveATR`closePrice;(valid;pos;all each val g;atr>0;not null t`close)];
  n:count each g;
  m:n div 2;
  halves:(n>=2;.mtf.longsum[qty;m#'g]>0;.mtf.longsum[qty;m _'g]>0);
  a,:.diag.checks[s,`d1`trade_volume_imbalance_change;b;`twoOrMoreSlots`positiveFirstHalf`positiveSecondHalf;halves];
  r:.diag.rollChecks[s,`d1`relative_daily_trade_count_20d;t;c;"f"$.mtf.longsum[ts`trades;g]];
  possible:pos&(all each val g)&(atr>0)&not null t`close;
  z:.diag.tradeFields!(?[pos;1f;0n];?[pos;1f;0n];?[possible;1f;0n];?[all halves;1f;0n];r 0);
  (z;a,r 1)};
.diag.bookChecks:{[s;t;c;g;f;env]
  ob:env`book;
  dep:$[env`future;ob[`vol_b_l10]+ob`vol_s_l10;ob[`vol_b]+ob`vol_s];
  spread:ob $[env`future;`spread_l1;`spread_bbo];
  k:s,`d1,.diag.bookField;
  ok:not null ob`source_time;
  i:raze g;
  a:.diag.checks[k;f[`begin]i;`stampSlots`otherStampSlots`depthSlots`spreadSlots`publicationSlots;(ok i;env[`bookOther]i;(not null dep)i;(not null spread)i;(not null ob`systime)i)];
  valid:.mtf.done[dep;g];
  a,:.diag.checks[k;t`begin;`allStamps`allDepths`allSpreads`allPublicationTimes;(all each ok g;valid;.mtf.done[spread;g];.mtf.done[ob`systime;g])];
  r:.diag.rollChecks[k;t;c;.mtf.ok[valid;med each dep g]];
  ((enlist .diag.bookField)!enlist r 0;a,r 1)};
.diag.oiChecks:{[s;t;c;g;ts]
  a:"j"$ts[`oi_open] first each g;
  b:"j"$ts[`oi_close] last each g;
  qty:("j"$ts`vol_b)+"j"$ts`vol_s;
  out:.diag.checks[s,`d1`relative_open_interest_change;t`begin;`firstOI`positiveFirstOI`lastOI;(not null a;a>0;not null b)];
  out,:.diag.checks[s,`d1`volume_to_open_interest_ratio;t`begin;`positiveFirstOI`allVolumes;(a>0;.mtf.done[qty;g])];
  r:.diag.rollChecks[s,`d1`relative_open_interest_20;t;c;"f"$b];
  z:.diag.oiFields!(?[(a>0)&not null b;1f;0n];?[(a>0)&.mtf.done[qty;g];1f;0n];r 0);
  (z;out,r 1)};
/ Для диагностики нужны только маски допустимости. Нет расчёта полного графа.
/ Число 1f обозначает доступное значение, не его величину. Для сравнения
/ глубин оставляем знак текущей медианы при положительном знаменателе.
.diag.hourInputs:{[t;c;g;env]
  ts:env`trade;
  qty:("j"$ts`vol_b)+"j"$ts`vol_s;
  ok:.mtf.longsum[qty;g]>0;
  ob:env`book;
  dep:$[env`future;ob[`vol_b_l10]+ob`vol_s_l10;ob[`vol_b]+ob`vol_s];
  v:.mtf.ok[.mtf.done[dep;g];med each dep g];
  `trade_volume_imbalance`relative_order_book_depth_at_time_20d!(?[ok;1f;0n];.mtf.ok[.diag.prior[t;c;v]>0;v])};
.diag.stats:{[s;sc;t;c;f;env]
  out:.mtf.blank[.diag.dailyFields,`relative_order_book_depth_at_time_20d;count t];
  out:out,(`pubTrade`pubBook`pubFiz!3#enlist (count t)#0Np);
  checks:.diag.empty;
  if[(0=count t)|(0=count c)|(0=count f);
    if[sc=`d1;checks:.diag.checks[s,`d1`trade_volume_imbalance;t`begin;`hasSlots`stampConfigured;((count t)#0b;(count t)#.db.stamp in `begin`stop)]];
    :(out;checks)];
  gi:.mtf.groups[t;c;f];
  g:gi 1;
  sel:gi 0;
  if[sc=`d1;
    checks:.diag.checks[s,`d1`trade_volume_imbalance;t`begin;`hasSlots`stampConfigured;((til count t) in sel;(count t)#.db.stamp in `begin`stop)]];
  if[(0=count g)|0=count env;:(out;checks)];
  u:t sel;
  if[sc=`h1;:(out,.mtf.pick[.diag.hourInputs[u;c;g;env];sel?til count t];checks)];
  attr14:(.base.atrOn[14;sc;t;c])sel;
  trade:.diag.tradeChecks[s;u;c;g;f;env;attr14];
  book:.diag.bookChecks[s;u;c;g;f;env];
  z:(trade 0),book 0;
  checks,: (trade 1),book 1;
  z[`pubTrade]:.mtf.rev[env[`trade;`systime];g];
  z[`pubBook]:.mtf.rev[env[`book;`systime];g];
  if[env`future;
    oi:.diag.oiChecks[s;u;c;g;env`trade];
    z:z,oi 0;
    checks,:oi 1];
  (out,.mtf.pick[z;sel?til count t];checks)};
/ FUTOI и обычный открытый интерес в статистике сделок — разные источники.
/ На правой границе допускается более поздняя публикация, на левой — нет.
.diag.fizChecks:{[s;t;c;oi;asset]
  ok:(oi[`secid]=asset`underlying)&oi[`clgroup]="F";
  b:t`begin;
  k:c[`begin]?b;
  e:c[`stop]k;
  d:c[`day]k;
  fg:oi where ok;
  a:fg where not (null fg`systime)|(null fg`sess_id)|null fg`seqnum;
  l:.mtf.fizStart[a;b;t;c];
  r:a (a[`source_time]?e);
  valid:((not null l`systime)&l[`systime]<=b)&not null r`systime;
  ord:(l[`sess_id]<>r`sess_id)|l[`seqnum]<r`seqnum;
  initial:("j"$l`pos_long)+abs "j"$l`pos_short;
  final:("j"$r`pos_long)+abs "j"$r`pos_short;
  share:s,`d1`individual_net_position_share;
  out:.diag.checks[share;b;`assetRows`groupF`dayWithF`exactRight`rightMetadata`rightTradingDate`positiveFinal`rightPosition;((count b)#0<count oi;(count b)#0<count fg;d in fg`trade_session_date;e in fg`source_time;not null r`systime;d=r`trade_session_date;final>0;not null r`pos)];
  change:s,`d1`relative_individual_net_position_change;
  out,:.diag.checks[change;b;`exactLeft`leftMetadata`leftKnownExact`leftKnownFallback`bothPublished`sequenceOrNewSession;(b in fg`source_time;b in a`source_time;b=l`source_time;(not null l`source_time)&b<>l`source_time;valid;valid&ord)];
  both:not (null l`pos)|null r`pos;
  out,:.diag.checks[change;b;`leftTradingDate`rightTradingDate`positiveInitial`bothPositions;(d=l`trade_session_date;d=r`trade_session_date;initial>0;both)];
  pass:(d=r`trade_session_date)&(final>0)&not null r`pos;
  diff:valid&ord&both&(initial>0)&(d=l`trade_session_date)&d=r`trade_session_date;
  z:(.diag.fizFields,`pubFiz)!(?[pass;1f;0n];?[diff;1f;0n];r`systime);
  (z;out)};
.diag.daily:{[s;t;c;asset;f;env]
  pair:.diag.stats[s;`d1;t;c;f;env];
  out:pair 0;
  a:pair 1;
  fut:asset[`market]=`futures;
  known:fut&not null asset`underlying;
  a,:.diag.checks[s,`d1`individual_net_position_share;t`begin;`future`mappedUnderlying;((count t)#fut;(count t)#known)];
  if[known&(0<count t)&0<count c;
    cs:`secid`source_time`clgroup`sess_id`seqnum`pos`pos_long`pos_short`trade_session_date`systime;
    oi:.db.range[`moex_futoi_5m;asset`underlying;cs;0Np;0Np];
    r:.diag.fizChecks[s;t;c;oi;asset];
    a,:r 1;
    out:out,r 0];
  j:0;
  do[count .diag.dailyFields;
    name:.diag.dailyFields j;
    a,:.diag.summary[s,`d1,name;t;c;out name];
    j+:1];
  (out;a)};
/ H1. Завершившаяся D1 выбирается к началу H1, затем сверяется публикация.
.diag.hours:{[s;t;c;z;td;cd;zd]
  b:t`begin;
  ix:.mtf.ix[cd;td;b];
  a:.diag.empty;
  j:0;
  do[3;
    k:s,`h1,.diag.hourFields j;
    left:z (`relative_order_book_depth_at_time_20d`trade_volume_imbalance`trade_volume_imbalance j);
    right:zd[`relative_daily_order_book_depth_20d`trade_volume_imbalance`individual_net_position_share j]ix;
    pub:zd[`pubBook`pubTrade`pubFiz j]ix;
    known:(not null pub)&pub<=b;
    a,:.diag.checks[k;b;`hourValue`completedDay`dayValue`publicationTime`publishedByHour;(not null left;ix<count td;not null right;not null pub;known)];
    if[j=0;a,:.diag.checks[k;b;`positiveHour`positiveDay;(left>0;right>0)]];
    expected:known&$[j=0;(left>0)&right>0;not (null left)|null right];
    a,:.diag.summary[k;t;c;?[expected;1f;0n]];
    j+:1];
  a};
.diag.coverage:{[s]
  .sch.must[(-11h=type s)&not null s;"instrument symbol expected"];
  .sch.must[`mtf in .db.enabled;"diagnostics requires MTF"];
  f:.db.calendar[s;`m5];
  a:.diag.minutes[s;f];
  asset:.db.asset s;
  available:(asset[`market] in `stock`futures)&.db.stamp in `begin`stop;
  env:$[available&0<count f;.diag.sources[s;asset;f];()];
  td:.diag.read[s;`d1;`begin`high`low`close,.diag.dailyFields];
  cd:.db.calendar[s;`d1];
  d:.diag.daily[s;td;cd;asset;f;env];
  t:.diag.read[s;`h1;`begin,.diag.hourFields];
  c:.db.calendar[s;`h1];
  h:.diag.stats[s;`h1;t;c;f;env];
  a,(d 1),.diag.hours[s;t;c;h 0;td;cd;d 0]};
