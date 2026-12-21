/ Счётчики относятся к логическим операциям, байты файловой системы не оценивают.
.io.resetStats:{[]
  .io.readNs::0j;.io.readRows::0j;.io.readCols::0j;.io.rewrites::0j;.io.rewriteRows::0j;
  .io.appendRows::0j;.io.sourceCells::0j;.io.same::0j;.io.weaker::0j;
  .io.compared::0j;.io.changed::0j;.io.newParts::0j;
  .io.firstRows::0j;.io.blankCells::0j;
  .io.warmTextChecks::0j;.io.directColumnSets::0j;.io.directCells::0j;
  .io.directAppends::0j;.io.skippedBegin::0j;.io.exactEdits::0j;
  .io.textAppendRows::0j;.io.mixedStores::0j;.io.plainStores::0j;
  .io.emptiedParts::0j;.io.refilledParts::0j;.io.laterAtConfirm::0j;
  1b
  };
.io.resetStats[];
.io.stats:{[]
  `readRows`readCols`rewrites`rewriteRows`appendRows`sourceCells`same`weaker`compared`changed`newParts`firstRows`blankCells`readNs`warmTextChecks`directColumnSets`directCells`directAppends`skippedBegin`exactEdits`textAppendRows`mixedStores`plainStores`emptiedParts`refilledParts`laterAtConfirm!(.io.readRows;.io.readCols;.io.rewrites;.io.rewriteRows;.io.appendRows;.io.sourceCells;.io.same;.io.weaker;.io.compared;.io.changed;.io.newParts;.io.firstRows;.io.blankCells;.io.readNs;.io.warmTextChecks;.io.directColumnSets;.io.directCells;.io.directAppends;.io.skippedBegin;.io.exactEdits;.io.textAppendRows;.io.mixedStores;.io.plainStores;.io.emptiedParts;.io.refilledParts;.io.laterAtConfirm)
  };
.io.detail:`hi`kind`fields`labels!(0Np;`;`symbol$();`symbol$());
/ В одном вызове принимается диапазон одного инструмента. Порядок прихода произвольный.
/ На равной версии в одной порции допускается только точный повтор.
.io.norm:{[nm;s;t]
  .sch.validate[nm;t];
  .sch.must[(-11h=type s)&not null s;"invalid instrument"];
  .sch.must[all s=t`secid;"one instrument per batch"];
  if[0=count t;:t];
  d:.sch.defs nm;
  k:d`k;
  if[2=count k;times:t d`clock;if[all (1 _ times)>-1 _ times;:t]];
  a:(k,d`ver) xasc distinct t;
  .sch.must[(count a)=count distinct .sch.project[a;k,d`ver];"conflicting duplicate in batch"];
  ix:asc (count[a]-1)-where differ reverse .sch.project[a;k];
  a ix
  };
.io.slices:{[nm;s;t]
  d:.sch.defs nm;
  if[not nm in .cfg.segmented;:enlist (.db.locate[nm;`;0Nm];t)];
  g:group .db.month t d`clock;
  a:();i:0;
  do[count g;
    m:(key g)i;
    a,:enlist (.db.locate[nm;s;m];t g m);
    i+:1];
  a
  };
/ В памяти только последнее время для каждого третьего ключа, без рядов метрик.
.io.tips:([]nm:`symbol$();secid:`symbol$();latest:());
.io.tipIndex:{[nm;s]
  t:.io.tips;
  where (nm=t`nm)&s=t`secid
  };
/ После перестройки общей части физические позиции изменились у нескольких рядов.
.io.forgetTips:{[i]
  nm:.db.parts[`nm]i;
  if[3<>count .sch.defs[nm]`k;:1b];
  t:.io.tips;
  hit:nm=t`nm;
  if[nm in .cfg.segmented;hit:hit&(.db.parts[`sid]i)=t`secid];
  if[any hit;.io.tips::t where not hit];
  1b
  };
.io.remember:{[nm;s;k]
  a:.io.tips;
  ix:.io.tipIndex[nm;s];
  if[0=count k;
    if[count ix;.io.tips::a (til count a) except ix];
    :k];
  $[count ix;a[first ix;`latest]:k;a:a upsert (nm;s;k)];
  .io.tips::a;
  k
  };
.io.trim:{[k;t]
  if[0=count t;:t];
  g:group t last k;
  t last each value g
  };
.io.lastKeys:{[nm;s]
  d:.sch.defs nm;
  k:d`k;
  if[3=count k;
    ix:.io.tipIndex[nm;s];
    if[count ix;:.io.tips[first ix;`latest]];
    :.io.remember[nm;s;.io.trim[k;.db.range[nm;s;k;0Np;0Np]]]];
  val:.db.lastTime[nm;s];
  if[null val;:.sch.project[d`full;k]];
  flip k!(enlist s;enlist val)
  };
.io.deep:{[nm;old;t]
  if[(0=count t)|0=count old;:0b];
  d:.sch.defs nm;
  k:d`k;
  tm:d`clock;
  if[2=count k;:(min t tm)<last old tm];
  f:last k;
  any (t tm)<((old f)!old tm)t f
  };
.io.labels:{[k;t]
  if[2=count k;:`symbol$()];
  a:distinct t last k;
  $[10h=type a;`$'string a;a]
  };
/ У чисел с плавающей точкой find различает точные значения, в отличие от сравнения с допуском.
.io.neq:{[x;y]
  if[(type x) in 0 8 9h;:(x?x)<>x?y];
  x<>y
  };
/ Полный ключ ищется в пересекающемся промежутке. Последовательная допись
/ не требует чтения старых исходных значений или столбцов признаков.
.io.diff:{[nm;part;t]
  d:.sch.defs nm;
  k:d`k;
  tm:d`clock;
  added:(t;0#t;`long$();`symbol$();1b);
  if[0=.db.parts[`cnt]part;:added];
  if[2=count k;
    edge:.db.lastTime[nm;first t`secid];
    if[(not null edge)&edge<first t tm;
      .io.skippedBegin::.io.skippedBegin+1;
      :added]];
  seg:nm in .cfg.segmented;
  pos:.db.positions[part;first t`secid];
  if[(not seg)&0=count pos;:added];
  clock:.db.getCol[part;tm];
  tip:$[seg;last clock;clock last pos];
  if[tip<first t tm;:added];
  if[not seg;clock:clock pos];
  a:clock binr first t tm;
  b:1+clock bin last t tm;
  loc:a+til b-a;
  at:$[seg;loc;pos loc];
  if[0=count at;:(t;0#t;`long$();`symbol$();0b)];
  keyNames:1 _ k;
  known:enlist[tm]!enlist clock loc;
  if[3=count k;f:last k;known[f]:(.db.getCol[part;f])at];
  hit:(flip known)?.sch.project[t;keyNames];
  ix:where hit<count at;
  add:t where hit=count at;
  ordered:$[count add;tip<first add tm;1b];
  if[(3=count k)&0<count add;
    if[tip=first add tm;ordered:(last known f)<first add f]];
  if[0=count ix;:(add;0#t;`long$();`symbol$();ordered)];
  at:at hit ix;
  .io.edits[nm;part;t ix;at;add;ordered]
  };
.io.edits:{[nm;part;incoming;at;add;ordered]
  d:.sch.defs nm;
  k:d`k;
  v:d`ver;
  oldVer:(.db.getCol[part;v])at;
  newVer:incoming v;
  valid:where newVer>=oldVer;
  .io.weaker::.io.weaker+(count at)-count valid;
  if[0=count valid;:(add;0#incoming;`long$();`symbol$();ordered)];
  at:at valid;
  fresh:incoming valid;
  eq:oldVer[valid]=newVer valid;
  known:(flip .sch.project[fresh;k]);
  known[v]:oldVer valid;
  cs:(d`raw) except k,v;
  known:known,cs!{[p;at;f] (.db.getCol[p;f])at}[part;at;] each cs;
  / Ключи уникальны, сравнение таблиц через find остаётся точным и для повторов значений.
  same:(til count fresh)=(flip known)?.sch.project[fresh;key known];
  if[not nm in .sch.candles;.sch.must[all (not eq)|same;"conflicting source version"]];
  .io.same::.io.same+sum same;
  changed:where not same;
  if[0=count changed;:(add;0#incoming;`long$();`symbol$();ordered)];
  changedCols:v,cs;
  changedCols:changedCols where {[x;y;col] any .io.neq[x col;y col]}[known;fresh;] each changedCols;
  (add;fresh changed;at changed;changedCols;ordered)
  };
.io.rowCount:{[i;n] .db.rowCount[i;n]};
/ Для каждого графа известен первый ещё пустой физический индекс части.
/ При перестройке части информация сбрасывается, при дописи помечается новый блок.
.io.blanks:(`long$())!();
.io.fresh:{[i;groups;start]
  b:.io.blanks;
  x:$[i in key b;b i;4#0W];
  idx:.sch.groups?groups;
  x[idx]:start;
  b[i]:x;
  .io.blanks::b;
  1b
  };
/ Вложенные строки безопасно дописываются только при общей типизации.
/ Смешанные текстовые значения и пустой байтовый вектор сохраняются через set.
.io.allText:`long$();
.io.mixedText:`long$();
.io.textOnly:{[t;cs] all {[t;c] all 10h=type each t c}[t;] each cs};
.io.setText:{[i;t;cs]
  if[i in .io.allText;.io.allText::.io.allText except enlist i];
  if[i in .io.mixedText;.io.mixedText::.io.mixedText except enlist i];
  if[0=count t;:0b];
  safe:.io.textOnly[t;cs];
  $[safe;.io.allText::.io.allText,i;.io.mixedText::.io.mixedText,i];
  safe
  };
.io.canAppendText:{[i;cs]
  if[i in .io.allText;:1b];
  if[i in .io.mixedText;:0b];
  / После старта читаются один раз только вложенные поля данной части.
  .io.warmTextChecks::.io.warmTextChecks+1;
  .io.setText[i;.db.fetch[i;cs];cs]
  };
/ Ускорение только внутри текущего вызова. Номер и позиция относятся к его дописи.
.io.release:{[]
  .io.acceptedRows::(`symbol$())!();
  1b
  };
.io.release[];
.io.directTables:.sch.byScale `m1`m5;
.io.accepted:{[nm;s;lo]
  if[(not nm in .io.directTables)|not s in key .io.acceptedRows;:()];
  r:.io.acceptedRows s;
  if[nm<>.db.parts[`nm]first r;:()];
  if[(first r[2;`begin])<>lo;:()];
  if[(.db.parts[`cnt]r 0)<>(r 1)+count r 2;:()];
  r 2
  };
.io.resetParts:{[]
  .io.release[];
  .io.tips::0#.io.tips;
  .io.blanks::(`long$())!();
  .io.allText::`long$();
  .io.mixedText::`long$();
  .io.fullGroups::`symbol$();
  .io.pending::();
  .io.emptied::`long$();
  1b
  };
.io.emptied:`long$();
.io.store:{[i;t]
  p:.db.partDir i;
  p set .Q.en[.db.root;t];
  nm:.db.parts[`nm]i;
  .db.reindex[nm];
  .db.dropTips[i];
  .io.forgetTips[i];
  strings:.sch.defs[nm]`strings;
  if[count strings;
    safe:.io.setText[i;t;strings];
    if[count t;$[safe;.io.plainStores::.io.plainStores+1;.io.mixedStores::.io.mixedStores+1]]];
  if[(0=count t)&0<.db.parts[`cnt]i;
    .io.emptied::.io.emptied,i;
    .io.emptiedParts::.io.emptiedParts+1];
  if[(0<count t)&i in .io.emptied;
    .io.emptied::.io.emptied except enlist i;
    .io.refilledParts::.io.refilledParts+1];
  if[nm in .sch.candles;
    $[count t;
      .io.fresh[i;.sch.groups;$[.db.parts[`cnt]i;0W;0j]];
      if[i in key .io.blanks;.io.blanks::(enlist i) _ .io.blanks]]];
  $[.db.parts[`cnt]i;
    [.io.rewrites::.io.rewrites+1;.io.rewriteRows::.io.rewriteRows+count t];
    [.io.newParts::.io.newParts+1;.io.firstRows::.io.firstRows+count t]];
  .io.rowCount[i;count t]
  };
.io.patch:{[i;f;ix;v]
  path:.db.col[i;f];
  .db.colGet+:1;
  old:(get path)ix;
  j:where .io.neq[old;v];
  if[count j;@[path;ix j;:;v j]];
  count j
  };
/ Вставка внутрь уже упорядоченного двухчастного ряда. Для общей части
/ номера строк инструмента переводятся в физические позиции. Чужие ряды
/ не сортируются. Для составных ключей порядок включает метку наблюдения.
.io.insert:{[nm;i;old;block]
  d:.sch.defs nm;
  if[3=count d`k;:(d`k) xasc old,block];
  tm:d`clock;
  seg:nm in .cfg.segmented;
  pos:.db.positions[i;first block`secid];
  clock:(old tm)pos;
  if[seg;if[(last block tm)<first clock;:block,old]];
  n:count old;
  dst:clock binr block tm;
  if[not seg;dst:(pos,n)dst];
  dst+:til count block;
  seq:til n+count block;
  ix:seq;
  ix[dst]:n+til count block;
  ix[seq except dst]:til n;
  (old,block)ix
  };
.io.merge:{[nm;i;delta]
  d:.sch.defs nm;
  add:delta 0; edits:delta 1; whereOld:delta 2; fs:delta 3; ordered:delta 4;
  n:.db.parts[`cnt]i;
  if[(0<count edits)&0=count fs;'"empty changed fields"];
  if[0=n;
    .io.store[i;.sch.pack[nm;add]];
    if[(0<count add)&2=count d`k;
      sid:first add`secid;
      if[i=last .db.slices[nm;sid];.db.setTip[nm;sid;last add d`clock]]];
    :1b];
  / Редкие правки вложенных строк и вставки внутрь ряда требуют сборки части.
  / Для замещения сохраняются все прежние признаки остальных графов.
  strings:d`strings;
  slow:(not ordered)|any fs in strings;
  if[(not slow)&(0<count add)&0<count strings;
    slow:not .io.textOnly[add;strings];
    if[not slow;slow:not .io.canAppendText[i;strings]]];
  if[slow;
    old:.db.fetch[i;cols d`full];
    j:0;
    do[count fs;
      f:fs j;
      patch:where .io.neq[old[whereOld;f];edits f];
      old[whereOld patch;f]:(edits f)patch;
      .io.sourceCells::.io.sourceCells+count patch;
      j+:1];
    if[count add;
      block:.sch.pack[nm;add];
      old:$[ordered;old,block;.io.insert[nm;i;old;block]]];
    :.io.store[i;old]];
  j:0;
  do[count fs;
    f:fs j;
    / Для одной строки .io.edits уже выделила ровно отличающиеся поля.
    $[1=count whereOld;
      [@[.db.col[i;f];whereOld;:;edits f];
       .io.sourceCells::.io.sourceCells+1;
       .io.exactEdits::.io.exactEdits+1];
      .io.sourceCells::.io.sourceCells+.io.patch[i;f;whereOld;edits f]];
    j+:1];
  if[count add;
    block:.sch.pack[nm;add];
    simple:2=count d`k;
    if[simple;edge:.db.lastTime[nm;first add`secid]];
    (.db.partFile i) upsert .Q.en[.db.root;block];
    if[nm in .sch.candles;
      start:$[i in key .io.blanks;n&.io.blanks i;n];
      .io.fresh[i;.sch.groups;start]];
    .db.extend[nm;first add`secid;n;count add];
    .io.appendRows::.io.appendRows+count add;
    if[count strings;.io.textAppendRows::.io.textAppendRows+count add];
    .io.rowCount[i;n+count add];
    if[simple;.db.setTip[nm;first add`secid;edge|last add d`clock]]];
  1b
  };
.io.writeAgainst:{[nm;s;t;baseline] .io.writeNorm[nm;s;.io.norm[nm;s;t];baseline]};
.io.writeNorm:{[nm;s;a;baseline]
  if[0=count a;:()];
  d:.sch.defs nm;
  k:d`k;
  tm:d`clock;
  old:$[98h=type baseline;baseline;.io.lastKeys[nm;s]];
  g:.io.slices[nm;s;a];
  todo:(); rows:(); changed:`symbol$(); adds:0; j:0;
  do[count g;
    p:g[j;0];
    delta:.io.diff[nm;p;g[j;1]];
    if[(0<count delta 0)|0<count delta 1;
      todo,:enlist (p;delta);
      changed:changed union delta 3;
      adds+:count delta 0;
      rows,:enlist .sch.project[delta 0;k];
      rows,:enlist .sch.project[delta 1;k]];
    j+:1];
  if[0=count todo;:()];
  rows:raze rows;
  deep:.io.deep[nm;old;rows];
  kind:$[0=adds;`edit;adds=count rows;`add;`mix];
  if[adds;changed:d`raw];
  .io.detail::`hi`kind`fields`labels!(1+max rows tm;kind;changed;.io.labels[k;rows]);
  if[3=count k;
    priorRows:.io.lastKeys[nm;s];
    latest:.io.trim[k;k xasc priorRows,rows]];
  if[not .db.busy;.db.mark 1b];
  j:0;
  do[count todo;
    .io.merge[nm;todo[j;0];todo[j;1]];
    j+:1];
  if[3=count k;.io.remember[nm;s;latest]];
  if[(nm in .io.directTables)&(98h<>type baseline)&(1=count todo)&(not deep)&kind=`add;
    p:todo[0;0];
    add:todo[0;1;0];
    accepted:.io.acceptedRows;
    accepted[s]:(p;(.db.parts[`cnt]p)-count add;add);
    .io.acceptedRows::accepted];
  (nm;s;min rows tm;deep;count rows)
  };
.io.write:{[nm;s;t] .io.writeAgainst[nm;s;t;()]};
/ Проверка наличия предыстории до замены. Для составного ключа нужны
/ более ранние значения каждой затронутой метрики, поиск идёт с ранних частей.
.io.hasEarlier:{[nm;s;lo]
  ix:.db.slices[nm;s];
  if[0=count ix;:0b];
  i:first ix;
  pos:$[nm in .cfg.segmented;0;first .db.positions[i;s]];
  if[null pos;:0b];
  ((.db.getCol[i;.sch.defs[nm]`clock])pos)<lo
  };
.io.hasEarlierFor:{[nm;s;lo;labels]
  d:.sch.defs nm;
  if[2=count d`k;:.io.hasEarlier[nm;s;lo]];
  ix:.db.partsFor[nm;s;0Np;lo];
  seg:nm in .cfg.segmented;
  needed:distinct labels;
  j:0;
  do[count ix;
    if[0=count needed;:1b];
    i:ix j;
    pos:.db.positions[i;s];
    clock:(.db.getCol[i;d`clock])pos;
    n:clock binr lo;
    if[n;
      at:$[seg;til n;n#pos];
      needed:needed except (.db.getCol[i;last d`k])at];
    j+:1];
  0=count needed
  };
/ Для обычного ключа достаточно границ ряда и ключей внутри удаления.
.io.cutSimple:{[nm;s;ks;mask]
  if[any (1 _ not mask)&-1 _ mask;:1b];
  tm:.sch.defs[nm]`clock;
  if[(last (.io.lastKeys[nm;s])tm)>last (ks tm) where mask;:1b];
  not .io.hasEarlier[nm;s;first (ks tm) where mask]
  };
/ По третьему ключу достаточно промежутка удаления, его предыдущей границы и вершин.
.io.cutWindow:{[nm;s;ks;mask]
  d:.sch.defs nm;
  f:last d`k;tm:d`clock;
  ids:ks f;
  labels:distinct ids where mask;
  tip:.io.lastKeys[nm;s];
  lastBy:(tip f)!tip tm;
  j:0;
  do[count labels;
    lab:labels j;
    at:where ids=lab;
    submask:mask at;
    if[any (1 _ not submask)&-1 _ submask;:1b];
    removed:(ks tm)at where submask;
    if[(lastBy lab)>last removed;:1b];
    if[not .io.hasEarlierFor[nm;s;first removed;enlist lab];:1b];
    j+:1];
  0b
  };
.io.shrink:{[i;d;gone]
  n:.db.parts[`cnt]i;
  / Список gone состоит только из проверенных и уже существующих ключей.
  if[n=count gone;:.io.store[i;d`full]];
  k:d`k;
  r:.db.fetch[i;k];
  keep:where not r in gone;
  .sch.must[(count gone)=n-count keep;"delete key mismatch"];
  names:cols d`full;
  cs:names except k;
  v:flip r keep;
  v:v,cs!{[p;pos;f] (.db.getCol[p;f])pos}[i;keep;] each cs;
  .io.store[i;flip names!v names]
  };
.io.removeSelected:{[nm;s;rmKeys;complete]
  d:.sch.spec nm;
  if[0=count rmKeys;:()];
  k:d`k;
  tm:d`clock;
  if[12h=type rmKeys;
    .sch.must[2=count k;"expected full source key"];
    rmKeys:flip k!((count rmKeys)#s;rmKeys)];
  .sch.must[(98h=type rmKeys)&all k in cols rmKeys;"expected full source key"];
  rmKeys:.sch.project[rmKeys;k];
  .sch.must[all s=rmKeys`secid;"one instrument per deletion"];
  ks:$[complete;rmKeys;.db.range[nm;s;k;min rmKeys tm;1+max rmKeys tm]];
  mask:$[complete;(count ks)#1b;ks in rmKeys];
  if[not any mask;:()];
  gone:ks where mask;
  lo:min gone tm; hi:1+max gone tm;
  deep:$[2=count k;.io.cutSimple[nm;s;ks;mask];.io.cutWindow[nm;s;ks;mask]];
  ix:.db.partsFor[nm;s;lo;hi];
  .io.detail::`hi`kind`fields`labels!(hi;`cut;d`raw;.io.labels[k;gone]);
  if[not .db.busy;.db.mark 1b];
  seg:nm in .cfg.segmented;
  if[seg;months:.db.month gone tm];
  j:0;
  do[count ix;
    p:ix j;
    local:$[seg;gone where months=.db.parts[`ym]p;gone];
    if[count local;.io.shrink[p;d;local]];
    j+:1];
  (nm;s;lo;deep;count gone)
  };
.io.removeKeys:{[nm;s;rmKeys] .io.removeSelected[nm;s;rmKeys;0b]};
.io.remove:{[nm;s;a;b]
  d:.sch.spec nm;
  .sch.must[(-12h=type a)&(-12h=type b)&a<b;"expected UTC timestamps [a,b)"];
  .io.removeSelected[nm;s;.db.range[nm;s;d`k;a;b];1b]
  };
/ При полном проходе M1 и M5 каждый столбец одной части принадлежит одному
/ инструменту. Отключённые поля очищаются сразу. У остальных проверяется
/ полнота ключей и столбцов до записи готового вектора, включая все NULL.
.io.fullGroups:`symbol$();
.io.pending:();
.io.blankPart:{[i;nm;n;groups]
  cs:.sch.owned[nm;groups];
  z:.sch.defs[nm]`types;
  b:0;
  do[count cs;
    c:cs b;
    (.db.col[i;c]) set n#(z c)$();
    b+:1];
  if[count cs;.io.fresh[i;groups;0j]];
  1b
  };
.io.startFull:{[groups;run]
  p:.db.parts;
  .io.fullGroups::groups inter run;
  remain:.sch.groups!(count .sch.groups)#enlist (count p)#0b;
  ix:where (p[`nm] in .sch.candles)&p[`cnt]>0;
  j:0;
  do[count ix;
    i:ix j;
    nm:p[`nm]i;
    direct:`symbol$();
    if[nm in .cfg.segmented;
      direct:.io.fullGroups inter distinct value .sch.defs[nm]`owners;
      if[count direct;remain[direct;i]:1b]];
    blank:groups except direct;
    if[count blank;.io.blankPart[i;nm;p[`cnt]i;blank]];
    j+:1];
  .io.pending::remain;
  1b
  };
.io.endFull:{[]
  .sch.must[not any raze value .io.pending;"full calculation missed a part"];
  .io.pending::();
  .io.fullGroups::`symbol$();
  1b
  };
.io.clear:{[groups] .io.startFull[groups;`symbol$()];.io.endFull[]};
.io.publishFull:{[grp;i;tm;out;ids]
  nm:.db.parts[`nm]i;
  .sch.must[.io.pending[grp;i];"unexpected full publication"];
  .sch.must[(count ids)=.db.parts[`cnt]i;"incomplete full rows"];
  cs:key out;
  .sch.must[(count cs)=count .sch.owned[nm;grp];"incomplete full fields"];
  .sch.must[(tm ids)~.db.getCol[i;`begin];"full output keys changed"];
  types:.sch.defs[nm]`types;
  changed:0j;j:0;
  do[count cs;
    f:cs j;
    v:.sch.cast[types f;(out f)ids];
    (.db.col[i;f]) set v;
    changed+:sum not null v;
    j+:1];
  .io.pending[grp;i]:0b;
  .io.fresh[i;enlist grp;0W];
  .io.directColumnSets::.io.directColumnSets+count cs;
  .io.directCells::.io.directCells+(count ids)*count cs;
  .io.changed::.io.changed+changed;
  changed
  };
.io.indexFor:{[s;grp;i;nm;times]
  if[(grp=`base)&(nm in .io.directTables)&s in key .io.acceptedRows;
    a:.io.acceptedRows s;
    if[(i=first a)&(times~a[2;`begin])&(.db.parts[`cnt]i)=(a 1)+count times;
      .io.directAppends::.io.directAppends+count times;
      :(a 1)+til count times]];
  pos:.db.positions[i;s];
  clock:(.db.getCol[i;`begin])pos;
  at:clock binr times;
  .sch.must[all times=clock at;"output key not found"];
  $[nm in .cfg.segmented;at;pos at]
  };
/ Граф публикует только свои столбцы и те ключи, для которых собирался результат.
/ Сдвиги физических строк в общей части не меняют соответствия инструменту.
.io.publishPart:{[s;grp;i;tm;out;ids]
  nm:.db.parts[`nm]i;
  if[(grp in .io.fullGroups)&nm in .cfg.segmented;:.io.publishFull[grp;i;tm;out;ids]];
  ix:.io.indexFor[s;grp;i;nm;tm ids];
  types:.sch.defs[nm]`types;
  cs:key out;
  fresh:0b;
  if[i in key .io.blanks;fresh:(min ix)>=.io.blanks[i;.sch.groups?grp]];
  changed:0;j:0;
  do[count cs;
    f:cs j;
    v:.sch.cast[types f;(out f)ids];
    $[fresh;
      [nz:where not null v;
       if[count nz;@[.db.col[i;f];ix nz;:;v nz]];
       changed+:count nz];
      changed+:.io.patch[i;f;ix;v]];
    j+:1];
  if[changed;.io.fresh[i;enlist grp;$[fresh;1+max ix;0W]]];
  $[fresh;
    .io.blankCells::.io.blankCells+(count ix)*count cs;
    .io.compared::.io.compared+(count ix)*count cs];
  .io.changed::.io.changed+changed;
  changed
  };
.io.publish:{[s;sc;grp;tm;out;lo]
  nm:.sch.byScale sc;
  cs:key out;
  .sch.must[(0<count cs)&((count cs)=count distinct cs)&all cs in .sch.owned[nm;grp];"graph output set mismatch"];
  .sch.must[all (count tm)=count each out cs;"graph output size mismatch"];
  if[0=count tm;:0];
  .sch.must[(12h=type tm)&not any null tm;"expected timestamp vector"];
  .sch.must[all (1 _ tm)>-1 _ tm;"unordered or duplicate output timestamp"];
  ids:$[null lo;til count tm;where tm>=lo];
  if[0=count ids;:0];
  parts:.db.partsFor[nm;s;tm first ids;1+last tm];
  seg:nm in .cfg.segmented;
  if[seg;months:.db.month tm ids];
  j:0;done:0;changed:0;
  do[count parts;
    i:parts j;
    slice:$[seg;ids where months=.db.parts[`ym]i;ids];
    if[count slice;
      changed+:.io.publishPart[s;grp;i;tm;out;slice];
      done+:count slice];
    j+:1];
  .sch.must[done=count ids;"output rows changed"];
  changed
  };
