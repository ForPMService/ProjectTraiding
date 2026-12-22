/ Оба входа принимают типизированную таблицу исходных полей.
.input.check:{[nm;t]
  .require[nm in .reg.names;"unknown table"];
  .require[98h=type t;"expected unkeyed table"];
  spec:.reg.t nm;cs:spec`raw;
  .require[cs~cols t;"raw columns or order mismatch"];
  .require[(type each value flip t)~type each value flip .tab.raw[nm;spec`empty];"column type mismatch"];
  .require[not any any each null each value flip .tab.key[nm;t];"null key"];
  if[`clgroup in cs;.require[all t[`clgroup] in "FY";"clgroup must be F or Y"]];
  if[`reference in cs;
    .require[all 10h=type each t`reference;"reference must be a list of strings"];
    .require[all (0=count each t`reference)|"V"=first each t`reference;"bad reference encoding"]];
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
  ids:reverse .db.ids[nm;s];i:0;
  while[i<count ids;
    a:.db.pick[ids i;k];i+:1;
    loc:where ((a`secid)=s)&(a f)=v;
    if[count loc;:(a c)last loc]];
  0Np
  };
.input.head:{[nm;s;beforeT;t]
  k:.reg.t[nm;`keys];c:k 1;
  groups:$[count[k]=2;enlist til count t;value group t k 2];
  i:0;
  while[i<count groups;
    x:t groups i;i+:1;
    ts:x c;
    .require[all (1 _ ts)>=-1 _ ts;"realtime batch is out of order"];
    prevTime:.input.latest[nm;s;beforeT;first x];
    if[not null prevTime;.require[prevTime<=first ts;"earlier time requires history"]]];
  1b
  };
.input.one:{[r;nm;s;t]
  m:.reg.t nm;c:m`clock;
  live:r=`realtime;
  beforeT:$[live;.buf.live[nm;s];.buf.history[nm;s;t]];
  if[live;.input.head[nm;s;beforeT;t]];
  keyData:.tab.key[nm;t];
  if[count[t]<>count distinct keyData;t:t asc last each value group keyData];
  t:.tab.asc[t;c];
  old:.tab.raw[nm;beforeT];
  fresh:t where (old?t)=count old;
  if[0=count fresh;:0j];
  block:.tab.combine[nm;beforeT;.tab.expand[nm;fresh]];
  changed:(.tab.key[nm;block])?.tab.key[nm;fresh];
  state:.calc.apply[nm;s;block;changed;.cfg.graphs];
  .buf.stage[r;nm;s;state changed;state];
  .link.update[r;nm;s;state changed];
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
  .calc.saved::snapshot 2;
  .ma.atr:0#0n;
  .ma.next:()!();.ma.saved:()!();
  -2 "KDBX receive ",msg;
  'msg
  };
.input.add:{[r;nm;t]
  .input.check[nm;t];
  if[0=count t;:0j];
  snapshot:(.buf.rows;.buf.since;.calc.saved);
  d:.[.input.stage;(r;nm;t);.input.restore[snapshot;]];
  .diag.log[`receive;r;nm;count t;d];
  .write.due r;
  count t
  };
.write.history:{[nm;t] .input.add[`history;nm;t]};
.write.realtime:{[nm;t] .input.add[`realtime;nm;t]};
