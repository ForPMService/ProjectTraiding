/ Порции на диске принадлежат только открытой операции. Чтение до confirm
/ видит исходные строки. Один блок памяти для набора страниц, затем при
/ применении один месяц инструмента либо одна общая часть таблицы.
.hist.blocks:([]nm:`symbol$();secid:`symbol$();ym:`month$();file:`symbol$();pages:`long$());
.hist.spans:([]nm:`symbol$();secid:`symbol$();lo:`timestamp$();hi:`timestamp$());
/ После сбоя в каталоге могут лежать блоки, которые не принадлежат
/ новой операции. Не затираем их и не включаем в список удаления.
.hist.inventory:{[]
  .hist.reserved::`long$();
  if[`staging in key .db.root;
    ids:"J"$string key .db.file "staging";
    .hist.reserved::ids where not null ids];
  1b
  };
.hist.reset:{[]
  f:.hist.blocks`file;
  if[count f;hdel each f where not null f];
  .hist.blocks::0#.hist.blocks;
  .hist.spans::0#.hist.spans;
  .hist.next::0j;
  .hist.reserved::`long$();
  .hist.keyNow::();
  .hist.buffer::();
  .hist.size::0j;
  .hist.failed::0b;
  .hist.paged::0j;
  .hist.erased::0j;
  1b
  };
.hist.cancel:{[]
  .ctl.check[];
  .sch.must[.ctl.history;"history not open"];
  .hist.reset[];
  .ctl.history::0b;
  1b
  };
.hist.flush:{[]
  if[0=.hist.size;:1b];
  id:.hist.next;
  while[id in .hist.reserved;id+:1];
  path:.db.file["staging/",string id];
  .hist.next::1+id;
  data:raze .hist.buffer;
  path set data;
  .hist.blocks::.hist.blocks upsert (.hist.keyNow,(path;count .hist.buffer));
  .meter.inc[`stageBlocks;1];
  .meter.inc[`stageRows;.hist.size];
  .hist.buffer::();
  .hist.size::0j;
  1b
  };
.hist.enq:{[nm;s;m;t]
  tag:(nm;s;m);
  if[not tag~.hist.keyNow;.hist.flush[];.hist.keyNow::tag];
  .hist.buffer::.hist.buffer,enlist t;
  .hist.size::.hist.size+count t;
  if[.hist.size>=8192;.hist.flush[]];
  1b
  };
.hist.pending:{[n] `mode`changes`jobs`net!(`pending;n;0#.plan.log;0)};
.hist.start:{[]
  .ctl.check[];
  .sch.must[.ctl.history;"call begin first"];
  .sch.must[not .hist.failed;"history page failed, cancel before retry"];
  .hist.failed::1b;
  1b
  };
.hist.page:{[nm;s;t]
  .hist.start[];
  tic:.z.p;
  a:.io.norm[nm;s;t];
  if[count a;
    g:group .db.month a .sch.defs[nm]`clock;
    j:0;
    do[count g;
      .hist.enq[nm;s;(key g)j;a (value g)j];
      j+:1]];
  .hist.paged::.hist.paged+count t;
  .meter.inc[`paged;count t];
  .meter.inc[`stageNs;"j"$(.z.p-tic)];
  .hist.failed::0b;
  .hist.pending count t
  };
/ erase только регистрирует диапазон. Для ответа нужны две позиции
/ в отсортированном времени, без таблицы ключей и третьего поля.
.hist.countSpan:{[nm;s;lo;hi]
  k:.sch.defs[nm]`clock;
  ix:.db.partsFor[nm;s;lo;hi];
  n:0j;j:0;
  do[count ix;
    p:ix j;
    pos:.db.positions[p;s];
    ts:(.db.getCol[p;k])pos;
    n+:(ts binr hi)-ts binr lo;
    j+:1];
  n
  };
.hist.erase:{[nm;s;lo;hi]
  .hist.start[];
  .sch.spec nm;
  .sch.must[(-11h=type s)&not null s;"invalid instrument"];
  .sch.must[(-12h=type lo)&(-12h=type hi)&lo<hi;"expected timestamps [lo,hi)"];
  w:.hist.spans;
  .sch.must[not any (nm=w`nm)&s=w`secid;"one replacement span per series"];
  n:.hist.countSpan[nm;s;lo;hi];
  .hist.spans::w upsert (nm;s;lo;hi);
  .hist.erased::.hist.erased+n;
  .hist.failed::0b;
  .hist.pending n
  };
/ Только на подтверждении определяем части, вошедшие в замещение.
/ В том числе учитываем put, поступивший после объявления диапазона.
.hist.entries:{[]
  b:.hist.blocks;
  w:.hist.spans;
  j:0;
  do[count w;
    r:w j;
    ix:.db.partsFor[r`nm;r`secid;r`lo;r`hi];
    if[count ix;
      n:count ix;
      b,:([]nm:n#r`nm;secid:n#r`secid;ym:.db.parts[`ym]ix;file:n#`;pages:n#0j)];
    j+:1];
  `nm`secid`ym xasc b
  };
.hist.span:{[nm;s]
  w:.hist.spans;
  w where (nm=w`nm)&s=w`secid
  };
.hist.input:{[b]
  f:b`file;
  f:f where not null f;
  if[0=count f;:.sch.raw first b`nm];
  a:raze get each f;
  / Отдельная страница уже нормализована. В общем наборе проверяем
  / возможные совпадения ключей между страницами всех файлов.
  if[1=sum b`pages;:a];
  .io.norm[first b`nm;first b`secid;a]
  };
/ Уточнение головы по исходным границам ряда именно перед применением.
/ Сверяем каждую изменённую категорию, включая добавленные ключи.
.hist.suffix:{[nm;s;tip;span;rows]
  if[(0=count span)|0=count tip;:0b];
  d:.sch.defs nm;
  k:d`k;
  tm:d`clock;
  lo:first span`lo;
  hi:first span`hi;
  if[((min rows tm)<lo)|(max rows tm)>=hi;:0b];
  if[2=count k;
    if[(last tip tm)>=hi;.io.laterAtConfirm::.io.laterAtConfirm+1;:0b];
    :.io.hasEarlier[nm;s;lo]];
  ids:distinct rows last k;
  if[any ((tip last k) in ids)&(tip tm)>=hi;.io.laterAtConfirm::.io.laterAtConfirm+1;:0b];
  .io.hasEarlierFor[nm;s;lo;ids]
  };
/ Позиции уже существующих ключей из одной части, вместе с индексами
/ строк в общем файле. Возвращаем только строки пересечения с запросом.
.hist.lookup:{[nm;i;s;lo;hi]
  d:.sch.defs nm;
  k:d`k;tm:d`clock;
  empty:(.sch.project[d`full;k];`long$());
  if[0=.db.parts[`cnt]i;:empty];
  pos:.db.positions[i;s];
  seg:nm in .cfg.segmented;
  if[(not seg)&0=count pos;:empty];
  ts:(.db.getCol[i;tm])pos;
  a:ts binr lo;
  n:(ts binr hi)-a;
  if[0>=n;:empty];
  loc:a+til n;
  at:$[seg;loc;pos loc];
  data:(`secid,tm)!(n#s;ts loc);
  if[3=count k;f:last k;data[f]:(.db.getCol[i;f])at];
  .io.readRows::.io.readRows+n;
  .io.readCols::.io.readCols+count k;
  (flip data;at)
  };
/ Одно сопоставление определяет добавления, совпадения и пропуски.
/ Ключ с более слабой версией считается присутствующим и не удаляется.
.hist.replace:{[nm;i;s;span;a;tip]
  d:.sch.defs nm;
  k:d`k;tm:d`clock;
  lo:first span`lo;hi:first span`hi;
  left:lo;right:hi;
  if[count a;left:left&first a tm;right:right|1+last a tm];
  data:.hist.lookup[nm;i;s;left;right];
  known:first data;at:last data;
  hit:known?.sch.project[a;k];
  match:where hit<count at;
  add:a where hit=count at;
  missing:where ((known tm)>=lo)&(known tm)<hi;
  missing:missing except hit match;
  ordered:0=count add;
  if[count add;ordered:(0=count tip)|((first add tm)>max tip tm)];
  delta:$[count match;
    .io.edits[nm;i;a match;at hit match;add;ordered];
    (add;0#a;`long$();`symbol$();ordered)];
  (delta;at missing;known missing)
  };
/ Совпавший повтор не порождает событий, в том числе в середине истории.
.hist.change:{[nm;i;s;span;a;tip]
  d:.sch.defs nm;k:d`k;tm:d`clock;
  z:$[count span;
    .hist.replace[nm;i;s;span;a;tip];
    (.io.diff[nm;i;a];`long$();.sch.project[0#a;k])];
  delta:z 0;
  gone:z 2;
  rows:.sch.project[delta 0;k],.sch.project[delta 1;k],gone;
  if[0=count rows;:(delta;z 1;.ctl.empty)];
  adds:count delta 0;
  edits:count delta 1;
  kind:$[(count rows)=count gone;`cut;(count rows)=adds;`add;(count rows)=edits;`edit;`mix];
  fs:$[adds+count gone;d`raw;delta 3];
  deep:(0<count gone)|.io.deep[nm;tip;rows];
  hi:1+max rows tm;
  if[deep;
    if[.hist.suffix[nm;s;tip;span;rows];deep:0b;hi:first span`hi]];
  ev:.ctl.empty upsert (nm;s;min rows tm;deep;count rows;hi;kind;fs;.io.labels[k;rows]);
  (delta;z 1;ev)
  };
/ При сдвиге позиций сначала применяем правки к старым позициям.
/ После единственной перестановки к прежним смещениям уже не обращаемся.
.hist.rewrite:{[nm;i;steps]
  d:.sch.defs nm;
  m:.db.parts[`cnt]i;
  rm:raze {x 1} each steps;
  add:raze {x[0;0]} each steps;
  if[count add;add:.sch.pack[nm;add]];
  if[m=count rm;
    :.io.store[i;$[count add;(d`k) xasc add;d`full]]];
  old:.db.fetch[i;cols d`full];
  j:0;
  do[count steps;
    delta:steps[j;0];
    e:delta 1;at:delta 2;fs:delta 3;
    b:0;
    do[count fs;
      f:fs b;
      patch:where .io.neq[old[at;f];e f];
      if[count patch;old[at patch;f]:(e f)patch];
      .io.sourceCells::.io.sourceCells+count patch;
      b+:1];
    j+:1];
  if[count add;
    old:old,add;
    ix:til count old;
    if[count rm;ix:ix except rm];
    sk:.sch.project[old;d`k];
    sk[`ix]:til count old;
    seq:((d`k) xasc sk ix)`ix;
    :.io.store[i;old seq]];
  if[count rm;old:old (til m) except rm];
  .io.store[i;old]
  };
.hist.merge:{[nm;i;steps]
  if[0=count steps;:1b];
  if[not .db.busy;.db.mark 1b];
  if[(0=.db.parts[`cnt]i)|any {(0<count x 1)|not x[0;4]} each steps;
    :.hist.rewrite[nm;i;steps]];
  / Общий файл со смешанным текстом тоже пересобираем один раз.
  fs:.sch.defs[nm]`strings;
  if[(1<count steps)&0<count fs;
    if[any {[fs;x] any x[0;3] in fs}[fs;] each steps;:.hist.rewrite[nm;i;steps]];
    withAdd:steps where {0<count x[0;0]} each steps;
    if[count withAdd;
      if[not all {[fs;x] .io.textOnly[x[0;0];fs]}[fs;] each withAdd;:.hist.rewrite[nm;i;steps]];
      if[not .io.canAppendText[i;fs];:.hist.rewrite[nm;i;steps]]]];
  j:0;
  do[count steps;
    delta:steps[j;0];
    .io.merge[nm;i;delta];
    j+:1];
  if[3=count .sch.defs[nm]`k;.io.forgetTips[i]];
  1b
  };
/ Если после удаления остались более поздние строки диапазона, их
/ расчёты надо обновить от первой фактической перемены.
.hist.recheck:{[ev]
  if[0=count ev;:ev];
  if[(first ev`kind)=`cut;
    nm:first ev`nm;
    tip:.io.lastKeys[nm;first ev`secid];
    if[any (tip .sch.defs[nm]`clock)>=first ev`lo;ev[0;`kind]:`mix]];
  ev
  };
.hist.combine:{[t]
  if[2>count t;:t];
  kinds:distinct t`kind;
  kd:$[1=count kinds;first kinds;`mix];
  fs:distinct raze t`fields;
  lab:distinct raze t`labels;
  .ctl.empty upsert (first t`nm;first t`secid;min t`lo;any t`deep;sum t`n;max t`hi;kd;fs;lab)
  };
/ По частым таблицам память ограничивается одним месяцем инструмента.
.hist.series:{[blocks]
  nm:first blocks`nm;s:first blocks`secid;
  tip:.io.lastKeys[nm;s];
  span:.hist.span[nm;s];
  g:group blocks`ym;
  ev:.ctl.empty;
  j:0;
  do[count g;
    b:blocks (value g)j;
    t:.hist.input b;
    $[count span;
      [i:.db.locate[nm;s;first b`ym];
       step:.hist.change[nm;i;s;span;t;tip];
       if[count step 2;
         .hist.merge[nm;i;enlist step];
         ev,:step 2]];
      ev,:.ctl.event .io.writeNorm[nm;s;t;tip]];
    j+:1];
  .hist.recheck .hist.combine ev
  };
/ Общая часть сохраняется одним вызовом при перестановке, все инструменты
/ сверяются до первого сдвига, номера соседних строк стабильны.
.hist.common:{[blocks]
  nm:first blocks`nm;
  i:.db.locate[nm;`;0Nm];
  g:group blocks`secid;
  ev:.ctl.empty;
  steps:();j:0;
  do[count g;
    s:(key g)j;
    t:.hist.input blocks (value g)j;
    span:.hist.span[nm;s];
    step:.hist.change[nm;i;s;span;t;.io.lastKeys[nm;s]];
    if[count step 2;
      steps,:enlist step;
      ev,:step 2];
    j+:1];
  .hist.merge[nm;i;steps];
  j:0;
  do[count ev;
    if[`cut=ev[`kind]j;ev[j;`kind]:first (.hist.recheck ev enlist j)`kind];
    j+:1];
  ev
  };
.hist.apply:{[]
  b:.hist.entries[];
  g:group b`nm;
  ev:.ctl.empty;
  j:0;
  do[count g;
    nm:(key g)j;
    batch:b (value g)j;
    $[nm in .cfg.segmented;
      [bySec:group batch`secid;
       k:0;
       do[count bySec;
         ev,:.hist.series batch (value bySec)k;
         k+:1]];
      ev,:.hist.common batch];
    j+:1];
  ev
  };
