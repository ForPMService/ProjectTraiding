/ Векторная математика. До публикации все дробные результаты остаются float.
\d .ptmath
ind:use `ptindicators;
safeDivide:ind[`safeDivide];
trueRange:ind[`trueRange];
wilder:ind[`wilder];
efficiency:ind[`efficiency];
safe:{[a;b] $[(null b) or b=0f;0n;a%b]};
ratio:{[a;b] safeDivide["f"$a;"f"$b]};
lnRatio:{[a;b]
 r:log ratio[a;b];
 r[where (a<=0) or b<=0]:0n;
 r
 };
sg:{[v] ?[null v;0n;"f"$signum v]};
square:{x*x};
full:{[n;v;out] @["f"$out;where n<>n mcount v;:;0n]};
ma:{[n;v] full[n;v;n mavg v]};
highN:{[n;v] full[n;v;n mmax v]};
lowN:{[n;v] full[n;v;n mmin v]};
sigma:{[n;v] full[n;v;n mdev v]};
zscore:{[v]
 base:prev v;
 ratio[v-ma[100;base];(sqrt 100%99)*sigma[100;base]]
 };
smooth:{[n;alpha;v]
 out:(count v)#0n;
 ix:where not null v;
 if[n>count ix;:out];
 seed:avg v n#ix;
 out[(n-1) _ ix]:alpha ema seed,v n _ ix;
 out
 };
wld:{[n;v] smooth[n;1f%n;v]};
expMean:{[n;v] smooth[n;2f%(n+1);v]};
strength:{[n;c]
 delta:c-prev c;
 pos:wld[n;?[null delta;0n;0f|delta]];
 down:wld[n;?[null delta;0n;0f|neg delta]];
 100f*ratio[pos;pos+down]
 };
direction:{[h;l;atr]
 u:h-prev h;
 d:(prev l)-l;
 p:?[null u;0n;?[(u>d) and u>0;u;0f]];
 m:?[null d;0n;?[(d>u) and d>0;d;0f]];
 pos:100f*ratio[wld[14;p];atr];
 down:100f*ratio[wld[14;m];atr];
 (pos;down;wld[14;100f*ratio[abs pos-down;pos+down]])
 };
/ Регрессия по последовательным индексам. Центрируем время внутри каждого окна.
slope:{[n;v]
 ix:"f"$til count v;
 num:(n msum ix*v)-(ix-0.5*n-1)*n msum v;
 den:(n*((n*n)-1))%12f;
 full[n;v;num%den]
 };
fit:{[n;v]
 s:slope[n;v];
 ratio[((n*n)-1)*square s;12f*square sigma[n;v]]
 };
sinceExtreme:{[n;v]
 best:highN[n;v];
 out:(count v)#0n;
 left:where not null best;
 i:0;
 while[(i<n) and 0<count left;
  hit:best[left]=v left-i;
  out[left where hit]:"f"$i;
  left:left where not hit;
  i+:1];
 out
 };
runLength:{[c]
 delta:signum c-prev c;
 delta[0]:0;
 ix:til count c;
 run:1+ix-maxs ix*differ delta;
 delta*run
 };
rankAtr:{[a]
 n:count a;
 out:n#0n;
 ix:where (not null a) and 100=100 mcount prev a;
 if[count ix;
  z:(count ix)#0f;
  i:1;
  while[i<=100;z+:a[ix]>=a ix-i;i+:1];
  out[ix]:z%100f];
 out
 };
yearRatio:{[day;c]
 out:(count c)#0n;
 lo:1+day bin day-364;
 i:first where day>=(first day)+364;
 if[null i;:out];
 while[i<count c;
  out[i]:safe[c i;max (lo i;1+i-lo i) sublist c];
  i+:1];
 out
 };
/ Сопоставимые интервалы заданы сеткой. Пропущенная запись остаётся NULL.
/ На вход передаётся индекс фактического бара в полной сетке периода.
slotBase:{[b;v;volatility]
 grid:b[`grid];
 ids:b[`ix];
 vals:(count grid)#0n;
 vals[ids]:"f"$v;
 classes:([] session:grid[`session];slot:grid[`slot];duration:grid[`end]-grid[`begin]);
 chunks:value group classes;
 result:(count grid)#0n;
 i:0;
 while[i<count chunks;
  seq:chunks i;
  if[20<count seq;
   a:vals seq;
   p:20 _ til count a;
   p:p where 20=(20 mcount prev a) p;
   if[count p;
    windows:flip {x y-z}[a;p;] each 1+til 20;
    result[seq p]:$[volatility;sqrt avg each square each windows;med each windows]]];
  i+:1];
 result ids
 };
relative:{[b;v] ratio[v;slotBase[b;v;0b]]};
relPrior:{[n;v]
 out:(count v)#0n;
 ok:where n=n mcount prev v;
 if[count ok;out[ok]:med each flip {x y-z}[v;ok;] each 1+til n];
 ratio[v;out]
 };
cumSession:{[b;v]
 g:b[`grid];
 ix:b[`ix];
 tmp:(count g)#0n;
 tmp[ix]:v;
 blocks:value group flip `trade_day`session#flip g;
 res:(count g)#0n;
 i:0;
 while[i<count blocks;
  idx:blocks i;
  x:tmp idx;
  res[idx]:?[(sums null x)>0;0n;sums x];
  i+:1];
 res ix
 };
yangZhang:{[o;h;l;c]
 overnight:lnRatio[o;prev c];
 body:lnRatio[c;o];
 rs:(lnRatio[h;o]*lnRatio[h;c])+lnRatio[l;o]*lnRatio[l;c];
 k:0.34%1.34+21f%19;
 a:(square sigma[20;overnight])+k*square sigma[20;body];
 sqrt ((20f%19)*a)+(1f-k)*ma[20;rs]
 };
/ Дробные величины инициализируются из тех же исходных цен для всех масштабов.
baseSeries:{[t;grid]
 ids:grid[`begin]?t[`begin];
 .ptdb.must[all ids<count grid;"KDB-X: candle outside supplied schedule"];
 o:"f"$t[`open];
 h:"f"$t[`high];
 l:"f"$t[`low];
 c:"f"$t[`close];
 tr:trueRange[h;l;prev c];
 `o`h`l`c`v`turn`tr`atr`day`begin`end`grid`ix!(o;h;l;c;t[`volume];t[`value];tr;wld[14;tr];grid[`trade_day] ids;t[`begin];grid[`end] ids;grid;ids)
 };
price5m:{[b]
 o:b[`o];h:b[`h];l:b[`l];c:b[`c];v:b[`v];a:b[`atr];tr:b[`tr];
 pc:prev c;
 rv:relative[b;v];
 di:direction[h;l;a];
 slow:expMean[26;c];
 ppo:100f*ratio[(expMean[12;c])-slow;abs slow];
 signal:expMean[9;ppo];
 stoch:100f*ratio[c-lowN[14;l];highN[14;h]-lowN[14;l]];
 z:(`symbol$())!();
 z[`atr_normalized_log_return_1]:ratio[lnRatio[c;1 xprev c];(sqrt 1f)*ratio[a;abs c]];
 z[`atr_normalized_log_return_5]:ratio[lnRatio[c;5 xprev c];(sqrt 5f)*ratio[a;abs c]];
 z[`atr_normalized_log_return_20]:ratio[lnRatio[c;20 xprev c];(sqrt 20f)*ratio[a;abs c]];
 z[`atr_normalized_log_return_50]:ratio[lnRatio[c;50 xprev c];(sqrt 50f)*ratio[a;abs c]];
 z[`log_return_z_score_1]:zscore lnRatio[c;1 xprev c];
 z[`log_return_z_score_5]:zscore lnRatio[c;5 xprev c];
 z[`log_return_z_score_20]:zscore lnRatio[c;20 xprev c];
 z[`log_return_z_score_50]:zscore lnRatio[c;50 xprev c];
 z[`close_distance_from_ema_20_atr]:ratio[c-expMean[20;c];a];
 z[`close_distance_from_ema_50_atr]:ratio[c-expMean[50;c];a];
 z[`close_distance_from_ema_100_atr]:ratio[c-expMean[100;c];a];
 z[`ema_50_change_over_5_atr]:ratio[(expMean[50;c])-5 xprev expMean[50;c];a];
 z[`rsi_7]:strength[7;c];
 z[`rsi_14]:strength[14;c];
 z[`rsi_21]:strength[21;c];
 z[`ppo_line_12_26]:ppo;
 z[`ppo_signal_12_26_9]:signal;
 z[`ppo_histogram_12_26_9]:ppo-signal;
 z[`stochastic_fast_k_14]:stoch;
 z[`stochastic_fast_d_14_3]:ma[3;stoch];
 z[`relative_atr_14]:ratio[a;abs c];
 z[`relative_atr_100]:ratio[wld[100;tr];abs c];
 z[`atr_ratio_14_100]:ratio[a;wld[100;tr]];
 z[`relative_true_range]:ratio[tr;abs c];
 z[`true_range_to_atr_14]:ratio[tr;a];
 z[`close_to_close_volatility_20]:sqrt ma[20;square lnRatio[c;pc]];
 z[`parkinson_volatility_20]:sqrt ma[20;square lnRatio[h;l]]%4f*log 2f;
 z[`candle_body_share]:ratio[abs c-o;h-l];
 z[`upper_wick_share]:ratio[h-(o|c);h-l];
 z[`lower_wick_share]:ratio[(o&c)-l;h-l];
 z[`close_position_in_range]:ratio[c-l;h-l];
 z[`distance_to_high_20_atr]:ratio[highN[20;h]-c;a];
 z[`distance_to_low_20_atr]:ratio[c-lowN[20;l];a];
 z[`distance_to_high_50_atr]:ratio[highN[50;h]-c;a];
 z[`distance_to_low_50_atr]:ratio[c-lowN[50;l];a];
 z[`bars_since_high_20]:sinceExtreme[20;h];
 z[`bars_since_low_20]:sinceExtreme[20;neg l];
 z[`opening_gap_atr_14]:?[differ b[`day];ratio[o-pc;a];0n];
 z[`positive_directional_indicator_14]:di 0;
 z[`negative_directional_indicator_14]:di 1;
 z[`adx_14]:di 2;
 z[`kaufman_efficiency_ratio_20]:efficiency[20;c];
 z[`linear_regression_slope_20_atr]:ratio[slope[20;c];a];
 z[`linear_regression_r_squared_20]:fit[20;c];
 z[`signed_close_run_length]:runLength c;
 z[`rising_close_share_20]:ma[20;?[null pc;0n;"f"$c>pc]];
 z[`relative_volume_at_time_20d]:rv;
 z[`relative_turnover_at_time_20d]:relative[b;b[`turn]];
 z[`relative_cumulative_volume_20d]:relative[b;cumSession[b;v]];
 z
 };
price1h:{[b]
 h:b[`h];l:b[`l];c:b[`c];v:b[`v];a:b[`atr];tr:b[`tr];
 rv:relative[b;v];
 di:direction[h;l;a];
 z:(`symbol$())!();
 z[`atr_normalized_log_return_1]:ratio[lnRatio[c;1 xprev c];(sqrt 1f)*ratio[a;abs c]];
 z[`atr_normalized_log_return_3]:ratio[lnRatio[c;3 xprev c];(sqrt 3f)*ratio[a;abs c]];
 z[`atr_normalized_log_return_6]:ratio[lnRatio[c;6 xprev c];(sqrt 6f)*ratio[a;abs c]];
 z[`rsi_14]:strength[14;c];
 z[`adx_14]:di 2;
 z[`relative_atr_14]:ratio[a;abs c];
 z[`atr_ratio_6_24]:ratio[wld[6;tr];wld[24;tr]];
 z[`kaufman_efficiency_ratio_6]:efficiency[6;c];
 z[`close_distance_from_ema_20_atr]:ratio[c-expMean[20;c];a];
 z[`relative_volume_at_time_20d]:rv;
 z
 };
price4h:{[b]
 o:b[`o];h:b[`h];l:b[`l];c:b[`c];v:b[`v];a:b[`atr];tr:b[`tr];
 pc:prev c;
 rv:relative[b;v];
 di:direction[h;l;a];
 slow:expMean[26;c];
 ppo:100f*ratio[(expMean[12;c])-slow;slow];
 signal:expMean[9;ppo];
 stoch:100f*ratio[c-lowN[14;l];highN[14;h]-lowN[14;l]];
 z:(`symbol$())!();
 z[`atr_normalized_log_return_1]:ratio[lnRatio[c;1 xprev c];(sqrt 1f)*ratio[a;abs c]];
 z[`atr_normalized_log_return_3]:ratio[lnRatio[c;3 xprev c];(sqrt 3f)*ratio[a;abs c]];
 z[`atr_normalized_log_return_6]:ratio[lnRatio[c;6 xprev c];(sqrt 6f)*ratio[a;abs c]];
 z[`atr_normalized_log_return_12]:ratio[lnRatio[c;12 xprev c];(sqrt 12f)*ratio[a;abs c]];
 z[`log_return_z_score_3]:zscore lnRatio[c;3 xprev c];
 z[`log_return_z_score_6]:zscore lnRatio[c;6 xprev c];
 z[`log_return_z_score_12]:zscore lnRatio[c;12 xprev c];
 z[`close_distance_from_ema_20_atr]:ratio[c-expMean[20;c];a];
 z[`close_distance_from_ema_50_atr]:ratio[c-expMean[50;c];a];
 z[`close_distance_from_ema_100_atr]:ratio[c-expMean[100;c];a];
 z[`ema_20_change_over_5_atr]:ratio[(expMean[20;c])-5 xprev expMean[20;c];a];
 z[`ema_50_change_over_5_atr]:ratio[(expMean[50;c])-5 xprev expMean[50;c];a];
 z[`rsi_7]:strength[7;c];
 z[`rsi_14]:strength[14;c];
 z[`rsi_21]:strength[21;c];
 z[`ppo_line_12_26]:ppo;
 z[`ppo_signal_12_26_9]:signal;
 z[`ppo_histogram_12_26_9]:ppo-signal;
 z[`stochastic_fast_k_14]:stoch;
 z[`stochastic_fast_d_14_3]:ma[3;stoch];
 z[`positive_directional_indicator_14]:di 0;
 z[`negative_directional_indicator_14]:di 1;
 z[`adx_14]:di 2;
 z[`kaufman_efficiency_ratio_10]:efficiency[10;c];
 z[`kaufman_efficiency_ratio_20]:efficiency[20;c];
 z[`linear_regression_slope_20_atr]:ratio[slope[20;c];a];
 z[`linear_regression_r_squared_20]:fit[20;c];
 z[`relative_atr_14]:ratio[a;abs c];
 z[`relative_atr_50]:ratio[wld[50;tr];abs c];
 z[`atr_ratio_14_50]:ratio[a;wld[50;tr]];
 z[`relative_true_range]:ratio[tr;abs c];
 z[`true_range_to_atr_14]:ratio[tr;a];
 z[`close_to_close_volatility_20]:sqrt ma[20;square lnRatio[c;pc]];
 z[`parkinson_volatility_20]:sqrt ma[20;square lnRatio[h;l]]%4f*log 2f;
 z[`atr_14_percentile_100]:rankAtr a;
 z[`bollinger_bandwidth_20_2]:ratio[4f*sigma[20;c];abs ma[20;c]];
 z[`distance_to_previous_high_20_atr]:ratio[(prev highN[20;h])-c;a];
 z[`distance_to_previous_low_20_atr]:ratio[c-prev lowN[20;l];a];
 z[`donchian_channel_position_20]:ratio[c-prev lowN[20;l];prev (highN[20;h])-lowN[20;l]];
 z[`donchian_channel_width_20_atr]:ratio[prev (highN[20;h])-lowN[20;l];a];
 z[`distance_to_previous_high_50_atr]:ratio[(prev highN[50;h])-c;a];
 z[`distance_to_previous_low_50_atr]:ratio[c-prev lowN[50;l];a];
 z[`donchian_channel_position_50]:ratio[c-prev lowN[50;l];prev (highN[50;h])-lowN[50;l]];
 z[`donchian_channel_width_50_atr]:ratio[prev (highN[50;h])-lowN[50;l];a];
 z[`bars_since_high_20]:sinceExtreme[20;h];
 z[`bars_since_low_20]:sinceExtreme[20;neg l];
 z[`candle_body_share]:ratio[abs c-o;h-l];
 z[`upper_wick_share]:ratio[h-(o|c);h-l];
 z[`lower_wick_share]:ratio[(o&c)-l;h-l];
 z[`close_position_in_range]:ratio[c-l;h-l];
 z[`relative_volume_at_time_20d]:rv;
 z[`relative_turnover_at_time_20d]:relative[b;b[`turn]];
 z[`relative_volume_trend_6]:slope[6;rv];
 z[`up_bar_volume_share_6]:ratio[ma[6;?[null pc;0n;v*c>pc]];ma[6;v]];
 z
 };
/ В окне SMA нужны n последовательных позиций. Пробел разрывает окно,
/ смежные даты исходного ряда могут быть разделены неторговыми днями.
daySma:{[n;c;ids]
 out:ma[n;c];
 ?[(n-1)=ids-(n-1) xprev ids;out;0n]
 };
price1d:{[b;info]
 o:b[`o];h:b[`h];l:b[`l];c:b[`c];v:b[`v];a:b[`atr];tr:b[`tr];
 pc:prev c;
 rv:relative[b;v];
 di:direction[h;l;a];
 slow:expMean[26;c];
 ppo:100f*ratio[(expMean[12;c])-slow;slow];
 signal:expMean[9;ppo];
 amihud:$[(info[`market]=`stock) and info[`rub];ratio[abs ratio[c;pc]-1f;b[`turn]%1000000f];(count c)#0n];
 z:(`symbol$())!();
 z[`log_return_1]:lnRatio[c;1 xprev c];
 z[`log_return_5]:lnRatio[c;5 xprev c];
 z[`log_return_20]:lnRatio[c;20 xprev c];
 z[`log_return_60]:lnRatio[c;60 xprev c];
 z[`log_return_120]:lnRatio[c;120 xprev c];
 z[`log_return_250]:lnRatio[c;250 xprev c];
 z[`atr_normalized_log_return_1]:ratio[lnRatio[c;1 xprev c];(sqrt 1f)*ratio[a;abs c]];
 z[`atr_normalized_log_return_5]:ratio[lnRatio[c;5 xprev c];(sqrt 5f)*ratio[a;abs c]];
 z[`atr_normalized_log_return_20]:ratio[lnRatio[c;20 xprev c];(sqrt 20f)*ratio[a;abs c]];
 z[`log_return_z_score_1]:zscore lnRatio[c;1 xprev c];
 z[`log_return_z_score_5]:zscore lnRatio[c;5 xprev c];
 z[`log_return_z_score_20]:zscore lnRatio[c;20 xprev c];
 sma20:daySma[20;c;b[`ix]];
 sma50:daySma[50;c;b[`ix]];
 sma100:daySma[100;c;b[`ix]];
 sma200:daySma[200;c;b[`ix]];
 z[`close_distance_from_sma_20_atr]:ratio[c-sma20;a];
 z[`close_distance_from_sma_50_atr]:ratio[c-sma50;a];
 z[`close_distance_from_sma_100_atr]:ratio[c-sma100;a];
 z[`close_distance_from_sma_200_atr]:ratio[c-sma200;a];
 z[`close_distance_from_ema_20_atr]:ratio[c-expMean[20;c];a];
 z[`close_distance_from_ema_50_atr]:ratio[c-expMean[50;c];a];
 z[`close_distance_from_ema_200_atr]:ratio[c-expMean[200;c];a];
 z[`sma_50_slope_10_atr]:ratio[(sma50)-10 xprev sma50;10f*a];
 z[`sma_200_slope_20_atr]:ratio[(sma200)-20 xprev sma200;20f*a];
 z[`sma_50_200_spread_atr]:ratio[sma50-sma200;a];
 z[`rsi_14]:strength[14;c];
 z[`ppo_line_12_26]:ppo;
 z[`ppo_signal_12_26_9]:signal;
 z[`ppo_histogram_12_26_9]:ppo-signal;
 z[`positive_directional_indicator_14]:di 0;
 z[`negative_directional_indicator_14]:di 1;
 z[`adx_14]:di 2;
 z[`kaufman_efficiency_ratio_20]:efficiency[20;c];
 z[`linear_regression_slope_20_atr]:ratio[slope[20;c];a];
 z[`linear_regression_r_squared_20]:fit[20;c];
 z[`kaufman_efficiency_ratio_60]:efficiency[60;c];
 z[`linear_regression_slope_60_atr]:ratio[slope[60;c];a];
 z[`linear_regression_r_squared_60]:fit[60;c];
 z[`relative_atr_14]:ratio[a;abs c];
 z[`relative_atr_50]:ratio[wld[50;tr];abs c];
 z[`atr_ratio_14_50]:ratio[a;wld[50;tr]];
 z[`relative_true_range]:ratio[tr;abs c];
 z[`true_range_to_atr_14]:ratio[tr;a];
 z[`close_to_close_volatility_20]:sqrt ma[20;square lnRatio[c;pc]];
 z[`atr_14_percentile_100]:rankAtr a;
 z[`bollinger_bandwidth_20_2]:ratio[4f*sigma[20;c];abs ma[20;c]];
 z[`close_to_close_volatility_60]:sqrt ma[60;square lnRatio[c;pc]];
 z[`yang_zhang_volatility_20]:yangZhang[o;h;l;c];
 z[`distance_to_previous_high_20_atr]:ratio[(prev highN[20;h])-c;a];
 z[`distance_to_previous_low_20_atr]:ratio[c-prev lowN[20;l];a];
 z[`distance_to_previous_high_60_atr]:ratio[(prev highN[60;h])-c;a];
 z[`distance_to_previous_low_60_atr]:ratio[c-prev lowN[60;l];a];
 z[`distance_to_previous_high_250_atr]:ratio[(prev highN[250;h])-c;a];
 z[`distance_to_previous_low_250_atr]:ratio[c-prev lowN[250;l];a];
 z[`donchian_channel_position_20]:ratio[c-prev lowN[20;l];prev (highN[20;h])-lowN[20;l]];
 z[`donchian_channel_width_20_atr]:ratio[prev (highN[20;h])-lowN[20;l];a];
 z[`donchian_channel_position_60]:ratio[c-prev lowN[60;l];prev (highN[60;h])-lowN[60;l]];
 z[`donchian_channel_width_60_atr]:ratio[prev (highN[60;h])-lowN[60;l];a];
 z[`bars_since_high_250]:sinceExtreme[250;h];
 z[`bars_since_low_250]:sinceExtreme[250;neg l];
 z[`close_to_52_week_high_ratio]:yearRatio[b[`day];c];
 z[`drawdown_60]:1f-ratio[c;highN[60;c]];
 z[`candle_body_share]:ratio[abs c-o;h-l];
 z[`upper_wick_share]:ratio[h-(o|c);h-l];
 z[`lower_wick_share]:ratio[(o&c)-l;h-l];
 z[`close_position_in_range]:ratio[c-l;h-l];
 z[`opening_gap_atr_14]:ratio[o-pc;a];
 z[`intraday_log_return]:lnRatio[c;o];
 z[`opening_gap_filled]:?[(null pc) or o=pc;0n;"f"$?[(o>pc);l<=pc;h>=pc]];
 z[`signed_close_run_length]:runLength c;
 z[`rising_close_share_20]:ma[20;?[null pc;0n;"f"$c>pc]];
 z[`relative_daily_volume_20d]:rv;
 z[`relative_daily_turnover_20d]:relative[b;b[`turn]];
 z[`relative_volume_trend_20]:slope[20;rv];
 z[`up_bar_volume_share_20]:ratio[ma[20;?[null pc;0n;v*c>pc]];ma[20;v]];
 z[`amihud_illiquidity]:amihud;
 z[`amihud_illiquidity_mean_20]:ma[20;amihud];
 z
 };
\d .
