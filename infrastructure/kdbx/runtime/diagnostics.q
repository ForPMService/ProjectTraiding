/ События без динамических имён символов.
.diag.events:0j;
.diag.log:{[op;r;nm;inputN;delta]
  .diag.events+:1;
  if[.cfg.log;-1 .j.j `time`operation`route`table`received`changed!(.z.p;op;r;nm;inputN;delta)];
  1b
  };

.diag.buffers:{[]
  b:$[.cfg.compute;`b1`b2`b3`b4;`b1`b2];
  ([]buffer:b;rows:.buf.count each b;ipcBytes:.buf.bytes each b)
  };
.diag.status:{[]
  enabled:$[.cfg.compute;.calc.enabled;`symbol$()];
  ready:$[.cfg.compute;count .calc.ready;0j];
  total:sum .reg.fields[`owner]<>`raw;
  `buffers`firstPending`graphs`months`dictionary`memory`fieldsWithCode`fieldsPending!(
    .diag.buffers[];.buf.since;enabled;.db.months[];count get .db.symFile;.Q.w[];ready;total-ready)
  };
