/ Расчётные окна принадлежат модулю расчёта. Они не владеют записью.
.window.empty:{[] .reg.names!.reg.empty each .reg.names};
.window.data:`b3`b4!(.window.empty[];.window.empty[]);
.window.get:{[b;nm;s] .tab.of[.window.data[b;nm];s]};
.window.clear:{[b;s]
  if[s~`;.window.data[b]:.window.empty[]];
  if[not s~`;
    .window.data[b]:.reg.names!{[syms;t]
      ix:t[`secid] in syms;
      $[any ix;t where not ix;t]
      }[(),s;] each value .window.data b];
  .calc.forget s
  };
.window.reset:{[s] .window.clear[`b3;s];.window.clear[`b4;s];1b};
.window.store:{[r;nm;s;frame]
  b:$[r=`history;`b3;`b4];
  other:$[r=`history;`b4;`b3];
  if[r=`realtime;frame:(neg .calc.rows&count frame)#frame];
  .window.data[b;nm]:.tab.without[.window.data[b;nm];s],frame;
  .window.data[other;nm]:.tab.without[.window.data[other;nm];s];
  1b
  };
.window.patch:{[nm;t]
  k:.tab.key[nm;t];
  i:0;
  while[i<2;
    b:`b3`b4 i;i+:1;
    q:.window.data[b;nm];
    if[count q;
      loc:(.tab.key[nm;q])?k;
      hit:where loc<count q;
      if[count hit;q[loc hit]:t hit;.window.data[b;nm]:q]]];
  1b
  };
.window.history:{[nm;s;a]
  clock:.reg.t[nm;`clock];
  lo:min a clock;hi:1+max a clock;
  n:.calc.rows;
  prevFrame:.window.get[`b3;nm;s];
  if[count prevFrame;
    time:prevFrame clock;
    l:time binr lo;h:time binr hi;
    if[(l>=n)&n<=(count time)-h;:prevFrame (l-n)+til (2*n)+h-l]];
  disk:.context.read[nm;s;lo;hi;n;n;.reg.t[nm;`all]];
  t:.tab.combine[nm;disk;.context.pending[nm;s]];
  ts:t clock;
  start:0|(ts binr lo)-n;
  stop:count[t]&(ts binr hi)+n;
  t start+til stop-start
  };
.window.live:{[nm;s]
  a:.window.get[`b4;nm;s];
  if[count a;:a];
  t:.tab.combine[nm;.context.read[nm;s;0Wp;0Wp;.calc.rows;0;.reg.t[nm;`all]];.context.pending[nm;s]];
  (neg .calc.rows&count t)#t
  };
