/ Окно закрывает контроллер. Здесь каждая принятая строка уже относится
/ к конкретному ряду. До завершения операции подготовка не меняет каталог.
/ lo и hi блока — время первой и последней строки включительно.
.hist.blocks:([]nm:`symbol$();secid:`symbol$();ym:`month$();file:`symbol$();lo:`timestamp$();hi:`timestamp$();ready:`boolean$();size:`long$();slot:`long$());
.hist.final:0b;
.hist.directRows:0j;
.hist.memory:();
.hist.next:0j;
.hist.reserved:`long$();
.hist.failed:0b;
.hist.staged:0j;
.hist.erased:0j;
/ У замещения правая граница исключена. Ноль строк требует отдельного
/ подтверждения успешного окончания источника на том же диапазоне.
.hist.spans:([]nm:`symbol$();secid:`symbol$();lo:`timestamp$();hi:`timestamp$();received:`long$();done:`boolean$());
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
  .hist.final::0b;
  .hist.memory::();
  .hist.spans::0#.hist.spans;
  .hist.next::0j;
  .hist.reserved::`long$();
  .hist.failed::0b;
  .hist.staged::0j;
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
.hist.pending:{[n] `mode`changes`jobs`net!(`pending;n;0#.plan.log;0)};
.hist.start:{[]
  .ctl.check[];
  .sch.must[.ctl.history;"call begin first"];
  .sch.must[not .hist.failed;"history failed, cancel before retry"];
  .hist.failed::1b;
  1b
  };
.hist.whereSpan:{[nm;s]
  w:.hist.spans;
  where (nm=w`nm)&s=w`secid
  };
.hist.span:{[nm;s] .hist.spans .hist.whereSpan[nm;s]};
/ Только диапазоны, объявленные до первой строки операции.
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
  .sch.must[0=.hist.staged;"declare replacement before history rows"];
  .sch.must[(-11h=type s)&not null s;"invalid instrument"];
  .sch.must[(-12h=type lo)&-12h=type hi;"expected timestamps"];
  .sch.must[(not null lo)&(not null hi)&lo<hi;"expected [lo,hi)"];
  .sch.must[0=count .hist.whereSpan[nm;s];"one replacement span per series"];
  n:.hist.countSpan[nm;s;lo;hi];
  .hist.spans::.hist.spans upsert (nm;s;lo;hi;0j;0b);
  .hist.erased::.hist.erased+n;
  .hist.failed::0b;
  .hist.pending n
  };
.hist.complete:{[nm;s;lo;hi;n]
  .hist.start[];
  .sch.must[(-11h=type nm)&-11h=type s;"expected series"];
  ix:.hist.whereSpan[nm;s];
  .sch.must[1=count ix;"unknown replacement series"];
  i:first ix;
  r:.hist.spans i;
  .sch.must[(lo~r`lo)&hi~r`hi;"replacement span mismatch"];
  .sch.must[(type n) in -6 -7h;"expected row count"];
  .sch.must[n=r`received;"replacement row count mismatch"];
  .hist.spans[i;`done]:1b;
  .hist.failed::0b;
  1b
  };
/ При завершении передачи последнее ограниченное окно сразу идёт
/ на проверку и применение. На диск выходят только более ранние окна.
/ Номера файлов переиспользуются в следующей операции.
.hist.saveBlock:{[nm;s;m;a;ready]
  path:`;slot:0Nj;
  if[.hist.final;
    slot:count .hist.memory;
    .hist.memory::.hist.memory,enlist a;
    .hist.directRows::.hist.directRows+count a];
  if[not .hist.final;
    id:.hist.next;
    while[id in .hist.reserved;id+:1];
    path:.db.file["staging/",string id];
    .hist.next::1+id;
    path set a;
    .meter.inc[`stageBlocks;1];
    .meter.inc[`stageRows;count a]];
  ts:a .sch.defs[nm]`clock;
  lo:$[ready;first ts;min ts];
  hi:$[ready;last ts;max ts];
  .hist.blocks::.hist.blocks upsert (nm;s;m;path;lo;hi;ready;count a;slot);
  1b
  };
.hist.stage:{[nm;s;t]
  .hist.start[];
  tic:.z.p;
  n:count t;
  a:.io.norm[nm;s;t];
  ix:.hist.whereSpan[nm;s];
  if[count ix;
    i:first ix;
    r:.hist.spans i;
    .sch.must[not r`done;"replacement already complete"];
    ts:t .sch.defs[nm]`clock;
    .sch.must[all (ts>=r`lo)&ts<r`hi;"row outside replacement span"];
    .hist.spans[i;`received]+:n];
  / У статистики сохраняем все версии, если было совмещение по ключу.
  / Иначе сильная версия скроет конфликт слабых версий из разных окон.
  ready:(n=count a)|nm in .sch.candles;
  if[not ready;a:t];
  if[count a;
    splitMonth:nm in .cfg.segmented;
    if[not splitMonth;.hist.saveBlock[nm;s;0Nm;a;ready]];
    if[splitMonth;
      g:group .db.month a .sch.defs[nm]`clock;
      j:0;
      do[count g;
        .hist.saveBlock[nm;s;(key g)j;a (value g)j;ready];
        j+:1]]];
  .hist.staged::.hist.staged+n;
  .meter.inc[`stagedRows;n];
  .meter.inc[`stageNs;"j"$(.z.p-tic)];
  .hist.failed::0b;
  .hist.pending n
  };
/ Дополняем список затронутых частей теми, откуда исчезли все входные строки.
.hist.entries:{[]
  b:.hist.blocks;
  w:.hist.spans;
  j:0;
  do[count w;
    r:w j;
    ix:.db.partsFor[r`nm;r`secid;r`lo;r`hi];
    if[count ix;
      n:count ix;
      b,:([]nm:n#r`nm;secid:n#r`secid;ym:.db.parts[`ym]ix;file:n#`;lo:n#0Np;hi:n#0Np;ready:n#1b;size:n#0j;slot:n#0Nj)];
    j+:1];
  `nm`secid`ym xasc b
  };
/ Если окна не пересекаются и упорядочены, повторная сортировка не нужна.
.hist.ordered:{[b] (all b`ready)&all (1 _ b`lo)>-1 _ b`hi};
.hist.input:{[b]
  f:b where not null b`file;
  slots:b[`slot] where not null b`slot;
  if[(0=count f)&0=count slots;:.sch.raw first b`nm];
  if[count f;a:$[1=count f;get first f`file;raze get each f`file]];
  if[count slots;
    mem:$[1=count slots;.hist.memory first slots;raze .hist.memory slots];
    a:$[count f;a,mem;mem]];
  if[.hist.ordered b where not null b`lo;:a];
  .io.norm[first b`nm;first b`secid;a]
  };
/ Проверки до появления признака незавершённой записи. Для свечей
/ равный приоритет допустим. У статистики конфликт возможен между
/ окнами или с существующей частью. Пустую базу повторно не читаем.
.hist.checkBlocks:{[b]
  nm:first b`nm;
  if[nm in .sch.candles;:1b];
  s:first b`secid;
  ix:.db.slices[nm;s];
  if[nm in .cfg.segmented;ix:ix where (first b`ym)=.db.parts[`ym]ix];
  if[(0=count ix)&.hist.ordered b;:1b];
  a:.hist.input b;
  if[count ix;.io.preflight[nm;s;a]];
  1b
  };
/ Подтверждённое число входных строк само по себе не доказывает полноту.
/ Повтор ключа нельзя использовать вместо отсутствующего ключа. Для
/ упорядоченных блоков с уникальными строками достаточно их метаданных.
.hist.protect:{[r]
  if[0=r`received;:1b];
  nm:r`nm;s:r`secid;
  b:.hist.blocks;
  b:b where (nm=b`nm)&s=b`secid;
  if[(r`received)=sum b`size;
    if[.hist.ordered b;:1b];
    g:group b`ym;
    j:0;n:0j;
    do[count g;
      n+:count .hist.input b (value g)j;
      j+:1];
    if[n=r`received;:1b]];
  / Доказан повтор внутри окна или между окнами. Допустимая замена
  / сохраняет все прежние ключи диапазона, включая составные ключи.
  k:.sch.defs[nm]`k;
  ix:.db.partsFor[nm;s;r`lo;r`hi];
  j:0;
  do[count ix;
    p:ix j;
    known:first .hist.lookup[nm;p;s;r`lo;r`hi];
    if[count known;
      part:b where (.db.parts[`ym]p)=b`ym;
      .sch.must[0<count part;"duplicate keys with missing rows in replacement"];
      rows:.hist.input part;
      .sch.must[all ((.sch.project[rows;k])?known)<count rows;"duplicate keys with missing rows in replacement"]];
    j+:1];
  1b
  };
.hist.preflight:{[]
  .hist.start[];
  .sch.must[all .hist.spans`done;"incomplete replacement series"];
  if[count .hist.spans;.hist.protect each .hist.spans];
  b:.hist.blocks;
  g:group .sch.project[b;`nm`secid`ym];
  j:0;
  do[count g;
    .hist.checkBlocks b (value g)j;
    j+:1];
  .hist.failed::0b;
  1b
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
  / Служебные поправки прежних свечей не расширяют область расчёта.
  / Для счётчика изменённых ключей оставляем все физические изменения.
  net:count rows;
  if[5<count delta;
    if[net>count delta 5;
      rows:rows except delta 5;
      edits-:count delta 5]];
  kind:$[(count rows)=count gone;`cut;(count rows)=adds;`add;(count rows)=edits;`edit;`mix];
  fs:$[adds+count gone;d`raw;delta 3];
  deep:(0<count gone)|.io.deep[nm;tip;rows];
  if[(nm in .sch.candles)&fs~enlist `ingest_priority;deep:0b];
  hi:1+max rows tm;
  if[deep;
    if[.hist.suffix[nm;s;tip;span;rows];deep:0b;hi:first span`hi]];
  ev:.ctl.empty upsert (nm;s;min rows tm;deep;net;hi;kind;fs;.io.labels[k;rows]);
  (delta;z 1;ev)
  };
/ При сдвиге позиций сначала применяем правки к старым позициям.
/ После единственной перестановки к прежним смещениям уже не обращаемся.
.hist.rewrite:{[nm;i;steps]
  d:.sch.defs nm;
  m:.db.parts[`cnt]i;
  rm:raze {x 1} each steps;
  add:raze {x[0;0]} each steps;
  if[(0=m)&.ctl.initial&(nm in .io.directTables)&0<count add;
    :.io.initialStore[i;add]];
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
  .io.mergeMany[nm;i;steps];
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
  net:sum t`n;
  if[(first t`nm) in .sch.candles;
    active:where not {x~enlist `ingest_priority} each t`fields;
    if[count active;t:t active]];
  kinds:distinct t`kind;
  kd:$[1=count kinds;first kinds;`mix];
  fs:distinct raze t`fields;
  lab:distinct raze t`labels;
  .ctl.empty upsert (first t`nm;first t`secid;min t`lo;any t`deep;net;max t`hi;kd;fs;lab)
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
    if[0=count span;ev,:.ctl.event .io.writeNorm[nm;s;t;tip]];
    if[count span;
      i:.db.locate[nm;s;first b`ym];
      step:.hist.change[nm;i;s;span;t;tip];
      if[count step 2;
        .hist.merge[nm;i;enlist step];
        ev,:step 2]];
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
    splitMonth:nm in .cfg.segmented;
    if[not splitMonth;ev,:.hist.common batch];
    if[splitMonth;
      bySec:group batch`secid;
      k:0;
      do[count bySec;
        ev,:.hist.series batch (value bySec)k;
        k+:1]];
    j+:1];
  ev
  };
