/ Согласование биржевых источников по ожидаемым слотам. Пропущенная
/ запись остаётся пропуском, исходные строки в KDB-X не дополняются.
\d .ptmath
segments:{[grid;ix]
 starts:(differ grid[`session] ix) or (differ grid[`trade_day] ix) or (grid[`begin] ix)<>prev grid[`end] ix;
 (where starts) cut ix
 };
ranges:{[grid;b]
 a:grid[`begin] binr b[`begin];
 e:grid[`end] bin b[`end];
 {x+til 0|1+y-x}'[a;e]
 };
strictSum:{[x]
 if[(0=count x) or any null x;:0n];
 $[(type x) in 5 6 7h;"f"$sum "j"$x;sum "f"$x]
 };
strictMed:{[x] $[(0=count x) or any null x;0n;med x]};
flowRatio:{[buy;sell] safe[buy-sell;buy+sell]};
imb:{[t;ix] flowRatio[strictSum t[`vol_b] ix;strictSum t[`vol_s] ix]};
tradeBar:{[t;ix;m]
 n:count ix;
 if[0=n;:8#0n];
 buy:"f"$t[`vol_b] ix;
 sell:"f"$t[`vol_s] ix;
 v:buy+sell;
 vol:strictSum v;
 trades:strictSum t[`trades] ix;
 majority:0n;vwap:0n;shift:0n;
 if[vol>0;
  majority:avg buy>sell;
  px:"f"$t[`pr_vwap] ix;
  pos:where v>0;
  if[not any null px pos;vwap:v[pos] wavg px pos]];
 if[(n>1) and ((m=0) or n=m);
  k:n div 2;
  shift:imb[t;k _ ix]-imb[t;k#ix]];
 op:0n;cl:0n;
 if[`oi_open in cols t;op:"f"$t[`oi_open] first ix;cl:"f"$t[`oi_close] last ix];
 (imb[t;ix];trades;majority;vwap;shift;op;cl;vol)
 };
bookBar:{[book;ix]
 if[0=count ix;:5#0n];
 spread:book[`spread] ix;
 balance:book[`balance] ix;
 peak:$[any null spread;0n;max spread];
 (strictMed spread;peak;safe[strictSum balance;count ix];last balance;strictMed book[`depth] ix)
 };
orderBar:{[t;ix]
 if[0=count ix;:3#0n];
 p:strictSum t[`put_vol_b] ix;
 s:strictSum t[`put_vol_s] ix;
 b:strictSum t[`cancel_vol_b] ix;
 c:strictSum t[`cancel_vol_s] ix;
 (flowRatio[p;s];flowRatio[b;c];safe[b+c;p+s])
 };
bookVectors:{[t;stock]
 if[stock;
  :`spread`balance`depth!("f"$t[`spread_bbo];"f"$t[`imbalance_vol_bbo];("j"$t[`vol_b])+"j"$t[`vol_s])];
 bid:"f"$t[`vol_b_l1];
 ask:"f"$t[`vol_s_l1];
 `spread`balance`depth!("f"$t[`spread_l1];ratio[bid-ask;bid+ask];("j"$t[`vol_b_l10])+"j"$t[`vol_s_l10])
 };
/ Физические лица. Допустимые нижние границы задаёт календарь.
snapshot:{[t;stamp;earliest]
 out:(count stamp)#0Nj;
 if[0=count t;:out];
 ix:t[`source_time] bin stamp;
 i:0;
 while[i<count ix;
  j:ix i;
  if[not null earliest i;
   while[j>=0;
    if[(t[`source_time] j)<earliest i;j:-1];
    if[j>=0;
     pub:t[`systime] j;
     if[(not null pub) and pub<=stamp i;out[i]:j;j:-1]];
    j-:1]];
  i+:1];
 out
 };
positions:{[b;t]
 g:b[`grid] b[`ix];
 n:count g;
 if[not all `from_start`from_end in cols g;:(n#0n;n#0n)];
 lo:snapshot[t;b[`begin];g[`from_start]];
 hi:snapshot[t;b[`end];g[`from_end]];
 v:"f"$t[`pos];
 den:("f"$t[`pos_long])+abs "f"$t[`pos_short];
 (ratio[v[hi]-v lo;den lo];ratio[v hi;den hi])
 };
flows:{[b;feed;which;ix]
 size:`hour`four`day!12 48 0j;
 a:flip tradeBar[feed[`trade];;size which] each ix;
 o:flip bookBar[feed[`book];] each ix;
 p:flip orderBar[feed[`orders];] each ix;
 state:positions[b;feed[`fiz]];
 z:(`symbol$())!();
 z[`trade_volume_imbalance]:a 0;
 z[`buy_dominant_interval_share]:a 2;
 z[`close_distance_from_trade_vwap_atr]:ratio[b[`c]-a 3;b[`atr]];
 z[`trade_volume_imbalance_change]:a 4;
 z[`median_bid_ask_spread_bps]:o 0;
 z[`mean_best_level_order_book_imbalance]:o 2;
 if[which<>`four;
  z[`maximum_bid_ask_spread_bps]:o 1;
  z[`closing_best_level_order_book_imbalance]:o 3];
 z[$[which=`day;`relative_daily_trade_count_20d;`relative_trade_count_at_time_20d]]:relative[b;a 1];
 z[$[which=`day;`relative_daily_order_book_depth_20d;`relative_order_book_depth_at_time_20d]]:relative[b;o 4];
 z[`order_placement_volume_imbalance]:p 0;
 z[`order_cancellation_volume_imbalance]:p 1;
 z[`cancellation_to_placement_volume_ratio]:p 2;
 z[`relative_open_interest_change]:ratio[a[6]-a 5;a 5];
 z[`relative_individual_net_position_change]:state 0;
 if[which<>`hour;
  z[`individual_net_position_share]:state 1;
  z[`relative_open_interest_20]:relPrior[20;a 6];
  z[`volume_to_open_interest_ratio]:ratio[a 7;a 5]];
 z
 };
hiDaily:{[b;t]
 fs:.ptwrite.outputFields `moex_candles_1d;
 fs:fs where fs like "hhi_*";
 ts:b[`grid][`source_time] b[`ix];
 z:(`symbol$())!();
 i:0;
 while[i<count fs;
  f:fs i;
  sub:t where t[`metric]=f;
  z[f]:("f"$sub[`value] sub[`source_time]?ts)%10000f;
  i+:1];
 z
 };
/ Один ценовой путь через весь бар. Для BV и VR разрывы служат границами.
pathBar:{[feed;ix]
 if[0=count ix;:3#0n];
 closePx:feed[`c] ix;
 base:(feed[`o] first ix),-1 _ closePx;
 r:lnRatio[closePx;base];
 if[any null r;:3#0n];
 rv:sum square r;
 (sqrt rv;safe[sum square r where r<0;rv];safe[abs (last closePx)-first base;sum abs closePx-base])
 };
segmentReturns:{[feed;ix]
 c:feed[`c] ix;
 lnRatio[c;(feed[`o] first ix),-1 _ c]
 };
bivar:{[v] (1.5707963267948966*(count v)%-1+count v)*sum (abs 1 _ v)*abs -1 _ v};
jump:{[feed;ix]
 if[12>count ix;:0n];
 groups:segments[feed[`grid];ix];
 if[any 2>count each groups;:0n];
 rs:segmentReturns[feed;] each groups;
 if[any null raze rs;:0n];
 rv:sum square raze rs;
 bv:sum bivar each rs;
 safe[0f|rv-bv;rv]
 };
/ Достаточные статистики полных неперекрывающихся блоков для VR.
blockSums:{[k;rs]
 blocks:raze {x cut ((x*((count y) div x))#y)}[k;] each rs;
 if[0=count blocks;:5#0f];
 v:raze blocks;
 if[any null v;:5#0n];
 s:sum each blocks;
 ("f"$count s;sum s;sum square s;sum v;sum square v)
 };
varianceWindow:{[k;daily]
 totals:{full[20;x;20 msum x]} each flip daily;
 j:totals 0;
 n:k*j;
 large:ratio[totals 2;j]-square ratio[totals 1;j];
 small:ratio[totals 4;n]-square ratio[totals 3;n];
 out:ratio[large;k*small];
 out[where (j<20) or small<=0]:0n;
 out
 };
dayBlocks:{[feed;ix]
 if[0=count ix;:4#enlist 5#0n];
 gs:segments[feed[`grid];ix];
 a:segmentReturns[feed;] each gs;
 if[any null raze a;:4#enlist 5#0n];
 b:ratio'[a;{x y}[feed[`season];] each gs];
 (blockSums[12;a];blockSums[12;b];blockSums[48;a];blockSums[48;b])
 };
paths:{[b;feed;which;ix]
 p:flip pathBar[feed;] each ix;
 z:(`symbol$())!();
 z[`realized_volatility_5m]:p 0;
 z[`downside_semivariance_share_5m]:p 1;
 z[`intrabar_efficiency_ratio_5m]:p 2;
 rv:square p 0;
 if[which<>`hour;z[`jump_variation_share_5m]:jump[feed;] each ix];
 if[which<>`day;z[`relative_realized_variance_at_time_5m_20d]:relative[b;rv];:z];
 fast:ma[5;rv];slow:ma[22;rv];
 z[`mean_realized_variance_5d]:fast;
 z[`mean_realized_variance_22d]:slow;
 z[`daily_realized_variance_to_previous_5d_ratio]:ratio[rv;prev fast];
 z[`mean_realized_variance_5d_to_22d_ratio]:ratio[fast;slow];
 chunks:flip dayBlocks[feed;] each ix;
 z[`variance_ratio_5m_1h_20d]:varianceWindow[12;chunks 0];
 z[`seasonality_adjusted_variance_ratio_5m_1h_20d]:varianceWindow[12;chunks 1];
 z[`variance_ratio_5m_4h_20d]:varianceWindow[48;chunks 2];
 z[`seasonality_adjusted_variance_ratio_5m_4h_20d]:varianceWindow[48;chunks 3];
 z
 };
\d .
