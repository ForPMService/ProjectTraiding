/ H4 и D1. Выходы вычисляются из цен и общих опор, независимо от распознавания фигур.
/ Разрешённый знаменатель для амплитуд, ширин и ATR строго положителен.
.geo.pos:{[v] ?[v>0f;"f"$v;0n]};

/ Регрессия по пяти последним опорам одного вида. Координаты отсчитываются
/ от последней опоры окна для устойчивости на длинной истории и дорогих активах.
/ limit содержит последний индекс, подтверждение которого уже наступило.
.geo.fit:{[p;y0;limit;now]
  j:til count p;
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
  atNow:atLast[ix]+beta[ix]*(now-edge);
  `share`slope`value`start`edge!(share[ix];beta[ix];atNow;p[ix-4];edge)
  };

/ Обе линии оцениваются на одной и той же начальной свече общей части.
/ При непересекающихся интервалах опор отношение не определено. ATR не нужен.
.geo.channel:{[u;l;now]
  a:(u`start)|l`start;
  b:(u`edge)&l`edge;
  w:(u`value)-l`value;
  da:a-now;
  wa:w+da*((u`slope)-l`slope);
  ?[(a<=b)&(w>0f);w%.geo.pos wa;0n]
  };

/ События упорядочены по индексу опоры. Внутри серии одного знака
/ выбирается самая сильная опора, доступная на тот момент. Равная более
/ поздняя опора заменяет предыдущую без изменения предшествующих результатов.
.geo.events:{[p;sg;hv;lv]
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
  price:?[sg=1;skip _ hv;skip _ lv];
  score:sg*price;
  starts:where differ sg;
  best:raze maxs each starts cut score;
  id:til count p;
  chosen:fills ?[score=best;id;0N];
  prevGroup:starts[starts bin id]-1;
  `at`side`point`price`prior!(p;sg;p[chosen];price[chosen];prevGroup)
  };

/ r0 текущая точка, r2 предыдущая однотипная, r4 первая из трёх.
/ Шея проходит через r3 и r1. Для её расчёта обязательны все пять точек.
.geo.shoulders:{[ev;side;ix;closePx;atr;now]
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
  line:v[b]+slope*(now-pt[b]);
  neck:?[g>=0;(closePx-line)%atr;0n];
  `pair`head`shoulders`neck!(pair;head;shoulders;neck)
  };

.geo.moves:{[ev;ix;closePx]
  v:ev`price;
  prevIx:ev`prior;
  size:abs v-v[prevIx];
  amp:size[ix]%.geo.pos size[prevIx[ix]];
  / Продолжение импульса за последнюю вершину или впадину даёт нулевой откат.
  raw:(ev`side)[ix]*(v[ix]-closePx);
  pull:?[null raw;0n;0f|raw]%.geo.pos size[ix];
  `pull`amp!(pull;amp)
  };

/ Для пяти однотипных опор нужны шесть наблюдений (пять переходов).
/ Для плеч по обеим сторонам достаточно шести чередующихся серий.
/ Серия хранит сильнейшую точку, а не только последнюю по времени.
.geo.zero:`ph`vh`pl`vl`pt`sg`price!(0#0j;0#0f;0#0j;0#0f;0#0j;0#0j;0#0f);
.geo.lastSix:{[v;lim]
  n:1+v bin lim;
  (0|n-6)+til 6&n
  };
.geo.save:{[ph;vh;pl;vl;ev;lim]
  a:.geo.lastSix[ph;lim];
  b:.geo.lastSix[pl;lim];
  i:(ev`at) bin lim;
  ord:0#0j;
  do[6;if[i>=0;ord,:i;i:ev[`prior;i]]];
  ord:reverse ord;
  (key .geo.zero)!(ph a;vh a;pl b;vl b;ev[`point;ord];ev[`side;ord];ev[`price;ord])
  };
.geo.block:{[t;piv;start;offset;seed]
  k:piv`k;
  h:"f"$t`high;
  l:"f"$t`low;
  c:"f"$start _ t`close;
  atr:.geo.pos start _ piv`atr;
  a:piv`hi;b:piv`lo;
  a:a where a>=start-k;
  b:b where b>=start-k;
  ph:(seed`ph),offset+a;
  pl:(seed`pl),offset+b;
  vh:(seed`vh),h a;
  vl:(seed`vl),l b;
  now:offset+start+til count c;
  limit:now-k;
  u:.geo.fit[ph;vh;limit;now];
  bottomLine:.geo.fit[pl;vl;limit;now];
  pt:asc distinct a,b;
  sg:("j"$pt in a)-("j"$pt in b);
  ev:.geo.events[(seed`pt),offset+pt;(seed`sg),sg;(seed`price),h pt;(seed`price),l pt];
  out:.geo.values[c;atr;now;limit;ev;u;bottomLine];
  after:.geo.save[ph;vh;pl;vl;ev;last limit];
  before:.geo.save[ph;vh;pl;vl;ev;(last limit)-1];
  `data`after`before!(out;after;before)
  };
.geo.values:{[c;atr;now;limit;ev;u;b]
  ix:(ev`at) bin limit;
  mv:.geo.moves[ev;ix;c];
  top:.geo.shoulders[ev;1;ix;c;atr;now];
  bottom:.geo.shoulders[ev;-1;ix;c;atr;now];
  out:(enlist `higher_high_share_5)!enlist u`share;
  out[`higher_low_share_5]:b`share;
  out[`resistance_slope_atr]:(u`slope)%atr;
  out[`support_slope_atr]:(b`slope)%atr;
  out[`channel_contraction_ratio]:.geo.channel[u;b;now];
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
  };
.geo.run:{[scale;t;cal;piv]
  if[not scale in `h4`d1;'"geometry.scale"];
  piv:.swing.cover[piv;t;cal];
  .geo.block[t;piv;0;0;.geo.zero]`data
  };
