.link.update:{[r;nm;s;changed]
  if[nm=`moex_candles_1m;
    if[not `base in .calc.enabled;:0j];
    dest:`moex_candles_5m;
    ts:changed`begin;
    a:.context.overlay[dest;s;min[ts]-0D00:04;1+max ts;.reg.t[dest;`all]];
    if[0=count a;:0j];
    ix:(a`begin)bin ts;
    ix:distinct ix where (ix>=0)&ts<(a[`begin]ix)+0D00:05;
    if[not count ix;:0j];
    b:.minute.apply[s;a;ix];
    if[not a~b;.context.publish[r;dest;b ix]];
    :count ix];
  if[not (`mtf in .calc.enabled)&nm in `moex_candles_1h`moex_candles_4h`moex_candles_1d;:0j];
  ends:changed`end;
  if[all null ends;:0j];
  ends:ends where not null ends;
  targets:(.reg.candles?nm)#.reg.candles;
  targets:targets except enlist `moex_candles_1m;
  i:0;
  while[i<count targets;
    dest:targets i;i+:1;
    a:.context.overlay[dest;s;min[ends]-1D00:00;1+max ends;.reg.t[dest;`all]];
    ix:where a[`end] in ends;
    if[count ix;
      b:.mtf.apply[dest;s;a;ix];
      if[not a~b;.context.publish[r;dest;b ix]]]];
  1b
  };
