/ Межтаймфреймовые признаки. Интервалы календаря [begin,stop), время UTC.
/ Все векторы одного инструмента в хронологическом порядке. Отсутствие
/ ожидаемой строки не разрешает использовать соседнюю фактическую.
/ Состав семейства одинаков на полном и ограниченном проходах.
.mtf.targets:`m5`h1`h4`d1;
.mtf.parents:`h1`h4`d1;
.mtf.owned:.mtf.targets!.sch.owned[;`mtf]each .sch.byScale .mtf.targets;
.mtf.volMinute:`last_minute_volume_share`minute_volume_share_slope;
.mtf.minutes:`minute_1_atr_normalized_log_return`minute_2_atr_normalized_log_return`minute_3_atr_normalized_log_return`minute_4_atr_normalized_log_return`minute_5_atr_normalized_log_return`rising_minute_count`minute_direction_change_count`last_minute_volume_share`minute_volume_share_slope`last_minute_true_range_to_5m_range`missing_minute_count`relative_realized_variance_at_time_1m_20d;
.mtf.vRatio:enlist `mtf_log_relative_volume_ratio_5m_1h;
.mtf.trade5:`mtf_trade_volume_imbalance_gap_5m_1h`mtf_trade_volume_imbalance_vs_1d_ema_20_position;
.mtf.price5:`mtf_ema_20_position_consensus_1h_4h_1d`mtf_local_ema_20_position_alignment_1h_4h_1d`mtf_impulse_vs_4h_ema_20_position`mtf_rsi_gap_5m_1h`mtf_rsi_gap_5m_4h;
.mtf.price1:`mtf_rsi_gap_1h_4h`mtf_ema_20_position_alignment_1h_4h;
.mtf.price4:`mtf_rsi_gap_4h_1d`mtf_ema_20_position_alignment_4h_1d;
.mtf.level4:`mtf_completed_high_level_distance_4h_1d_20_atr`mtf_completed_low_level_distance_4h_1d_20_atr;
.mtf.level5:(.mtf.owned `m5) except .mtf.minutes,.mtf.vRatio,.mtf.trade5,.mtf.price5;
.mtf.levelBy:.mtf.parents!{.mtf.level5 where (string .mtf.level5) like x}each ("*_1h_*";"*_4h_*";"*_1d_*");
.mtf.tradeRefs:`mtf_trade_volume_imbalance_gap_1h_4h`mtf_trade_volume_imbalance_gap_1h_1d`mtf_flow_prior_concentration_asymmetry_alignment_1h_1d`mtf_trade_volume_imbalance_vs_1d_individual_net_position;
.mtf.bookRefs:`mtf_median_bid_ask_spread_ratio_1h_1d`mtf_log_relative_order_book_depth_ratio_1h_1d;
.mtf.oiRefs:`mtf_individual_net_position_change_alignment_4h_1d`mtf_open_interest_change_alignment_4h_1d;
.mtf.tradeCols:`trade_volume_imbalance`buy_dominant_interval_share`close_distance_from_trade_vwap_atr`trade_volume_imbalance_change`relative_trade_count_at_time_20d`relative_daily_trade_count_20d;
.mtf.bookCols:`median_bid_ask_spread_bps`maximum_bid_ask_spread_bps`mean_best_level_order_book_imbalance`closing_best_level_order_book_imbalance`relative_order_book_depth_at_time_20d`relative_daily_order_book_depth_20d;
.mtf.orderCols:`order_placement_volume_imbalance`order_cancellation_volume_imbalance`cancellation_to_placement_volume_ratio;
.mtf.oiCols:`relative_open_interest_change`volume_to_open_interest_ratio`relative_open_interest_20;
.mtf.fizCols:`relative_individual_net_position_change`individual_net_position_share;
.mtf.hhiCols:{x where (string x) like "hhi_*"} .mtf.owned `d1;
.mtf.pathCols:`realized_volatility_5m`downside_semivariance_share_5m`intrabar_efficiency_ratio_5m`relative_realized_variance_at_time_5m_20d`jump_variation_share_5m`mean_realized_variance_5d`mean_realized_variance_22d`daily_realized_variance_to_previous_5d_ratio`mean_realized_variance_5d_to_22d_ratio`variance_ratio_5m_1h_20d`seasonality_adjusted_variance_ratio_5m_1h_20d`variance_ratio_5m_4h_20d`seasonality_adjusted_variance_ratio_5m_4h_20d;
.mtf.slotCols:`relative_trade_count_at_time_20d`relative_daily_trade_count_20d`relative_order_book_depth_at_time_20d`relative_daily_order_book_depth_20d`relative_realized_variance_at_time_5m_20d;
.mtf.families:.mtf.tradeCols,.mtf.bookCols,.mtf.orderCols,.mtf.oiCols,.mtf.fizCols,.mtf.hhiCols,.mtf.pathCols;
.mtf.ok:{[p;x] ?[p;"f"$x;0n]};
.mtf.rat:{[a;b] ("f"$a)%.mtf.ok[b>0;b]};
.mtf.lr:{[a;b] log .mtf.rat[.mtf.ok[a>0;a];b]};
.mtf.sgn:{[x] .mtf.ok[not null x;signum x]};
.mtf.imb:{[b;s] .mtf.rat[b-s;b+s]};
.mtf.done:{[x;g] all each (not null x)g};
.mtf.tot:{[x;g] .mtf.ok[.mtf.done[x;g];sum each x g]};
.mtf.rev:{[x;g] ?[.mtf.done[x;g];max each x g;0Np]};
.mtf.win:{[x;n] n=n msum "j"$not null x};
.mtf.blank:{[names;n] names!((count names)#enlist n#0n)};
.mtf.at:{[j;x] x j};
.mtf.pick:{[d;j] (key d)!.mtf.at[j;] each value d};
.mtf.ix:{[c;t;tm] j:c[`stop] bin tm;t[`begin]?c[`begin]j};
.mtf.bv:{[ctx;s;f;j]
  if[not s in key ctx`base;:(count j)#0n];
  d:ctx[`base;s];
  if[0=count d;:(count j)#0n];
  if[not f in key d;:(count j)#0n];
  "f"$(d f)j};
.mtf.feature:{[ctx;s;f;tm]
  i:.mtf.ix[ctx[`cals;s];ctx[`bars;s];tm];
  .mtf.bv[ctx;s;f;i]};
.mtf.ema:{[ctx;s;tm] .mtf.sgn .mtf.feature[ctx;s;`close_distance_from_ema_20_atr;tm]};
.mtf.rsi:{[ctx;s;tm] .mtf.feature[ctx;s;`rsi_14;tm]};
.mtf.stamps:{[c;ctx]
  $[ctx[`stamp] in `begin`stop;c ctx`stamp;(count c)#0Np]};

/ Предыдущие двадцать ожидаемых позиций одной фазы и длительности.
/ Для VR используется RMS исторических приращений. Текущая строка исключена.
.mtf.hist:{[v;mode]
  n:count v;
  if[n<21;:n#0n];
  a:prev v;
  good:.mtf.win[a;20];
  if[mode=`rms;:.mtf.ok[good;sqrt 20 mavg a*a]];
  i:where good;
  out:n#0n;
  k:0;
  while[k<count i;
    j:(k;4096) sublist i;
    out[j]:med each a (flip j-/:til 20);
    k+:4096];
  out};
.mtf.rolling:{[t;c;v;mode]
  / При менее чем двадцати предыдущих наблюдениях делить ещё не на что.
  if[((count c)<21)|(count t)<21;:(count t)#0n];
  g:value group flip `ss`nn`len!(c`session;c`slot;c[`stop]-c`begin);
  a:v (t[`begin]?c`begin);
  z:(count c)#0n;
  z[raze g]:raze .mtf.hist[;mode] each a g;
  z (c[`begin]?t`begin)};
.mtf.rel:{[t;c;v] .mtf.rat[v;.mtf.rolling[t;c;v;`median]]};

/ Предельные цены за ровно 20 завершённых ожидаемых интервалов B.
.mtf.band:{[ctx;s;tm]
  c:ctx[`cals;s];t:$[`bands in key ctx;ctx[`bands;s];ctx[`bars;s]];
  if[(0=count c)|0=count t;:2#enlist (count tm)#0n];
  if[`bands in key ctx;
    j:c[`stop] bin tm;
    lo:0|(min j)-19;
    c:(lo;1+(max j)-lo) sublist c];
  k:t[`begin]?c`begin;
  h:"f"$t[`high] k;l:"f"$t[`low] k;
  u:20 mmax h;v:20 mmin l;
  good:(u>v)&(.mtf.win[h;20])&.mtf.win[l;20];
  i:c[`stop] bin tm;
  (.mtf.ok[good;u]i;.mtf.ok[good;v]i)};
.mtf.levels:{[ctx;s;t;at;cp;names]
  z:.mtf.band[ctx;s;t`begin];u:z 0;v:z 1;
  p:"f"$t`close;h:"f"$t`high;l:"f"$t`low;
  mask:not (null cp)|(null p)|(null u)|null v;
  up:(cp<=u)&p>u;dn:(cp>=v)&p<v;
  bu:(cp<=u)&(p<=u)&h>u;bd:(cp>=v)&(p>=v)&l<v;
  br:.mtf.ok[mask;("j"$up)-"j"$dn];
  rej:.mtf.ok[mask&not (null h)|null l;?[bu&bd;2;("j"$bd)-"j"$bu]];
  names!(.mtf.rat[u-p;at];.mtf.rat[p-v;at];.mtf.rat[u-h;at];.mtf.rat[l-v;at];br;rej)};

/ Внутренний путь минуты. Столбцы пяти шагов в отдельных векторах.
.mtf.minute:{[t;c;ctx]
  m:ctx[`bars;`m1];n:count t;
  stopAt:c[`stop](c[`begin]?t`begin);
  b:t`begin;
  valid:stopAt=b+0D00:05:00;
  ix:m[`begin]?/:b+/:"n"$60000000000*til 5;
  full:valid&0=sum (count m)=ix;
  out:.mtf.blank[.mtf.minutes;n];
  out[`missing_minute_count]:.mtf.ok[valid;sum (count m)=ix];
  if[not any full;:out];
  cc:"f"$m[`close]ix;
  ret:.mtf.lr'[cc;(enlist "f"$t`open),(-1 _ cc)];
  atr:$[`minuteAtr in key ctx;ctx`minuteAtr;`minuteFull in key ctx;(ctx`minuteFull)last ix;(.base.atr[14;m])last ix];
  a:.mtf.rat[atr;abs last cc];
  i:0;lastRet:n#0f;sw:n#0f;rv:n#0f;pos:n#0f;
  do[5;
    x:ret i;
    out[(key out)i]:.mtf.ok[full;.mtf.rat[x;a]];
    rv+:x*x;
    pos+:x>0;
    sw+:(lastRet*x)<0;
    lastRet:?[x=0;lastRet;x];
    i+:1];
  full:full&not null rv;
  out[`rising_minute_count]:.mtf.ok[full;pos];
  out[`minute_direction_change_count]:.mtf.ok[full;sw];
  rvOk:full&.mtf.consistent[t;m;ix];
  out[`relative_realized_variance_at_time_1m_20d]:.mtf.rel[t;c;.mtf.ok[rvOk;rv]];
  out,.mtf.minuteV[t;m;ix;valid&0=sum (count m)=ix]};
/ Сопоставление собственной OHLC пятиминутки и минутного пути.
/ Цены хранятся в одной шкале real, объёмы источников могут иметь разные единицы.
.mtf.consistent:{[t;m;ix]
  h:m[`high]ix;l:m[`low]ix;
  valid:all (not null each h)&not null each l;
  valid:valid&(t[`open]=m[`open]first ix)&t[`close]=m[`close]last ix;
  valid&(t[`high]=max h)&t[`low]=min l};
.mtf.volumeShares:{[m;ix;full]
  v:m[`volume]ix;
  vtot:.mtf.ok[full&all v>=0;sum v];
  vls:((v 3)-(v 1))+2*((v 4)-v 0);
  `last_minute_volume_share`minute_volume_share_slope!(.mtf.rat[last v;vtot];.mtf.rat[vls;10*vtot])};
.mtf.minuteV:{[t;m;ix;full]
  h:"f"$m[`high]last ix;l:"f"$m[`low]last ix;p:"f"$m[`close]ix 3;
  tr:.mtf.ok[full&not (null h)|(null l)|null p;(h-l)|((abs h-p)|abs l-p)];
  z:.mtf.volumeShares[m;ix;full];
  z[`last_minute_true_range_to_5m_range]:.mtf.rat[tr;("f"$t`high)-"f"$t`low];
  z};

/ Для H1, H4, D1 сначала готовим наборы ожидаемых пятиминутных позиций.
/ Группы всегда содержат исходные позиции календаря, в том числе позиции без сделок.
.mtf.groups:{[t;c;f]
  dst:t[`begin] bin f`begin;
  ix:c[`begin]?t`begin;
  sel:where (dst>=0)&(f[`stop]<=c[`stop] ix dst)&f[`day]=c[`day] ix dst;
  g:group dst sel;
  (key g;sel value g)};
.mtf.parts:{[f;g]
  w:f[`begin];
  seg:sums "j"$(w<>prev f`stop)|(differ f`session)|differ f`day;
  part:group flip `parent`seg!(raze (count each g)#'til count g;seg raze g);
  (key[part]`parent;(raze g)value part)};
.mtf.returns:{[bars;f;g]
  ix:bars[`begin]?f`begin;
  o:"f"$bars[`open]ix;p:"f"$bars[`close]ix;
  start:prev p;
  j:first each g;
  start[j]:o j;
  .mtf.lr[p;start]};
.mtf.path:{[g;f;m;s]
  i:m[`begin]?f`begin;
  p:"f"$m[`close]i;
  o:"f"$m[`open]i first each g;
  beg:prev p;beg[first each g]:o;
  r:.mtf.lr[p;beg];
  rv:.mtf.tot[r*r;g];
  if[s=`h1;
    lo:f[`begin] first each g;
    hi:f[`stop] last each g;
    contiguous:(hi-lo)="n"$300000000000*count each g;
    rv:.mtf.ok[contiguous;rv]];
  negvar:.mtf.tot[(r*r)*r<0;g];
  eff:.mtf.rat[abs o-p last each g;.mtf.tot[abs p-beg;g]];
  `realized_volatility_5m`downside_semivariance_share_5m`intrabar_efficiency_ratio_5m!(sqrt rv;.mtf.rat[negvar;rv];.mtf.ok[not null rv;eff])};

/ Сегментная вариация и VR заново начинают ценовой путь на каждом перерыве.
.mtf.jump:{[g;par;parts;r]
  rv:.mtf.tot[r*r;g];
  u:abs r;
  p:u*prev u;
  p[first each parts]:0f;
  m:count each parts;
  pp:value group par;
  ok:((count each g)>=12)&all each (m>=2)pp;
  bv:(1.5707963267948966*(m%(m-1)))*sum each p parts;
  b:sum each bv pp;
  .mtf.ok[ok&(rv>0);(0f|rv-b)%rv]};
.mtf.blocks:{[k;seg]
  n:k*((count seg) div k);
  $[n;k cut n#seg;()]};
.mtf.vrWindow:{[k;days;v;j]
  ix:raze days j-til 20;
  if[(count ix)<20*k;:0n];
  x:v ix;
  if[any null x;:0n];
  dv:var x;
  if[(null dv)|dv<=0;:0n];
  (var sum each k cut x)%k*dv};
.mtf.vrPair:{[k;parts;par;g;r;adj;eligible]
  ids:raze each .mtf.blocks[k;] each parts;
  days:raze each ids value group par;
  n:count g;
  u:w:n#0n;
  js:where eligible;
  if[count js;
    u[js]:.mtf.vrWindow[k;days;r;] each js;
    w[js]:.mtf.vrWindow[k;days;adj;] each js];
  (u;w)};
.mtf.vr:{[t;c;g;f;pair;r]
  a:.mtf.rolling[f;f;r;`rms];
  adj:.mtf.rat[r;a];
  num:c[`begin]?t`begin;
  ok:(19=(num-19 xprev num))&.mtf.win[.mtf.tot[r;g];20];
  p:.mtf.vrPair[12;pair 1;pair 0;g;r;adj;ok];
  u:.mtf.vrPair[48;pair 1;pair 0;g;r;adj;ok];
  `variance_ratio_5m_1h_20d`seasonality_adjusted_variance_ratio_5m_1h_20d`variance_ratio_5m_4h_20d`seasonality_adjusted_variance_ratio_5m_4h_20d!(p,u)};
.mtf.segStats:{[s;t;c;f;g;m]
  pair:.mtf.parts[f;g];
  r:.mtf.returns[m;f;pair 1];
  out:(enlist `jump_variation_share_5m)!enlist .mtf.jump[g;pair 0;pair 1;r];
  if[s=`d1;out:out,.mtf.vr[t;c;g;f;pair;r]];
  out};
.mtf.dailyMean:{[v;i;k]
  good:(.mtf.win[v;k])&((k-1)=i-(k-1)xprev i);
  .mtf.ok[good;k mavg v]};
.mtf.har:{[v;t;c]
  ix:c[`begin]?t`begin;
  a:.mtf.dailyMean[v;ix;5];
  b:.mtf.dailyMean[v;ix;22];
  y:.mtf.ok[1=ix-prev ix;prev a];
  `mean_realized_variance_5d`mean_realized_variance_22d`daily_realized_variance_to_previous_5d_ratio`mean_realized_variance_5d_to_22d_ratio!(a;b;.mtf.rat[v;y];.mtf.rat[a;b])};

/ Исходные биржевые объёмы суммируются в long до деления.
.mtf.longsum:{[x;g]
  y:"j"$x;
  ?[.mtf.done[y;g];sum each y g;0Nj]};
.mtf.ratioGroup:{[b;s;g] .mtf.imb[.mtf.longsum[b;g];.mtf.longsum[s;g]]};
.mtf.change:{[s;b;v;g]
  m:count each g;
  k:m div 2;
  fst:.mtf.ratioGroup[b;v;k#'g];
  snd:.mtf.ratioGroup[b;v;k _'g];
  good:$[s=`d1;m>=2;m=$[s=`h1;12;48]];
  .mtf.ok[good;snd-fst]};
.mtf.trade:{[s;t;c;g;ts;atr]
  b:"j"$ts`vol_b;
  v:"j"$ts`vol_s;
  w:b+v;
  qty:.mtf.longsum[w;g];
  cash:.mtf.tot[?[w=0;0f;w*"f"$ts`pr_vwap];g];
  dose:.mtf.ok[qty>0;avg each (b>v)g];
  dst:.mtf.rat[("f"$t`close)-.mtf.rat[cash;qty];atr];
  z:`trade_volume_imbalance`buy_dominant_interval_share`close_distance_from_trade_vwap_atr`trade_volume_imbalance_change`pubTrade!(.mtf.ratioGroup[b;v;g];dose;dst;.mtf.change[s;b;v;g];.mtf.rev[ts`systime;g]);
  k:$[s=`d1;`relative_daily_trade_count_20d;`relative_trade_count_at_time_20d];
  z[k]:.mtf.rel[t;c;"f"$.mtf.longsum[ts`trades;g]];
  z};
.mtf.order:{[os;g]
  a:.mtf.longsum[os`put_vol_b;g];
  b:.mtf.longsum[os`put_vol_s;g];
  d:.mtf.longsum[os`cancel_vol_b;g];
  e:.mtf.longsum[os`cancel_vol_s;g];
  `order_placement_volume_imbalance`order_cancellation_volume_imbalance`cancellation_to_placement_volume_ratio!(.mtf.imb[a;b];.mtf.imb[d;e];.mtf.rat[d+e;a+b])};
.mtf.book:{[s;t;c;g;ob;fut]
  spr:"f"$ob $[fut;`spread_l1;`spread_bbo];
  imb:$[fut;.mtf.imb[ob`vol_b_l1;ob`vol_s_l1];"f"$ob`imbalance_vol_bbo];
  dep:$[fut;ob[`vol_b_l10]+ob`vol_s_l10;ob[`vol_b]+ob`vol_s];
  d:.mtf.ok[.mtf.done[dep;g];med each dep g];
  a:.mtf.ok[.mtf.done[spr;g];med each spr g];
  b:.mtf.ok[.mtf.done[imb;g];avg each imb g];
  z:`median_bid_ask_spread_bps`mean_best_level_order_book_imbalance`pubBook!(a;b;.mtf.rev[ob`systime;g]);
  if[s<>`h4;
    z[`maximum_bid_ask_spread_bps]:.mtf.ok[.mtf.done[spr;g];max each spr g];
    z[`closing_best_level_order_book_imbalance]:imb last each g];
  k:$[s=`d1;`relative_daily_order_book_depth_20d;`relative_order_book_depth_at_time_20d];
  z[k]:.mtf.rel[t;c;d];
  z};
.mtf.oi:{[s;t;c;g;ts]
  a:"j"$ts[`oi_open] first each g;
  b:"j"$ts[`oi_close] last each g;
  y:(enlist `relative_open_interest_change)!enlist .mtf.rat[b-a;a];
  if[s<>`h1;
    v:.mtf.longsum[("j"$ts`vol_b)+"j"$ts`vol_s;g];
    y[`volume_to_open_interest_ratio]:.mtf.rat[v;a];
    if[s=`d1;y[`relative_open_interest_20]:.mtf.rel[t;c;"f"$b]];
    if[s=`h4;
      series:b (t[`begin]?c`begin);
      base:(.mtf.hist["f"$series;`median])(c[`begin]?t`begin);
      y[`relative_open_interest_20]:.mtf.rat[b;base]]];
  y};

/ FIZ привязан к активу и к границам интервала. Позиция справа может
/ публиковаться позже границы. Известность левой позиции проверяется строго.
.mtf.fizStart:{[a;b;t;c]
  exact:a[`source_time]?b;
  isKnown:(exact<count a)&a[`systime][exact]<=b;
  / Если снимок на границе ещё не вышел, допустим предыдущий только
  / при календарной смежности внутри той же сессии, в пределах пяти минут.
  j:c[`begin]?t`begin;
  prevJ:j-1;
  linked:(j<count c)&(j>0)&c[`stop][prevJ]=b;
  linked:linked&(c[`day][prevJ]=c[`day]j)&c[`session][prevJ]=c[`session]j;
  back:a[`source_time]?(b-("n"$300000000000));
  fallback:?[linked&(a[`systime][back]<=b);back;count a];
  a (?[isKnown;exact;fallback])};
.mtf.fiz:{[s;t;c;oi;asset]
  ok:(oi[`secid]=asset`underlying)&(oi[`clgroup]="F")&not null oi`systime;
  ok:ok&(not null oi`sess_id)&not null oi`seqnum;
  a:oi where ok;
  k:c[`begin]?t`begin;
  b:t`begin;e:c[`stop]k;
  start:.mtf.fizStart[a;b;t;c];
  finish:a (a[`source_time]?e);
  valid:((not null start`systime)&start[`systime]<=b)&(not null finish`systime);
  valid:valid&((start[`sess_id]<>finish`sess_id)|start[`seqnum]<finish`seqnum);
  valid:valid&(c[`day][k]=finish`trade_session_date)&c[`day][k]=start`trade_session_date;
  initial:("j"$start`pos_long)+abs "j"$start`pos_short;
  final:("j"$finish`pos_long)+abs "j"$finish`pos_short;
  diff:("j"$finish`pos)-"j"$start`pos;
  out:`relative_individual_net_position_change`pubFiz!(.mtf.ok[valid;.mtf.rat[diff;initial]];finish`systime);
  if[s<>`h1;out[`individual_net_position_share]:.mtf.ok[c[`day][k]=finish`trade_session_date;.mtf.rat[finish`pos;final]]];
  out};
.mtf.hhi:{[t;c;hi]
  names:`hhi_volume`hhi_buy`hhi_sell`hhi_netflow_buy`hhi_netflow_sell`hhi_passive`hhi_agressive`hhi_passive_buy`hhi_agressive_buy`hhi_passive_sell`hhi_agressive_sell;
  e:c[`stop] (c[`begin]?t`begin);
  out:.mtf.blank[names;count t];
  pub:2#enlist (count t)#0Np;
  i:0;
  do[count names;
    f:names i;
    z:hi where hi[`metric]=f;
    row:z (z[`source_time] bin e);
    known:(row[`source_time]>=t`begin)&not null row`systime;
    v:"f"$row`value;
    out[f]:.mtf.ok[known&v within 0 10000;v%10000];
    if[f=`hhi_agressive_buy;pub[0]:row`systime];
    if[f=`hhi_agressive_sell;pub[1]:row`systime];
    i+:1];
  out[`pubHI]:(pub 0)|pub 1;
  out};
/ Одно выравнивание на календарь M5 для всех трёх старших масштабов.
/ До выборки строк оставляем только столбцы, участвующие в формулах.
.mtf.align:{[x;fields;ix]
  .mtf.pick[fields#flip x;x[`source_time]?ix]};
.mtf.feeds:{[asset;ctx]
  x:ctx`extra;ix:.mtf.stamps[ctx[`cals;`m5];ctx];
  fut:asset[`market]=`futures;
  ts:x $[fut;`moex_trade_stats_5m_futures;`moex_trade_stats_5m_stock];
  ob:x $[fut;`moex_ob_stats_5m_futures;`moex_ob_stats_5m_stock];
  tf:`vol_b`vol_s`trades`pr_vwap`systime;
  if[fut;tf:tf,`oi_open`oi_close];
  bf:$[fut;`spread_l1`vol_b_l1`vol_s_l1`vol_b_l10`vol_s_l10`systime;`spread_bbo`imbalance_vol_bbo`vol_b`vol_s`systime];
  z:`trade`book`future!(.mtf.align[ts;tf;ix];.mtf.align[ob;bf;ix];fut);
  if[not fut;z[`orders]:.mtf.align[x`moex_order_stats_5m_stock;`put_vol_b`put_vol_s`cancel_vol_b`cancel_vol_s;ix]];
  z};
.mtf.stats:{[s;t;c;g;atr;env]
  b:env`trade;
  z:.mtf.trade[s;t;c;g;b;atr],.mtf.book[s;t;c;g;env`book;env`future];
  if[env`future;:z,.mtf.oi[s;t;c;g;b]];
  z,.mtf.order[env`orders;g]};
.mtf.pathStats:{[s;u;c;g;f;m]
  z:.mtf.path[g;f;m;s];
  rv:z[`realized_volatility_5m]*z`realized_volatility_5m;
  if[s=`d1;z:z,.mtf.har[rv;u;c]];
  if[s<>`d1;z[`relative_realized_variance_at_time_5m_20d]:.mtf.rel[u;c;rv]];
  if[s<>`h1;z:z,.mtf.segStats[s;u;c;f;g;m]];
  z};
.mtf.agg:{[s;t;c;ctx]
  f:ctx[`cals;`m5];m:ctx[`bars;`m5];
  gi:.mtf.groups[t;c;f];
  g:gi 1;
  if[0=count g;:(0#`)!()];
  sel:gi 0;
  u:t sel;
  z:.mtf.pathStats[s;u;c;g;f;m];
  if[`feeds in key ctx;
    atr:$[`atr in key ctx[`base;s];ctx[`base;s;`atr];.base.atrOn[14;s;t;c]];
    z:z,.mtf.stats[s;u;c;g;atr sel;ctx`feeds]];
  .mtf.pick[z;sel?til count t]};
.mtf.flow:{[s;ctx;asset]
  t:ctx[`bars;s];c:ctx[`cals;s];n:count t;
  z:.mtf.blank[.sch.owned[.sch.byScale s;`mtf];n];
  z:z,(`pubTrade`pubBook`pubFiz`pubHI!4#enlist n#0Np);
  if[(0=n)|0=count c;:z];
  if[count ctx[`cals;`m5];z:z,.mtf.agg[s;t;c;ctx]];
  if[(asset[`market]=`futures)&not null asset`underlying;
    z:z,.mtf.fiz[s;t;c;ctx[`extra;`moex_futoi_5m];asset]];
  if[(s=`d1)&asset[`market] in `stock`futures;
    keyHI:$[asset[`market]=`futures;`moex_hi2_daily_futures;`moex_hi2_daily_stock];
    z:z,.mtf.hhi[t;c;ctx[`extra;keyHI]]];
  z};
.mtf.flows:{[asset;ctx]
  sc:`h1`h4`d1;
  if[(asset[`market] in `stock`futures)&(ctx[`stamp] in `begin`stop)&0<count ctx[`cals;`m5];
    ctx[`feeds]:.mtf.feeds[asset;ctx]];
  sc!.mtf.flow[;ctx;asset]each sc};

/ B проверяет время публикации последнего использованного источника.
.mtf.past:{[ctx;s;tm;f;pub]
  ix:.mtf.ix[ctx[`cals;s];ctx[`bars;s];tm];
  z:ctx[`flows;s];
  revAt:(z pub)ix;
  .mtf.ok[(not null revAt)&revAt<=tm;(z f)ix]};
.mtf.m5levels:{[ctx;t;c]
  calIx:c[`begin]?t`begin;
  priorIx:t[`begin]?c[`begin]calIx-1;
  cp:.mtf.ok[calIx<count c;t[`close]priorIx];
  if[`prior in key ctx;cp:ctx`prior];
  at:$[`atr5 in key ctx;ctx`atr5;.base.atrOn[14;`m5;t;c]];
  want:$[`want in key ctx;ctx`want;.mtf.owned `m5];
  h:p:d:(`symbol$())!();
  if[any want in .mtf.levelBy `h1;
    h:.mtf.levels[ctx;`h1;t;at;cp;`mtf_close_to_1h_completed_high_20_atr`mtf_close_to_1h_completed_low_20_atr`mtf_high_to_1h_completed_high_20_atr`mtf_low_to_1h_completed_low_20_atr`mtf_1h_completed_level_breakout_status_20`mtf_1h_completed_level_rejection_status_20]];
  if[any want in .mtf.levelBy `h4;
    p:.mtf.levels[ctx;`h4;t;at;cp;`mtf_close_to_4h_completed_high_20_atr`mtf_close_to_4h_completed_low_20_atr`mtf_high_to_4h_completed_high_20_atr`mtf_low_to_4h_completed_low_20_atr`mtf_4h_completed_level_breakout_status_20`mtf_4h_completed_level_rejection_status_20]];
  if[any want in .mtf.levelBy `d1;
    d:.mtf.levels[ctx;`d1;t;at;cp;`mtf_close_to_1d_completed_high_20_atr`mtf_close_to_1d_completed_low_20_atr`mtf_high_to_1d_completed_high_20_atr`mtf_low_to_1d_completed_low_20_atr`mtf_1d_completed_level_breakout_status_20`mtf_1d_completed_level_rejection_status_20]];
  h,p,d};
.mtf.m5flow:{[t;c;asset;ctx]
  r:(count t)#0n;
  if[not asset[`market] in `stock`futures;:r];
  if[not ctx[`stamp] in `begin`stop;:r];
  ts:ctx[`extra;$[asset[`market]=`futures;`moex_trade_stats_5m_futures;`moex_trade_stats_5m_stock]];
  j:ts[`source_time]?(.mtf.stamps[c;ctx]) (c[`begin]?t`begin);
  .mtf.imb["j"$ts[`vol_b]j;"j"$ts[`vol_s]j]};
.mtf.m5links:{[t;c;asset;ctx]
  b:t`begin;e:c[`stop] (c[`begin]?b);
  j:til count t;
  want:$[`want in key ctx;ctx`want;.mtf.owned `m5];
  out:(`symbol$())!();
  if[any .mtf.price5 in want;
    h:.mtf.ema[ctx;`h1;e];p:.mtf.ema[ctx;`h4;e];d:.mtf.ema[ctx;`d1;e];
    sig:(h+p+d)%3;
    x:.mtf.sgn .mtf.bv[ctx;`m5;`close_distance_from_ema_20_atr;j];
    ret:.mtf.bv[ctx;`m5;`atr_normalized_log_return_1;j];
    r:.mtf.bv[ctx;`m5;`rsi_14;j];
    out:`mtf_ema_20_position_consensus_1h_4h_1d`mtf_local_ema_20_position_alignment_1h_4h_1d`mtf_impulse_vs_4h_ema_20_position!(sig;x*sig;p*ret);
    out[`mtf_rsi_gap_5m_1h]:(r-.mtf.rsi[ctx;`h1;e])%100;
    out[`mtf_rsi_gap_5m_4h]:(r-.mtf.rsi[ctx;`h4;e])%100];
  if[any .mtf.trade5 in want;
    imb:$[`imb5 in key ctx;ctx`imb5;.mtf.m5flow[t;c;asset;ctx]];
    if[`mtf_trade_volume_imbalance_gap_5m_1h in want;
      out[`mtf_trade_volume_imbalance_gap_5m_1h]:imb-.mtf.past[ctx;`h1;b;`trade_volume_imbalance;`pubTrade]];
    if[`mtf_trade_volume_imbalance_vs_1d_ema_20_position in want;
      if[not any .mtf.price5 in want;d:.mtf.ema[ctx;`d1;e]];
      out[`mtf_trade_volume_imbalance_vs_1d_ema_20_position]:imb*d]];
  if[`mtf_log_relative_volume_ratio_5m_1h in want;
    v:.mtf.bv[ctx;`m5;`relative_volume_at_time_20d;j];
    out[`mtf_log_relative_volume_ratio_5m_1h]:.mtf.lr[v;.mtf.feature[ctx;`h1;`relative_volume_at_time_20d;b]]];
  out};
.mtf.m5:{[t;c;asset;ctx]
  .mtf.m5links[t;c;asset;ctx],.mtf.m5levels[ctx;t;c],.mtf.minute[t;c;ctx]};
.mtf.h1:{[t;c;ctx]
  b:t`begin;e:c[`stop] (c[`begin]?b);
  j:til count t;
  z:ctx[`flows;`h1];
  want:$[`want in key ctx;ctx`want;.mtf.owned `h1];
  iv:z`trade_volume_imbalance;
  if[any .mtf.price1 in want;
    r:.mtf.bv[ctx;`h1;`rsi_14;j];
    u:.mtf.sgn .mtf.bv[ctx;`h1;`close_distance_from_ema_20_atr;j];
    z[`mtf_rsi_gap_1h_4h]:(r-.mtf.rsi[ctx;`h4;e])%100;
    z[`mtf_ema_20_position_alignment_1h_4h]:u*.mtf.ema[ctx;`h4;e]];
  if[`mtf_trade_volume_imbalance_gap_1h_4h in want;
    z[`mtf_trade_volume_imbalance_gap_1h_4h]:iv-.mtf.past[ctx;`h4;b;`trade_volume_imbalance;`pubTrade]];
  if[`mtf_trade_volume_imbalance_gap_1h_1d in want;
    z[`mtf_trade_volume_imbalance_gap_1h_1d]:iv-.mtf.past[ctx;`d1;b;`trade_volume_imbalance;`pubTrade]];
  if[`mtf_median_bid_ask_spread_ratio_1h_1d in want;
    z[`mtf_median_bid_ask_spread_ratio_1h_1d]:.mtf.rat[z`median_bid_ask_spread_bps;.mtf.past[ctx;`d1;b;`median_bid_ask_spread_bps;`pubBook]]];
  if[`mtf_log_relative_order_book_depth_ratio_1h_1d in want;
    z[`mtf_log_relative_order_book_depth_ratio_1h_1d]:.mtf.lr[z`relative_order_book_depth_at_time_20d;.mtf.past[ctx;`d1;b;`relative_daily_order_book_depth_20d;`pubBook]]];
  if[`mtf_flow_prior_concentration_asymmetry_alignment_1h_1d in want;
    x:.mtf.past[ctx;`d1;b;`hhi_agressive_buy;`pubHI];
    y:.mtf.past[ctx;`d1;b;`hhi_agressive_sell;`pubHI];
    z[`mtf_flow_prior_concentration_asymmetry_alignment_1h_1d]:iv*(x-y)];
  if[`mtf_trade_volume_imbalance_vs_1d_individual_net_position in want;
    z[`mtf_trade_volume_imbalance_vs_1d_individual_net_position]:iv*.mtf.sgn .mtf.past[ctx;`d1;b;`individual_net_position_share;`pubFiz]];
  z};
.mtf.h4:{[t;c;ctx]
  b:t`begin;e:c[`stop] (c[`begin]?b);
  j:til count t;
  z:ctx[`flows;`h4];
  want:$[`want in key ctx;ctx`want;.mtf.owned `h4];
  if[any .mtf.price4 in want;
    r:.mtf.bv[ctx;`h4;`rsi_14;j];
    u:.mtf.sgn .mtf.bv[ctx;`h4;`close_distance_from_ema_20_atr;j];
    z[`mtf_rsi_gap_4h_1d]:(r-.mtf.rsi[ctx;`d1;e])%100;
    z[`mtf_ema_20_position_alignment_4h_1d]:u*.mtf.ema[ctx;`d1;e]];
  if[any .mtf.level4 in want;
    h:.mtf.band[ctx;`h4;b];d:.mtf.band[ctx;`d1;b];
    a:$[`atr4 in key ctx;ctx`atr4;.base.atrOn[14;`h4;t;c]];
    z[`mtf_completed_high_level_distance_4h_1d_20_atr]:.mtf.rat[abs (h 0)-d 0;a];
    z[`mtf_completed_low_level_distance_4h_1d_20_atr]:.mtf.rat[abs (h 1)-d 1;a]];
  if[`mtf_individual_net_position_change_alignment_4h_1d in want;
    x:.mtf.past[ctx;`d1;b;`relative_individual_net_position_change;`pubFiz];
    z[`mtf_individual_net_position_change_alignment_4h_1d]:(.mtf.sgn x)*.mtf.sgn z`relative_individual_net_position_change];
  if[`mtf_open_interest_change_alignment_4h_1d in want;
    y:.mtf.past[ctx;`d1;b;`relative_open_interest_change;`pubTrade];
    z[`mtf_open_interest_change_alignment_4h_1d]:(.mtf.sgn y)*.mtf.sgn z`relative_open_interest_change];
  z};
.mtf.run:{[s;t;c;asset;ctx]
  keysOut:.sch.owned[.sch.byScale s;`mtf];
  if[(0=count t)|(0=count c)|0=count keysOut;:.mtf.blank[keysOut;count t]];
  if[not `flows in key ctx;ctx[`flows]:.mtf.flows[asset;ctx]];
  d:$[s=`m5;.mtf.m5[t;c;asset;ctx];s=`h1;.mtf.h1[t;c;ctx];s=`h4;.mtf.h4[t;c;ctx];ctx[`flows;`d1]];
  if[not all keysOut in key d;'"mtf_output"];
  d:keysOut#d;
  absent:where not t[`begin] in c`begin;
  if[count absent;d:(key d)!.mtf.invalidate[absent;] each value d];
  d};
.mtf.invalidate:{[ix;x] x[ix]:0n;x};
