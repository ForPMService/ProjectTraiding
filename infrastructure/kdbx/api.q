/ Публичные команды. Имена и типы колонок печатаются самим процессом q.
.api.status:{[]
  `revision`opened`history`unfinished`graphs`stamp`parts`rows`package!(.cfg.revision;.db.opened;.ctl.history;.db.busy;.db.enabled;.db.stamp;count .db.parts;sum .db.parts`cnt;"1.2.0")
  };
.api.schema:{[] .sch.fields};
.api.input:{[nm] .sch.raw nm};
.api.read:{[nm;s;cs;lo;hi] .ctl.check[];.db.range[nm;s;cs;lo;hi]};
.api.profile:{[s;market;rub;underlying] .ctl.profile[s;market;rub;underlying]};
.api.calendar:{[s;sc;c] .ctl.calendar[s;sc;c]};
.api.begin:{[] .ctl.begin[]};
.api.finish:{[] .ctl.finish[]};

.api.put:{[nm;s;t] .ctl.put[nm;s;t]};
.api.putMany:{[items] .ctl.putMany items};
.api.page:{[nm;s;t] .hist.page[nm;s;t]};
.api.confirm:{[expected]
  .sch.must[(expected=.hist.paged)&(type expected) in -6 -7h;"incomplete history"];
  .ctl.finish[]
  };
.api.erase:{[nm;s;lo;hi]
  .ctl.check[];
  if[.ctl.history;:.hist.erase[nm;s;lo;hi]];
  .ctl.receive .io.remove[nm;s;lo;hi]
  };
.api.diagnose:{[s] .ctl.setup[];.diag.coverage s};
.api.metrics:{[] .meter.read[]};
.api.rebuild:{[] .ctl.setup[];.ctl.commit[.ctl.empty;1b]};
.api.graphs:{[names]
  .ctl.setup[];
  .sch.must[(11h=type names)&all names in .sch.groups;"graph symbol vector expected"];
  a:.sch.groups inter names;
  if[a~.db.enabled;:.ctl.none[]];
  .db.mark 1b;
  old:.db.enabled;
  .db.enabled::a;
  .plan.switch[.ctl.empty;old except a;a except old]
  };
.api.stamp:{[x]
  .ctl.setup[];
  .sch.must[(-11h=type x)&x in `unknown`begin`stop;"unknown interval stamp"];
  if[x=.db.stamp;:.ctl.none[]];
  .db.mark 1b;
  .db.stamp::x;
  .plan.switch[.ctl.empty;`symbol$();.db.enabled inter enlist `mtf]
  };
.api.recalculate:{[grp]
  .ctl.setup[];
  .sch.must[(-11h=type grp)&grp in .db.enabled;"enabled graph required"];
  .db.mark 1b;
  .plan.switch[.ctl.empty;`symbol$();enlist grp]
  };
.api.cancel:{[] .hist.cancel[]};
