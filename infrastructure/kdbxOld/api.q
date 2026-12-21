/ Команды qIPC 1.3. Состояние очередей читается отдельно от состояния каталога.
.api.status:{[]
  d:`revision`opened`history`unfinished`graphs`stamp`parts`rows`package!(.cfg.revision;.db.opened;.ctl.history;.db.busy;.db.enabled;.db.stamp;count .db.parts;sum .db.parts`cnt;"1.3.0");
  d,`historyPending`realtimePending`historyFault`realtimeFault`clock!(.buf.rows 0;.buf.rows 1;(.buf.failed 0)|.hist.failed;.buf.failed 1;.buf.sim)
  };
.api.schema:{[] .sch.fields};
.api.input:{[nm] .sch.raw nm};
.api.read:{[nm;s;cs;lo;hi] .maint.work[];.ctl.check[];.db.range[nm;s;cs;lo;hi]};
.api.profile:{[s;market;rub;underlying] .maint.work[];.ctl.profile[s;market;rub;underlying]};
.api.calendar:{[s;sc;c] .maint.work[];.ctl.calendar[s;sc;c]};
.api.begin:{[] .maint.work[];.buf.begin[]};
.api.history:{[nm;t] .maint.work[];.buf.offer[0;nm;t]};
.api.realtime:{[nm;t] .maint.work[];.buf.offer[1;nm;t]};
.api.complete:{[nm;s;lo;hi;n] .maint.work[];.buf.complete[nm;s;lo;hi;n]};
.api.confirm:{[n] .maint.work[];.buf.finish n};
.api.endRealtime:{[] .maint.work[];.buf.endLive[]};
.api.advance:{[ts] .maint.work[];.buf.advance ts};
.api.buffers:{[] .buf.status[]};
.api.rejectLive:{[accepted;pending] .maint.release[];.buf.rejectLive[accepted;pending]};
.api.cancel:{[] .maint.release[];.buf.cancel[]};
.api.erase:{[nm;s;lo;hi] .maint.release[];.buf.erase[nm;s;lo;hi]};
.api.diagnose:{[s] .maint.work[];.ctl.setup[];.diag.coverage s};
.api.metrics:{[] .meter.read[]};
.api.rebuild:{[] .maint.work[];.ctl.setup[];.ctl.commit[.ctl.empty;1b]};
.api.graphs:{[names]
  .maint.work[];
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
  .maint.work[];
  .ctl.setup[];
  .sch.must[(-11h=type x)&x in `unknown`begin`stop;"unknown interval stamp"];
  if[x=.db.stamp;:.ctl.none[]];
  .db.mark 1b;
  .db.stamp::x;
  .plan.switch[.ctl.empty;`symbol$();.db.enabled inter enlist `mtf]
  };
.api.recalculate:{[grp]
  .maint.work[];
  .ctl.setup[];
  .sch.must[(-11h=type grp)&grp in .db.enabled;"enabled graph required"];
  .db.mark 1b;
  .plan.switch[.ctl.empty;`symbol$();enlist grp]
  };
