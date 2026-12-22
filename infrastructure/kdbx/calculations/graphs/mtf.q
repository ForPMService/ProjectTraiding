/ Совпадение фактических концов баров. Не заменяем пропущенное состояние произвольно старым.
.mtf.get:{[nm;s;ends]
  cs:`secid`begin`end`rsi_14`close_distance_from_ema_20_atr;
  / Если сопоставить свечи нельзя, прежние значения тоже нужно заменить.
  if[all null ends;:count[ends]#.tab.pick[.reg.empty nm;cs]];
  hi:1+max ends;
  lo:min[ends]-2D00:00;
  d:.context.read[nm;s;lo;hi;0;0;cs];
  if[not .calc.offline;
    a:.context.pending[nm;s];
    d:.tab.combine[nm;d;.tab.pick[a;cs]]];
  d:d where not null d`end;
  d (d`end)?ends
  };
.mtf.sign:{[v] ?[null v;0n;"f"$signum v]};
.mtf.apply:{[nm;s;t;ix]
  if[not nm in `moex_candles_5m`moex_candles_1h`moex_candles_4h;:t];
  ends:t[`end]ix;
  x:"f"$t[`rsi_14]ix;
  y:.mtf.sign t[`close_distance_from_ema_20_atr]ix;
  out:()!();
  if[nm=`moex_candles_5m;
    h:.mtf.get[`moex_candles_1h;s;ends];
    w:.mtf.get[`moex_candles_4h;s;ends];
    d:.mtf.get[`moex_candles_1d;s;ends];
    out[`mtf_rsi_gap_5m_1h]:(x-h`rsi_14)%100;
    out[`mtf_rsi_gap_5m_4h]:(x-w`rsi_14)%100;
    e:`close_distance_from_ema_20_atr;
    z:(.mtf.sign[h e]+.mtf.sign[w e]+.mtf.sign[d e])%3;
    out[`mtf_ema_20_position_consensus_1h_4h_1d]:z;
    out[`mtf_local_ema_20_position_alignment_1h_4h_1d]:z*y;
    out[`mtf_impulse_vs_4h_ema_20_position]:t[`atr_normalized_log_return_1;ix]*.mtf.sign w e];
  if[nm=`moex_candles_1h;
    w:.mtf.get[`moex_candles_4h;s;ends];
    out[`mtf_rsi_gap_1h_4h]:(x-w`rsi_14)%100;
    out[`mtf_ema_20_position_alignment_1h_4h]:y*.mtf.sign w`close_distance_from_ema_20_atr];
  if[nm=`moex_candles_4h;
    d:.mtf.get[`moex_candles_1d;s;ends];
    out[`mtf_rsi_gap_4h_1d]:(x-d`rsi_14)%100;
    out[`mtf_ema_20_position_alignment_4h_1d]:y*.mtf.sign d`close_distance_from_ema_20_atr];
  .calc.patch[nm;t;ix;out]
  };
