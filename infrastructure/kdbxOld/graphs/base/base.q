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
/ Горизонт h. В окне 100 предыдущих логарифмических доходностей
/ внутренние цены сокращаются. В среднем остаются h пар крайних цен.
/ Сумму квадратов считаем в одном порядке, начиная с ближайшей свечи.
/ Рабочие векторы ограничены блоком. Префикс служит только входом.
.base.z100:{[h;c;p;x;skip]
  n:count x;
  out:n#0n;
  k:skip|100+h;
  if[k>=n;:out];
  u:prev x;
  ok:(.base.valid[101;x;p])&((100 mmax u)>100 mmin u);
  while[k<n;
    size:4096&n-k;
    ii:k+where (k;size) sublist ok;
    k+:size;
    if[count ii;
      / Каждая граничная доходность внутри блока вычисляется один раз.
      a:(first ii)-h;
      span:(last ii)-a;
      edge:.base.ln[(a;span) sublist c;(a-100;span) sublist c];
      pos:ii-a;
      mu:(count ii)#0f;
      j:1;
      do[h;
        mu+:edge pos-j;
        j+:1];
      mu:mu%100f;
      sqq:(count ii)#0f;
      j:1;
      do[100;
        d:(x ii-j)-mu;
        sqq+:d*d;
        j+:1];
      out[ii]:.base.ratio[(x ii)-mu;sqrt sqq%99f]]];
  out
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
.base.daygap:{[o;c;at;d;a]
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
  rv:z`rv;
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
  res[`log_return_z_score_1]:.base.z100[1;c;p;r1;z`skip];
  r5:.base.lret[5;c;p];
  res[`atr_normalized_log_return_5]:.base.ratio[r5;relative*sqrt 5f];
  res[`log_return_z_score_5]:.base.z100[5;c;p;r5;z`skip];
  r20:.base.lret[20;c;p];
  res[`atr_normalized_log_return_20]:.base.ratio[r20;relative*sqrt 20f];
  res[`log_return_z_score_20]:.base.z100[20;c;p;r20;z`skip];
  r50:.base.lret[50;c;p];
  res[`atr_normalized_log_return_50]:.base.ratio[r50;relative*sqrt 50f];
  res[`log_return_z_score_50]:.base.z100[50;c;p;r50;z`skip];
  res[`close_to_close_volatility_20]:sqrt .base.ma[20;.base.square r1;p];
  res
  }
.base.trendM5:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  e20:z[`sm;`e20];
  res[`close_distance_from_ema_20_atr]:.base.ratio[c-e20;a];
  e50:z[`sm;`e50];
  res[`close_distance_from_ema_50_atr]:.base.ratio[c-e50;a];
  res[`ema_50_change_over_5_atr]:.base.ratio[e50-5 xprev e50;a];
  e100:z[`sm;`e100];
  res[`close_distance_from_ema_100_atr]:.base.ratio[c-e100;a];
  res
  }
.base.momentumM5:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;
  res[`rsi_7]:.base.strength[z[`sm;`up7];z[`sm;`dn7]];
  res[`rsi_14]:.base.strength[z[`sm;`up14];z[`sm;`dn14]];
  res[`rsi_21]:.base.strength[z[`sm;`up21];z[`sm;`dn21]];
  ppoVals:.base.osc[z`sm];
  res[`ppo_line_12_26]:ppoVals 0;
  res[`ppo_signal_12_26_9]:ppoVals 1;
  res[`ppo_histogram_12_26_9]:ppoVals 2;
  st:.base.stoch[h;l;c;p];
  res[`stochastic_fast_k_14]:st 0;
  res[`stochastic_fast_d_14_3]:st 1;
  di:.base.directional[z`sm;a];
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
  res[`signed_close_run_length]:z[`sm;`run];
  res[`rising_close_share_20]:.base.upshare[20;c;p];
  res
  }
.base.volatilityM5:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;trv:z`trv;p:z`p;
  res[`true_range_to_atr_14]:.base.ratio[trv;a];
  longAtr:z[`sm;`a100];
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
  res[`opening_gap_atr_14]:.base.daygap[o;c;at;z`days;a];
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
  rv:z`rv;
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
  e20:z[`sm;`e20];
  res[`close_distance_from_ema_20_atr]:.base.ratio[c-e20;a];
  res
  }
.base.momentumH1:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;
  res[`rsi_14]:.base.strength[z[`sm;`up14];z[`sm;`dn14]];
  di:.base.directional[z`sm;a];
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
  res[`atr_ratio_6_24]:.base.ratio[z[`sm;`a6];z[`sm;`a24]];
  res
  }
.base.activityH1:{[z]
  res:(`symbol$())!();
  at:z`at;cal:z`cal;t:z`t;
  rv:z`rv;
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
  res[`log_return_z_score_3]:.base.z100[3;c;p;r3;z`skip];
  r6:.base.lret[6;c;p];
  res[`atr_normalized_log_return_6]:.base.ratio[r6;relative*sqrt 6f];
  res[`log_return_z_score_6]:.base.z100[6;c;p;r6;z`skip];
  r12:.base.lret[12;c;p];
  res[`atr_normalized_log_return_12]:.base.ratio[r12;relative*sqrt 12f];
  res[`log_return_z_score_12]:.base.z100[12;c;p;r12;z`skip];
  res[`close_to_close_volatility_20]:sqrt .base.ma[20;.base.square r1;p];
  res
  }
.base.trendH4:{[z]
  res:(`symbol$())!();
  c:z`c;a:z`a;p:z`p;
  e20:z[`sm;`e20];
  res[`close_distance_from_ema_20_atr]:.base.ratio[c-e20;a];
  res[`ema_20_change_over_5_atr]:.base.ratio[e20-5 xprev e20;a];
  e50:z[`sm;`e50];
  res[`close_distance_from_ema_50_atr]:.base.ratio[c-e50;a];
  res[`ema_50_change_over_5_atr]:.base.ratio[e50-5 xprev e50;a];
  e100:z[`sm;`e100];
  res[`close_distance_from_ema_100_atr]:.base.ratio[c-e100;a];
  res
  }
.base.momentumH4:{[z]
  res:(`symbol$())!();
  h:z`h;l:z`l;c:z`c;a:z`a;p:z`p;
  res[`rsi_7]:.base.strength[z[`sm;`up7];z[`sm;`dn7]];
  res[`rsi_14]:.base.strength[z[`sm;`up14];z[`sm;`dn14]];
  res[`rsi_21]:.base.strength[z[`sm;`up21];z[`sm;`dn21]];
  ppoVals:.base.osc[z`sm];
  res[`ppo_line_12_26]:ppoVals 0;
  res[`ppo_signal_12_26_9]:ppoVals 1;
  res[`ppo_histogram_12_26_9]:ppoVals 2;
  st:.base.stoch[h;l;c;p];
  res[`stochastic_fast_k_14]:st 0;
  res[`stochastic_fast_d_14_3]:st 1;
  di:.base.directional[z`sm;a];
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
  longAtr:z[`sm;`a50];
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
  rv:z`rv;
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
  res[`log_return_z_score_1]:.base.z100[1;c;p;r1;z`skip];
  r5:.base.lret[5;c;p];
  res[`log_return_5]:r5;
  res[`atr_normalized_log_return_5]:.base.ratio[r5;relative*sqrt 5f];
  res[`log_return_z_score_5]:.base.z100[5;c;p;r5;z`skip];
  r20:.base.lret[20;c;p];
  res[`log_return_20]:r20;
  res[`atr_normalized_log_return_20]:.base.ratio[r20;relative*sqrt 20f];
  res[`log_return_z_score_20]:.base.z100[20;c;p;r20;z`skip];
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
  e20:z[`sm;`e20];
  res[`close_distance_from_ema_20_atr]:.base.ratio[c-e20;a];
  e50:z[`sm;`e50];
  res[`close_distance_from_ema_50_atr]:.base.ratio[c-e50;a];
  e200:z[`sm;`e200];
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
  res[`rsi_14]:.base.strength[z[`sm;`up14];z[`sm;`dn14]];
  ppoVals:.base.osc[z`sm];
  res[`ppo_line_12_26]:ppoVals 0;
  res[`ppo_signal_12_26_9]:ppoVals 1;
  res[`ppo_histogram_12_26_9]:ppoVals 2;
  di:.base.directional[z`sm;a];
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
  res[`signed_close_run_length]:z[`sm;`run];
  res[`rising_close_share_20]:.base.upshare[20;c;p];
  res
  }
.base.volatilityD1:{[z]
  res:(`symbol$())!();
  o:z`o;h:z`h;l:z`l;c:z`c;a:z`a;trv:z`trv;p:z`p;
  res[`true_range_to_atr_14]:.base.ratio[trv;a];
  longAtr:z[`sm;`a50];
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
  rv:z`rv;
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
/ Состояние ограничено последними наблюдениями. В него попадают значения
/ float до округления, включая наблюдение непосредственно перед головой.
/ При повторной правке в old передаётся только неизменившийся префикс.
.base.prior:{[old;k] $[k in key old;old k;0#0n]}
.base.cont:{[v;n;alpha;x;resetAt]
  k:count v;
  if[0=k;:.base.smooth[n;alpha;x;resetAt]];
  / Незаконченный прогрев целиком помещается в хранимое окно.
  if[null last v;:v,k _ .base.smooth[n;alpha;x;resetAt]];
  u:k _ x;
  resetAt:k _ resetAt;
  stop:((null u)|resetAt)?1b;
  y:1 _ alpha ema (last v),stop#u;
  if[stop=count u;:v,y];
  v,y,.base.smooth[n;alpha;stop _ u;stop _ resetAt]
  }
.base.wilder:{[old;k;n;x]
  .base.cont[.base.prior[old;k];n;1f%n;x;(count x)#0b]
  }
.base.expo:{[old;k;n;x;p]
  .base.cont[.base.prior[old;k];n;2f%(n+1);.base.mask[not null p;x];not .base.span[2;p]]
  }
.base.runs:{[old;c;p]
  v:.base.prior[old;`run];
  k:count v;
  if[0=k;:.base.runlen[c;p]];
  r:1 _ .base.runlen[(k-1) _ c;(k-1) _ p];
  if[(not null last v)&0<>last v;
    hit:(signum last v)=signum r;
    i:til hit?0b;
    r[i]+:last v];
  v,r
  }
.base.strength:{[a;b] .base.ratio[100f*a;a+b]}
.base.osc:{[d] (d`line;d`signal;(d`line)-d`signal)}
.base.directional:{[d;a]
  (.base.ratio[100f*d`pos;a];.base.ratio[100f*d`negDm;a];d`adx)
  }
.base.dmState:{[old;h;l;atrv;p]
  a:h-prev h;
  b:(prev l)-l;
  ok:(.base.span[2;p])&(not null a)&not null b;
  plus:.base.wilder[old;`pos;14;.base.mask[ok;?[(a>b)&(a>0f);a;0f]]];
  minus:.base.wilder[old;`negDm;14;.base.mask[ok;?[(b>a)&(b>0f);b;0f]]];
  up:.base.ratio[100f*plus;atrv];
  dn:.base.ratio[100f*minus;atrv];
  dx:.base.ratio[100f*abs up-dn;up+dn];
  `pos`negDm`adx!(plus;minus;.base.wilder[old;`adx;14;dx])
  }
.base.recur:{[sc;z;old]
  c:z`c;p:z`p;trv:z`trv;
  d:(enlist `atr)!enlist .base.wilder[old;`atr;14;trv];
  if[sc=`m1;:d];
  d[`e20]:.base.expo[old;`e20;20;c;p];
  dx:.base.mask[.base.span[2;p];c-prev c];
  up:.base.mask[not null dx;0f|dx];
  dn:.base.mask[not null dx;0f|neg dx];
  d[`up14]:.base.wilder[old;`up14;14;up];
  d[`dn14]:.base.wilder[old;`dn14;14;dn];
  d,:.base.dmState[old;z`h;z`l;d`atr;p];
  if[sc=`h1;
    d[`a6]:.base.wilder[old;`a6;6;trv];
    d[`a24]:.base.wilder[old;`a24;24;trv];
    :d];
  d[`e50]:.base.expo[old;`e50;50;c;p];
  d[`e12]:.base.expo[old;`e12;12;c;p];
  d[`e26]:.base.expo[old;`e26;26;c;p];
  d[`line]:.base.ratio[100f*((d`e12)-d`e26);$[sc=`m5;abs d`e26;d`e26]];
  d[`signal]:.base.expo[old;`signal;9;d`line;p];
  if[sc in `m5`d1;d[`run]:.base.runs[old;c;p]];
  $[sc=`m5;d[`a100]:.base.wilder[old;`a100;100;trv];d[`a50]:.base.wilder[old;`a50;50;trv]];
  $[sc=`d1;d[`e200]:.base.expo[old;`e200;200;c;p];
    [d[`e100]:.base.expo[old;`e100;100;c;p];
     d[`up7]:.base.wilder[old;`up7;7;up];
     d[`dn7]:.base.wilder[old;`dn7;7;dn];
     d[`up21]:.base.wilder[old;`up21;21;up];
     d[`dn21]:.base.wilder[old;`dn21;21;dn]]];
  d
  }
/ Расписание и сопоставимые объёмы подготавливаются один раз для всех семейств.
.base.frame:{[sc;t;cal;asset;at;days;rv]
  z:`t`cal`asset`p`at`days`rv!(t;cal;asset;.base.grid[sc;at];at;days;rv);
  z[`c]:"f"$t`close;
  if[sc<>`m1;
    z[`h]:"f"$t`high;
    z[`l]:"f"$t`low;
    if[sc<>`h1;z[`o]:"f"$t`open];
    if[sc in `h4`d1;z[`v]:"f"$t`volume];
    if[sc=`d1;z[`cash]:"f"$t`value]];
  z[`trv]:$[sc=`m1;.base.range t;.base.validRange[z`p;t]];
  z
  }
.base.calc:{[sc;z;old]
  d:.base.recur[sc;z;old];
  z[`a]:d`atr;
  z[`sm]:d;
  z[`skip]:count .base.prior[old;`atr];
  r:$[sc=`m1;.base.m1[z];
    sc=`m5;.base.m5[z];
    sc=`h1;.base.h1[z];
    sc=`h4;.base.h4[z];
    sc=`d1;.base.d1[z];
    '"base.scale"];
  (r;d)
  }
.base.batch:{[sc;t;cal;asset]
  at:.base.position[t;cal];
  rv:.base.volumes[sc;t;cal;at];
  days:$[sc=`m5;(cal`day)at;`date$()];
  z:.base.frame[sc;t;cal;asset;at;days;rv];
  (.base.calc[sc;z;(`symbol$())!()]),(at;days;rv)
  }
.base.run:{[scale;t;cal;asset] first .base.batch[scale;t;cal;asset]}


/ Только зависимости межтаймфреймового графа при выключенной записи основного
/ или отсутствии изменений собственного ряда. Округление на этой границе запрещено.
.base.forLinks:{[sc;t;cal]
  at:.base.position[t;cal];
  p:.base.grid[sc;at];
  a:.base.wild[14;.base.validRange[p;t]];
  c:"f"$t`close;
  z:`close_distance_from_ema_20_atr`rsi_14!(.base.ratio[c-.base.expavg[20;c;p];a];.base.rsi[14;c;p]);
  if[sc=`m5;z[`atr_normalized_log_return_1]:.base.ratio[.base.lret[1;c;p];.base.ratio[a;abs c]]];
  z[`atr]:a;
  if[sc in `m5`h1;
    rv:(count t)#0n;
    if[count cal;
      v:t[`volume](t`begin)?cal`begin;
      rv:(.base.slotRatio[v;(distinct cal`day)?cal`day;value group .base.classes cal;sc=`m5])at];
    z[`relative_volume_at_time_20d]:rv];
  z
  };
