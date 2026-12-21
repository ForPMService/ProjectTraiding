/ Одна строка события относится к одному источнику и инструменту. Правая граница исключена.
.ctl.empty:([]nm:`symbol$();secid:`symbol$();lo:`timestamp$();deep:`boolean$();n:`long$();hi:`timestamp$();kind:`symbol$();fields:();labels:());
.ctl.history:0b;
.ctl.initial:0b;
.ctl.applying:0b;
.ctl.check:{[]
  .sch.must[.db.opened;"database not open"];
  .sch.must[(not .db.busy)&not .ctl.applying;"unfinished operation"];
  1b
  };
.ctl.none:{[] `mode`changes`jobs`net!(`unchanged;0;0#.plan.log;0)};
.ctl.commit:{[ev;force]
  if[(not force)&0=count ev;.meter.inc[`unchanged;1];:.ctl.none[]];
  if[not .db.busy;.db.mark 1b];
  tic:.z.p;
  z:.plan.schedule[ev;force];
  .io.release[];
  .meter.inc[`planNs;"j"$(.z.p-tic)];
  .meter.inc[`net;z`net];
  .db.mark 0b;
  z
  };
.ctl.event:{[row]
  if[0=count row;:.ctl.empty];
  a:.io.detail;
  .io.detail::`hi`kind`fields`labels!(0Np;`;`symbol$();`symbol$());
  r:row;
  r[4]:"j"$r 4;
  .ctl.empty upsert (r,(a`hi;a`kind;a`fields;a`labels))
  };
.ctl.receive:{[row] .ctl.commit[.ctl.event row;0b]};
.ctl.put:{[nm;s;t]
  .ctl.check[];
  .io.release[];
  tic:.z.p;
  r:.io.write[nm;s;t];
  .meter.inc[`writeNs;"j"$(.z.p-tic)];
  ans:.ctl.receive r;
  ans[`changes]:count t;
  ans
  };
/ putMany принимает только уже собранную порцию. Сначала нормализуются все группы.
/ Конфликтующие строки одной версии не выбираются по случайному порядку.
.ctl.pair:{[item]
  .sch.must[(0h=type item)&3=count item;"expected (table;secid;rows)"];
  .sch.must[all -11h=type each 2#item;"invalid group key"];
  .sch.must[98h=type item 2;"expected unkeyed table"];
  2#item
  };
.ctl.putMany:{[items]
  .ctl.check[];
  .io.release[];
  .sch.must[(0h=type items)&0<count items;"expected list of groups"];
  pairs:.ctl.pair each items;
  gs:group pairs;
  rows:items[;2];
  total:sum count each rows;
  data:();j:0;
  do[count gs;
    pair:(key gs)j;
    batch:rows (value gs)j;
    / Перед объединением нескольких таблиц проверяем исходные типы
    / каждой, чтобы приведение в raze не скрыло ошибку поставщика.
    if[1<count batch;.sch.validate[pair 0;] each batch];
    data,:enlist .io.norm[pair 0;pair 1;$[1=count batch;first batch;raze batch]];
    j+:1];
  tic:.z.p;
  ev:.ctl.empty;
  j:0;
  do[count gs;
    pair:(key gs)j;
    ev,:.ctl.event .io.writeNorm[pair 0;pair 1;data j;()];
    j+:1];
  .meter.inc[`writeNs;"j"$(.z.p-tic)];
  ans:.ctl.commit[ev;0b];
  ans[`changes]:total;
  ans
  };
.ctl.begin:{[]
  .ctl.check[];
  .sch.must[not .ctl.history;"history already open"];
  .hist.reset[];
  .hist.inventory[];
  .ctl.history::1b;
  1b
  };
.ctl.finish:{[]
  .ctl.check[];
  .sch.must[.ctl.history;"no history operation"];
  .sch.must[not .hist.failed;"history page failed, cancel before retry"];
  .io.release[];
  .hist.flush[];
  .ctl.applying::1b;
  .ctl.initial::not any .db.parts[`cnt]>0;
  tic:.z.p;
  ev:.hist.apply[];
  .meter.inc[`writeNs;"j"$(.z.p-tic)];
  ans:.ctl.commit[ev;0b];
  ans[`changes]:.hist.paged+.hist.erased;
  .ctl.initial::0b;
  .hist.reset[];
  .ctl.history::0b;
  .ctl.applying::0b;
  ans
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
  `mode`changes`jobs`net!(`metadata;0;0#.plan.log;0)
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

  / Будущие слоты без затронутых свечей не требуют вычислений.
  k:0;
  if[count prevCal;
    lim:(count c)&count prevCal;
    k:first (where (til lim)<>(lim#prevCal)?lim#c),lim];
  newOnly:k<count c;
  if[k=count c;newOnly:k<count prevCal];
  if[newOnly;
    t0:min (c[`begin]k),prevCal[`begin]k;
    touched:0b;
    j:0;
    / Календарь M1 нужен только собственному минутному ряду.
    scales:$[sc=`m1;enlist sc;`m5`h1`h4`d1];
    do[count scales;
      nm:.sch.byScale scales j;
      if[not touched;
        tip:.io.lastKeys[nm;s];
        if[count tip;
          touched:(last tip`begin)>=t0;
          if[not touched;
            lastBar:.db.range[nm;s;enlist `end;last tip`begin;0Np];
            touched:any lastBar[`end]>=t0]]];
      j+:1];
    if[not touched;
      cacheEntry:.plan.lookup[s;sc];
      if[count cacheEntry;cacheEntry[`slot]:.db.emptyCal;.plan.store[s;sc;cacheEntry]];
      .db.save[];
      .db.mark 0b;
      :`mode`changes`jobs`net!(`metadata;0;0#.plan.log;0)]];
  .ctl.contextChanged s
  };
