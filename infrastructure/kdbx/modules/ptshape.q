/ Геометрия H4 и D1. Окно экстремума справа учитывается только в доступной части.
/ Численные допуски соответствуют ProjectTraiding, параметры фигур v0.1.
\d .ptshape
types:`ascending_channel`descending_channel`rectangle`symmetrical_triangle`ascending_triangle`descending_triangle`rising_wedge`falling_wedge`bull_flag`bear_flag`double_top`double_bottom`head_and_shoulders`inverse_head_and_shoulders`triple_top`triple_bottom`bull_pennant`bear_pennant`cup_and_handle`inverse_cup_and_handle`broadening_top`broadening_bottom`ascending_broadening_wedge`descending_broadening_wedge`right_angled_ascending_broadening`right_angled_descending_broadening`rounding_top`rounding_bottom`diamond_top`diamond_bottom`v_top`v_bottom`island_top`island_bottom`bump_and_run_top`bump_and_run_bottom;
flat:{[v] ("f"$v;0f)};
line:{[ix;v]
 m:(v[1]-v[0])%(ix[1]-ix[0]);
 (v[0]-m*ix[0];m)
 };
atBar:{[ln;t] ln[0]+ln[1]*t};
priorTrend:{[b;start;side]
 if[start<21;:0b];
 a:b[`atr] start-1;
 if[(null a) or a<=0;:0b];
 a<=side*((b[`c] start-1)-b[`c] start-21)
 };
/ Плато принадлежит последней точке. Совпадающие high и low могут
/ образовать границы, но не два свинга одного бара.
pivot:{[v;i;t;w]
 if[i<w;:0b];
 (v[i]>=max (i-w;w) sublist v) and v[i]>max (i+1;w&t-i) sublist v
 };
swing:{[b;old;ix;side]
 if[0=count old;:enlist (ix;side)];
 p:last old;
 if[side<>p 1;:old,enlist (ix;side)];
 v:$[side=1;b[`h];b[`minusLow]];
 $[v[ix]>=v p 0;(-1 _ old),enlist (ix;side);old]
 };
pivots:{[b;prevState;t;w]
 hi:prevState[`hi];lo:prevState[`lo];sw:prevState[`sw];
 i:0|t-w;
 while[i<=t;
  h:pivot[b[`h];i;t;w];l:pivot[b[`minusLow];i;t;w];
  if[h;hi,:i];
  if[l;lo,:i];
  if[h<>l;sw:swing[b;sw;i;$[h;1j;-1j]]];
  if[i=t-w;
   / Сохраняем последние опоры OLS и достаточную историю самой длинной фигуры.
   if[6<count hi;hi:-6#hi];
   if[6<count lo;lo:-6#lo];
   if[150<count sw;sw:-150#sw];
   prevState:`hi`lo`sw!(hi;lo;sw)];
  i+:1];
 `hi`lo`sw`confirmed`t`w`atr!(hi;lo;sw;prevState;t;w;b[`atr] t)
 };
regress:{[idx;v]
 if[5>count idx;:0n 0n];
 x:"f"$-5#idx;
 y:v -5#idx;
 slope:cov[x;y]%var x;
 ((avg y)-slope*avg x;slope)
 };
swingStats:{[b;s;t]
 if[0=count s;:0n 0n 0n];
 if[1=count s;:(0n;0n;"f"$t-s[0;0])];
 pts:flip neg[3&count s]#s;
 idx:pts 0;
 vals:?[pts[1]=1;b[`h] idx;b[`l] idx];
 amp:abs deltas vals;
 lastAmp:last amp;
 pull:.ptmath.safe[abs (last vals)-b[`c] t;lastAmp];
 rel:$[3=count vals;.ptmath.safe[lastAmp;amp 1];0n];
 (pull;rel;"f"$t-last idx)
 };
neck:{[b;sw;t;side]
 r:3#0n;
 if[3>count sw;:r];
 s:$[side=(last sw) 1;sw;-1 _ sw];
 if[3>count s;:r];
 p:$[side=1;b[`h];b[`minusLow]];
 q:$[side=1;b[`l];b[`minusHigh]];
 ix:first flip s;
 top:p -3#ix;
 r[0]:abs top[2]-top[0];
 if[5>count s;:r];
 ix:-5#ix;
 v:p ix 0 2 4;
 ni:ix 1 3;
 ln:line[ni;q ni];
 r[1]:v[1]-v[0]|v[2];
 r[2]:b[`c;t]-side*atBar[ln;t];
 r
 };
geometry:{[b;state]
 t:state[`t];a:state[`atr];p:state[`confirmed];
 hi:p[`hi];lo:p[`lo];sw:p[`sw];h:b[`h];l:b[`l];
 r:18#0n;
 if[6<=count hi;r[0]:avg 0<1 _ deltas h -6#hi];
 if[6<=count lo;r[1]:avg 0<1 _ deltas l -6#lo];
 r[5 6 7]:swingStats[b;sw;t];
 if[(null a) or a<=0;:r];
 u:regress[hi;h];d:regress[lo;l];
 r[2 3]:(u[1];d[1])%a;
 r[8 9]:((atBar[u;t])-b[`c;t];b[`c;t]-atBar[d;t])%a;
 if[(5<=count hi) and 5<=count lo;
  fromIx:(first -5#hi)|first -5#lo;
  dist:u-d;
  start:atBar[dist;fromIx];now:atBar[dist;t];
  if[(start>0) and now>0;r[4]:now%start]];
 u:neck[b;sw;t;1j];d:neck[b;sw;t;-1j];
 r[10 11 12 13 14 15 16 17]:(u[0];d[0];u[1];d[1];u[0];d[0];u[2];d[2])%a;
 if[null u 1;r[14]:0n];
 if[null d 1;r[15]:0n];
 r
 };
/ Состояние кандидата хранит абсолютные координаты, состояние и первую точку пробоя.
candidate:{[s;pts;up;down;dir;minBars;maxBars;confirmed]
 t:s[`t];
 span:1+(max pts)-min pts;
 if[(span>maxBars) or t>=(min pts)+maxBars;:()];
 complete:(not any null pts) and (span>=minBars) and all confirmed;
 stage:$[complete;2j;1j];
 mask:sum ("j"$2 xexp til count pts)*confirmed;
 `pts`up`down`dir`stage`mask`born`br`expiry!(pts;up;down;dir;stage;mask;t;0Nj;maxBars)
 };
partial:{[s;pts;n;maxBars]
 if[2>count pts;:()];
 p:pts,(n-count pts)#0Nj;
 ok:(not null p) and p<=s[`t]-s[`w];
 candidate[s;p;flat 0n;flat 0n;0j;1;maxBars;ok]
 };
/ Две заданные границы. Один набор опор используется статусом, маской и возрастами.
channelOK:{[k;u;d]
 para:0.05>=abs u-d;
 uf:(abs u)<=0.05;df:(abs d)<=0.05;
 $[k=0;(u>0) and (d>0) and para;
   k=1;(u<0) and (d<0) and para;
   k=2;uf and df;
   k=3;(u<0) and d>0;
   k=4;uf and d>0;
   k=5;(u<0) and df;
   k=6;(u>0) and d>u;
   k=7;(d<0) and u<d;
   k=8;para and ((u<=0.05) and d<=0.05);
   k=9;para and ((u>=-0.05) and d>=-0.05);
   k in 16 17;(u<0) and d>0;
   k=22;(u>d) and d>0;
   k=23;(d<u) and u<0;
   k=24;df and u>0;
   k=25;uf and d<0;0b]
 };
pole:{[b;s;k;pts]
 sign:$[k in 8 16;1j;-1j];
 sw:s[`sw];
 if[2>count sw;:()];
 ix:first flip sw;
 lastPole:last where ix<=min pts;
 if[(null lastPole) or lastPole<1;:()];
 if[sign<>sw[lastPole;1];:()];
 ab:ix (-1 0)+lastPole;
 v:$[sign=1;b[`h];b[`minusLow]];
 low:$[sign=1;b[`l];b[`minusHigh]];
 amp:v[ab 1]-low ab 0;
 dur:ab[1]-ab[0];span:(max pts)-min pts;
 if[not (dur within 2 20) and (span within 4 30) and span<=2*dur;:()];
 if[amp<3*s[`atr];:()];
 if[(v[ab 1]-min (ab 1;1+s[`t]-ab 1) sublist low)>0.5*amp;:()];
 ab
 };
channel:{[b;s;k]
 hi:s[`hi];lo:s[`lo];a:s[`atr];
 flag:k in 8 9 16 17;
 short:s[`w]=2;
 minBars:$[flag;6;short;8;12];maxBars:$[flag;60;short;80;120];
 if[(0=count hi) or 0=count lo;:()];
 if[(2>count hi) or 2>count lo;
  if[flag;
   sw:s[`sw];
   if[2>count sw;:()];
   side:$[k in 8 16;1j;-1j];
   if[side<>(last sw) 1;:()];
   ab:first flip -2#sw;
   if[not (ab[1]-ab[0]) within 2 20;:()];
   amp:$[side=1;(b[`h] ab 1)-b[`l] ab 0;(b[`h] ab 0)-b[`l] ab 1];
   if[amp<3*a;:()];
   :partial[s;ab;6;60]];
  pp:(last hi;0Nj;last lo;0Nj);
  if[k>=22;pp:pp 0 2 1 3];
  :partial[s;pp;4;maxBars]];
 h:-2#hi;l:-2#lo;
 x:h[0]|l[0];y:h[1]&l[1];
 if[x>=y;:()];
 u:line[h;b[`h] h];d:line[l;b[`l] l];
 if[not channelOK[k;u[1]%a;d[1]%a];:()];
 if[k in 2 4 25;u:flat avg b[`h] h];
 if[k in 2 5 24;d:flat avg b[`l] l];
 widths:atBar[u-d;(x;y)];
 if[(0>=min widths) or a>max widths;:()];
 if[(k in 3 4 5 6 7 16 17) and widths[0]<=widths[1];:()];
 if[(k>=22) and widths[0]>=widths[1];:()];
 pts:h,l;dir:0j;
 if[flag;
  ab:pole[b;s;k;pts];
  if[0=count ab;:()];
  dir:$[k in 8 16;1j;-1j];
  pts:ab,$[k>=16;pts 0 2 1 3;pts]];
 if[k>=22;pts:pts 0 2 1 3];
 candidate[s;pts;u;d;dir;minBars;maxBars;pts<=s[`t]-s[`w]]
 };
/ Верхние и нижние варианты одного условия проверяются после отражения цены.
directed:{[s;pts;cap;neck;side;minBars;maxBars]
 up:$[side=1;cap;neg neck];
 dn:$[side=1;neck;neg cap];
 candidate[s;pts;up;dn;neg side;minBars;maxBars;pts<=s[`t]-s[`w]]
 };
curve:{[prices;a]
 n:count prices;
 if[n<5;:0b];
 x:-1f+2f*(til n)%n-1;
 y:(prices-first prices)%a;
 q:x*x;
 aa:cov[q;y]%var q;
 if[(null aa) or aa>-1f;:0b];
 bb:cov[x;y]%var x;
 if[0.6<abs bb%2f*aa;:0b];
 fitted:(aa*q)+bb*x;
 if[0>=var y;:0b];
 0.7<=1f-(var y-fitted)%var y
 };
reversal:{[b;s;k;side;pts]
 a:s[`atr];
 top:$[side=1;b[`h];b[`minusLow]];
 bot:$[side=1;b[`l];b[`minusHigh]];
 short:s[`w]=2;
 minBars:$[k<12;$[short;6;10];short;8;12];
 maxBars:$[short;80;120];
 p:top pts 0 2;
 if[k<12;
  trough:bot pts 1;
  if[((abs p[1]-p[0])>0.5*a) or ((min p)-trough)<a;:()];
  :directed[s;pts;flat max p;flat trough;side;minBars;maxBars]];
 p:top pts 0 2 4;
 ni:pts 1 3;nv:bot ni;
 if[a>(max p)-min nv;:()];
 if[k<14;
  if[(abs p[0]-p[2])>0.5*a;:()];
  if[(p[1]-p[0]|p[2])<0.5*a;:()];
  :directed[s;pts;flat max p;line[ni;nv];side;minBars;maxBars]];
 if[not priorTrend[b;first pts;side];:()];
 if[k<16;
  if[((max p)-min p)>0.5*a;:()];
  :directed[s;pts;flat max p;flat min nv;side;12;120]];
 if[not (p[0]<p[1]) and (p[1]<p[2]) and nv[0]>nv[1];:()];
 ln:line[pts 0 4;p 0 2];other:line[ni;nv];
 if[(0.5*a)<abs p[1]-atBar[ln;pts 2];:()];
 if[0>=min atBar[ln-other;ni];:()];
 candidate[s;pts;$[side=1;ln;neg other];$[side=1;other;neg ln];0j;12;120;pts<=s[`t]-s[`w]]
 };
cup:{[b;s;side;pts]
 a:s[`atr];
 v:$[side=1;b[`h];b[`minusLow]];
 l:$[side=1;b[`l];b[`minusHigh]];
 len:pts[2]-pts[0];dur:pts[4]-pts[2];
 if[not (len within 19 119) and (dur within 2 30) and dur<len;:()];
 if[not priorTrend[b;first pts;side];:()];
 rims:v pts 0 2;
 if[(0.5*a)<abs rims[0]-rims[1];:()];
 depth:(min rims)-l pts 1;
 if[(depth<2*a) or (rims[1]-l pts 3)>0.5*depth;:()];
 if[not curve[(neg side)*(pts 0;len+1) sublist b[`c];a];:()];
 ln:line[pts 2 4;v pts 2 4];
 if[ln[1]>0.05*a;:()];
 directed[s;pts;flat neg l pts 3;neg ln;neg side;1;150]
 };
sharp:{[b;s;k;side;pts]
 h:$[side=1;b[`h];b[`minusLow]];
 l:$[side=1;b[`l];b[`minusHigh]];
 a:s[`atr];
 if[k<32;
  if[not all (1 _ deltas pts) within 1 8;:()];
  if[(2*a)>min (h pts 1)-l pts 0 2;:()];
  :directed[s;pts;flat h pts 1;flat l pts 0;side;3;17]];
 ln:line[pts 0 1;l pts 0 1];
 if[ln[1]<=0;:()];
 speed:(h[pts 2]-l[pts 1])%(pts[2]-pts[1]);
 if[(speed<=2*ln[1]) or (h[pts 2]-atBar[ln;pts 2])<2*a;:()];
 if[l[pts 3]>=h[pts 2];:()];
 directed[s;pts;flat h pts 2;ln;side;8;120]
 };
chain:{[b;s;k;side]
 sw:s[`sw];
 n:$[k in 10 11 30 31;3;k>=34;4;5];
 needed:$[k>=30;neg side;side];
 if[2>count sw;:()];
 ix:first flip sw;
 starts:where needed=last flip sw;
 starts:reverse starts where starts<=(count sw)-n;
 if[0=count starts;
  if[needed<>sw[0;1];ix:1 _ ix];
  limit:$[k in 18 19;150;k in 30 31;17;s[`w]=2;80;120];
  :partial[s;ix;n;limit]];
 i:0;
 while[i<count starts;
  pts:(starts i;n) sublist ix;
  if[150<s[`t]-first pts;:()];
  found:$[k in 18 19;cup[b;s;side;pts];k>=30;sharp[b;s;k;side;pts];reversal[b;s;k;side;pts]];
  if[count found;:found];
  i+:1];
 ()
 };
rounding:{[b;s;side]
 t:s[`t];a:s[`atr];c:b[`c];
 n:20;
 while[n<=(120&t+1);
  firstIx:1+t-n;
  if[((0.5*a)>=abs c[t]-c[firstIx]) and priorTrend[b;firstIx;side];
   v:side*(firstIx;n) sublist c;
   if[(((max v)-((first v)|last v))>=2*a) and curve[v;a];
    pts:firstIx+floor 0.5+((til 5)*n-1)%4f;
    up:flat max v;dn:flat (first v)&last v;
    :candidate[s;pts;$[side=1;up;neg dn];$[side=1;dn;neg up];neg side;20;120;5#1b]]];
  n+:1];
 / До минимальной длины сформированной дуги проверяем только доступную форму.
 n:5;
 while[n<=(19&t+1);
  firstIx:1+t-n;
  if[priorTrend[b;firstIx;side];
   v:side*(firstIx;n) sublist c;
   if[curve[v;a];
    pts:firstIx+floor 0.5+((til 5)*n-1)%4f;
    :candidate[s;pts;flat 0n;flat 0n;neg side;20;120;5#0b]]];
  n+:1];
 ()
 };
island:{[b;s;side]
 t:s[`t];h:$[side=1;b[`h];b[`minusLow]];l:$[side=1;b[`l];b[`minusHigh]];
 i:t-1;
 while[i>=0|t-11;
  if[(l[i+1]>h[i]) and priorTrend[b;i;side];
   if[i=t-1;:partial[s;(i;t);5;12]];
   ix:i+1+til t-i+1;
   bottom:(h i)|h t;
   top:(l i+1)&l t-1;
   if[(top>bottom) and top<=min l ix;
    p:ix last where (b[`h] ix)=max b[`h] ix;
    q:ix last where (b[`l] ix)=min b[`l] ix;
    pts:(i;i+1;t-1;p;q);
    r:candidate[s;pts;flat[side*top];flat[side*top];neg side;1;12;5#1b];
    r[`stage]:$[side=1;4j;3j];r[`br]:t;
    :r];
   if[(min l ix)>h[i];if[l[t]>h[i];:partial[s;(i;i+1);5;12]]]];
  i-:1];
 ()
 };
diamond:{[b;s;side]
 if[((count s[`hi])<3) or (count s[`lo])<3;
  n:(count s[`hi])&count s[`lo];
  if[0=n;:()];
  pts:raze flip (neg[n]#s[`hi];neg[n]#s[`lo]);
  if[not priorTrend[b;min pts;side];:()];
  :partial[s;pts;6;120]];
 hi:-3#s[`hi];lo:-3#s[`lo];
 h:b[`h] hi;l:b[`l] lo;
 if[not (h[1]>h[0]|h[2]) and l[1]<l[0]&l[2];:()];
 pts:raze flip (hi;lo);
 if[not priorTrend[b;min pts;side];:()];
 if[(hi[0]|lo[0])>=hi[1]&lo[1];:()];
 if[(hi[1]|lo[1])>=hi[2]&lo[2];:()];
 if[0>=min atBar[line[2#hi;2#h]-line[2#lo;2#l];(hi[0]|lo[0];hi[1]&lo[1])];:()];
 up:line[1 _ hi;1 _ h];dn:line[1 _ lo;1 _ l];
 if[0>=min atBar[up-dn;(hi[1]|lo[1];hi[2]&lo[2])];:()];
 candidate[s;pts;up;dn;0j;12;120;pts<=s[`t]-s[`w]]
 };
recognize:{[b;s;k]
 side:$[0=k mod 2;1j;-1j];
 $[(k<10) or k in 16 17 22 23 24 25;channel[b;s;k];
   k in 26 27;rounding[b;s;side];
   k in 28 29;diamond[b;s;side];
   k in 32 33;island[b;s;side];
   chain[b;s;k;side]]
 };
/ Подтверждённый пробой фиксирует опоры. Разрушение выводится один бар.
prefer:{[fresh;old]
 if[fresh[`stage]<>old[`stage];:fresh[`stage]>old[`stage]];
 idx:til count fresh[`pts];
 bits:"j"$2 xexp idx;
 a:sum (fresh[`mask] div bits) mod 2;
 b:sum (old[`mask] div bits) mod 2;
 if[a<>b;:a>b];
 x:fresh[`pts];y:old[`pts];
 if[(max x)<>max y;:(max x)>max y];
 if[(min x)<>min y;:(min x)>min y];
 d:where x<>y;
 $[count d;x[first d]>y first d;0b]
 };
advance:{[b;s;k;old;cutoff]
 t:s[`t];a:s[`atr];c:b[`c;t];
 locked:0b;
 if[count old;locked:old[`stage] in 3 4];
 item:old;
 if[not locked;
  fresh:recognize[b;s;k];
  if[count fresh;if[cutoff>=max fresh[`pts];fresh:()]];
  if[0=count old;item:fresh];
  if[count old;
   if[count fresh;
    if[prefer[fresh;old];item:fresh]];
   if[(old[`stage]=1) and 0=count fresh;item[`stage]:5]]];
 if[0=count item;:()];
 if[item[`stage]=5;:item];
 u:atBar[item[`up];t];d:atBar[item[`down];t];
 eps:0.1*a;
 if[locked;
  fail:$[item[`stage]=3;c<u-eps;c>d+eps];
  if[k in 32 33;fail:$[item[`stage]=3;b[`l;t]<=u;b[`h;t]>=d]];
  if[fail or (t-item[`br])>20;item[`stage]:5];
  :item];
 if[item[`stage] in 3 4;:item];
 if[(item[`stage]=1) and (t-min item[`pts])>=item[`expiry];item[`stage]:5;:item];
 if[item[`stage]=2;
  if[((t-item[`born])>20) or u<=d;item[`stage]:5;:item];
  direction:$[c>u+eps;1j;c<d-eps;-1j;0j];
  if[direction<>0;
   if[(item[`dir]<>0) and direction<>item[`dir];item[`stage]:5;:item];
   item[`br]:t;
   item[`stage]:$[direction=1;3j;4j]]];
 item
 };
render:{[item;t;n]
 if[0=count item;:0j,(n-1)#0Nj];
 v:item[`stage],(t-item[`pts]),item[`mask],t-item[`br];
 .ptdb.must[n=count v;"KDB-X: pattern output width"];
 v
 };
allShapes:{[b;spec]
 .ptdb.must[(first each spec)~{`$(string x),"_status"} each (count spec)#types;"KDB-X: pattern order mismatch"];
 b[`minusLow]:neg b[`l];
 b[`minusHigh]:neg b[`h];
 w:$[14=count spec;2j;3j];
 n:count b[`c];
 fields:raze spec;
 shapeVals:(count fields)#enlist n#0Nj;
 geom:18#enlist n#0n;
 live:(count spec)#enlist ();
 cutoff:(count spec)#-1j;
 state:`hi`lo`sw!(`long$();`long$();());
 t:0;
 while[t<n;
  s:pivots[b;state;t;w];
  state:s[`confirmed];
  geom[;t]:geometry[b;s];
  if[s[`atr]>0;
   j:0;offset:0;
   while[j<count spec;
    item:advance[b;s;j;live j;cutoff j];
    width:count spec j;
    shapeVals[offset+til width;t]:render[item;t;width];
    if[count item;
     if[item[`stage]=5;cutoff[j]:max item[`pts];item:()]];
    live[j]:item;
    offset+:width;
    j+:1]];
  t+:1];
 names:`higher_high_share_5`higher_low_share_5`resistance_slope_atr`support_slope_atr`channel_contraction_ratio`swing_retracement_ratio`swing_amplitude_ratio`bars_since_last_swing`distance_to_resistance_trendline_atr`distance_to_support_trendline_atr`double_top_peak_difference_atr`double_bottom_trough_difference_atr`head_prominence_atr`inverse_head_prominence_atr`shoulder_height_difference_atr`inverse_shoulder_height_difference_atr`distance_to_neckline_atr`distance_to_inverse_neckline_atr;
 (names!geom),fields!shapeVals
 };
\d .
