/ Соглашения для имён и формул заданы в разделе 3 описания 4.8.2.
.base.returns:{[fs;c;rel]
  r:()!();
  ns:1 3 5 6 12 20 50 60 120 250;
  i:0;
  while[i<count ns;
    k:ns i;i+:1;
    names:.math.nm[;k;""] each ("log_return_";"atr_normalized_log_return_";"log_return_z_score_");
    if[any names in fs;
      v:.math.ret[c;.math.lag[k;c]];
      if[names[0] in fs;r[names 0]:v];
      if[names[1] in fs;r[names 1]:.math.div[v;rel*sqrt k]];
      if[names[2] in fs;r[names 2]:.math.z[100;v]]]];
  r
  };
.base.direction:{[fs;h;l;c;a]
  r:()!();d:c-prev c;
  if[`adx_14 in fs;
    u:h-prev h;v:(prev l)-l;
    valid:(not null u)&not null v;
    p:?[valid;?[(u>0)&u>v;u;0f];0n];
    m:?[valid;?[(v>0)&v>u;v;0f];0n];
    p:100*.math.div[.ma.wild[`plus;14;p];a];
    m:100*.math.div[.ma.wild[`minus;14;m];a];
    r[`positive_directional_indicator_14]:p;
    r[`negative_directional_indicator_14]:m;
    r[`adx_14]:.ma.wild[`adx;14;100*.math.div[abs p-m;p+m]]];
  ns:7 14 21;i:0;
  while[i<count ns;
    k:ns i;i+:1;f:.math.nm["rsi_";k;""];
    if[f in fs;
      g:.ma.wild[f;k;?[null d;0n;0f|d]];
      loss:.ma.wild[.math.nm["loss";k;""];k;?[null d;0n;0f|neg d]];
      r[f]:100*.math.div[g;g+loss]]];
  if[`stochastic_fast_k_14 in fs;
    lo:.math.lo[14;l];
    st:100*.math.div[c-lo;.math.hi[14;h]-lo];
    r[`stochastic_fast_k_14]:st;
    r[`stochastic_fast_d_14_3]:.math.mean[3;st]];
  r
  };
.base.trend:{[fs;c;a]
  r:()!();
  ns:20 50 100 200;i:0;
  while[i<count ns;
    k:ns i;i+:1;
    f:.math.nm["close_distance_from_ema_";k;"_atr"];
    if[f in fs;
      e:.ma.exp[f;k;c];
      r[f]:.math.div[c-e;a];
      change:.math.nm["ema_";k;"_change_over_5_atr"];
      if[change in fs;r[change]:.math.div[e-.math.lag[5;e];a]]];
    f:.math.nm["close_distance_from_sma_";k;"_atr"];
    if[f in fs;r[f]:.math.div[c-.math.mean[k;c];a]]];
  if[`sma_50_200_spread_atr in fs;
    sm:.math.mean[50;c];lg:.math.mean[200;c];
    r[`sma_50_200_spread_atr]:.math.div[sm-lg;a];
    r[`sma_50_slope_10_atr]:.math.div[sm-.math.lag[10;sm];10*a];
    r[`sma_200_slope_20_atr]:.math.div[lg-.math.lag[20;lg];20*a]];
  if[`ppo_line_12_26 in fs;
    slow:.ma.exp[`ema26;26;c];
    v:100*.math.div[.ma.exp[`ema12;12;c]-slow;abs slow];
    signalV:.ma.exp[`signal9;9;v];
    r[`ppo_line_12_26]:v;r[`ppo_signal_12_26_9]:signalV;
    r[`ppo_histogram_12_26_9]:v-signalV];
  r
  };
.base.eff:{[fs;c;a;vol]
  r:()!();d:c-prev c;
  ns:6 10 20 60;i:0;
  while[i<count ns;
    k:ns i;i+:1;f:.math.nm["kaufman_efficiency_ratio_";k;""];
    if[f in fs;r[f]:.math.div[abs c-.math.lag[k;c];.math.sum[k;abs d]]];
    f:.math.nm["linear_regression_slope_";k;"_atr"];
    if[f in fs;
      p:.math.reg[k;c];
      r[f]:.math.div[p 0;a];r[.math.nm["linear_regression_r_squared_";k;""]]:p 1];
    f:.math.nm["up_bar_volume_share_";k;""];
    if[f in fs;r[f]:.math.div[.math.sum[k;?[null d;0n;vol*d>0]];.math.sum[k;vol]]]];
  if[`signed_close_run_length in fs;
    r[`signed_close_run_length]:.math.run d;
    r[`rising_close_share_20]:.math.mean[20;?[null d;0n;"f"$d>0]]];
  r
  };
.base.levels:{[fs;h;l;c;a]
  r:()!();ns:20 50 60 250;i:0;
  while[i<count ns;
    k:ns i;i+:1;
    hi:.math.hi[k;h];lo:.math.lo[k;l];
    f:.math.nm["bars_since_high_";k;""];
    if[f in fs;
      r[f]:.math.age[k;h;hi];
      r[.math.nm["bars_since_low_";k;""]]:.math.age[k;l;lo]];
    f:.math.nm["distance_to_high_";k;"_atr"];
    if[f in fs;
      r[f]:.math.div[hi-c;a];
      r[.math.nm["distance_to_low_";k;"_atr"]]:.math.div[c-lo;a]];
    f:.math.nm["distance_to_previous_high_";k;"_atr"];
    if[f in fs;
      hi:prev hi;lo:prev lo;
      r[f]:.math.div[hi-c;a];
      r[.math.nm["distance_to_previous_low_";k;"_atr"]]:.math.div[c-lo;a];
      r[.math.nm["donchian_channel_position_";k;""]]:.math.div[c-lo;hi-lo];
      r[.math.nm["donchian_channel_width_";k;"_atr"]]:.math.div[hi-lo;a]]];
  r
  };
.base.yz:{[o;h;l;c]
  k:0.34%1.34+21f%19;
  rs:(.math.ret[h;o]*.math.ret[h;c])+.math.ret[l;o]*.math.ret[l;c];
  ov:.math.sq .math.sd[20;.math.ret[o;prev c]];
  iv:.math.sq .math.sd[20;.math.ret[c;o]];
  sqrt ov+(k*iv)+(1-k)*.math.mean[20;rs]
  };
.base.bars:{[fs;o;h;l;c;a]
  r:()!();width:h-l;
  if[`candle_body_share in fs;
    r[`candle_body_share]:.math.div[abs c-o;width];
    r[`upper_wick_share]:.math.div[?[null o+c;0n;h-o|c];width];
    r[`lower_wick_share]:.math.div[?[null o+c;0n;(o&c)-l];width];
    r[`close_position_in_range]:.math.div[c-l;width]];
  if[`intraday_log_return in fs;
    p:prev c;
    r[`intraday_log_return]:.math.ret[c;o];
    r[`opening_gap_atr_14]:.math.div[o-p;a];
    r[`opening_gap_filled]:?[(o=p)|null o+p+h+l;0n;"f"$?[o>p;l<=p;h>=p]];
    r[`drawdown_60]:1-.math.div[c;.math.hi[60;c]];
    r[`yang_zhang_volatility_20]:.base.yz[o;h;l;c]];
  if[`bollinger_bandwidth_20_2 in fs;
    r[`bollinger_bandwidth_20_2]:.math.div[4*20 mdev c;abs .math.mean[20;c]]];
  if[`close_to_close_volatility_20 in fs;
    v:.math.sq .math.ret[c;prev c];
    r[`close_to_close_volatility_20]:sqrt .math.mean[20;v];
    r[`close_to_close_volatility_60]:sqrt .math.mean[60;v];
    r[`parkinson_volatility_20]:sqrt .math.mean[20;.math.sq .math.ret[h;l]]%4*log 2f];
  r
  };
.base.compute:{[nm;t]
  fs:.reg.features nm;
  h:"f"$t`high;l:"f"$t`low;c:"f"$t`close;o:"f"$t`open;
  tr:.math.tr[h;l;c];
  a:.ma.wild[`atr;14;tr];.ma.atr::a;rel:.math.div[a;abs c];
  r:.base.returns[fs;c;rel];
  r[`relative_atr_14]:rel;
  r[`relative_true_range]:.math.div[tr;abs c];
  r[`true_range_to_atr_14]:.math.div[tr;a];
  if[`atr_ratio_6_24 in fs;r[`atr_ratio_6_24]:.math.div[.ma.wild[`a6;6;tr];.ma.wild[`a24;24;tr]]];
  if[`atr_ratio_14_100 in fs;
    slow:.ma.wild[`a100;100;tr];r[`relative_atr_100]:.math.div[slow;abs c];
    r[`atr_ratio_14_100]:.math.div[a;slow]];
  if[`atr_ratio_14_50 in fs;
    slow:.ma.wild[`a50;50;tr];
    r[`atr_ratio_14_50]:.math.div[a;slow];
    r[`relative_atr_50]:.math.div[slow;abs c]];
  if[`atr_14_percentile_100 in fs;
    rankV:count[a]#0n;
    js:where (not null a)&.math.ok[100;prev a];
    if[count js;rankV[js]:{[v;j] avg (v (j-100)+til 100)<=v j}[a;] each js];
    r[`atr_14_percentile_100]:rankV];
  r:r,.base.eff[fs;c;a;t`volume];
  if[nm<>`moex_candles_1m;
    r:r,.base.direction[fs;h;l;c;a];
    r:r,.base.trend[fs;c;a];
    r:r,.base.bars[fs;o;h;l;c;a];
    if[`candle_body_share in fs;r:r,.base.levels[fs;h;l;c;a]]];
  names:fs inter key r;
  names!r names
  };
