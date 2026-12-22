/ Если получены входы для уже существующей строки другой таблицы, сохраняем владельца записи.
.link.patch:{[r;nm;t]
  other:.buf.peer r;
  p:.buf.rows[other;nm];
  k:.tab.key[nm;t];
  if[count p;
    loc:(.tab.key[nm;p])?k;
    hit:where loc<count p;
    if[count hit;p[loc hit]:t hit;.buf.rows[other;nm]:p];
    left:where loc=count p];
  if[not count p;left:til count t];
  if[count left;
    s:first t`secid;
    b:.buf.target r;
    .buf.swap[b;nm;s;.tab.combine[nm;.buf.pending[b;nm;s];t left]];
    if[null .buf.since r;.buf.since[r]:.z.p]];
  i:2;
  while[i<4;
    b:.buf.names i;i+:1;
    q:.buf.rows[b;nm];
    if[count q;
      loc:(.tab.key[nm;q])?k;
      hit:where loc<count q;
      if[count hit;q[loc hit]:t hit;.buf.rows[b;nm]:q]]];
  1b
  };
.link.update:{[r;nm;s;changed]
  if[nm=`moex_candles_1m;
    if[not `base in .cfg.graphs;:0j];
    dest:`moex_candles_5m;
    ts:changed`begin;
    a:.buf.overlay[dest;s;min[ts]-0D00:04;1+max ts;.reg.t[dest;`all]];
    if[0=count a;:0j];
    ix:(a`begin)bin ts;
    ix:distinct ix where (ix>=0)&ts<(a[`begin]ix)+0D00:05;
    if[not count ix;:0j];
    b:.minute.apply[s;a;ix];
    if[not a~b;.link.patch[r;dest;b ix]];
    :count ix];
  if[not (`mtf in .cfg.graphs)&nm in `moex_candles_1h`moex_candles_4h`moex_candles_1d;:0j];
  ends:changed`end;
  if[all null ends;:0j];
  ends:ends where not null ends;
  targets:(.reg.candles?nm)#.reg.candles;
  targets:targets except enlist `moex_candles_1m;
  i:0;
  while[i<count targets;
    dest:targets i;i+:1;
    a:.buf.overlay[dest;s;min[ends]-1D00:00;1+max ends;.reg.t[dest;`all]];
    ix:where a[`end] in ends;
    if[count ix;
      b:.mtf.apply[dest;s;a;ix];
      if[not a~b;.link.patch[r;dest;b ix]]]];
  1b
  };
