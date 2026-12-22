/ Общие вычисления для истории, реального времени и пересчёта.
.calc.saved:.reg.names!{[nm_] (0#`)!()} each .reg.names;
.calc.raw:`secid`begin`end`open`high`low`close`volume`value;
.calc.forget:{[s]
  i:0;
  while[i<count .reg.candles;
    name:.reg.candles i;i+:1;
    old:.calc.saved name;
    .calc.saved[name]:$[s~`;(0#`)!();((),s) _ old]];
  1b
  };
.calc.graphs:{[g]
  .reg.require[11h=type g;"expected list of graphs"];
  .reg.require[all g in .calc.available;"graph not implemented"];
  .calc.enabled::distinct g;
  .calc.forget `;
  .calc.enabled
  };
.calc.offline:0b;
.calc.prefix:{[nm;s;start]
  if[.calc.offline;:.context.read[nm;s;-0Wp;start;0;0;.calc.raw]];
  .context.overlay[nm;s;-0Wp;start;.calc.raw]
  };
.calc.prepare:{[nm;s;t;fromIx]
  v:.tab.pick[t;.calc.raw];
  .ma.reset[];
  if[(fromIx>0)&s in key .calc.saved nm;
    z:.calc.saved[nm;s];
    if[(fromIx<=count z`times)&(fromIx#v`begin)~fromIx#z`times;
      .ma.skip::fromIx;.ma.saved::z`ma;:v]];
  pre:.calc.prefix[nm;s;first v`begin];
  pre,v
  };
.calc.cast:{[typ;v]
  bad:(null v)|(abs v)=0w;
  if[typ="h";bad:bad|(abs v)>32766];
  if[typ="i";bad:bad|(abs v)>2147483646];
  if[typ="e";bad:bad|(abs v)>3.4028234e38];
  typ$?[bad;0n;"f"$v]
  };
.calc.patch:{[nm;t;ix;out]
  cs:(.reg.features nm) inter key out;
  if[not count cs;:t];
  d:flip t;i:0;
  while[i<count cs;
    f:cs i;i+:1;
    v:.calc.cast[.reg.t[nm;`types]f;out f];
    .reg.require[(count ix)=count v;"wrong formula length"];
    if[count[ix]=count t;d[f]:v];
    if[count[ix]<>count t;d[f;ix]:v]];
  flip d
  };
.calc.apply:{[nm;s;t;ix;graphs]
  if[(not nm in .reg.candles)|0=count graphs;:t];
  if[0=count ix;:t];
  work:.calc.prepare[nm;s;t;min ix];
  offset:count[work]-count t;
  at:offset+ix;
  computed:.base.compute[nm;work];
  if[`base in graphs;
    result:first computed;
    subset:(key result)!{[j;v]v j}[at;] each value result;
    t:.calc.patch[nm;t;ix;subset];
    if[nm=`moex_candles_5m;t:.minute.apply[s;t;ix]]];
  if[(nm in `moex_candles_4h`moex_candles_1d)&(`geometry in graphs);
    t:.pivots.apply[nm;t;ix;work;at;last computed]];
  if[`mtf in graphs;t:.mtf.apply[nm;s;t;ix]];
  n:.calc.rows&count work;
  .calc.saved[nm;s]:`times`ma!((neg n)#work`begin;.ma.next);
  .ma.reset[];
  t
  };
