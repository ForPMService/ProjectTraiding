/ Пять фиксированных слотов от начала родной свечи. Сама свеча 5m остаётся источником OHLC.
.minute.fields:`minute_1_atr_normalized_log_return`minute_2_atr_normalized_log_return`minute_3_atr_normalized_log_return`minute_4_atr_normalized_log_return`minute_5_atr_normalized_log_return`rising_minute_count`minute_direction_change_count`last_minute_volume_share`minute_volume_share_slope`last_minute_true_range_to_5m_range`missing_minute_count;
.minute.one:{[u;h;l;v;atr;row]
  r:11#0n;r[10]:0f;
  if[not any null u;
    x:log u%(row`open),-1 _ u;
    if[all (u>0)&row[`open]>0;
      if[atr>0;r[til 5]:x*abs[last u]%atr];
      r[5]:"f"$sum x>0;
      sign:signum x where x<>0;
      r[6]:"f"$sum (1 _ sign)<>-1 _ sign]];
  if[(not any null v)&0<sum v;
    w:v%sum v;
    r[7]:last w;
    r[8]:sum (-2 -1 0 1 2f*w)%10];
  width:row[`high]-row[`low];
  if[(width>0)&not null h+l+u 3;
    r[9]:((h-l)|(abs h-u 3)|abs l-u 3)%width];
  r
  };
.minute.apply:{[s;t;ix]
  n:`moex_candles_1m;
  bars:t ix;
  ends:bars[`begin]+0D00:04;
  cs:`secid`begin`high`low`close`volume;
  hi:1+max ends;
  lo:min bars`begin;
  d:$[.calc.offline;.context.read[n;s;lo;hi;0;0;cs];.context.overlay[n;s;lo;hi;cs]];
  slots:raze {x+0D00:01*til 5} each bars`begin;
  positions:0N 5#(d`begin)?slots;
  missing:sum each positions=count d;
  out:(count ix)#enlist 11#0n;
  out[;10]:"f"$missing;
  valid:where missing=0;
  if[count valid;
    lastIx:ends valid;
    ok:0b;
    if[s in key .calc.saved n;
      cache:.calc.saved[n;s];
      if[`atr in key cache`ma;
        at:(cache`times)?lastIx;
        if[all at<count cache`times;z:cache[`ma;`atr]at;ok:1b]]];
    if[not ok;
      a:$[.calc.offline;.context.read[n;s;-0Wp;hi;0;0;cs];.context.overlay[n;s;-0Wp;hi;cs]];
      tr:.math.tr["f"$a`high;"f"$a`low;"f"$a`close];
      z:(.ma.fresh[14;1f%14;tr])(a`begin)?lastIx];
    i:0;
    while[i<count valid;
      j:valid i;
      p:d positions j;
      out[j]:.minute.one["f"$p`close;"f"$last p`high;"f"$last p`low;p`volume;z i;bars j];
      i+:1]];
  .calc.patch[`moex_candles_5m;t;ix;.minute.fields!flip out]
  };
