/ События без динамических имён символов.
.diag.events:0j;
.diag.log:{[op;r;nm;inputN;delta]
  .diag.events+:1;
  if[.cfg.log;-1 .j.j `time`operation`route`table`received`changed!(.z.p;op;r;nm;inputN;delta)];
  1b
  };
.diag.buffers:{[]
  b:.buf.names;
  ([]buffer:b;rows:.buf.count each b;ipcBytes:.buf.bytes each b)
  };
.diag.status:{[]
  `buffers`firstPending`graphs`parts`activeParts`dictionary`memory`fieldsWithCode`fieldsPending!(
    .diag.buffers[];.buf.since;.cfg.graphs;count .db.parts;sum .db.parts[`rows]>0;count get .db.symFile;.Q.w[];count .reg.ready;count[.reg.coverage]-count .reg.ready)
  };
