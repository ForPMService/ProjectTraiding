/ Отдельные таймеры считают время от первой изменённой строки.
.write.flush:{[r]
  .require[r in .buf.routes;"unknown route"];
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
.db.deleteRange:{[nm;s;lo;hi]
  .require[(nm in .reg.names)&(not null s)&lo<hi;"invalid range"];
  c:.reg.t[nm;`clock];n:0j;
  ids:.db.ids[nm;s];i:0;
  while[i<count ids;
    id:ids i;i+:1;
    ks:.db.pick[id;`secid,c];
    remove:(s=ks`secid)&((ks c)>=lo)&(ks c)<hi;
    if[any remove;
      .db.save[id;(.db.part id)where not remove];
      n+:sum remove]];
  if[n>0;.db.changed[]];
  .buf.dropScope[`b3;s];.buf.dropScope[`b4;s];
  .calc.forget s;
  n
  };
.db.clearFeatures:{[s]
  .require[not null s;"instrument required"];
  i:0;n:0j;
  while[i<count .reg.candles;
    nm:.reg.candles i;i+:1;
    ids:.db.ids[nm;s];j:0;
    while[j<count ids;
      id:ids j;j+:1;
      pos:.db.positions[id;s];
      if[count pos;
        t:.db.part id;
        t[pos]:.tab.expand[nm;.tab.raw[nm;t pos]];
        .db.save[id;t];n+:count pos]];
    j:0;
    while[j<2;
      b:.buf.names j;j+:1;
      a:.buf.pending[b;nm;s];
      if[count a;.buf.swap[b;nm;s;.tab.expand[nm;.tab.raw[nm;a]]]]]];
  .buf.dropScope[`b3;s];.buf.dropScope[`b4;s];
  .calc.forget s;
  if[n>0;.db.changed[]];
  n
  };
