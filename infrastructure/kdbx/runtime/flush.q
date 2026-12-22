/ Отдельные таймеры считают время от первой изменённой строки.
.write.flush:{[r]
  .reg.require[r in .buf.routes;"unknown route"];
  b:.buf.target r;
  nms:.reg.names where 0<count each value .buf.rows b;
  n:0j;i:0;
  while[i<count nms;
    nm:nms i;i+:1;
    t:.buf.rows[b;nm];
    wrote:.db.put[nm;t];
    .buf.rows[b;nm]:.reg.empty nm;
    n+:wrote;
    .diag.log[`flush;r;nm;count t;wrote]];
  .buf.since[r]:0Np;
  n
  };
.write.due:{[r]
  if[null .buf.since r;:0j];
  if[.cfg.delay<=.z.p-.buf.since r;:.write.flush r];
  lim:.cfg.maxBytes r;
  if[lim>0;if[lim<=.buf.bytes .buf.target r;:.write.flush r]];
  0j
  };
.write.tick:{[] .write.due each .buf.routes};
.write.error:{[msg] -2 "KDBX ",msg;0j};
.write.timer:{[] @[.write.due;`history;.write.error];@[.write.due;`realtime;.write.error];1b};

/ Удаление строк из обеих очередей не должно вызывать сохранение остальных данных.
.db.deleteRange:{[nm;s;lo;hi]
  .reg.require[-11h=type nm;"expected table symbol"];
  .reg.require[nm in .reg.names;"unknown table"];
  syms:.db.scope[s;lo;hi];
  n:.db.remove[nm;syms;lo;hi];
  i:0;
  while[i<count .buf.names;
    b:.buf.names i;r:.buf.routes i;i+:1;
    t:.buf.rows[b;nm];
    if[count t;
      hit:.db.mask[t`secid;syms;t .reg.t[nm;`clock];lo;hi];
      if[any hit;
        .buf.rows[b;nm]:t where not hit;
        .buf.resetClock r]]];
  if[.cfg.compute;.calc.resetWindows syms];
  n
  };
.db.clearFeaturesRange:{[s;lo;hi]
  syms:.db.scope[s;lo;hi];
  n:.db.eraseFeatures[syms;lo;hi];
  i:0;
  while[i<count .reg.candles;
    nm:.reg.candles i;i+:1;
    j:0;
    while[j<count .buf.names;
      b:.buf.names j;j+:1;
      a:.buf.rows[b;nm];
      if[count a;
        ix:where .db.mask[a`secid;syms;a`begin;lo;hi];
        if[count ix;
          a[ix]:.tab.expand[nm;.tab.raw[nm;a ix]];
          .buf.rows[b;nm]:a]]]];
  if[.cfg.compute;.calc.resetWindows syms];
  n
  };
.db.clearFeatures:{[s] .db.clearFeaturesRange[s;-0Wp;0Wp]};
