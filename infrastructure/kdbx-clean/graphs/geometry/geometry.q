/ H4 и D1. Выходы вычисляются из цен и общих опор, независимо от распознавания фигур.
/ Разрешённый знаменатель для амплитуд, ширин и ATR строго положителен.
.geo.pos:{[v] ?[v>0f;"f"$v;0n]}

/ Регрессия по пяти последним опорам одного вида. Координаты отсчитываются
/ от последней опоры окна для устойчивости на длинной истории и дорогих активах.
/ limit содержит последний индекс, подтверждение которого уже наступило.
.geo.fit:{[p;v;limit]
  j:til count p;
  y0:v[p];
  sx:sy:sxx:sxy:(count p)#0f;
  lag:1;
  do[4;
    dx:"f"$p[j-lag]-p;
    dy:y0[j-lag]-y0;
    sx+:dx;
    sy+:dy;
    sxx+:dx*dx;
    sxy+:dx*dy;
    lag+:1];
  den:sxx-((sx*sx)%5f);
  beta:(sxy-((sx*sy)%5f))%.geo.pos den;
  atLast:y0+(sy-beta*sx)%5f;
  share:?[j>=5;(5 msum y0>prev y0)%5f;0n];
  ix:p bin limit;
  edge:p[ix];
  atNow:atLast[ix]+beta[ix]*((til count limit)-edge);
  `share`slope`value`start`edge!(share[ix];beta[ix];atNow;p[ix-4];edge)
  }

/ Обе линии оцениваются на одной и той же начальной свече общей части.
/ При непересекающихся интервалах опор отношение не определено. ATR не нужен.
.geo.channel:{[u;l]
  a:(u`start)|l`start;
  b:(u`edge)&l`edge;
  w:(u`value)-l`value;
  da:a-til count w;
  wa:w+da*((u`slope)-l`slope);
  ?[(a<=b)&(w>0f);w%.geo.pos wa;0n]
  }

/ События упорядочены по индексу опоры. Внутри серии одного знака
/ выбирается самая сильная опора, доступная на тот момент. Равная более
/ поздняя опора заменяет предыдущую без изменения предшествующих результатов.
.geo.events:{[ph;pl;h;l]
  p:asc distinct ph,pl;
  sg:("j"$p in ph)-("j"$p in pl);
  / Если обе стороны подтверждены в одном баре, оставляем противоположную
  / предыдущей. До первой однозначной стороны не предполагаем порядок цен.
  if[not any 0<>sg;:`at`side`point`price`prior!((0#0j);(0#0j);(0#0j);(0#0f);(0#0j))];
  skip:first where 0<>sg;
  p:skip _ p;
  sg:skip _ sg;
  both:where 0=sg;
  z:0;
  do[count both;
    j:both z;
    sg[j]:neg sg[j-1];
    z+:1];
  price:?[sg=1;h[p];l[p]];
  score:sg*price;
  starts:where differ sg;
  best:raze maxs each starts cut score;
  id:til count p;
  chosen:fills ?[score=best;id;0N];
  prevGroup:starts[starts bin id]-1;
  `at`side`point`price`prior!(p;sg;p[chosen];price[chosen];prevGroup)
  }

/ r0 текущая точка, r2 предыдущая однотипная, r4 первая из трёх.
/ Шея проходит через r3 и r1. Для её расчёта обязательны все пять точек.
.geo.shoulders:{[ev;side;ix;closePx;atr]
  cand:where side=ev`side;
  a:cand[cand bin ix];
  back:ev`prior;
  b:back[a];
  d:back[b];
  e:back[d];
  g:back[e];
  v:ev`price;
  pt:ev`point;
  r0:v[a];
  r2:v[d];
  r4:v[g];
  pair:(abs r0-r2)%atr;
  shoulders:(abs r0-r4)%atr;
  cap:(side*r0)|side*r4;
  head:?[g>=0;((side*r2)-cap)%atr;0n];
  slope:(v[b]-v[e])%.geo.pos pt[b]-pt[e];
  line:v[b]+slope*((til count closePx)-pt[b]);
  neck:?[g>=0;(closePx-line)%atr;0n];
  `pair`head`shoulders`neck!(pair;head;shoulders;neck)
  }

.geo.moves:{[ev;ix;closePx]
  v:ev`price;
  prevIx:ev`prior;
  size:abs v-v[prevIx];
  amp:size[ix]%.geo.pos size[prevIx[ix]];
  / Продолжение импульса за последнюю вершину или впадину даёт нулевой откат.
  raw:(ev`side)[ix]*(v[ix]-closePx);
  pull:?[null raw;0n;0f|raw]%.geo.pos size[ix];
  `pull`amp!(pull;amp)
  }

.geo.run:{[scale;t;cal;asset;piv]
  if[not scale in `h4`d1;'"geometry.scale"];
  h:"f"$t`high;
  l:"f"$t`low;
  c:"f"$t`close;
  piv:.swing.cover[piv;t;cal];
  atr:.geo.pos piv`atr;
  ph:piv`hi;
  pl:piv`lo;
  k:piv`k;
  now:til count t;
  limit:now-k;
  u:.geo.fit[ph;h;limit];
  b:.geo.fit[pl;l;limit];
  ev:.geo.events[ph;pl;h;l];
  ix:(ev`at) bin limit;
  mv:.geo.moves[ev;ix;c];
  top:.geo.shoulders[ev;1;ix;c;atr];
  bottom:.geo.shoulders[ev;-1;ix;c;atr];
  out:(enlist `higher_high_share_5)!enlist u`share;
  out[`higher_low_share_5]:b`share;
  out[`resistance_slope_atr]:(u`slope)%atr;
  out[`support_slope_atr]:(b`slope)%atr;
  out[`channel_contraction_ratio]:.geo.channel[u;b];
  out[`swing_retracement_ratio]:mv`pull;
  out[`swing_amplitude_ratio]:mv`amp;
  out[`bars_since_last_swing]:now-((u`edge)|b`edge);
  out[`distance_to_resistance_trendline_atr]:((u`value)-c)%atr;
  out[`distance_to_support_trendline_atr]:(c-b`value)%atr;
  out[`double_top_peak_difference_atr]:top`pair;
  out[`double_bottom_trough_difference_atr]:bottom`pair;
  out[`head_prominence_atr]:top`head;
  out[`inverse_head_prominence_atr]:bottom`head;
  out[`shoulder_height_difference_atr]:top`shoulders;
  out[`inverse_shoulder_height_difference_atr]:bottom`shoulders;
  out[`distance_to_neckline_atr]:top`neck;
  out[`distance_to_inverse_neckline_atr]:bottom`neck;
  out
  }
