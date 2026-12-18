/ Межмасштабные зависимости. Индекс сначала выбирается в ожидаемой сетке,
/ затем проверяется наличие именно этой записи. Первое пропущенное значение
/ не заменяется более старым. Все временные диапазоны полуоткрытые.
\d .ptmath
barIndex:{[b;stamp]
 sched:b[`grid];
 ids:sched[`end] bin stamp;
 found:b[`begin]?sched[`begin] ids;
 found[where (ids<0) or found=count b[`begin]]:0Nj;
 found
 };
takeField:{[b;field;ix]
 if[0=count b[`c];:(count ix)#0n];
 b[`out][field] ix
 };
emaSide:{[b;ix] sg takeField[b;`close_distance_from_ema_20_atr;ix]};
frozen:{[b;stamps]
 ix:barIndex[b;stamps];
 if[0=count b[`c];:2#enlist (count stamps)#0n];
 ((highN[20;b[`h]]) ix;(lowN[20;b[`l]]) ix)
 };
levels:{[b;higher]
 a:b[`atr];c:b[`c];pc:prev c;h:b[`h];l:b[`l];
 pair:frozen[higher;b[`begin]];
 u:pair 0;d:pair 1;
 known:not (null u) or (null d) or null pc;
 rise:(pc<=u) and c>u;
 fall:(pc>=d) and c<d;
 top:(pc<=u) and (c<=u) and h>u;
 bot:(pc>=d) and (c>=d) and l<d;
 br:?[known;("f"$rise)-fall;0n];
 reject:?[known;?[top and bot;2f;("f"$bot)-top];0n];
 (ratio[u-c;a];ratio[c-d;a];ratio[u-h;a];ratio[l-d;a];br;reject)
 };
fiveLinks:{[b;hour;four;day;feed]
 hi:barIndex[hour;b[`end]];
 fi:barIndex[four;b[`end]];
 di:barIndex[day;b[`end]];
 hp:barIndex[hour;b[`begin]];
 e:emaSide[day;di];
 consensus:((emaSide[hour;hi])+(emaSide[four;fi])+e)%3f;
 v:b[`out];
 z:(`symbol$())!();
 z[`mtf_ema_20_position_consensus_1h_4h_1d]:consensus;
 z[`mtf_local_ema_20_position_alignment_1h_4h_1d]:consensus*sg v[`close_distance_from_ema_20_atr];
 z[`mtf_impulse_vs_4h_ema_20_position]:v[`atr_normalized_log_return_1]*emaSide[four;fi];
 z[`mtf_rsi_gap_5m_1h]:(v[`rsi_14]-takeField[hour;`rsi_14;hi])%100f;
 z[`mtf_rsi_gap_5m_4h]:(v[`rsi_14]-takeField[four;`rsi_14;fi])%100f;
 t:feed[`trade] b[`ix];
 buy:"f"$t[`vol_b];sell:"f"$t[`vol_s];
 imbalance:ratio[buy-sell;buy+sell];
 z[`mtf_trade_volume_imbalance_gap_5m_1h]:imbalance-takeField[hour;`trade_volume_imbalance;hp];
 z[`mtf_log_relative_volume_ratio_5m_1h]:lnRatio[v[`relative_volume_at_time_20d];takeField[hour;`relative_volume_at_time_20d;hp]];
 z[`mtf_trade_volume_imbalance_vs_1d_ema_20_position]:imbalance*e;
 fs:`mtf_close_to_1h_completed_high_20_atr`mtf_close_to_1h_completed_low_20_atr`mtf_high_to_1h_completed_high_20_atr`mtf_low_to_1h_completed_low_20_atr`mtf_1h_completed_level_breakout_status_20`mtf_1h_completed_level_rejection_status_20;
 z:z,fs!levels[b;hour];
 fs:`mtf_close_to_4h_completed_high_20_atr`mtf_close_to_4h_completed_low_20_atr`mtf_high_to_4h_completed_high_20_atr`mtf_low_to_4h_completed_low_20_atr`mtf_4h_completed_level_breakout_status_20`mtf_4h_completed_level_rejection_status_20;
 z:z,fs!levels[b;four];
 fs:`mtf_close_to_1d_completed_high_20_atr`mtf_close_to_1d_completed_low_20_atr`mtf_high_to_1d_completed_high_20_atr`mtf_low_to_1d_completed_low_20_atr`mtf_1d_completed_level_breakout_status_20`mtf_1d_completed_level_rejection_status_20;
 z:z,fs!levels[b;day];
 z
 };
hourLinks:{[b;four;day]
 fi:barIndex[four;b[`end]];
 fp:barIndex[four;b[`begin]];
 dp:barIndex[day;b[`begin]];
 v:b[`out];
 flow:v[`trade_volume_imbalance];
 z:(`symbol$())!();
 z[`mtf_rsi_gap_1h_4h]:(v[`rsi_14]-takeField[four;`rsi_14;fi])%100f;
 z[`mtf_ema_20_position_alignment_1h_4h]:(sg v[`close_distance_from_ema_20_atr])*emaSide[four;fi];
 z[`mtf_trade_volume_imbalance_gap_1h_4h]:flow-takeField[four;`trade_volume_imbalance;fp];
 z[`mtf_trade_volume_imbalance_gap_1h_1d]:flow-takeField[day;`trade_volume_imbalance;dp];
 spread:takeField[day;`median_bid_ask_spread_bps;dp];
 z[`mtf_median_bid_ask_spread_ratio_1h_1d]:ratio[v[`median_bid_ask_spread_bps];?[spread>0;spread;0n]];
 z[`mtf_log_relative_order_book_depth_ratio_1h_1d]:lnRatio[v[`relative_order_book_depth_at_time_20d];takeField[day;`relative_daily_order_book_depth_20d;dp]];
 z[`mtf_flow_prior_concentration_asymmetry_alignment_1h_1d]:flow*(takeField[day;`hhi_agressive_buy;dp]-takeField[day;`hhi_agressive_sell;dp]);
 z[`mtf_trade_volume_imbalance_vs_1d_individual_net_position]:flow*sg takeField[day;`individual_net_position_share;dp];
 z
 };
fourLinks:{[b;day;statusFields]
 di:barIndex[day;b[`end]];
 dp:barIndex[day;b[`begin]];
 v:b[`out];
 z:(`symbol$())!();
 z[`mtf_rsi_gap_4h_1d]:(v[`rsi_14]-takeField[day;`rsi_14;di])%100f;
 z[`mtf_ema_20_position_alignment_4h_1d]:(sg v[`close_distance_from_ema_20_atr])*emaSide[day;di];
 f:frozen[b;b[`begin]];d:frozen[day;b[`begin]];
 z[`mtf_completed_high_level_distance_4h_1d_20_atr]:ratio[abs f[0]-d[0];b[`atr]];
 z[`mtf_completed_low_level_distance_4h_1d_20_atr]:ratio[abs f[1]-d[1];b[`atr]];
 z[`mtf_individual_net_position_change_alignment_4h_1d]:(sg v[`relative_individual_net_position_change])*sg takeField[day;`relative_individual_net_position_change;dp];
 z[`mtf_open_interest_change_alignment_4h_1d]:(sg v[`relative_open_interest_change])*sg takeField[day;`relative_open_interest_change;dp];
 if[0=count statusFields;:z];
 live:v statusFields;
 priorDay:takeField[day;;di] each statusFields;
 ok:not (any null live) or any null priorDay;
 z[`mtf_pattern_up_agreement_4h_1d_count]:?[ok;"f"$sum (live=3) and priorDay=3;0n];
 z[`mtf_pattern_down_agreement_4h_1d_count]:?[ok;"f"$sum (live=4) and priorDay=4;0n];
 z[`mtf_pattern_conflict_4h_1d_count]:?[ok;"f"$sum ((live=3) and priorDay=4) or (live=4) and priorDay=3;0n];
 z
 };
/ Пять приростов общей траектории. Для неполных пятёрок публикуется
/ только фактическое число пропусков. ATR рассчитывается в float на префиксе.
turnCount:{[r]
 v:r where r<>0;
 $[2>count v;0j;-1+sum differ signum v]
 };
minuteChunk:{[b;minute]
 start:b[`begin];
 times:minute[`begin];
 n:count start;
 idx:{x?y+z*0D00:01:00.000000000}[times;start;] each til 5;
 missing:sum idx=count times;
 ok:where missing=0;
 z:(`symbol$())!();
 z[`missing_minute_count]:missing;
 fs:`minute_1_atr_normalized_log_return`minute_2_atr_normalized_log_return`minute_3_atr_normalized_log_return`minute_4_atr_normalized_log_return`minute_5_atr_normalized_log_return`rising_minute_count`minute_direction_change_count`last_minute_volume_share`minute_volume_share_slope`last_minute_true_range_to_5m_range;
 vals:(count fs)#enlist n#0n;
 rv:n#0n;
 if[count ok;
  pos:{x y}[;ok] each idx;
  c:{x y}[minute[`c];] each pos;
  v:{x y}[minute[`v];] each pos;
  base:(enlist b[`o] ok),-1 _ c;
  raw:lnRatio'[c;base];
  lastIx:last pos;
  scale:ratio[minute[`atr] lastIx;abs last c];
  norm:ratio[;scale] each raw;
  total:sum v;
  good:not any null raw;
  rv[ok]:?[good;sum square each raw;0n];
  values:norm,(?[good;"f"$sum raw>0;0n];?[good;"f"$turnCount each flip raw;0n];ratio[last v;total];ratio[sum -2 -1 0 1 2f*v;10f*total];ratio[minute[`tr] lastIx;(b[`h] ok)-b[`l] ok]);
  i:0;
  while[i<count fs;vals[i;ok]:values i;i+:1]];
 z:z,fs!vals;
 z[`rv]:rv;
 z
 };
\d .
