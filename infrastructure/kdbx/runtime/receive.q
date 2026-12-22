/ Оба входа принимают типизированную таблицу исходных полей.
.input.check:{[nm;t]
  .reg.require[nm in .reg.names;"unknown table"];
  .reg.require[98h=type t;"expected unkeyed table"];
  spec:.reg.t nm;cs:spec`raw;
  .reg.require[cs~cols t;"raw columns or order mismatch"];
  .reg.require[(type each value flip t)~type each value flip .tab.raw[nm;spec`empty];"column type mismatch"];
  .reg.require[not any any each null each value flip .tab.key[nm;t];"null key"];
  if[`clgroup in cs;.reg.require[all t[`clgroup] in "FY";"clgroup must be F or Y"]];
  if[`reference in cs;
    .reg.require[all 10h=type each t`reference;"reference must be a list of strings"];
    .reg.require[all (0=count each t`reference)|"V"=first each t`reference;"bad reference encoding"]];
  1b
  };
.input.latest:{[nm;s;beforeT;sample]
  k:.reg.t[nm;`keys];c:k 1;
  if[2=count k;:last beforeT c];
  f:k 2;
  v:sample f;
  loc:where (beforeT f)=v;
  if[count loc;:(beforeT c)last loc];
  p:.buf.current[nm;s];
  loc:where (p f)=v;
  if[count loc;:(p c)last loc];
  .db.lastTime[nm;s;sample]
  };
.input.head:{[nm;s;beforeT;t]
  k:.reg.t[nm;`keys];c:k 1;
  groups:$[count[k]=2;enlist til count t;value group t k 2];
  i:0;
  while[i<count groups;
    x:t groups i;i+:1;
    ts:x c;
    .reg.require[all (1 _ ts)>=-1 _ ts;"realtime batch is out of order"];
    prevTime:.input.latest[nm;s;beforeT;first x];
    if[not null prevTime;.reg.require[prevTime<=first ts;"earlier time requires history"]]];
  1b
  };
/ Без модуля расчёта достаточно строк в диапазоне пакета и последней записи.
.input.frame:{[nm;s;t;live]
  c:.reg.t[nm;`clock];
  disk:$[live;.db.tail[nm;s;1];.db.read[nm;s;min t c;1+max t c]];
  .tab.combine[nm;disk;.buf.current[nm;s]]
  };
.input.one:{[r;nm;s;t]
  m:.reg.t nm;c:m`clock;
  live:r=`realtime;
  beforeT:$[.cfg.compute;.calc.frame[r;nm;s;t];.input.frame[nm;s;t;live]];
  if[live;.input.head[nm;s;beforeT;t]];
  keyData:.tab.key[nm;t];
  if[count[t]<>count distinct keyData;t:t asc last each value group keyData];
  t:.tab.asc[t;c];
  old:.tab.raw[nm;beforeT];
  fresh:t where (old?t)=count old;
  if[0=count fresh;:0j];
  block:.tab.combine[nm;beforeT;.tab.expand[nm;fresh]];
  changed:(.tab.key[nm;block])?.tab.key[nm;fresh];
  state:$[.cfg.compute;.calc.apply[nm;s;block;changed;.calc.enabled];block];
  .buf.stage[r;nm;s;state changed];
  if[.cfg.compute;.calc.commit[r;nm;s;state;changed]];
  count fresh
  };
.input.stage:{[r;nm;t]
  g:group t`secid;
  i:0;d:0j;
  while[i<count g;
    s:(key g)i;i+:1;
    d+:.input.one[r;nm;s;t g s]];
  d
  };
.input.restore:{[snapshot;msg]
  .buf.rows::snapshot 0;
  .buf.since::snapshot 1;
  if[.cfg.compute;.calc.restore snapshot 2];
  -2 "KDBX receive ",msg;
  'msg
  };
.input.add:{[r;nm;t]
  .input.check[nm;t];
  if[0=count t;:0j];
  snapshot:(.buf.rows;.buf.since;$[.cfg.compute;.calc.snapshot[];()]);
  d:.[.input.stage;(r;nm;t);.input.restore[snapshot;]];
  .diag.log[`receive;r;nm;count t;d];
  .write.due r;
  count t
  };
.write.history:{[nm;t] .input.add[`history;nm;t]};
.write.realtime:{[nm;t] .input.add[`realtime;nm;t]};
