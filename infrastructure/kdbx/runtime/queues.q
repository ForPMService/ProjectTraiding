/ История и реальное время. Данные удерживаются до успешной записи.
.buf.routes:`history`realtime;
.buf.target:.buf.routes!`b1`b2;
.buf.peer:.buf.routes!`b2`b1;
.buf.since:.buf.routes!2#0Np;
.buf.blank:{[] .reg.names!.reg.empty each .reg.names};
.buf.names:`b1`b2;
.buf.rows:.buf.names!(.buf.blank[];.buf.blank[]);
.buf.pending:{[b;nm;s] .tab.of[.buf.rows[b;nm];s]};
.buf.values:{[b] $[b in .buf.names;value .buf.rows b;.calc.windowValues b]};
.buf.count:{[b] sum count each .buf.values b};
.buf.bytes:{[b] sum {$[count x;-22!x;0j]} each .buf.values b};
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
  .reg.require[-11h=type s;"scope must be a symbol"];
  if[.cfg.compute & b in `b3`b4;:.calc.clearWindow[b;s]];
  .reg.require[b in .buf.names;"unknown or disabled buffer"];
  .buf.dropScope[b;s];
  if[.cfg.compute;.calc.resetWindows s];
  .buf.resetClock `history;.buf.resetClock `realtime;
  1b
  };
.buf.current:{[nm;s]
  .tab.combine[nm;.buf.pending[`b1;nm;s];.buf.pending[`b2;nm;s]]
  };
.buf.overlay:{[nm;s;lo;hi;cs]
  a:.db.window[nm;s;lo;hi;0;0;cs];
  b:.buf.current[nm;s];
  time:b .reg.t[nm;`clock];
  .tab.combine[nm;a;.tab.pick[b where (time>=lo)&time<hi;cs]]
  };
.buf.stage:{[r;nm;s;changes]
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
  1b
  };
