/ Накопительные счётчики процесса. Снимки не сбрасываются между вызовами.
.meter.names:`globalClear`withoutJobs`crossFallback`unchanged`stagedRows`stageBlocks`stageRows`net`writeNs`planNs`stageNs`baseHeadNs`mtfHeadNs`shapesHeadNs`fullInstrumentNs;
.meter.counts:.meter.names!((count .meter.names)#0j);
.meter.inc:{[k;n] .meter.counts[k]+:n;1b};
.meter.calls:([]sc:`symbol$();grp:`symbol$();calls:`long$();rows:`long$();positions:`long$();changed:`long$();publishNs:`long$());
.meter.job:{[sc;grp;n;nc;written;ns]
  t:.meter.calls;
  j:where (sc=t`sc)&grp=t`grp;
  if[0=count j;t:t upsert (sc;grp;0j;0j;0j;0j;0j);j:enlist (count t)-1];
  i:first j;
  t[i;`calls`rows`positions`changed`publishNs]+:1,n,(n*nc),written,ns;
  .meter.calls::t;
  1b
  };
.meter.table:{[sc;grp;d]
  m:count d;
  ([]sc:m#sc;grp:m#grp;metric:key d;n:"j"$value d)
  };
.meter.read:{[]
  r:.meter.table[`all;`controller;.meter.counts],.meter.table[`all;`storage;.io.stats[]];
  r,:.meter.table[`all;`controller;(enlist `directStageRows)!enlist .hist.directRows];
  r,:.meter.table[`all;`shapes;.plan.shapeStats];
  r,:.meter.table[`all;`base;.plan.baseStats];
  r,:.meter.table[`all;`mtf;.mtf.statsHead];
  r,:.meter.table[`all;`cache;.db.cacheStats[]];
  w:.Q.w[];
  w[`domain]:$[.db.opened;count get `sym;0j];
  ks:`used`heap`peak`wmax`syms`symw`mmap`domain inter key w;
  if[count ks;r,:.meter.table[`all;`memory;ks!w ks]];
  j:0;
  do[count .meter.calls;
    a:.meter.calls j;
    r,:.meter.table[a`sc;a`grp;`sc`grp _ a];
    j+:1];
  r
  };
