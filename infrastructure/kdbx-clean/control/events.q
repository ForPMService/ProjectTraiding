/ У загрузчика две команды подачи. put — законченная порция, page — часть истории.
/ Удаление и вставка в истории накапливают общие границы до finish.
.ctl.empty:([]nm:`symbol$();secid:`symbol$();lo:`timestamp$();deep:`boolean$();n:`long$());
.ctl.changes:.ctl.empty;
.ctl.history:0b;
/ Границу сравнения берём до первой страницы, чтобы обратный порядок
/ новых страниц не превращал начальную загрузку в исправление старой истории.
.ctl.starts:([]nm:`symbol$();secid:`symbol$();priorKeys:());
.ctl.before:{[nm;s]
  d:.sch.spec nm;
  w:.ctl.starts;
  idx:where (w[`nm]=nm)&w[`secid]=s;
  if[count idx;:w[`priorKeys]first idx];
  baseKeys:.io.lastKeys[nm;s];
  if[(0<count baseKeys)&3=count d`k;
    labels:baseKeys last d`k;
    baseKeys:baseKeys last each value group labels];
  .ctl.starts::w upsert (nm;s;baseKeys);
  baseKeys
  };
.ctl.check:{[]
  .sch.must[.db.opened;"database not open"];
  .sch.must[(not .db.busy)|.ctl.history;"unfinished operation"];
  1b
  };
.ctl.none:{[] `mode`changes`jobs!(`unchanged;0;0#.plan.log)};
.ctl.commit:{[ev;force]
  if[(not force)&0=count ev;:.ctl.none[]];
  if[not .db.busy;.db.mark 1b];
  z:.plan.schedule[ev;force];
  if[not .ctl.history;.db.mark 0b];
  z
  };
.ctl.receive:{[row;defer]
  if[0=count row;:.ctl.none[]];
  r:row;
  r[4]:"j"$r 4;
  if[not defer;:.ctl.commit[.ctl.empty upsert r;0b]];
  a:.ctl.changes;
  ix:where (a[`nm]=r 0)&a[`secid]=r 1;
  $[count ix;
    [i:first ix;
     a[i;`lo]:a[i;`lo]&r 2;
     a[i;`deep]:a[i;`deep]|r 3;
     a[i;`n]:a[i;`n]+r 4];
    a:a upsert r];
  .ctl.changes::a;
  `mode`changes`jobs!(`pending;r 4;0#.plan.log)
  };
.ctl.begin:{[]
  .ctl.check[];
  .sch.must[not .ctl.history;"history already open"];
  .ctl.history::1b;
  .ctl.changes::.ctl.empty;
  1b
  };
.ctl.finish:{[]
  .ctl.check[];
  .sch.must[.ctl.history;"no history operation"];
  r:.ctl.commit[.ctl.changes;0b];
  .ctl.changes::.ctl.empty;
  .ctl.history::0b;
  .ctl.starts::0#.ctl.starts;
  if[.db.busy;.db.mark 0b];
  r
  };
.ctl.setup:{[]
  .ctl.check[];
  .sch.must[not .ctl.history;"complete the history operation before changing definitions"];
  1b
  };
.ctl.contextChanged:{[s]
  if[s in .db.instruments[];:.ctl.commit[.ctl.empty;1b]];
  .db.save[];
  .db.mark 0b;
  `mode`changes`jobs!(`metadata;0;0#.plan.log)
  };
.ctl.profile:{[s;market;rub;underlying]
  .ctl.setup[];
  .sch.must[(not null s)&(-11h=type s)&market in `stock`futures;"invalid profile"];
  .sch.must[(-1h=type rub)&(-11h=type underlying)&-11h=type market;"profile types"];
  cur:.db.assets;
  a:(cur where s<>cur`secid) upsert (s;market;rub;underlying);
  if[(`secid xasc a)~`secid xasc cur;:.ctl.none[]];
  .db.mark 1b;
  .db.assets::a;
  .ctl.contextChanged s
  };
.ctl.calendar:{[s;sc;c]
  .ctl.setup[];
  .sch.must[(-11h=type s)&not null s;"invalid instrument"];
  .sch.must[(-11h=type sc)&sc in .sch.scales;"unknown candle scale"];
  .sch.must[.db.emptyCal~0#c;"calendar columns or types"];
  .sch.must[0<count c;"empty calendar"];
  .sch.must[not any raze null each value flip c;"calendar has nulls"];
  .sch.must[all c[`begin]<c`stop;"invalid calendar boundaries"];
  .sch.must[all (1 _ c`begin)>=-1 _ c`stop;"calendar overlap or order"];
  .sch.must[all (1 _ c`day)>=-1 _ c`day;"trading day order"];
  .sch.must[all c[`slot]>=0;"negative calendar slot"];
  .sch.must[(count c)=count distinct .sch.project[c;`day`session`slot];"duplicate calendar slot"];
  prevCal:.db.calendar[s;sc];
  if[c~prevCal;:.ctl.none[]];
  ks:.db.calKeys;
  hit:where (s=ks`secid)&sc=ks`sc;
  id:$[count hit;first hit;count ks];
  .db.mark 1b;
  if[0=count hit;.db.calKeys::ks upsert (s;sc)];
  (.db.file "calendar/",string id) set c;
  newOnly:prevCal~(count prevCal)#c;
  if[(not newOnly)|0=count prevCal;:.ctl.contextChanged s];
  t0:c[`begin] count prevCal;
  .ctl.receive[(.sch.byScale sc;s;t0;0b;count[c]-count prevCal);0b]
  };
