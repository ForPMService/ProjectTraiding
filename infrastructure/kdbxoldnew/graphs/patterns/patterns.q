/ На входе закрытые наблюдения одного инструмента в хронологическом порядке.
/ Обход использует только события, известные на соответствующем баре.
/ У каждого типа собственное состояние. На текущем шаге сохраняются опоры
/ подтверждённого пробоя, код 5 выводится один раз, его прежняя последняя
/ точка ограничивает следующий поиск. Удалённые промежуточные кандидаты
/ не требуют дополнительной таблицы.
/ Граф фигур. Нумерация по разделу 5.2.14 реестра 4.8.2, первые 14 типов общие с H4.
/ Маска использует порядок координат ниже. Последние два поля — маска и возраст пробоя.
.patterns.fields:(
 `ascending_channel_status`ascending_channel_first_high_bars_ago`ascending_channel_second_high_bars_ago`ascending_channel_first_low_bars_ago`ascending_channel_second_low_bars_ago`ascending_channel_confirmed_points_mask`ascending_channel_breakout_bars_ago;
 `descending_channel_status`descending_channel_first_high_bars_ago`descending_channel_second_high_bars_ago`descending_channel_first_low_bars_ago`descending_channel_second_low_bars_ago`descending_channel_confirmed_points_mask`descending_channel_breakout_bars_ago;
 `rectangle_status`rectangle_first_high_bars_ago`rectangle_second_high_bars_ago`rectangle_first_low_bars_ago`rectangle_second_low_bars_ago`rectangle_confirmed_points_mask`rectangle_breakout_bars_ago;
 `symmetrical_triangle_status`symmetrical_triangle_first_high_bars_ago`symmetrical_triangle_second_high_bars_ago`symmetrical_triangle_first_low_bars_ago`symmetrical_triangle_second_low_bars_ago`symmetrical_triangle_confirmed_points_mask`symmetrical_triangle_breakout_bars_ago;
 `ascending_triangle_status`ascending_triangle_first_high_bars_ago`ascending_triangle_second_high_bars_ago`ascending_triangle_first_low_bars_ago`ascending_triangle_second_low_bars_ago`ascending_triangle_confirmed_points_mask`ascending_triangle_breakout_bars_ago;
 `descending_triangle_status`descending_triangle_first_high_bars_ago`descending_triangle_second_high_bars_ago`descending_triangle_first_low_bars_ago`descending_triangle_second_low_bars_ago`descending_triangle_confirmed_points_mask`descending_triangle_breakout_bars_ago;
 `rising_wedge_status`rising_wedge_first_high_bars_ago`rising_wedge_second_high_bars_ago`rising_wedge_first_low_bars_ago`rising_wedge_second_low_bars_ago`rising_wedge_confirmed_points_mask`rising_wedge_breakout_bars_ago;
 `falling_wedge_status`falling_wedge_first_high_bars_ago`falling_wedge_second_high_bars_ago`falling_wedge_first_low_bars_ago`falling_wedge_second_low_bars_ago`falling_wedge_confirmed_points_mask`falling_wedge_breakout_bars_ago;
 `bull_flag_status`bull_flag_impulse_start_bars_ago`bull_flag_impulse_end_bars_ago`bull_flag_first_high_bars_ago`bull_flag_second_high_bars_ago`bull_flag_first_low_bars_ago`bull_flag_second_low_bars_ago`bull_flag_confirmed_points_mask`bull_flag_breakout_bars_ago;
 `bear_flag_status`bear_flag_impulse_start_bars_ago`bear_flag_impulse_end_bars_ago`bear_flag_first_high_bars_ago`bear_flag_second_high_bars_ago`bear_flag_first_low_bars_ago`bear_flag_second_low_bars_ago`bear_flag_confirmed_points_mask`bear_flag_breakout_bars_ago;
 `double_top_status`double_top_first_peak_bars_ago`double_top_intermediate_low_bars_ago`double_top_second_peak_bars_ago`double_top_confirmed_points_mask`double_top_breakout_bars_ago;
 `double_bottom_status`double_bottom_first_bottom_bars_ago`double_bottom_intermediate_high_bars_ago`double_bottom_second_bottom_bars_ago`double_bottom_confirmed_points_mask`double_bottom_breakout_bars_ago;
 `head_and_shoulders_status`head_and_shoulders_left_shoulder_bars_ago`head_and_shoulders_first_low_bars_ago`head_and_shoulders_head_bars_ago`head_and_shoulders_second_low_bars_ago`head_and_shoulders_right_shoulder_bars_ago`head_and_shoulders_confirmed_points_mask`head_and_shoulders_breakout_bars_ago;
 `inverse_head_and_shoulders_status`inverse_head_and_shoulders_left_shoulder_bars_ago`inverse_head_and_shoulders_first_high_bars_ago`inverse_head_and_shoulders_head_bars_ago`inverse_head_and_shoulders_second_high_bars_ago`inverse_head_and_shoulders_right_shoulder_bars_ago`inverse_head_and_shoulders_confirmed_points_mask`inverse_head_and_shoulders_breakout_bars_ago;
 `triple_top_status`triple_top_first_extreme_bars_ago`triple_top_first_neckline_extreme_bars_ago`triple_top_second_extreme_bars_ago`triple_top_second_neckline_extreme_bars_ago`triple_top_third_extreme_bars_ago`triple_top_confirmed_points_mask`triple_top_breakout_bars_ago;
 `triple_bottom_status`triple_bottom_first_extreme_bars_ago`triple_bottom_first_neckline_extreme_bars_ago`triple_bottom_second_extreme_bars_ago`triple_bottom_second_neckline_extreme_bars_ago`triple_bottom_third_extreme_bars_ago`triple_bottom_confirmed_points_mask`triple_bottom_breakout_bars_ago;
 `bull_pennant_status`bull_pennant_pole_start_bars_ago`bull_pennant_pole_end_bars_ago`bull_pennant_first_high_bars_ago`bull_pennant_first_low_bars_ago`bull_pennant_second_high_bars_ago`bull_pennant_second_low_bars_ago`bull_pennant_confirmed_points_mask`bull_pennant_breakout_bars_ago;
 `bear_pennant_status`bear_pennant_pole_start_bars_ago`bear_pennant_pole_end_bars_ago`bear_pennant_first_high_bars_ago`bear_pennant_first_low_bars_ago`bear_pennant_second_high_bars_ago`bear_pennant_second_low_bars_ago`bear_pennant_confirmed_points_mask`bear_pennant_breakout_bars_ago;
 `cup_and_handle_status`cup_and_handle_left_rim_bars_ago`cup_and_handle_cup_extreme_bars_ago`cup_and_handle_right_rim_bars_ago`cup_and_handle_handle_extreme_bars_ago`cup_and_handle_handle_last_rim_bars_ago`cup_and_handle_confirmed_points_mask`cup_and_handle_breakout_bars_ago;
 `inverse_cup_and_handle_status`inverse_cup_and_handle_left_rim_bars_ago`inverse_cup_and_handle_cup_extreme_bars_ago`inverse_cup_and_handle_right_rim_bars_ago`inverse_cup_and_handle_handle_extreme_bars_ago`inverse_cup_and_handle_handle_last_rim_bars_ago`inverse_cup_and_handle_confirmed_points_mask`inverse_cup_and_handle_breakout_bars_ago;
 `broadening_top_status`broadening_top_first_extreme_bars_ago`broadening_top_first_opposite_bars_ago`broadening_top_second_extreme_bars_ago`broadening_top_second_opposite_bars_ago`broadening_top_third_extreme_bars_ago`broadening_top_confirmed_points_mask`broadening_top_breakout_bars_ago;
 `broadening_bottom_status`broadening_bottom_first_extreme_bars_ago`broadening_bottom_first_opposite_bars_ago`broadening_bottom_second_extreme_bars_ago`broadening_bottom_second_opposite_bars_ago`broadening_bottom_third_extreme_bars_ago`broadening_bottom_confirmed_points_mask`broadening_bottom_breakout_bars_ago;
 `ascending_broadening_wedge_status`ascending_broadening_wedge_first_high_bars_ago`ascending_broadening_wedge_first_low_bars_ago`ascending_broadening_wedge_second_high_bars_ago`ascending_broadening_wedge_second_low_bars_ago`ascending_broadening_wedge_confirmed_points_mask`ascending_broadening_wedge_breakout_bars_ago;
 `descending_broadening_wedge_status`descending_broadening_wedge_first_high_bars_ago`descending_broadening_wedge_first_low_bars_ago`descending_broadening_wedge_second_high_bars_ago`descending_broadening_wedge_second_low_bars_ago`descending_broadening_wedge_confirmed_points_mask`descending_broadening_wedge_breakout_bars_ago;
 `right_angled_ascending_broadening_status`right_angled_ascending_broadening_first_high_bars_ago`right_angled_ascending_broadening_first_low_bars_ago`right_angled_ascending_broadening_second_high_bars_ago`right_angled_ascending_broadening_second_low_bars_ago`right_angled_ascending_broadening_confirmed_points_mask`right_angled_ascending_broadening_breakout_bars_ago;
 `right_angled_descending_broadening_status`right_angled_descending_broadening_first_high_bars_ago`right_angled_descending_broadening_first_low_bars_ago`right_angled_descending_broadening_second_high_bars_ago`right_angled_descending_broadening_second_low_bars_ago`right_angled_descending_broadening_confirmed_points_mask`right_angled_descending_broadening_breakout_bars_ago;
 `rounding_top_status`rounding_top_left_bars_ago`rounding_top_left_quarter_bars_ago`rounding_top_middle_bars_ago`rounding_top_right_quarter_bars_ago`rounding_top_right_bars_ago`rounding_top_confirmed_points_mask`rounding_top_breakout_bars_ago;
 `rounding_bottom_status`rounding_bottom_left_bars_ago`rounding_bottom_left_quarter_bars_ago`rounding_bottom_middle_bars_ago`rounding_bottom_right_quarter_bars_ago`rounding_bottom_right_bars_ago`rounding_bottom_confirmed_points_mask`rounding_bottom_breakout_bars_ago;
 `diamond_top_status`diamond_top_first_high_bars_ago`diamond_top_first_low_bars_ago`diamond_top_middle_high_bars_ago`diamond_top_middle_low_bars_ago`diamond_top_last_high_bars_ago`diamond_top_last_low_bars_ago`diamond_top_confirmed_points_mask`diamond_top_breakout_bars_ago;
 `diamond_bottom_status`diamond_bottom_first_high_bars_ago`diamond_bottom_first_low_bars_ago`diamond_bottom_middle_high_bars_ago`diamond_bottom_middle_low_bars_ago`diamond_bottom_last_high_bars_ago`diamond_bottom_last_low_bars_ago`diamond_bottom_confirmed_points_mask`diamond_bottom_breakout_bars_ago;
 `v_top_status`v_top_left_extreme_bars_ago`v_top_turn_extreme_bars_ago`v_top_right_extreme_bars_ago`v_top_confirmed_points_mask`v_top_breakout_bars_ago;
 `v_bottom_status`v_bottom_left_extreme_bars_ago`v_bottom_turn_extreme_bars_ago`v_bottom_right_extreme_bars_ago`v_bottom_confirmed_points_mask`v_bottom_breakout_bars_ago;
 `island_top_status`island_top_before_first_gap_bars_ago`island_top_island_start_bars_ago`island_top_island_end_bars_ago`island_top_island_high_bars_ago`island_top_island_low_bars_ago`island_top_confirmed_points_mask`island_top_breakout_bars_ago;
 `island_bottom_status`island_bottom_before_first_gap_bars_ago`island_bottom_island_start_bars_ago`island_bottom_island_end_bars_ago`island_bottom_island_high_bars_ago`island_bottom_island_low_bars_ago`island_bottom_confirmed_points_mask`island_bottom_breakout_bars_ago;
 `bump_and_run_top_status`bump_and_run_top_lead_in_first_bars_ago`bump_and_run_top_lead_in_second_bars_ago`bump_and_run_top_bump_extreme_bars_ago`bump_and_run_top_run_extreme_bars_ago`bump_and_run_top_confirmed_points_mask`bump_and_run_top_breakout_bars_ago;
 `bump_and_run_bottom_status`bump_and_run_bottom_lead_in_first_bars_ago`bump_and_run_bottom_lead_in_second_bars_ago`bump_and_run_bottom_bump_extreme_bars_ago`bump_and_run_bottom_run_extreme_bars_ago`bump_and_run_bottom_confirmed_points_mask`bump_and_run_bottom_breakout_bars_ago);
.patterns.common:`mtf_pattern_up_agreement_4h_1d_count`mtf_pattern_down_agreement_4h_1d_count`mtf_pattern_conflict_4h_1d_count;
.patterns.sizes:0 4 4 4 4 4 4 4 4 6 6 3 3 5 5 5 5 6 6 5 5 5 5 4 4 4 4 5 5 6 6 3 3 5 5 4 4;
.patterns.minh4:0 8 8 8 8 8 8 8 8 6 6 6 6 8 8;
.patterns.maxh4:0 80 80 80 80 80 80 80 80 60 60 80 80 80 80;
.patterns.mind1:0 12 12 12 12 12 12 12 12 6 6 10 10 12 12 12 12 6 6 22 22 12 12 12 12 12 12 20 20 12 12 3 3 3 3 8 8;
.patterns.maxd1:0 120 120 120 120 120 120 120 120 60 60 120 120 120 120 120 120 60 60 150 150 120 120 120 120 120 120 120 120 120 120 17 17 12 12 120 120;

/ Параметры распознавания 0.1. Они не откалиброваны на торговых результатах.
.patterns.slope:0.05;
.patterns.parallel:0.05;
.patterns.level:0.5;
.patterns.fit:0.5;
.patterns.br:0.1;
.patterns.height:1f;
.patterns.head:0.5;
.patterns.trend:20;
.patterns.move:1f;
.patterns.awaitBars:20;
.patterns.afterBars:20;
.patterns.pole:3f;
.patterns.poleBars:2 20;
.patterns.pull:0.5;
.patterns.pullBars:4 30;
.patterns.handle:0.5;
.patterns.handleBars:2 30;
.patterns.curv:1f;
.patterns.fitMin:0.7;
.patterns.depth:2f;
.patterns.vertex:0.6;
.patterns.leg:2f;
.patterns.legBars:1 8;
.patterns.ratio:2f;
.patterns.deviation:2f;
.patterns.islandBars:1 10;
.patterns.weights:1 2 4 8 16 32;

/ Прямая хранится как значение при нулевом индексе и наклон.
.patterns.flat:{[v] ("f"$v),0f};
.patterns.line:{[v;p;offset]
 a:first p;b:last p;m:(v[b]-v[a])%(b-a);
 (v[a]-(offset+a)*m),m};
.patterns.val:{[u;i] u[0]+i*u[1]};
.patterns.span:{[a;b] a+til 1+b-a};
.patterns.prior:{[d;a;s]
 if[(a+d`offset)<=.patterns.trend;:0b];
 r:d[`atr;a-1];delta:d[`cl;a-1]-d[`cl;a-1+.patterns.trend];
 (r>0)&((s*delta)>=.patterns.move*r)};
.patterns.both:{[u;l;s] $[s=1;(u;l);(neg l;neg u)]};
.patterns.evalBand:{[p;u;l;offset]
 a:p[0]|p[2];b:p[1]&p[3];
 if[a>b;:0n 0n];
 .patterns.val[u;offset+a,b]-.patterns.val[l;offset+a,b]};

/ Сначала сливаем однотипные экстремумы. При одновременных High и Low оставляем
/ сторону, противоположную предыдущей. У первой такой свечи порядка нет.
.patterns.legs:{[d]
 h:d`hi;l:d`lo;ix:asc distinct h,l;
 dir:("j"$ix in h)-"j"$ix in l;
 pts:`long$();sg:`long$();j:0;
 do[count ix;
   k:ix j;s:dir j;j+:1;
   if[(s=0)&0<count sg;s:neg last sg];
   if[0<>s;
     same:s=last sg;
     if[same;
       v:$[s=1;d`h;d`l];
       if[(s*v k)>=s*v last pts;pts[(count pts)-1]:k]];
     if[not same;pts,:k;sg,:s]]];
 (pts;sg)};

/ Состояние кандидата — код, координаты, маска, момент формирования, пробой,
/ пара границ, допустимое направление, ограничение отката, число подтверждений.
.patterns.step:{[d;k;a]
 t:d`i;i:t+d`offset;c:d[`cl;t];eps:.patterns.br*d`r;st:a 0;
 if[k in 33 34;
   if[(st in 3 4)&i>a 4;
     if[$[k=33;d[`h;t]>=a 7;d[`l;t]<=a 7];a[0]:5]];
   if[(i-a 4)>.patterns.afterBars;a[0]:5];
   :a];
 if[not null a 7;
   if[$[1=a 6;d[`l;t]<a 7;d[`h;t]>a 7];a[0]:5;:a]];
 up:.patterns.val[a[5;0];i];dn:.patterns.val[a[5;1];i];
 if[st=2;
   if[(up<=dn)|((i-a 3)>.patterns.awaitBars);a[0]:5;:a];
   way:(c>up+eps)-c<dn-eps;
   if[way<>0;
     if[(0<>a 6)&way<>a 6;a[0]:5;:a];
     a[0]:$[way=1;3;4];a[4]:i];
   :a];
 if[((i-a 4)>.patterns.afterBars)|$[st=3;c<(up-eps);c>(dn+eps)];a[0]:5];
 a};
.patterns.choose:{[a;b]
 if[0=count a;:b];if[0=count b;:a];
 if[5=a 0;:a];
 if[((a 0) in 3 4)&(a 4)<>(b 4);:a];
 ca:3&a 0;cb:3&b 0;
 if[ca<>cb;:$[ca>cb;a;b]];
 x1:(a 8),(max a 1),(min a 1),a 1;
 x2:(b 8),(max b 1),(min b 1),b 1;
 ix:where x1<>x2;
 if[0=count ix;:a];
 $[x1[first ix]>x2[first ix];a;b]};

/ mode=0 — обычные опоры, 1 — неполная форма, 2 — окно закрытий,
/ 3 — первый гэп, 4 — полный остров. Состояние 2 требует полных опор.
.patterns.offer:{[d;k;a;p;bounds;way;guard;mode]
 n:d`i;firstP:min p;lastP:max p;
 if[((lastP+d`offset)<=d[`dead;k])|((1+lastP-firstP)>d[`mx;k]);:a];
 / Завершение окна правых опор допускает признание кандидата на пределе
 / длины, но не делает старый набор допустимым после произвольного ожидания.
 if[((1+n-firstP)>d[`mx;k])&(n<>lastP+d`k);:a];
 if[(count distinct p except enlist 0N)<2;:a];
 flags:(not null p)&p<=n-d`k;
 if[mode=2;flags:(count p)#(1+lastP-firstP)>=d[`mn;k]];
 if[mode=3;flags:11000b];
 if[mode=4;flags:11111b];
 mask:sum flags*(count flags)#.patterns.weights;
 st:$[mode=4;$[way=1;3;4];(mode<>1)&(all flags)&((1+lastP-firstP)>=d[`mn;k]);2;1];
 if[(st=1)&(1+n-firstP)>d[`mx;k];:a];
 n+:d`offset;
 b:(st;p+d`offset;mask;n;$[mode=4;n;0N];bounds;way;guard;sum flags);
 if[st=2;b:.patterns.step[d;k;b];if[5=b 0;:a]];
 .patterns.choose[a;b]};
.patterns.partial:{[d;k;a;p]
 n:.patterns.sizes k;
 .patterns.offer[d;k;a;p,((n-count p)#0N);();0;0n;1]};


/ Все пары соседних опор каждой границы с общим интервалом.
.patterns.bandTypes:{[d;u;l]
 e:.patterns.slope;pu:abs[u]<=e;pl:abs[l]<=e;
 par:abs[u-l]<=.patterns.parallel;
 ids:`long$();
 if[par&(u>0)&l>0;ids,:1];
 if[par&(u<0)&l<0;ids,:2];
 if[pu&pl;ids,:3];
 if[(u<0)&l>0;ids,:4];
 if[pu&l>0;ids,:5];
 if[pl&u<0;ids,:6];
 if[(u>0)&l>u;ids,:7];
 if[(l<0)&u<l;ids,:8];
 if[d`daily;
   if[(l>0)&u>l;ids,:23];
   if[(u<0)&l<u;ids,:24];
   if[pl&u>0;ids,:25];
   if[pu&l<0;ids,:26]];
 ids};
.patterns.flag:{[d;v;p;u;l;s]
 a:min p;b:max p;pts:d[`legs;0];sg:d[`legs;1];
 j:pts bin a;
 if[j<1;:v];if[s<>sg j;j-:1];if[j<1;:v];
 pp:pts[j+(-1 0)];startP:pp 0;endP:pp 1;
 width:endP-startP;
 if[not width within .patterns.poleBars;:v];
 hs:$[s=1;d`h;d`nl];ls:$[s=1;d`l;d`nh];
 amp:hs[endP]-ls[startP];if[amp<.patterns.pole*d`r;:v];
 if[(b-endP)>2*width;:v];
 if[not (b-endP) within .patterns.pullBars;:v];
 bound:hs[endP]-.patterns.pull*amp;
 if[bound>min ls .patterns.span[1+endP;d`i];:v];
 mu:u[1]%d`r;ml:l[1]%d`r;
 if[(abs[mu-ml]<=.patterns.parallel)&(max s*(mu,ml))<=.patterns.slope;
    k:$[s=1;9;10];v[k]:.patterns.offer[d;k;v k;pp,p;(u;l);s;s*bound;0]];
 if[(d`daily)&(mu<0)&ml>0;
    k:$[s=1;17;18];v[k]:.patterns.offer[d;k;v k;pp,p 0 2 1 3;(u;l);s;s*bound;0]];
 v};
.patterns.band:{[d;v;p]
 u:.patterns.line[d`h;p 0 1;d`offset];l:.patterns.line[d`l;p 2 3;d`offset];
 w:.patterns.evalBand[p;u;l;d`offset];if[not all w>0;:v];
 if[(min p)<(max p)-119;:v];
 r:d`r;ids:.patterns.bandTypes[d;u[1]%r;l[1]%r];
 j:0;
 do[count ids;
   k:ids j;j+:1;
   ru:$[k in 3 5 26;.patterns.flat avg d[`h;p 0 1];u];
   rl:$[k in 3 6 25;.patterns.flat avg d[`l;p 2 3];l];
   w:.patterns.evalBand[p;ru;rl;d`offset];
   good:(all w>0)&(max w)>=.patterns.height*r;
   if[k in 4 5 6 7 8;good&:w[0]>w[1]];
   if[k in 23 24 25 26;good&:w[0]<w[1]];
   if[good;
     idsP:$[k>=23;p 0 2 1 3;p];
     v[k]:.patterns.offer[d;k;v k;idsP;(ru;rl);0;0n;0]]];
 if[((max p)-min p)>60;:v];
 v:.patterns.flag[d;v;p;u;l;1];
 .patterns.flag[d;v;p;u;l;-1]};

/ У неполной фигуры проверяем наклон только на той стороне, обе опоры
/ которой уже известны. Отсутствующие точки не участвуют в маске.
.patterns.slopeOK:{[k;u;l]
 if[not null u;
    if[(k in 1 7 23 25)&u<=0;:0b];
    if[(k in 2 4 6 8 24)&u>=0;:0b];
    if[(k in 3 5 26)&abs[u]>.patterns.slope;:0b]];
 if[not null l;
    if[(k in 1 4 5 7 23)&l<=0;:0b];
    if[(k in 2 8 24 26)&l>=0;:0b];
    if[(k in 3 6 25)&abs[l]>.patterns.slope;:0b]];
 1b};
.patterns.openBand:{[d;v]
 h:d`hi;l:d`lo;
 if[(0=count h)|0=count l;:v];
 p:(last h),0N,(last l),0N;
 if[((last h)=last l)|d[`h;last h]<=d[`l;last l];:v];
 a:0n;b:0n;
 if[((count h)>1)&(last h)>last l;
   p[0 1]:-2#h;a:(last .patterns.line[d`h;p 0 1;d`offset])%d`r];
 if[((count l)>1)&(last l)>last h;
   p[2 3]:-2#l;b:(last .patterns.line[d`l;p 2 3;d`offset])%d`r];
 ids:$[d`daily;1 2 3 4 5 6 7 8 23 24 25 26;1+til 8];j:0;
 do[count ids;
    k:ids j;j+:1;
    if[.patterns.slopeOK[k;a;b];
       pt:$[k>=23;p 0 2 1 3;p];
       v[k]:.patterns.partial[d;k;v k;pt]]];
 v};

/ До появления обеих границ у флага и вымпела уже могут быть две опоры
/ выраженного импульса. Глубина и длительность всегда ограничены.
.patterns.openPole:{[d;v]
 pts:d[`legs;0];sg:d[`legs;1];j:1|((count pts)-4);
 while[j<count pts;
    p:pts[j+(-1 0)];s:sg j;j+:1;
    a:p 0;b:p 1;duration:b-a;age:d[`i]-b;
    if[(duration within .patterns.poleBars)&(age<=2*duration)&age<=last .patterns.pullBars;
       h:$[s=1;d`h;d`nl];l:$[s=1;d`l;d`nh];amp:h[b]-l[a];
       if[amp>=.patterns.pole*d`r;
         bound:h[b]-.patterns.pull*amp;
         if[(age=0)|bound<=min l .patterns.span[1+b;d`i];
            k:9+(s<0);v[k]:.patterns.partial[d;k;v k;p];
            if[d`daily;k+:8;v[k]:.patterns.partial[d;k;v k;p]]]]]];
 v};
/ Для каждой левой позиции берём только допустимый диапазон правых.
/ Сохраняем исходный порядок кандидатов без декартова произведения.
.patterns.ranges:{[lo;hi]
 n:0|1+hi-lo;
 a:where n;
 b:lo[a]+(til count a)-((sums n)-n)[a];
 (a;b)};
.patterns.overlap:{[h;l]
 a:0|l bin (-1 _ h)-1;
 b:((count l)-2)&l bin 1 _ h;
 .patterns.ranges[a;b]};
.patterns.bands:{[d;v]
 h:d`hi;l:d`lo;
 v:.patterns.openBand[d;v];
 v:.patterns.openPole[d;v];
 if[(2>count l)|2>count h;:v];
 ii:.patterns.overlap[h;l];j:0;
 do[count first ii;
   p:h[ii[0;j]+0 1],l[ii[1;j]+0 1];
   j+:1;
   v:.patterns.band[d;v;p]];
 v};


/ Цепочки свингов в порядке наблюдения. При смене знака одновременно меняются
/ верх / низ, направление пробоя и тип фигуры. Исторический ряд не разворачиваем.
.patterns.reversals:{[d;v;p;s]
 r:d`r;h:$[s=1;d`h;d`nl];l:$[s=1;d`l;d`nh];
 shift:s<0;n:count p;
 if[n<3;
    ids:$[d`daily;11 13 15 21;11 13];ids+:shift;j:0;
    do[count ids;k:ids j;j+:1;
      if[(k<15)|.patterns.prior[d;p 0;s];v[k]:.patterns.partial[d;k;v k;p]]];
    :v];
 e:h[p 0 2];b:l[p 1];
 if[(abs[e[0]-e[1]]<=r*.patterns.level)&((min e)-b)>=r*.patterns.height;
   k:11+shift;bd:.patterns.both[.patterns.flat max e;.patterns.flat b;s];
   v[k]:.patterns.offer[d;k;v k;3#p;bd;neg s;0n;0]];
 wasTrend:(d`daily)&.patterns.prior[d;p 0;s];
 if[n<5;
   if[(e[1]-e[0])>=r*.patterns.head;
     k:13+shift;v[k]:.patterns.partial[d;k;v k;p]];
   if[wasTrend&(abs[e[1]-e[0]]<=r*.patterns.level);
     k:15+shift;v[k]:.patterns.partial[d;k;v k;p]];
   if[wasTrend&e[1]>e[0];k:21+shift;v[k]:.patterns.partial[d;k;v k;p]];
   :v];
 p:5#p;e:h[p 0 2 4];b:l[p 1 3];outer:e 0 2;
 neck:.patterns.line[l;p 1 3;d`offset];top:.patterns.flat max e;
 if[(abs[e[0]-e[2]]<=r*.patterns.level)&((e[1]-max outer)>=r*.patterns.head)&((min outer)-max b)>=r*.patterns.height;
    k:13+shift;v[k]:.patterns.offer[d;k;v k;p;.patterns.both[top;neck;s];neg s;0n;0]];
 if[not wasTrend;:v];
 if[(((max e)-min e)<=r*.patterns.level)&((min e)-min b)>=r*.patterns.height;
    k:15+shift;v[k]:.patterns.offer[d;k;v k;p;.patterns.both[top;.patterns.flat min b;s];neg s;0n;0]];
 if[(e[0]<e[1])&(e[1]<e[2])&b[0]>b[1];
    topLine:.patterns.line[h;p 0 4;d`offset];
    w:.patterns.evalBand[p 0 4 1 3;topLine;neck;d`offset];
    if[(all w>0)&(w[1]>w[0])&(w[1]>=r*.patterns.height)&(abs[e[1]-.patterns.val[topLine;(p 2)+d`offset]]<=r*.patterns.fit);
       k:21+shift;v[k]:.patterns.offer[d;k;v k;p;.patterns.both[topLine;neck;s];0;0n;0]]];
 v};
.patterns.sharp:{[d;v;p;s]
 h:$[s=1;d`h;d`nl];l:$[s=1;d`l;d`nh];
 if[not (p[1]-p[0]) within .patterns.legBars;:v];
 a:l[p 0];b:h[p 1];k:31+(s<0);
 if[(b-a)<.patterns.leg*d`r;:v];
 if[3>count p;v[k]:.patterns.partial[d;k;v k;p];:v];
 if[not (p[2]-p[1]) within .patterns.legBars;:v];
 if[(b-l[p 2])<.patterns.leg*d`r;:v];
 bd:.patterns.both[.patterns.flat b;.patterns.flat a;s];
 v[k]:.patterns.offer[d;k;v k;3#p;bd;neg s;0n;0];v};
.patterns.chains:{[d;v]
 pts:d[`legs;0];sg:d[`legs;1];j:0;
 while[j<(count pts)-1;
    p:pts[j+til 5&((count pts)-j)];s:sg j;j+:1;
    v:.patterns.reversals[d;v;p;s];
    if[d`daily;v:.patterns.sharp[d;v;p;neg s]]];
 v};

/ Бриллианты. Первая сторона может быть любой. Хронологический порядок
/ проверяется отдельно для минимумов и максимумов.
.patterns.diamonds:{[d;v]
 h:d`hi;l:d`lo;
 if[(0=count h)|0=count l;:v];
 p:(last h),last l;s:$[.patterns.prior[d;min p;1];1;-1];
 if[.patterns.prior[d;min p;s];k:29+(s<0);v[k]:.patterns.partial[d;k;v k;p]];
 if[(3>count h)|3>count l;:v];
 ii:.patterns.overlap[-1 _ h;-1 _ l];
 a:ii 0;b:ii 1;hi:d[`h;h];lo:d[`l;l];
 ok:(hi[a+1]>hi[a]|hi[a+2])&(lo[b+1]<lo[b]&lo[b+2]);
 ok&:(h[a+1]<=l[b+2])&l[b+1]<=h[a+2];
 ii:flip (a where ok;b where ok);j:0;
 do[count ii;
    a:ii[j;0];b:ii[j;1];j+:1;
    p:raze flip (h[a+0 1 2];l[b+0 1 2]);
    u0:.patterns.line[d`h;p 0 2;d`offset];l0:.patterns.line[d`l;p 1 3;d`offset];
    u1:.patterns.line[d`h;p 2 4;d`offset];l1:.patterns.line[d`l;p 3 5;d`offset];
    wa:.patterns.evalBand[p 0 2 1 3;u0;l0;d`offset];wb:.patterns.evalBand[p 2 4 3 5;u1;l1;d`offset];
    if[(all (wa,wb)>0)&(wa[0]<wa[1])&(wb[0]>wb[1])&((max wa,wb)>=.patterns.height*d`r);
       s:$[.patterns.prior[d;min p;1];1;-1];
       if[.patterns.prior[d;min p;s];k:29+(s<0);v[k]:.patterns.offer[d;k;v k;p;(u1;l1);0;0n;0]]]];
 v};

/ Ускорение. Первые две точки однотипны, последующие две имеют разные стороны.
.patterns.bump:{[d;v;s]
 h:$[s=1;d`h;d`nl];l:$[s=1;d`l;d`nh];
 a:$[s=1;d`lo;d`hi];b:$[s=1;d`hi;d`lo];
 k:35+(s<0);j:1;
 while[j<count a;
   p:a[-1 0+j];j+:1;
   lead:.patterns.line[l;p;d`offset];
   if[lead[1]>0;
      e:b where b>last p;
      if[0=count e;v[k]:.patterns.partial[d;k;v k;p]];
      if[count e;
         x1:first e;
         gap:h[x1]-.patterns.val[lead;x1+d`offset];
         sl:(h[x1]-l last p)%(x1-last p);
         if[(gap>=.patterns.deviation*d`r)&sl>.patterns.ratio*lead[1];
            e:a where a>x1;
            if[0=count e;v[k]:.patterns.partial[d;k;v k;p,x1]];
            if[count e;
               x2:first e;
               if[(l[x2]<h[x1])&(abs[l[x2]-.patterns.val[lead;x2+d`offset]]<gap);
                 bd:.patterns.both[.patterns.flat h x1;lead;s];
                 v[k]:.patterns.offer[d;k;v k;p,x1,x2;bd;neg s;0n;0]]]]]]];
 v};


/ Коэффициенты квадратичной регрессии на симметричной сетке. После вычитания
/ средних x и x² ортогональны. Вершина задана в единицах нормированного окна.
.patterns.quad:{[d;a;b;s]
 n:1+b-a;if[n<5;:0b];
 y:d[`cl;.patterns.span[a;b]];if[any null y;:0b];
 y:(y-first y)%d`r;y-:avg y;
 x:-1f+2f*(til n)%(n-1);
 w:x*x;w-:avg w;aa:(sum y*w)%sum w*w;bb:(sum y*x)%sum x*x;
 if[(s*aa)<.patterns.curv;:0b];
 if[abs[bb%2*aa]>.patterns.vertex;:0b];
 ssq:sum y*y;if[ssq<=0;:0b];
 err:y-((aa*w)+bb*x);
 (1f-(sum err*err)%ssq)>=.patterns.fitMin};
.patterns.rounded:{[d;v]
 i:d`i;c:d`cl;r:d`r;
 a:(0|i-119)+til (0|((i&119)-3));
 a:a where abs[c[a]-c i]<=.patterns.level*r;
 j:0;
 do[count a;
   b:a j;j+:1;
   s:$[.patterns.prior[d;b;1];1;$[.patterns.prior[d;b;-1];-1;0]];
   if[s<>0;
      f:s*c .patterns.span[b;i];
      if[(((max f)-(first[f]|last f))>=.patterns.depth*r)&.patterns.quad[d;b;i;neg s];
         k:27+(s<0);
         p:b+floor 0.5+(0 1 2 3 4*(i-b))%4;
         bd:.patterns.both[.patterns.flat max f;.patterns.flat (first[f]&last f);s];
         v[k]:.patterns.offer[d;k;v k;p;bd;neg s;0n;2]]]];
 v};

/ Края чашки выбираются среди всех допустимых пар. Глубина измеряется по
/ фактической цене опоры. Для оценки кривизны берём только закрытия.
.patterns.handlePair:{[d;v;s;p;highs;lows]
 h:$[s=1;d`h;d`nl];l:$[s=1;d`l;d`nh];
 a:p 0;b:p 1;k:19+(s<0);
 if[not .patterns.prior[d;a;s];:v];
 mid:lows where (lows>a)&lows<b;
 if[0=count mid;:v];
 m:last mid where l[mid]=min l mid;
 depth:(min h p)-l m;
 if[depth<.patterns.depth*d`r;:v];
 if[not .patterns.quad[d;a;b;s];:v];
 points:a,m,b;
 ends:highs where ((highs-b) within .patterns.handleBars)&(highs-b)<b-a;
 if[0=count ends;v[k]:.patterns.partial[d;k;v k;points];:v];
 j:0;
 do[count ends;
   e:ends j;j+:1;
   mid:lows where (lows>b)&lows<e;
   if[0<count mid;
     lowP:last mid where l[mid]=min l mid;
     lineH:.patterns.line[h;b,e;d`offset];
     if[(lineH[1]<=.patterns.slope*d`r)&((h[b]-l[lowP]) within (0f;.patterns.handle*depth));
        bd:.patterns.both[lineH;.patterns.flat l lowP;s];
        v[k]:.patterns.offer[d;k;v k;points,lowP,e;bd;s;0n;0]]]];
 v};
.patterns.cups:{[d;v;s]
 h:$[s=1;d`h;d`nl];l:$[s=1;d`l;d`nh];
 hi:$[s=1;d`hi;d`lo];lo:$[s=1;d`lo;d`hi];
 if[(0=count hi)|0=count lo;:v];
 k:19+(s<0);
 a:hi where hi<last lo;
 if[0<count a;
   if[(.patterns.prior[d;last a;s])&h[last a]>l[last lo];
      v[k]:.patterns.partial[d;k;v k;(last a),last lo]]];
 pairs:.patterns.ranges[1+hi bin hi+18;hi bin hi+119];
 a:hi pairs 0;b:hi pairs 1;
 ok:abs[h[a]-h b]<=.patterns.level*d`r;
 idx:flip (a where ok;b where ok);
 j:0;do[count idx;v:.patterns.handlePair[d;v;s;idx j;hi;lo];j+:1];
 v};

/ Для острова первый полный гэп немедленно даёт координаты с маской 3.
/ У второго гэпа совпадение проверяем по пересечению ценовых интервалов.
.patterns.islands:{[d;v;s]
 i:d`i;h:$[s=1;d`h;d`nl];l:$[s=1;d`l;d`nh];
 k:33+(s<0);
 b:1|i-last .patterns.islandBars;
 while[b<=i;
   a:b-1;
   if[(l[b]>h[a])&.patterns.prior[d;a;s];
      z:$[i=b;b;i-1];
      seg:.patterns.span[b;z];
      gap0:h a;gap1:l[b]&l[z];
      closed:((i-b) within .patterns.islandBars)&(gap1>h[i]|gap0)&(min l seg)>=gap1;
      if[closed;
         u:d[`h;seg];w:d[`l;seg];
         ph:last seg where u=max u;pl:last seg where w=min w;
         v[k]:.patterns.offer[d;k;v k;a,b,z,ph,pl;();neg s;s*gap1;4]];
      if[not closed;
         if[((i-b)<last .patterns.islandBars)&(min l[seg,i])>gap0;
            v[k]:.patterns.offer[d;k;v k;a,b,0N,0N,0N;();neg s;0n;3]]]];
   b+:1];
 v};


.patterns.advance:{[d;old]
 v:(count old)#enlist ();j:1;
 while[j<count old;
   a:old j;
   if[0<count a;if[(a 0) in 2 3 4;v[j]:.patterns.step[d;j;a]]];
   j+:1];
 v};
.patterns.findAll:{[d;old]
 v:.patterns.advance[d;old];
 v:.patterns.bands[d;v];v:.patterns.chains[d;v];
 if[d`daily;
    v:.patterns.diamonds[d;v];v:.patterns.rounded[d;v];
    v:.patterns.cups[d;v;1];v:.patterns.cups[d;v;-1];
    v:.patterns.bump[d;v;1];v:.patterns.bump[d;v;-1];
    v:.patterns.islands[d;v;1];v:.patterns.islands[d;v;-1]];
 v};
.patterns.settle:{[d;old;v]
 j:1;dead:d`dead;
 while[j<count v;
   a:v j;b:old j;
   if[(0=count a)&0<count b;
     if[b[0]=1;a:b;a[0]:5;v[j]:a]];
   if[0<count a;
     if[a[0]=5;dead[j]:max a 1]];
   j+:1];
 (v;dead)};

/ Внутри истории храним индексы. В результат записываются только возраст
/ опор и пробоя. Запись одной строки использует одинаковый набор координат.
.patterns.emit:{[i;v;ok]
 j:1;row:(0#0j);
 while[j<count v;
   a:v j;
   $[0<count a;
      row,:a[0],(i-a 1),a[2],i-a 4;
      row,:($[ok&((i>.patterns.trend)|not j in 15 16 19 20 21 22 27 28 29 30 33 34);0;0N]),((2+.patterns.sizes j)#0N)];
   j+:1];
 row};
.patterns.subPiv:{[v;i;k]
 a:1+v bin i-150;b:1+v bin i-k;
 (a;b-a) sublist v};
/ Координаты кандидата и уравнения его границ храним в абсолютных
/ индексах ряда. Окно поиска опор не ограничивает срок жизни кандидата.
.patterns.zero:{[scale]
 n:$[scale=`d1;37;15];
 (n#enlist ();n#-1)};
.patterns.block:{[scale;t;piv;start;offset;seed]
 daily:scale=`d1;
 ids:$[daily;36;14];
 labels:raze ids#.patterns.fields;
 v:first seed;n:(count t)-start;
 d:`daily`h`l`cl`atr`k`offset!(daily;"f"$t`high;"f"$t`low;"f"$t`close;piv`atr;piv`k;offset);
 d[`nl]:neg d`l;d[`nh]:neg d`h;
 d[`mn]:$[daily;.patterns.mind1;.patterns.minh4];
 d[`mx]:$[daily;.patterns.maxd1;.patterns.maxh4];
 d[`dead]:last seed;
 rows:n#enlist ();i:start;before:seed;
 do[n;
   if[i=(count t)-1;before:(v;d`dead)];
   d[`i]:i;d[`r]:d[`atr;i];
   ok:(d[`r]>0)&not any null (d[`h;i];d[`l;i];d[`cl;i]);
   if[ok;
      more:.swing.live[piv;t;i];
      d[`hi]:.patterns.subPiv[piv`hi;i;piv`k],more`hi;
      d[`lo]:.patterns.subPiv[piv`lo;i;piv`k],more`lo;
      d[`legs]:.patterns.legs d;
      work:.patterns.settle[d;v;.patterns.findAll[d;v]];
      v:work 0;d[`dead]:work 1];
   if[not ok;v:(ids+1)#enlist ()];
   rows[i-start]:.patterns.emit[offset+i;v;ok];
   i+:1];
 data:labels!flip rows;
 `data`after`before!(data;(v;d`dead);before)};
.patterns.series:{[scale;t;piv]
 .patterns.block[scale;t;piv;0;0;.patterns.zero scale]`data};

/ Не заменяем пропущенную дневную строку произвольным более старым статусом.
/ Сопоставление производится по правым исключающим границам календарей.
.patterns.agree:{[t;cal;res;daily]
 n:count t;missing:.patterns.common!(3#enlist n#0N);
 if[(0=count cal)|0=count daily;:missing];
 dc:daily`cal;bars:daily`bars;dr:daily`results;
 if[(0=count dc)|(0=count bars)|0=count dr;:missing];
 names:first each 14#.patterns.fields;
 if[not all names in key dr;:missing];
 ix:(cal`begin)?t`begin;at:(cal`stop) ix;
 expected:(dc`stop) bin at;
 dayidx:(bars`begin)?(dc`begin) expected;
 good:(ix<count cal)&(expected>=0)&dayidx<count bars;
 up:n#0j;dn:up;crossed:up;j:0;
 do[count names;
   hs:res names j;ds:dr[names j;dayidx];j+:1;
   good&:not (null hs)|null ds;
   up+:((hs=3)&ds=3);
   dn+:((hs=4)&ds=4);
   crossed+:((hs=3)&ds=4)|((hs=4)&ds=3)];
 .patterns.common!(?[good;up;0N];?[good;dn;0N];?[good;crossed;0N])};
.patterns.run:{[scale;t;cal;piv;daily]
 if[not scale in `h4`d1;'"patterns.scale"];
 piv:.swing.cover[piv;t;cal];
 res:.patterns.series[scale;t;piv];
 if[scale=`h4;res,:.patterns.agree[t;cal;res;daily]];
 res};

