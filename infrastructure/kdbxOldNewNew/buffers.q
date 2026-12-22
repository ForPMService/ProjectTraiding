/ Б1 и Б2 держат только ещё не сохранённые версии. Б3 и Б4 не владеют записью.
.buf.names:`b1`b2`b3`b4;
.buf.routes:`history`realtime;
.buf.target:.buf.routes!`b1`b2;
.buf.window:.buf.routes!`b3`b4;
.buf.peer:.buf.routes!`b2`b1;
.buf.since:.buf.routes!2#0Np;
.buf.blank:{[] .reg.names!.reg.empty each .reg.names};
.buf.rows:.buf.names!{[b] .buf.blank[]} each .buf.names;
.buf.pending:{[b;nm;s] .tab.of[.buf.rows[b;nm];s]};
.buf.count:{[b] sum count each value .buf.rows b};
.buf.bytes:{[b] sum {$[count x;-22!x;0j]} each value .buf.rows b};
.buf.resetClock:{[r] if[0=.buf.count .buf.target r;.buf.since[r]:0Np];1b};
.buf.swap:{[b;nm;s;t]
  a:.buf.rows[b;nm];
  .buf.rows[b;nm]:.tab.without[a;s],t;
  1b
  };
.buf.dropScope:{[b;s]
  if[null s;.buf.rows[b]:.buf.blank[];:1b];
  .buf.rows[b]:.reg.names!{[sym;t].tab.without[t;sym]}[s;] each value .buf.rows b;
  1b
  };
.buf.clear:{[b;s]
  .require[b in .buf.names;"unknown buffer"];
  .require[-11h=type s;"scope must be a symbol"];
  .buf.dropScope[b;s];
  .calc.forget s;
  if[b in `b1`b2;
    .buf.dropScope[`b3;s];.buf.dropScope[`b4;s];
    .buf.resetClock `history;.buf.resetClock `realtime];
  1b
  };
.buf.current:{[nm;s]
  .tab.combine[nm;.buf.pending[`b1;nm;s];.buf.pending[`b2;nm;s]]
  };
.buf.history:{[nm;s;a]
  clock:.reg.t[nm;`clock];
  lo:min a clock;hi:1+max a clock;
  n:.cfg.rows;
  prevFrame:.buf.pending[`b3;nm;s];
  if[count prevFrame;
    time:prevFrame clock;
    l:time binr lo;h:time binr hi;
    if[(l>=n)&n<=(count time)-h;:prevFrame (l-n)+til (2*n)+h-l]];
  disk:.db.window[nm;s;lo;hi;n;n;.reg.t[nm;`all]];
  t:.tab.combine[nm;disk;.buf.current[nm;s]];
  ts:t clock;
  start:0|(ts binr lo)-n;
  stop:count[t]&(ts binr hi)+n;
  t start+til stop-start
  };
.buf.live:{[nm;s]
  a:.buf.pending[`b4;nm;s];
  if[count a;:a];
  t:.tab.combine[nm;.db.tail[nm;s;.cfg.rows];.buf.current[nm;s]];
  (neg .cfg.rows&count t)#t
  };
.buf.overlay:{[nm;s;lo;hi;cs]
  a:.db.window[nm;s;lo;hi;0;0;cs];
  b:.buf.current[nm;s];
  time:b .reg.t[nm;`clock];
  .tab.combine[nm;a;.tab.pick[b where (time>=lo)&time<hi;cs]]
  };
.buf.stage:{[r;nm;s;changes;frame]
  out:.buf.target r;other:.buf.peer r;
  p:.buf.pending[other;nm;s];
  if[count p;
    newKeys:.tab.key[nm;changes];
    keep:where (newKeys?.tab.key[nm;p])=count newKeys;
    .buf.swap[other;nm;s;p keep];
    .buf.resetClock .buf.routes .buf.names?other];
  t:.tab.combine[nm;.buf.pending[out;nm;s];changes];
  .buf.swap[out;nm;s;t];
  if[null .buf.since r;.buf.since[r]:.z.p];
  if[r=`realtime;frame:(neg .cfg.rows&count frame)#frame];
  .buf.swap[.buf.window r;nm;s;frame];
  .buf.swap[$[r=`history;`b4;`b3];nm;s;.reg.empty nm];
  1b
  };
