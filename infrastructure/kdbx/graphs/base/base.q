/ Основной граф. На входе один упорядоченный ряд одного инструмента.
/ Формулы опираются на реестр 4.8.2. Расчёт в float до записи в таблицу.
/ У .base.run выходные векторы имеют длину исходного ряда, включая прогрев.
/ Позиции календаря M5 и H1 измеряются в ожидаемых интервалах, D1 удвоены
/ для строгой последовательности торговых дней. M1 и H4 используют наблюдения.
/ Без расписания недоступны окна, требующие подтверждения календаря,
/ статистика пропусков, нормы по времени, первый бар сессии и 52 недели.

.base.mask:{[ok;x] ?[ok;"f"$x;0n]}
.base.ratio:{[x;y] x%?[0f=y;0n;"f"$y]}
.base.ln:{[x;y] log .base.mask[(x>0f)&(y>0f);.base.ratio[x;y]]}
.base.square:{x*x}
.base.full:{[n;x] n=n msum not null x}
.base.span:{[n;p]
  k:n-1;
  v:k xprev p;
  ok:.base.full[n;p];
  ok&(p-v)<=2*k
  }
.base.valid:{[n;x;p] .base.full[n;x]&.base.span[n;p]}
.base.ma:{[n;x;p] .base.mask[.base.valid[n;x;p];n mavg x]}
.base.hi:{[n;x;p] .base.mask[.base.valid[n;x;p];n mmax x]}
.base.lo:{[n;x;p] .base.mask[.base.valid[n;x;p];n mmin x]}

/ Инициализация средней первых n значений каждого непрерывного отрезка.
/ Обрабатываем целые отрезки встроенной ema. NULL запускает новый прогрев.
.base.smooth:{[n;alpha;x;resetAt]
  good:not null x;
  b:where good&(resetAt|not prev good);
  e:1+where good&((next resetAt)|not next good);
  ix:where n<=(e-b);
  r:(count x)#0n;
  j:0;
  do[count ix;
    i:ix j;
    a:b i;
    z:(e i)-a;
    seed:avg (a;n) sublist x;
    u:(a+n;z-n) sublist x;
    r[(a+n-1)+til 1+z-n]:alpha ema (seed,u);
    j+:1];
  r
  }
.base.wild:{[n;x] .base.smooth[n;1f%n;x;(count x)#0b]}
.base.expavg:{[n;x;p]
  .base.smooth[n;2f%(n+1);.base.mask[not null p;x];not .base.span[2;p]]
  }
.base.range:{[t]
  h:"f"$t`high;
  l:"f"$t`low;
  c:prev "f"$t`close;
  .base.mask[(not null c)&(not null h)&not null l;(h-l)|(abs h-c)|abs l-c]
  }
.base.atr:{[n;t] .base.wild[n;.base.range t]}
.base.lret:{[n;c;p]
  .base.mask[.base.valid[n+1;c;p];.base.ln[c;n xprev c]]
  }
.base.z100:{[x;p]
  u:prev x;
  ok:(.base.valid[101;x;p])&((100 mmax u)>100 mmin u);
  .base.mask[ok;.base.ratio[x-100 mavg u;(sqrt 100f%99)*100 mdev u]]
  }
.base.er:{[n;c;p]
  .base.mask[.base.valid[n+1;c;p];.base.ratio[abs c-n xprev c;n msum abs c-prev c]]
  }
/ Локальная регрессия. Вычитание первой цены каждого окна устраняет
/ зависимость точности от уровня ряда и длины предшествующей истории.
/ Перебираем смещения, не создавая матрицу всех перекрывающихся окон.
.base.reg:{[n;x;p]
  ok:.base.valid[n;x;p];
  ref:(n-1) xprev x;
  sy:sqq:xy:(count x)#0f;
  mid:(n-1)%2f;
  xx:(n*((n*n)-1))%12f;
  i:0;
  do[n;
    y:(((n-1)-i) xprev x)-ref;
    sy+:y;
    sqq+:y*y;
    xy+:(i-mid)*y;
    i+:1];
  yy:sqq-((sy*sy)%n);
  slope:.base.mask[ok;xy%xx];
  r2:.base.mask[ok&(yy>0f);1f&0f|.base.ratio[xy*xy;xx*yy]];
  (slope;r2)
  }
.base.rsi:{[n;c;p]
  dx:.base.mask[.base.span[2;p];c-prev c];
  pos:.base.wild[n;.base.mask[not null dx;0f|dx]];
  downv:.base.wild[n;.base.mask[not null dx;0f|neg dx]];
  .base.ratio[100f*pos;pos+downv]
  }
.base.dm:{[h;l;atrv;p]
  a:h-prev h;
  b:(prev l)-l;
  ok:(.base.span[2;p])&(not null a)&not null b;
  plus:.base.wild[14;.base.mask[ok;?[(a>b)&(a>0f);a;0f]]];
  minus:.base.wild[14;.base.mask[ok;?[(b>a)&(b>0f);b;0f]]];
  up:.base.ratio[100f*plus;atrv];
  dn:.base.ratio[100f*minus;atrv];
  dx:.base.ratio[100f*abs up-dn;up+dn];
  (up;dn;.base.wild[14;dx])
  }
.base.ppo:{[c;useAbs;p]
  slow:.base.expavg[26;c;p];
  line:.base.ratio[100f*((.base.expavg[12;c;p])-slow);$[useAbs;abs slow;slow]];
  sig:.base.expavg[9;line;p];
  (line;sig;line-sig)
  }
.base.stoch:{[h;l;c;p]
  a:.base.lo[14;l;p];
  b:.base.hi[14;h;p];
  k:.base.ratio[100f*(c-a);b-a];
  (k;.base.ma[3;k;p])
  }
.base.age:{[n;x;target]
  ans:(count x)#0n;
  i:0;
  do[n;
    hit:(null ans)&(not null target)&(target=i xprev x);
    ans[where hit]:"f"$i;
    i+:1];
  ans
  }
.base.runlen:{[c;p]
  dx:.base.mask[.base.span[2;p];c-prev c];
  s:signum 0f^dx;
  i:til count c;
  k:maxs ?[differ s;i;0];
  r:.base.mask[not null dx;s*1+i-k];
  if[not null first c;r[0]:0f];
  r
  }
.base.upshare:{[n;c;p]
  .base.mask[.base.valid[n+1;c;p];(n msum c>prev c)%n]
  }
.base.vshare:{[n;c;v;p]
  ok:(.base.valid[n+1;c;p])&.base.full[n;v];
  .base.mask[ok;.base.ratio[n msum ?[c>prev c;v;0f];n msum v]]
  }
.base.rank100:{[x;p]
  r:(count x)#0;
  k:1;
  do[100;r+:x>=k xprev x;k+:1];
  .base.mask[.base.valid[101;x;p];r%100f]
  }
.base.band:{[c;p]
  .base.ratio[4f*20 mdev c;abs .base.ma[20;c;p]]
  }
.base.yz:{[o;h;l;c;p]
  u:.base.ln[o;prev c];
  v:.base.ln[c;o];
  rs:((.base.ln[h;o])*.base.ln[h;c])+((.base.ln[l;o])*.base.ln[l;c]);
  ok:(.base.valid[21;c;p])&(.base.full[20;u])&(.base.full[20;v])&.base.full[20;rs];
  k:0.34%(1.34+21f%19);
  s:((20f%19)*(.base.square[20 mdev u])+k*.base.square[20 mdev v])+(1f-k)*20 mavg rs;
  .base.mask[ok&(s>=0f);sqrt 0f|s]
  }
.base.gapfilled:{[o;h;l;c;p]
  cp:prev c;
  ok:(.base.span[2;p])&(not null o)&(not null cp)&o<>cp;
  .base.mask[ok&?[o>cp;not null l;not null h];?[o>cp;l<=cp;h>=cp]]
  }
.base.illiquid:{[c;cash;asset;p]
  if[not ((asset`market)~`stock)&(asset`rub)~1b;:(count c)#0n];
  .base.mask[(.base.span[2;p])&(cash>0f);.base.ratio[abs (.base.ratio[c;prev c])-1f;cash%1000000f]]
  }

/ Расписание включает все ожидаемые свечи, даже если биржа не прислала строку.
/ Для M1 и M5 берём именно предыдущие 20 торговых дней по календарю.
/ Сопоставимые позиции группируем по сессии, номеру и длительности интервала.
.base.slotMedian:{[x;d;strict]
  n:count x;
  r:n#0n;
  if[n<21;:r];
  ok:prev .base.full[20;x];
  if[strict;ok&:20=d-20 xprev d];
  ids:where ok;
  k:0;
  while[k<count ids;
    j:(k;4096) sublist ids;
    m:med each x[(j-20)+\:til 20];
    r[j]:.base.ratio[x j;m];
    k+:4096];
  r
  }
.base.slotRatio:{[x;dayNo;sets;strict]
  out:(count x)#0n;
  k:0;
  do[count sets;
    j:sets k;
    out[j]:.base.slotMedian[x j;dayNo j;strict];
    k+:1];
  out
  }
.base.cumulative:{[v;cal]
  sessions:distinct cal`session;
  gs:value group (sessions?cal`session)+(count sessions)*"j"$cal`day;
  out:(count v)#0n;
  k:0;
  do[count gs;
    j:gs k;
    u:v j;
    out[j]:.base.mask[0=sums null u;sums u];
    k+:1];
  out
  }
/ Уплотняем классы в целые коды. Порядок справочников внутри одного
/ запуска роли не играет, одиночный расчёт применяет ту же группировку.
.base.classes:{[cal]
  sessions:distinct cal`session;
  widths:(cal`stop)-cal`begin;
  durations:distinct widths;
  code:(durations?widths)+(count durations)*cal`slot;
  (sessions?cal`session)+(count sessions)*code
  }
.base.volumes:{[sc;t;cal;at]
  za:(count t)#0n;
  if[0=count cal;:(za;za;za)];
  ix:(t`begin)?cal`begin;
  v:(t`volume)ix;
  dn:(distinct cal`day)?cal`day;
  gs:value group .base.classes cal;
  strict:sc in `m1`m5;
  rv:.base.slotRatio[v;dn;gs;strict];
  if[sc in `m1`h1;:(rv at;za;za)];
  rcash:.base.slotRatio[(t`value)ix;dn;gs;strict];
  if[sc<>`m5;:(rv at;rcash at;za)];
  cv:.base.cumulative[v;cal];
  rcum:.base.slotRatio[cv;dn;gs;strict];
  (rv at;rcash at;rcum at)
  }
.base.miss:{[at]
  width:1+at-13 xprev at;
  .base.mask[(width>=14)&.base.full[14;at];.base.ratio[width-14;width]]
  }
.base.daygap:{[o;c;at;cal;a]
  if[0=count cal;:(count c)#0n];
  d:(cal`day)at;
  ok:(1=at-prev at)&(d<>prev d);
  .base.mask[ok;.base.ratio[o-prev c;a]]
  }
/ Контроль левой границы по полному расписанию. Начало исключено.
.base.year:{[c;at;cal]
  out:(count c)#0n;
  if[0=count cal;:out];
  days:cal`day;
  firstDay:first days;
  left:(days at)-364;
  start:1+days bin left;
  need:1+at-start;
  candidates:where (not null at)&(firstDay<=left)&(need>0)&need<=1+til count c;
  k:0;
  do[count candidates;
    j:candidates k;
    b:1+j-need j;
    if[at[b]=start j;
      v:(b;need j) sublist c;
      if[not any null v;
        top:max v;
        if[top<>0f;out[j]:c[j]%top]]];
    k+:1];
  out
  }

.base.retM1:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  relative:.base.ratio[a;abs c];
  r1:.base.lret[1;c;p];
  res[`atr_normalized_log_return_1]:.base.ratio[r1;relative*sqrt 1f];
  res
  }
.base.directionM1:{[z]
  res:(`symbol$())!();
  c:z`c;p:z`p;
  res[`kaufman_efficiency_ratio_20]:.base.er[20;c;p];
  res
  }
.base.volatilityM1:{[z]
  res:(`symbol$())!();
  a:z`a;trv:z`trv;
  res[`true_range_to_atr_14]:.base.ratio[trv;a];
  res
  }
.base.activityM1:{[z]
  res:(`symbol$())!();
  at:z`at;cal:z`cal;t:z`t;
  rv:.base.volumes[`m1;t;cal;at];
  res[`relative_volume_at_time_20d]:rv 0;
  res[`missing_minute_share_14]:.base.miss[at];
  res
  }
.base.m1:{[z]
  r:.base.retM1[z];
  r,:.base.directionM1[z];
  r,:.base.volatilityM1[z];
  r,:.base.activityM1[z];
  r
  }
.base.retM5:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  relative:.base.ratio[a;abs c];
  res[`relative_atr_14]:relative;
  r1:.base.lret[1;c;p];
  res[`atr_normalized_log_return_1]:.base.ratio[r1;relative*sqrt 1f];
  res[`log_return_z_score_1]:.base.z100[r1;p];
  r5:.base.lret[5;c;p];
  res[`atr_normalized_log_return_5]:.base.ratio[r5;relative*sqrt 5f];
  res[`log_return_z_score_5]:.base.z100[r5;p];
  r20:.base.lret[20;c;p];
  res[`atr_normalized_log_return_20]:.base.ratio[r20;relative*sqrt 20f];
  res[`log_return_z_score_20]:.base.z100[r20;p];
  r50:.base.lret[50;c;p];
  res[`atr_normalized_log_return_50]:.base.ratio[r50;relative*sqrt 50f];
  res[`log_return_z_score_50]:.base.z100[r50;p];
  res[`close_to_close_volatility_20]:sqrt .base.ma[20;.base.square r1;p];
  res
  }
.base.trendM5:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  e20:.base.expavg[20;c;p];
  res[`close_distance_from_ema_20_atr]:.base.ratio[c-e20;a];
  e50:.base.expavg[50;c;p];
  res[`close_distance_from_ema_50_atr]:.base.ratio[c-e50;a];
  res[`ema_50_change_over_5_atr]:.base.ratio[e50-5 xprev e50;a];
  e100:.base.expavg[100;c;p];
  res[`close_distance_from_ema_100_atr]:.base.ratio[c-e100;a];
  res
  }
.base.momentumM5:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;
  res[`rsi_7]:.base.rsi[7;c;p];
  res[`rsi_14]:.base.rsi[14;c;p];
  res[`rsi_21]:.base.rsi[21;c;p];
  ppoVals:.base.ppo[c;1b;p];
  res[`ppo_line_12_26]:ppoVals 0;
  res[`ppo_signal_12_26_9]:ppoVals 1;
  res[`ppo_histogram_12_26_9]:ppoVals 2;
  st:.base.stoch[h;l;c;p];
  res[`stochastic_fast_k_14]:st 0;
  res[`stochastic_fast_d_14_3]:st 1;
  di:.base.dm[h;l;a;p];
  res[`positive_directional_indicator_14]:di 0;
  res[`negative_directional_indicator_14]:di 1;
  res[`adx_14]:di 2;
  res
  }
.base.directionM5:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  res[`kaufman_efficiency_ratio_20]:.base.er[20;c;p];
  fit20:.base.reg[20;c;p];
  res[`linear_regression_slope_20_atr]:.base.ratio[fit20 0;a];
  res[`linear_regression_r_squared_20]:fit20 1;
  res[`signed_close_run_length]:.base.runlen[c;p];
  res[`rising_close_share_20]:.base.upshare[20;c;p];
  res
  }
.base.volatilityM5:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;trv:z`trv;p:z`p;
  res[`true_range_to_atr_14]:.base.ratio[trv;a];
  longAtr:.base.wild[100;trv];
  res[`relative_atr_100]:.base.ratio[longAtr;abs c];
  res[`atr_ratio_14_100]:.base.ratio[a;longAtr];
  res[`relative_true_range]:.base.ratio[trv;abs c];
  res[`parkinson_volatility_20]:sqrt (.base.ma[20;.base.square .base.ln[h;l];p])%(4f*log 2f);
  res
  }
.base.candleM5:{[z]
  res:(`symbol$())!();
  o:z`o;h:z`h;l:z`l;c:z`c;a:z`a;at:z`at;cal:z`cal;
  spanHL:h-l;
  res[`candle_body_share]:.base.ratio[abs c-o;spanHL];
  res[`upper_wick_share]:.base.mask[(not null o)&not null c;.base.ratio[h-(o|c);spanHL]];
  res[`lower_wick_share]:.base.mask[(not null o)&not null c;.base.ratio[(o&c)-l;spanHL]];
  res[`close_position_in_range]:.base.ratio[c-l;spanHL];
  res[`opening_gap_atr_14]:.base.daygap[o;c;at;cal;a];
  res
  }
.base.levelsM5:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;
  hh:.base.hi[20;h;p];
  ll:.base.lo[20;l;p];
  res[`bars_since_high_20]:.base.age[20;h;hh];
  res[`bars_since_low_20]:.base.age[20;l;ll];
  res[`distance_to_high_20_atr]:.base.ratio[hh-c;a];
  res[`distance_to_low_20_atr]:.base.ratio[c-ll;a];
  hh:.base.hi[50;h;p];
  ll:.base.lo[50;l;p];
  res[`distance_to_high_50_atr]:.base.ratio[hh-c;a];
  res[`distance_to_low_50_atr]:.base.ratio[c-ll;a];
  res
  }
.base.activityM5:{[z]
  res:(`symbol$())!();
  at:z`at;cal:z`cal;t:z`t;
  rv:.base.volumes[`m5;t;cal;at];
  res[`relative_volume_at_time_20d]:rv 0;
  res[`relative_turnover_at_time_20d]:rv 1;
  res[`relative_cumulative_volume_20d]:rv 2;
  res
  }
.base.m5:{[z]
  r:.base.retM5[z];
  r,:.base.trendM5[z];
  r,:.base.momentumM5[z];
  r,:.base.directionM5[z];
  r,:.base.volatilityM5[z];
  r,:.base.candleM5[z];
  r,:.base.levelsM5[z];
  r,:.base.activityM5[z];
  r
  }
.base.retH1:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  relative:.base.ratio[a;abs c];
  res[`relative_atr_14]:relative;
  r1:.base.lret[1;c;p];
  res[`atr_normalized_log_return_1]:.base.ratio[r1;relative*sqrt 1f];
  r3:.base.lret[3;c;p];
  res[`atr_normalized_log_return_3]:.base.ratio[r3;relative*sqrt 3f];
  r6:.base.lret[6;c;p];
  res[`atr_normalized_log_return_6]:.base.ratio[r6;relative*sqrt 6f];
  res
  }
.base.trendH1:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  e20:.base.expavg[20;c;p];
  res[`close_distance_from_ema_20_atr]:.base.ratio[c-e20;a];
  res
  }
.base.momentumH1:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;
  res[`rsi_14]:.base.rsi[14;c;p];
  di:.base.dm[h;l;a;p];
  res[`adx_14]:di 2;
  res
  }
.base.directionH1:{[z]
  res:(`symbol$())!();
  c:z`c;p:z`p;
  res[`kaufman_efficiency_ratio_6]:.base.er[6;c;p];
  res
  }
.base.volatilityH1:{[z]
  res:(`symbol$())!();
  trv:z`trv;
  res[`atr_ratio_6_24]:.base.ratio[.base.wild[6;trv];.base.wild[24;trv]];
  res
  }
.base.activityH1:{[z]
  res:(`symbol$())!();
  at:z`at;cal:z`cal;t:z`t;
  rv:.base.volumes[`h1;t;cal;at];
  res[`relative_volume_at_time_20d]:rv 0;
  res
  }
.base.h1:{[z]
  r:.base.retH1[z];
  r,:.base.trendH1[z];
  r,:.base.momentumH1[z];
  r,:.base.directionH1[z];
  r,:.base.volatilityH1[z];
  r,:.base.activityH1[z];
  r
  }
.base.retH4:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  relative:.base.ratio[a;abs c];
  res[`relative_atr_14]:relative;
  r1:.base.lret[1;c;p];
  res[`atr_normalized_log_return_1]:.base.ratio[r1;relative*sqrt 1f];
  r3:.base.lret[3;c;p];
  res[`atr_normalized_log_return_3]:.base.ratio[r3;relative*sqrt 3f];
  res[`log_return_z_score_3]:.base.z100[r3;p];
  r6:.base.lret[6;c;p];
  res[`atr_normalized_log_return_6]:.base.ratio[r6;relative*sqrt 6f];
  res[`log_return_z_score_6]:.base.z100[r6;p];
  r12:.base.lret[12;c;p];
  res[`atr_normalized_log_return_12]:.base.ratio[r12;relative*sqrt 12f];
  res[`log_return_z_score_12]:.base.z100[r12;p];
  res[`close_to_close_volatility_20]:sqrt .base.ma[20;.base.square r1;p];
  res
  }
.base.trendH4:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  e20:.base.expavg[20;c;p];
  res[`close_distance_from_ema_20_atr]:.base.ratio[c-e20;a];
  res[`ema_20_change_over_5_atr]:.base.ratio[e20-5 xprev e20;a];
  e50:.base.expavg[50;c;p];
  res[`close_distance_from_ema_50_atr]:.base.ratio[c-e50;a];
  res[`ema_50_change_over_5_atr]:.base.ratio[e50-5 xprev e50;a];
  e100:.base.expavg[100;c;p];
  res[`close_distance_from_ema_100_atr]:.base.ratio[c-e100;a];
  res
  }
.base.momentumH4:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;
  res[`rsi_7]:.base.rsi[7;c;p];
  res[`rsi_14]:.base.rsi[14;c;p];
  res[`rsi_21]:.base.rsi[21;c;p];
  ppoVals:.base.ppo[c;0b;p];
  res[`ppo_line_12_26]:ppoVals 0;
  res[`ppo_signal_12_26_9]:ppoVals 1;
  res[`ppo_histogram_12_26_9]:ppoVals 2;
  st:.base.stoch[h;l;c;p];
  res[`stochastic_fast_k_14]:st 0;
  res[`stochastic_fast_d_14_3]:st 1;
  di:.base.dm[h;l;a;p];
  res[`positive_directional_indicator_14]:di 0;
  res[`negative_directional_indicator_14]:di 1;
  res[`adx_14]:di 2;
  res
  }
.base.directionH4:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  res[`kaufman_efficiency_ratio_10]:.base.er[10;c;p];
  res[`kaufman_efficiency_ratio_20]:.base.er[20;c;p];
  fit20:.base.reg[20;c;p];
  res[`linear_regression_slope_20_atr]:.base.ratio[fit20 0;a];
  res[`linear_regression_r_squared_20]:fit20 1;
  res
  }
.base.volatilityH4:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;trv:z`trv;p:z`p;
  res[`true_range_to_atr_14]:.base.ratio[trv;a];
  longAtr:.base.wild[50;trv];
  res[`relative_atr_50]:.base.ratio[longAtr;abs c];
  res[`atr_ratio_14_50]:.base.ratio[a;longAtr];
  res[`relative_true_range]:.base.ratio[trv;abs c];
  res[`atr_14_percentile_100]:.base.rank100[a;p];
  res[`bollinger_bandwidth_20_2]:.base.band[c;p];
  res[`parkinson_volatility_20]:sqrt (.base.ma[20;.base.square .base.ln[h;l];p])%(4f*log 2f);
  res
  }
.base.candleH4:{[z]
  res:(`symbol$())!();
  o:z`o;h:z`h;l:z`l;c:z`c;
  spanHL:h-l;
  res[`candle_body_share]:.base.ratio[abs c-o;spanHL];
  res[`upper_wick_share]:.base.mask[(not null o)&not null c;.base.ratio[h-(o|c);spanHL]];
  res[`lower_wick_share]:.base.mask[(not null o)&not null c;.base.ratio[(o&c)-l;spanHL]];
  res[`close_position_in_range]:.base.ratio[c-l;spanHL];
  res
  }
.base.levelsH4:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;
  hh:.base.hi[20;h;p];
  ll:.base.lo[20;l;p];
  res[`bars_since_high_20]:.base.age[20;h;hh];
  res[`bars_since_low_20]:.base.age[20;l;ll];
  hh:.base.mask[.base.span[2;p];prev hh];
  ll:.base.mask[.base.span[2;p];prev ll];
  res[`distance_to_previous_high_20_atr]:.base.ratio[hh-c;a];
  res[`distance_to_previous_low_20_atr]:.base.ratio[c-ll;a];
  res[`donchian_channel_position_20]:.base.ratio[c-ll;hh-ll];
  res[`donchian_channel_width_20_atr]:.base.ratio[hh-ll;a];
  hh:.base.hi[50;h;p];
  ll:.base.lo[50;l;p];
  hh:.base.mask[.base.span[2;p];prev hh];
  ll:.base.mask[.base.span[2;p];prev ll];
  res[`distance_to_previous_high_50_atr]:.base.ratio[hh-c;a];
  res[`distance_to_previous_low_50_atr]:.base.ratio[c-ll;a];
  res[`donchian_channel_position_50]:.base.ratio[c-ll;hh-ll];
  res[`donchian_channel_width_50_atr]:.base.ratio[hh-ll;a];
  res
  }
.base.activityH4:{[z]
  res:(`symbol$())!();
  c:z`c;v:z`v;p:z`p;at:z`at;cal:z`cal;t:z`t;
  rv:.base.volumes[`h4;t;cal;at];
  res[`relative_volume_at_time_20d]:rv 0;
  res[`relative_turnover_at_time_20d]:rv 1;
  res[`relative_volume_trend_6]:first .base.reg[6;rv 0;p];
  res[`up_bar_volume_share_6]:.base.vshare[6;c;v;p];
  res
  }
.base.h4:{[z]
  r:.base.retH4[z];
  r,:.base.trendH4[z];
  r,:.base.momentumH4[z];
  r,:.base.directionH4[z];
  r,:.base.volatilityH4[z];
  r,:.base.candleH4[z];
  r,:.base.levelsH4[z];
  r,:.base.activityH4[z];
  r
  }
.base.retD1:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  relative:.base.ratio[a;abs c];
  res[`relative_atr_14]:relative;
  r1:.base.lret[1;c;p];
  res[`log_return_1]:r1;
  res[`atr_normalized_log_return_1]:.base.ratio[r1;relative*sqrt 1f];
  res[`log_return_z_score_1]:.base.z100[r1;p];
  r5:.base.lret[5;c;p];
  res[`log_return_5]:r5;
  res[`atr_normalized_log_return_5]:.base.ratio[r5;relative*sqrt 5f];
  res[`log_return_z_score_5]:.base.z100[r5;p];
  r20:.base.lret[20;c;p];
  res[`log_return_20]:r20;
  res[`atr_normalized_log_return_20]:.base.ratio[r20;relative*sqrt 20f];
  res[`log_return_z_score_20]:.base.z100[r20;p];
  r60:.base.lret[60;c;p];
  res[`log_return_60]:r60;
  r120:.base.lret[120;c;p];
  res[`log_return_120]:r120;
  r250:.base.lret[250;c;p];
  res[`log_return_250]:r250;
  res[`close_to_close_volatility_20]:sqrt .base.ma[20;.base.square r1;p];
  res[`close_to_close_volatility_60]:sqrt .base.ma[60;.base.square r1;p];
  res
  }
.base.trendD1:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  e20:.base.expavg[20;c;p];
  res[`close_distance_from_ema_20_atr]:.base.ratio[c-e20;a];
  e50:.base.expavg[50;c;p];
  res[`close_distance_from_ema_50_atr]:.base.ratio[c-e50;a];
  e200:.base.expavg[200;c;p];
  res[`close_distance_from_ema_200_atr]:.base.ratio[c-e200;a];
  s20:.base.ma[20;c;p];
  res[`close_distance_from_sma_20_atr]:.base.ratio[c-s20;a];
  s50:.base.ma[50;c;p];
  res[`close_distance_from_sma_50_atr]:.base.ratio[c-s50;a];
  res[`sma_50_slope_10_atr]:.base.ratio[s50-10 xprev s50;10f*a];
  s100:.base.ma[100;c;p];
  res[`close_distance_from_sma_100_atr]:.base.ratio[c-s100;a];
  s200:.base.ma[200;c;p];
  res[`close_distance_from_sma_200_atr]:.base.ratio[c-s200;a];
  res[`sma_200_slope_20_atr]:.base.ratio[s200-20 xprev s200;20f*a];
  res[`sma_50_200_spread_atr]:.base.ratio[s50-s200;a];
  res
  }
.base.momentumD1:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;
  res[`rsi_14]:.base.rsi[14;c;p];
  ppoVals:.base.ppo[c;0b;p];
  res[`ppo_line_12_26]:ppoVals 0;
  res[`ppo_signal_12_26_9]:ppoVals 1;
  res[`ppo_histogram_12_26_9]:ppoVals 2;
  di:.base.dm[h;l;a;p];
  res[`positive_directional_indicator_14]:di 0;
  res[`negative_directional_indicator_14]:di 1;
  res[`adx_14]:di 2;
  res
  }
.base.directionD1:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  res[`kaufman_efficiency_ratio_20]:.base.er[20;c;p];
  fit20:.base.reg[20;c;p];
  res[`linear_regression_slope_20_atr]:.base.ratio[fit20 0;a];
  res[`linear_regression_r_squared_20]:fit20 1;
  res[`kaufman_efficiency_ratio_60]:.base.er[60;c;p];
  fit60:.base.reg[60;c;p];
  res[`linear_regression_slope_60_atr]:.base.ratio[fit60 0;a];
  res[`linear_regression_r_squared_60]:fit60 1;
  res[`signed_close_run_length]:.base.runlen[c;p];
  res[`rising_close_share_20]:.base.upshare[20;c;p];
  res
  }
.base.volatilityD1:{[z]
  res:(`symbol$())!();
  o:z`o;h:z`h;l:z`l;c:z`c;a:z`a;trv:z`trv;p:z`p;
  res[`true_range_to_atr_14]:.base.ratio[trv;a];
  longAtr:.base.wild[50;trv];
  res[`relative_atr_50]:.base.ratio[longAtr;abs c];
  res[`atr_ratio_14_50]:.base.ratio[a;longAtr];
  res[`relative_true_range]:.base.ratio[trv;abs c];
  res[`atr_14_percentile_100]:.base.rank100[a;p];
  res[`bollinger_bandwidth_20_2]:.base.band[c;p];
  res[`yang_zhang_volatility_20]:.base.yz[o;h;l;c;p];
  res
  }
.base.candleD1:{[z]
  res:(`symbol$())!();
  o:z`o;h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;
  spanHL:h-l;
  res[`candle_body_share]:.base.ratio[abs c-o;spanHL];
  res[`upper_wick_share]:.base.mask[(not null o)&not null c;.base.ratio[h-(o|c);spanHL]];
  res[`lower_wick_share]:.base.mask[(not null o)&not null c;.base.ratio[(o&c)-l;spanHL]];
  res[`close_position_in_range]:.base.ratio[c-l;spanHL];
  res[`opening_gap_atr_14]:.base.ratio[o-prev c;a];
  res[`intraday_log_return]:.base.ln[c;o];
  res[`opening_gap_filled]:.base.gapfilled[o;h;l;c;p];
  res
  }
.base.levelsD1:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;at:z`at;cal:z`cal;
  hh:.base.hi[20;h;p];
  ll:.base.lo[20;l;p];
  hh:.base.mask[.base.span[2;p];prev hh];
  ll:.base.mask[.base.span[2;p];prev ll];
  res[`distance_to_previous_high_20_atr]:.base.ratio[hh-c;a];
  res[`distance_to_previous_low_20_atr]:.base.ratio[c-ll;a];
  res[`donchian_channel_position_20]:.base.ratio[c-ll;hh-ll];
  res[`donchian_channel_width_20_atr]:.base.ratio[hh-ll;a];
  hh:.base.hi[60;h;p];
  ll:.base.lo[60;l;p];
  hh:.base.mask[.base.span[2;p];prev hh];
  ll:.base.mask[.base.span[2;p];prev ll];
  res[`distance_to_previous_high_60_atr]:.base.ratio[hh-c;a];
  res[`distance_to_previous_low_60_atr]:.base.ratio[c-ll;a];
  res[`donchian_channel_position_60]:.base.ratio[c-ll;hh-ll];
  res[`donchian_channel_width_60_atr]:.base.ratio[hh-ll;a];
  hh:.base.hi[250;h;p];
  ll:.base.lo[250;l;p];
  res[`bars_since_high_250]:.base.age[250;h;hh];
  res[`bars_since_low_250]:.base.age[250;l;ll];
  hh:.base.mask[.base.span[2;p];prev hh];
  ll:.base.mask[.base.span[2;p];prev ll];
  res[`distance_to_previous_high_250_atr]:.base.ratio[hh-c;a];
  res[`distance_to_previous_low_250_atr]:.base.ratio[c-ll;a];
  res[`close_to_52_week_high_ratio]:.base.year[c;at;cal];
  res[`drawdown_60]:1f-.base.ratio[c;.base.hi[60;c;p]];
  res
  }
.base.activityD1:{[z]
  res:(`symbol$())!();
  c:z`c;v:z`v;cash:z`cash;p:z`p;at:z`at;cal:z`cal;t:z`t;asset:z`asset;
  rv:.base.volumes[`d1;t;cal;at];
  res[`relative_daily_volume_20d]:rv 0;
  res[`relative_daily_turnover_20d]:rv 1;
  res[`relative_volume_trend_20]:first .base.reg[20;rv 0;p];
  res[`up_bar_volume_share_20]:.base.vshare[20;c;v;p];
  ill:.base.illiquid[c;cash;asset;p];
  res[`amihud_illiquidity]:ill;
  res[`amihud_illiquidity_mean_20]:.base.ma[20;ill;p];
  res
  }
.base.d1:{[z]
  r:.base.retD1[z];
  r,:.base.trendD1[z];
  r,:.base.momentumD1[z];
  r,:.base.directionD1[z];
  r,:.base.volatilityD1[z];
  r,:.base.candleD1[z];
  r,:.base.levelsD1[z];
  r,:.base.activityD1[z];
  r
  }

/ Сопоставление ожидаемых позиций по началу свечи. Незарегистрированная
/ позиция не прибавляет искусственную строку в календарь.
.base.position:{[t;cal]
  if[0=count cal;:(count t)#0N];
  i:(cal`begin)?t`begin;
  ?[i<count cal;i;0N]
  }
.base.grid:{[scale;at]
  $[scale in `h4`m1;til count at;scale=`d1;2*at;at]
  }
.base.validRange:{[p;t] .base.mask[.base.span[2;p];.base.range t]}
/ Общая точная величина для зависимых графов при пропусках в расписании.
.base.atrOn:{[n;sc;t;cal]
  p:.base.grid[sc;.base.position[t;cal]];
  .base.wild[n;.base.validRange[p;t]]
  }
.base.firstMinute:{[t;cal]
  trv:.base.range t;
  a:.base.wild[14;trv];
  z:`t`cal`p`at`trv`a`c!(t;cal;til count t;.base.position[t;cal];trv;a;"f"$t`close);
  (.base.m1[z];last a)
  }
/ Последние npre наблюдений входят в t перед новым хвостом. Коэффициент
/ сглаживания и порядок вычисления те же, что в первом проходе.
/ hist содержит begin и volume предыдущих 20 торговых дней и новых строк.
.base.nextMinute:{[t;cal;seed;npre;hist]
  if[(npre<20)|(npre>=count t)|null seed;'"base.minute.seed"];
  trv:npre _ .base.range t;
  if[any null trv;'"base.minute.input"];
  a:1 _ (1f%14) ema (seed,trv);
  c:"f"$t`close;
  p:til count t;
  at:.base.position[t;cal];
  res:(`symbol$())!();
  res[`atr_normalized_log_return_1]:.base.ratio[npre _ .base.lret[1;c;p];.base.ratio[a;abs npre _ c]];
  res[`kaufman_efficiency_ratio_20]:npre _ .base.er[20;c;p];
  res[`true_range_to_atr_14]:.base.ratio[trv;a];
  res[`relative_volume_at_time_20d]:.base.recentVolume[hist;cal;npre _ at];
  res[`missing_minute_share_14]:npre _ .base.miss at;
  (res;last a)
  }
/ Применяется только для новых строк. Сессии и интервалы без новых баров
/ не требуют расчёта нормы. Пропущенная ожидаемая позиция остаётся NULL.
.base.recentVolume:{[hist;cal;at]
  out:(count at)#0n;
  if[0=count cal;:out];
  mask:where not null at;
  if[0=count mask;:out];
  idx:at mask;
  dayNo:(distinct cal`day)?cal`day;
  slots:.base.classes cal;
  i:where slots in distinct slots idx;
  subkeys:slots i;
  g:value group subkeys;
  vols:(hist`volume)((hist`begin)?(cal`begin)i);
  rv:.base.slotRatio[vols;dayNo i;g;1b];
  out[mask]:rv[i?idx];
  out
  }
/ Расчёт одного ряда. Переход через недопустимый разрыв прерывает
/ рекурсивное сглаживание. Цены храним в float до финального преобразования.
.base.run:{[scale;t;cal;asset]
  if[scale=`m1;:first .base.firstMinute[t;cal]];
  at:.base.position[t;cal];
  p:.base.grid[scale;at];
  trv:.base.validRange[p;t];
  a:.base.wild[14;trv];
  z:`t`cal`asset`p`at`trv`a!(t;cal;asset;p;at;trv;a);
  z[`o]:"f"$t`open;
  z[`c]:"f"$t`close;
  z[`h]:"f"$t`high;
  z[`l]:"f"$t`low;
  z[`v]:"f"$t`volume;
  z[`cash]:"f"$t`value;
  $[scale=`m5;.base.m5[z];
    scale=`h1;.base.h1[z];
    scale=`h4;.base.h4[z];
    scale=`d1;.base.d1[z];
    '"base.scale"]
  }

/ Только зависимости межтаймфреймового графа при выключенной записи основного
/ или отсутствии изменений собственного ряда. Округление на этой границе запрещено.
.base.forLinks:{[sc;t;cal]
  at:.base.position[t;cal];
  p:.base.grid[sc;at];
  a:.base.wild[14;.base.validRange[p;t]];
  c:"f"$t`close;
  z:`close_distance_from_ema_20_atr`rsi_14!(.base.ratio[c-.base.expavg[20;c;p];a];.base.rsi[14;c;p]);
  if[sc=`m5;z[`atr_normalized_log_return_1]:.base.ratio[.base.lret[1;c;p];.base.ratio[a;abs c]]];
  if[sc in `m5`h1;z[`relative_volume_at_time_20d]:first .base.volumes[sc;t;cal;at]];
  z
  };
