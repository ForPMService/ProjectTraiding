/ Общий расчёт для Б3, Б4 и вызова полного пересчёта.
.calc.saved:.reg.names!{[nm] (0#`)!()} each .reg.names;
.calc.raw:`secid`begin`end`open`high`low`close`volume`value;
.calc.forget:{[s]
  i:0;
  while[i<count .reg.candles;
    name:.reg.candles i;i+:1;
    old:.calc.saved name;
    .calc.saved[name]:$[null s;(0#`)!();(enlist s) _ old]];
  1b
  };
.calc.graphs:{[g]
  .require[11h=type g;"expected list of graphs"];
  .require[all g in .reg.available;"graph not implemented"];
  .cfg.graphs::distinct g;
  .calc.forget `;
  .cfg.graphs
  };
.calc.offline:0b;
.calc.prefix:{[nm;s;start]
  if[.calc.offline;:.db.window[nm;s;-0Wp;start;0;0;.calc.raw]];
  .buf.overlay[nm;s;-0Wp;start;.calc.raw]
  };
.calc.prepare:{[nm;s;t;fromIx]
  v:.tab.pick[t;.calc.raw];
  .ma.skip:0j;.ma.saved:()!();.ma.next:()!();
  if[(fromIx>0)&s in key .calc.saved nm;
    z:.calc.saved[nm;s];
    if[(fromIx<=count z`times)&(fromIx#v`begin)~fromIx#z`times;
      .ma.skip:fromIx;.ma.saved:z`ma;:v]];
  if[0=count .db.ids[nm;s];
    if[0=count .buf.current[nm;s];:v]];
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
    .require[(count ix)=count v;"wrong formula length"];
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
  result:.base.compute[nm;work];
  if[`base in graphs;
    subset:(key result)!{[j;v]v j}[at;] each value result;
    t:.calc.patch[nm;t;ix;subset];
    if[nm=`moex_candles_5m;t:.minute.apply[s;t;ix]]];
  if[(nm in `moex_candles_4h`moex_candles_1d)&(`geometry in graphs);
    t:.pivots.apply[nm;t;ix;work;at;graphs]];
  if[`mtf in graphs;t:.mtf.apply[nm;s;t;ix]];
  .ma.atr:0#0n;
  n:.cfg.rows&count work;
  .calc.saved[nm;s]:`times`ma!((neg n)#work`begin;.ma.next);
  .ma.next:()!();.ma.saved:()!();
  t
  };
.calc.all:{[dummy]
  total:0j;
  names:reverse .reg.candles;j:0;
  while[j<count names;
    nm:names j;j+:1;
    ids:where (.db.parts[`nm]=nm)&.db.parts[`rows]>0;
    ids:ids iasc .db.parts[`ym]ids;
    i:0;
    while[i<count ids;
      id:ids i;i+:1;
      rows:.db.part id;
      bySym:group rows`secid;
      k:0;
      while[k<count bySym;
        s:(key bySym)k;k+:1;
        indices:bySym s;
        front:.db.window[nm;s;first rows[`begin]indices;first rows[`begin]indices;.cfg.rows;0;.reg.t[nm;`all]];
        block:front,rows indices;
        ix:count[front]+til count indices;
        nextRows:.calc.apply[nm;s;block;ix;.reg.available];
        rows[indices]:nextRows ix];
      .db.save[id;rows];total+:count rows]];
  .db.changed[];
  total
  };
.calc.reset:{[]
  .calc.offline:0b;
  .buf.dropScope[`b3;`];
  .buf.dropScope[`b4;`];
  .calc.forget `
  };
.calc.onError:{[err] .calc.reset[];'err};
.calc.recalculateAll:{[]
  .calc.forget `;
  .calc.offline:1b;
  n:@[.calc.all;0;.calc.onError];
  .calc.reset[];
  `status`rows`fieldsWithCode`fieldsPending!(`partial;n;count .reg.ready;count[.reg.coverage]-count .reg.ready)
  };
