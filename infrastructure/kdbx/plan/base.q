/ Состояние основного графа находится в памяти процесса, отдельно по рядам.
/ На старте или после среза головы точное состояние собирается с начала ряда.
/ За границу опубликованных столбцов с округлением вычисления не возвращаются.
.plan.inputFields:.sch.scales!{$[x in `m1`h1;`begin`close`high`low`volume;`begin`close`high`low`volume`open`value]} each .sch.scales;
.plan.cols:{[sc] .plan.inputFields sc};
.plan.tailSize:`m1`m5`h1`h4`d1!21 151 26 113 366;
/ Контейнеры двух уровней остаются списками даже при совпадающем наборе ключей.
/ Иначе q автоматически превращает список словарей в таблицу.
.plan.baseStats:`coldRows`warmRows`windowRows`activityRows`slotDays`slotRows`seedDays`directRows`slotReused`linksKept!10#0j;
.plan.lookup:{[s;sc]
  if[not sc in key .plan.cache;:.plan.none];
  a:.plan.cache[sc;1];
  $[s in key a;a[s;1];.plan.none]
  };
.plan.forget:{[s;sc]
  a:.plan.cache;
  if[sc in key a;a[sc]:(sc;(enlist s) _ a[sc;1]);.plan.cache::a];
  1b
  };
.plan.store:{[s;sc;state]
  a:.plan.cache;
  b:$[sc in key a;a[sc;1];.plan.none];
  b[s]:(s;state);
  a[sc]:(sc;b);
  .plan.cache::a;
  1b
  };
/ На время одного расчёта инструмента сохраняем длинные связи для MTF.
/ Временные связи содержат только метки и значения до округления.
/ Исходные ценовые столбцы после расчёта не удерживаются.
.plan.linkSec:`;
.plan.freshLinks:(`symbol$())!();
.plan.beginLinks:{[s]
  .plan.linkSec::s;
  .plan.freshLinks::.plan.none;
  1b
  };
.plan.endLinks:{[] .plan.beginLinks `};
.plan.lookupHot:{[s;sc]
  if[(s=.plan.linkSec)&sc in key .plan.freshLinks;:.plan.freshLinks[sc;1]];
  .plan.lookup[s;sc]
  };
.plan.tailLinks:{[s;sc;tm]
  a:.plan.lookupHot[s;sc];
  if[0=count a;:()];
  ts:a[`t;`begin];
  i:ts?tm;
  if[any i=count ts;:()];
  d:a`links;
  (key d)!{[i;x] x i}[i;] each value d
  };
.plan.minuteATR:{[s;tm]
  d:.plan.tailLinks[s;`m1;tm];
  $[count d;d`atr;()]
  };
.plan.linkFields:{[sc]
  f:$[sc=`m1;`symbol$();`close_distance_from_ema_20_atr`rsi_14];
  if[sc=`m5;f,:`atr_normalized_log_return_1];
  if[sc in `m5`h1;f,:`relative_volume_at_time_20d];
  f
  };
.plan.linkNames:.sch.scales!.plan.linkFields each .sch.scales;
.plan.links:{[sc;r;sm]
  f:.plan.linkNames sc;
  d:(enlist `atr)!enlist sm`atr;
  if[count f;d,:f!r f];
  d
  };
.plan.slice:{[d;i] (key d)!{[i;x] x i}[i;] each value d};
.plan.capture:{[s;sc;t;z;result;slot]
  n:(count t)&.plan.tailSize sc;
  if[sc=`d1;
    / Если календарь содержит несколько дневных строк на дату, 366 строк мало.
    d:z[`cal;`day];
    if[count d;
      dates:d z`at;
      if[any not null dates;n:n|(count dates)-first where dates>-364+max dates]]];
  n:n&count t;
  i:((count t)-n)+til n;
  state:(enlist `t)!enlist .sch.project[t i;.plan.cols sc];
  state[`sm]:.plan.slice[result 1;i];
  / ATR между рекурсией и связями общий. Остальные входы нарезаем один раз.
  links:(enlist `atr)!enlist state[`sm;`atr];
  f:.plan.linkNames sc;
  if[count f;links,:.plan.slice[f#first result;i]];
  state[`links]:links;
  state[`at]:(z`at)i;
  state[`days]:$[sc=`m5;(z`days)i;`date$()];
  state[`rv]:{[i;x] x i}[i;] each z`rv;
  state[`slot]:first slot;
  state[`roll]:last slot;
  if[(s=.plan.linkSec)&n<count t;
    tmp:`t`links!(.sch.project[t;enlist `begin];.plan.links[sc;first result;result 1]);
    .plan.freshLinks[sc]:(sc;tmp);
    .plan.baseStats[`linksKept]+:count t];
  .plan.store[s;sc;state]
  };
.plan.withLinks:{[s;sc;t;cal;asset]
  .plan.baseStats[`coldRows]+:count t;
  a:.base.batch[sc;t;cal;asset];
  z:`cal`at`days`rv!(cal;a 2;a 3;a 4);
  slot:.plan.seedDay[sc;t;cal;a 2];
  .plan.capture[s;sc;t;z;2#a;slot];
  (first a;.plan.links[sc;first a;a 1])
  };
.plan.seed:{[s;sc;t;cal;asset] first .plan.withLinks[s;sc;t;cal;asset]};
.plan.emitBase:{[s;sc;tm;out;lo]
  if[0=count out;:0b];
  if[not null lo;
    k:sum tm<lo;
    if[k;
      tm:k _ tm;
      out:(key out)!{[k;x] k _ x}[k;] each value out]];
  if[0=count tm;:0b];
  .plan.put[s;sc;`base;tm;out;lo];
  1b
  };
.plan.baseOnly:{[s;sc;lo]
  t:.db.range[.sch.byScale sc;s;.plan.cols sc;0Np;0Np];
  if[0=count t;.plan.forget[s;sc];:0b];
  out:.plan.seed[s;sc;t;.db.calendar[s;sc];.db.asset s];
  .plan.emitBase[s;sc;t`begin;out;lo]
  };
/ В начале каждого торгового дня для каждой позиции единожды выбираются
/ предыдущие 20 сопоставимых интервалов. Пропущенная позиция сохраняет NULL.
.plan.medians:{[v;rows;ix;n]
  r:n#0n;
  if[count ix;
    y:v rows;
    keep:where not any each null each y;
    if[count keep;r[ix keep]:med each y keep]];
  r
  };
.plan.daySlots:{[sc;cal;hist;offset]
  days:cal`day;
  ix:where days=last days;
  slots:.base.classes cal;
  a:(group slots)slots ix;
  good:where 21<=count each a;
  rows:{-1 _ -21#x} each a good;
  if[(sc in `m1`m5)&0<count good;
    dn:(distinct days)?days;
    i:where 20=(last dn)-dn first each rows;
    rows:rows i;good:good i];
  b:(hist`begin)?cal`begin;
  v:(hist`volume)b;
  n:count ix;
  d:cal ix;
  d[`idx]:offset+ix;
  d[`vmed]:.plan.medians[v;rows;good;n];
  if[not sc in `m1`h1;d[`xmed]:.plan.medians[(hist`value)b;rows;good;n]];
  if[sc=`m5;
    d[`cmed]:.plan.medians[.base.cumulative[v;cal];rows;good;n];
    d[`vol]:v ix;
    d[`cv]:.base.cumulative[d`vol;d];
    prevIx:n#0N;
    groups:value group d`session;
    k:0;
    do[count groups;
      j:groups k;
      prevIx[j]:prev j;
      k+:1];
    d[`prevIx]:prevIx];
  / Календарные позиции 20 завершённых дней. Для M1 сохраняем только
  / объёмы, для M5 дополнительно обороты. Текущий день ещё меняется.
  histState:.plan.none;
  if[sc in `m1`m5;
    left:.plan.slotStart[sc;cal;last days];
    j:left+til (first ix)-left;
    histState:`offset`stop`vol!(offset+left;offset+first ix;v j);
    if[sc=`m5;histState[`cash]:(hist`value)b j]];
  (d;histState)
  };
.plan.dropSlots:{[state]
  state[`slot]:.db.emptyCal;
  state[`roll]:.plan.none;
  state
  };
.plan.byDay:{[sc;fresh;slots]
  day:first slots;
  i:(day`begin)?fresh`begin;
  rv:.base.ratio[fresh`volume;(day`vmed)i];
  cash:cum:(count fresh)#0n;
  if[not sc in `m1`h1;cash:.base.ratio[fresh`value;(day`xmed)i]];
  if[sc=`m5;
    day[i;`vol]:fresh`volume;
    / Переписываем незакрытую свечу от суммы перед ней, без двойного учёта.
    if[1=count i;
      j:first i;
      k:day[j;`prevIx];
      day[j;`cv]:day[j;`vol]+$[null k;0f;day[k;`cv]]];
    if[1<>count i;day[`cv]:.base.cumulative[day`vol;day]];
    cum:.base.ratio[(day`cv)i;(day`cmed)i]];
  ((day`idx)i;(day`day)i;(rv;cash;cum);(day;last slots))
  };
/ Для H1, H4 и D1 пропуски в днях допустимы. Границу чтения задаёт
/ двадцатое предшествующее вхождение каждой нужной сессии, позиции и ширины.
.plan.slotStart:{[sc;cal;day]
  if[sc in `m1`m5;
    / Дни в расписании упорядочены. Переходим через границы суток,
    / не формируя вектор всех дат и не просматривая весь минутный ряд.
    days:cal`day;
    k:days binr day;
    do[20;if[k>0;k:days binr days k-1]];
    :k];
  k:(cal`day)?day;
  if[0=k;:0];
  codes:.base.classes cal;
  g:group k#codes;
  ks:(key g) inter distinct k _ codes;
  $[count ks;min {x 0|(count x)-20} each g ks;k]
  };
/ При восстановлении расчёта свечи и календарь уже загружены.
/ Вне текущего дня остаются только сопоставимые объёмы и обороты M1/M5.
.plan.seedDay:{[sc;t;cal;at]
  if[(sc=`d1)|(0=count cal)|0=count t;:(.db.emptyCal;.plan.none)];
  if[null last at;:(.db.emptyCal;.plan.none)];
  day:(cal`day)last at;
  hi:1+(cal`day)bin day;
  start:.plan.slotStart[sc;hi#cal;day];
  c:(start;hi-start) sublist cal;
  lo:(t`begin)binr first c`begin;
  cs:$[sc in `m1`h1;`begin`volume;`begin`volume`value];
  hist:lo _ .sch.project[t;cs];
  .plan.baseStats[`seedDays]+:1;
  .plan.daySlots[sc;c;hist;start]
  };
/ Если начало нового окна уже есть в памяти, дочитываем с границы
/ предыдущего дня. После смены календаря или среза ряда кэш сброшен.
.plan.slotInput:{[s;sc;cs;c;start;roll;fresh]
  kept:0;
  if[count roll;
    if[(start>=roll`offset)&start<roll`stop;
      if[roll[`stop]<=start+(c`day)?last c`day;
        kept:roll[`stop]-start]]];
  / Все строки от границы изменения уже получены при чтении головы.
  lo:c[kept;`begin];
  hi:first fresh`begin;
  hist:.sch.project[fresh;cs];
  if[lo<hi;
    prevRows:.db.range[.sch.byScale sc;s;cs;lo;hi];
    .plan.baseStats[`slotRows]+:count prevRows;
    hist:prevRows,hist];
  .plan.baseStats[`slotDays]+:1;
  if[0=kept;:hist];
  .plan.baseStats[`slotReused]+:kept;
  saved:([]begin:kept#c`begin;volume:(neg kept)#roll`vol);
  if[sc=`m5;saved[`value]:(neg kept)#roll`cash];
  saved,hist
  };
.plan.newSlots:{[s;sc;fresh;cal;roll]
  tm:fresh`begin;
  i:(cal`begin)binr tm;
  at:?[tm=(cal`begin)i;i;0N];
  days:(cal`day)at;
  zero:(count fresh)#0n;
  if[all null at;:(at;days;(zero;zero;zero);(.db.emptyCal;.plan.none))];
  endDay:max days;
  hi:1+(cal`day)bin endDay;
  start:.plan.slotStart[sc;hi#cal;min days];
  c:(start;hi-start) sublist cal;
  cs:$[sc in `m1`h1;`begin`volume;`begin`volume`value];
  hist:.plan.slotInput[s;sc;cs;c;start;roll;fresh];
  slots:.plan.daySlots[sc;c;hist;start];
  if[all (fresh`begin) in slots[0;`begin];:.plan.byDay[sc;fresh;slots]];
  rv:.base.volumes[sc;hist;c;at-start];
  if[sc in `m1`h1;rv:(first rv;zero;zero)];
  if[sc in `h4`d1;rv[2]:zero];
  (at;days;rv;slots)
  };
.plan.frame:{[s;sc;old;k;fresh;act]
  day:old`slot;
  cal:.db.emptyCal;
  reuseDay:(sc<>`d1)&all (fresh`begin) in day`begin;
  if[reuseDay;part:.plan.byDay[sc;fresh;(day;old`roll)]];
  if[not reuseDay;
    cal:.db.calendar[s;sc];
    part:.plan.newSlots[s;sc;fresh;cal;old`roll]];
  at:(k#old`at),part 0;
  days:$[sc=`m5;(k#old`days),part 1;`date$()];
  rv:{[k;a;b] (k#a),b}[k;;]'[old`rv;part 2];
  t:(k#old`t),fresh;
  if[act;
    z:`t`rv`p!(t;rv;.base.grid[sc;at]);
    if[sc in `h4`d1;
      z[`v]:t`volume;
      z[`c]:"f"$t`close;
      if[sc=`d1;z[`cash]:t`value;z[`asset]:.db.asset s]];
    :(z;part 3)];
  z:.base.frame[sc;t;cal;.db.asset s;at;days;rv];
  (z;part 3)
  };
/ Исправления объёма или оборота не затрагивают ценовые индикаторы.
.plan.activity:{[sc;z;fields]
  r:.plan.none;
  d:sc=`d1;
  p:z`p;
  if[`volume in fields;
    rv:first z`rv;
    r[$[d;`relative_daily_volume_20d;`relative_volume_at_time_20d]]:rv;
    if[sc=`m5;r[`relative_cumulative_volume_20d]:last z`rv];
    if[sc in `h4`d1;
      n:$[d;20;6];
      r[$[d;`relative_volume_trend_20;`relative_volume_trend_6]]:first .base.reg[n;rv;p];
      r[$[d;`up_bar_volume_share_20;`up_bar_volume_share_6]]:.base.vshare[n;z`c;z`v;p]]];
  if[`value in fields;
    r[$[d;`relative_daily_turnover_20d;`relative_turnover_at_time_20d]]:z[`rv;1];
    if[d;
      ill:.base.illiquid[z`c;z`cash;z`asset;p];
      r[`amihud_illiquidity]:ill;
      r[`amihud_illiquidity_mean_20]:.base.ma[20;ill;p]]];
  r
  };
.plan.activityCold:{[s;sc;lo;fields]
  cs:enlist `begin;
  if[`volume in fields;cs,:`volume];
  if[`value in fields;cs,:`value];
  if[sc in `h4`d1;cs,:`close];
  cal:.db.calendar[s;sc];
  start:0Np;
  if[(sc in `m1`m5)&count cal;
    i:(cal`begin)bin lo;
    if[i>=0;start:(cal`begin).plan.slotStart[sc;cal;cal[i;`day]]]];
  t:.db.range[.sch.byScale sc;s;cs;start;0Np];
  if[0=count t;:0b];
  if[not `volume in cs;t[`volume]:(count t)#0n];
  if[not `value in cs;t[`value]:(count t)#0n];
  at:.base.position[t;cal];
  rv:.base.volumes[sc;t;cal;at];
  z:`asset`p`rv`v`cash!(.db.asset s;.base.grid[sc;at];rv;t`volume;t`value);
  if[sc in `h4`d1;z[`c]:"f"$t`close];
  .plan.baseStats[`activityRows]+:count t;
  .plan.emitBase[s;sc;t`begin;.plan.activity[sc;z;fields];lo]
  };
/ В последней строке уже известны остальные исходные поля. После изменения
/ читаем только отличающиеся столбцы и начало свечи для проверки позиции.
.plan.edited:{[s;sc;lo;t;fields]
  a:.db.range[.sch.byScale sc;s;distinct `begin,fields;lo;0Np];
  if[(1<>count a)|(first a`begin)<>last t`begin;:.db.range[.sch.byScale sc;s;.plan.cols sc;lo;0Np]];
  b:-1#t;
  i:0;
  do[count fields;f:fields i;b[f]:a f;i+:1];
  b
  };
.plan.priceEdit:{[s;sc;old;k;fresh]
  cal:$[sc=`d1;.db.calendar[s;sc];.db.emptyCal];
  t:(k#old`t),fresh;
  z:.base.frame[sc;t;cal;.db.asset s;old`at;old`days;old`rv];
  (z;(old`slot;old`roll))
  };
.plan.openEdit:{[s;sc;old;z;lo]
  z[`a]:old[`sm;`atr];
  out:$[sc=`m5;.base.candleM5[z];sc=`h4;.base.candleH4[z];.base.candleD1[z]];
  out:(enlist `close_position_in_range) _ out;
  if[sc=`d1;out[`yang_zhang_volatility_20]:.base.yz[z`o;z`h;z`l;z`c;z`p]];
  old[`t]:z`t;
  .plan.store[s;sc;old];
  .plan.emitBase[s;sc;z[`t;`begin];out;lo]
  };
.plan.baseHead:{[s;sc;ev]
  if[0=count ev;:0b];
  lo:min ev`lo;
  fields:distinct raze ev`fields;
  fields:fields inter .plan.cols sc;
  if[all `cut=ev`kind;.plan.forget[s;sc];:0b];
  edit:all `edit=ev`kind;
  if[edit&0=count fields;:0b];
  act:edit&all fields in `volume`value;
  old:.plan.lookup[s;sc];
  if[count old;
    tm:old[`t;`begin];
    if[(lo<last tm)|any (ev`kind) in `cut`calendar;
      .plan.forget[s;sc];old:.plan.none]];
  if[0=count old;
    if[act;:.plan.activityCold[s;sc;lo;fields]];
    :.plan.baseOnly[s;sc;lo]];
  k:sum tm<lo;
  if[edit&k=count tm;.plan.forget[s;sc];:.plan.baseOnly[s;sc;lo]];
  fresh:();
  if[(sc in `m1`m5)&all `add=ev`kind;
    direct:.io.accepted[.sch.byScale sc;s;lo];
    if[count direct;
      fresh:.sch.project[direct;.plan.cols sc];
      .plan.baseStats[`directRows]+:count fresh]];
  if[0=count fresh;
    fresh:$[edit;.plan.edited[s;sc;lo;old`t;fields];.db.range[.sch.byScale sc;s;.plan.cols sc;lo;0Np]]];
  if[0=count fresh;.plan.forget[s;sc];:0b];
  edit:edit&1=count fresh;
  act:act&edit;
  a:$[edit&not any fields in `volume`value;
    .plan.priceEdit[s;sc;old;k;fresh];
    .plan.frame[s;sc;old;k;fresh;act]];
  z:first a;
  if[edit&fields~enlist `open;:.plan.openEdit[s;sc;old;z;lo]];
  if[act;
    .plan.baseStats[`activityRows]+:count z`t;
    out:.plan.activity[sc;z;fields];
    old[`t]:z`t;old[`rv]:z`rv;old[`slot]:a[1;0];old[`roll]:a[1;1];
    if[(sc in `m5`h1)&`volume in fields;old[`links;`relative_volume_at_time_20d]:first z`rv];
    .plan.store[s;sc;old];
    :.plan.emitBase[s;sc;z[`t;`begin];out;lo]];
  sm:$[k=count tm;old`sm;.plan.slice[old`sm;til k]];
  .plan.baseStats[`warmRows]+:count fresh;
  .plan.baseStats[`windowRows]+:k;
  r:.base.calc[sc;z;sm];
  / Первая строка сохранённого окна лишена своего предыдущего закрытия.
  / Для межтаймфреймовой связи берём её готовую точную доходность.
  if[(sc=`m5)&k>0;
    r[0;`atr_normalized_log_return_1;0]:first old[`links;`atr_normalized_log_return_1]];
  .plan.capture[s;sc;z`t;z;r;last a];
  .plan.emitBase[s;sc;z[`t;`begin];first r;lo]
  };

