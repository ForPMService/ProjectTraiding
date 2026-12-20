/ В одном вызове принимается диапазон одного инструмента. Порядок прихода произвольный.
/ На равной версии в одной порции допускается только точный повтор.
.io.norm:{[nm;s;t]
  .sch.validate[nm;t];
  .sch.must[(-11h=type s)&not null s;"invalid instrument"];
  .sch.must[all s=t`secid;"one instrument per batch"];
  if[0=count t;:t];
  d:.sch.defs nm;
  k:d`k;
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
.io.lastKeys:{[nm;s]
  d:.sch.defs nm;
  k:d`k;
  if[3=count k;:.db.range[nm;s;k;0Np;0Np]];
  ix:.db.slices[nm;s];
  if[0=count ix;:.sch.project[d`full;k]];
  a:.db.fetch[last ix;k];
  -1#a where s=a`secid
  };
.io.deep:{[nm;old;t]
  if[(0=count t)|0=count old;:0b];
  d:.sch.defs nm;
  k:d`k;
  tm:d`clock;
  if[2=count k;:(min t tm)<last old tm];
  f:last k;
  forIds:distinct t f;
  j:0;
  do[count forIds;
    a:forIds j;
    before:(old tm) where a=old f;
    if[count before;if[(min (t tm) where a=t f)<max before;:1b]];
    j+:1];
  0b
  };
.io.diff:{[nm;part;t]
  d:.sch.defs nm;
  k:d`k;
  v:d`ver;
  if[0=.db.parts[`cnt]part;:t];
  old:.db.fetch[part;k];
  if[(nm in .cfg.segmented)&(last old k 1)<first t k 1;:t];
  pos:old?.sch.project[t;k];
  ix:where pos<count old;
  if[0=count ix;:t];
  known:(.db.fetch[part;d`raw])pos ix;
  fresh:t ix;
  takeIt:(count t)#1b;
  equal:where (known v)=fresh v;
  takeIt[ix where (known v)>fresh v]:0b;
  if[count equal;
    / Уникальные ключи уже выровнены. Find различает близкие значения float без допуска Match.
    dupe:(til count equal)=(known equal)?fresh equal;
    if[not nm in .sch.candles;.sch.must[all dupe;"conflicting source version"]];
    takeIt[ix equal where dupe]:0b];
  t where takeIt
  };
.io.rowCount:{[i;n] p:.db.parts;p[i;`cnt]:n;.db.parts::p;1b};
.io.store:{[i;t]
  p:.db.file[(.db.path i),"/"];
  p set .Q.en[.db.root;t];
  .io.rowCount[i;count t]
  };
.io.merge:{[nm;i;t]
  d:.sch.defs nm;
  a:.sch.pack[nm;t];
  n:.db.parts[`cnt]i;
  if[0=n;:.io.store[i;a]];
  if[(nm in .cfg.segmented)&not "*" in value d`types;
    tm:d`clock;
    if[(last .db.getCol[i;tm])<first t tm;
      (.db.file .db.path i) upsert .Q.en[.db.root;a];
      :.io.rowCount[i;n+count t]]];
  old:.db.fetch[i;cols d`full];
  k:d`k;
  keep:where not (.sch.project[old;k]) in .sch.project[t;k];
  .io.store[i;k xasc (old keep),a]
  };
.io.writeAgainst:{[nm;s;t;baseline]
  a:.io.norm[nm;s;t];
  if[0=count a;:()];
  old:$[98h=type baseline;baseline;.io.lastKeys[nm;s]];
  g:.io.slices[nm;s;a];
  todo:();j:0;
  do[count g;
    p:g[j;0];
    add:.io.diff[nm;p;g[j;1]];
    if[count add;todo,:enlist (p;add)];
    j+:1];
  if[0=count todo;:()];
  rows:raze todo[;1];
  deep:.io.deep[nm;old;rows];
  if[not .db.busy;.db.mark 1b];
  j:0;
  do[count todo;
    .io.merge[nm;todo[j;0];todo[j;1]];
    j+:1];
  (nm;s;min rows .sch.defs[nm]`clock;deep;count rows)
  };
.io.write:{[nm;s;t] .io.writeAgainst[nm;s;t;()]}
/ Удаление [a,b). Если диапазон простирается до последней записи, это срез головы.
/ Удаление всего непустого ряда очищает производные во всей базе.
.io.remove:{[nm;s;a;b]
  d:.sch.spec nm;
  .sch.must[(-12h=type a)&(-12h=type b)&a<b;"expected UTC timestamps [a,b)"];
  k:d`k;
  tm:d`clock;
  ks:.db.range[nm;s;k;0Np;0Np];
  mask:((ks tm)>=a)&(ks tm)<b;
  if[not any mask;:()];
  deep:(all mask)|any (ks tm)>=b;
  if[3=count k;
    f:last k;
    deep:0b;
    ids:distinct (ks f) where mask;
    j:0;
    do[count ids;
      loc:where (ks f)=ids j;
      deep:deep|(all mask loc)|any (ks tm)[loc]>=b;
      j+:1]];
  ix:.db.slices[nm;s];
  if[not .db.busy;.db.mark 1b];
  j:0;
  do[count ix;
    p:ix j;
    r:.db.fetch[p;`secid,tm];
    gone:(s=r`secid)&((r tm)>=a)&(r tm)<b;
    if[any gone;
      retained:(.db.fetch[p;cols d`full]) where not gone;
      .io.store[p;retained]];
    j+:1];
  (nm;s;min (ks tm) where mask;deep;sum mask)
  };
/ При глобальной очистке переписываются только столбцы признаков.
.io.clear:{[groups]
  p:.db.parts;
  ix:where (p[`nm] in .sch.candles)&p[`cnt]>0;
  j:0;
  do[count ix;
    i:ix j;
    nm:p[`nm]i;
    n:p[`cnt]i;
    cs:.sch.owned[nm;groups];
    z:.sch.defs[nm]`types;
    b:0;
    do[count cs;
      c:cs b;
      (.db.col[i;c]) set n#(z c)$();
      b+:1];
    j+:1];
  1b
  };

/ Запись по ключу свечи. Сдвиг строки в общей таблице не сдвигает чужой результат.
/ Изменяются только поля владельца и только фактически отличающиеся элементы.
.io.patch:{[i;f;ix;v]
  path:.db.col[i;f];
  old:(get path)ix;
  if[old~v;:0];
  j:where not old=v;
  if[count j;@[path;ix j;:;v j]];
  count j
  };
.io.publish:{[s;sc;grp;tm;out;lo]
  nm:.sch.byScale sc;
  cs:.sch.owned[nm;grp];
  .sch.must[(count[cs]=count key out)&all cs in key out;"graph output set mismatch"];
  .sch.must[all (count tm)=count each out cs;"graph output size mismatch"];
  parts:.db.slices[nm;s];
  if[not null lo;tmix:where tm>=lo;if[0=count tmix;:0]];
  if[0=count tm;:0];
  start:$[null lo;first tm;lo|first tm];
  if[nm in .cfg.segmented;parts:parts where (.db.parts[`ym]parts)>=.db.month start];
  types:.sch.defs[nm]`types;
  j:0;done:0;changed:0;
  do[count parts;
    i:parts j;
    at:.db.getCol[i;`begin];
    mask:at>=start;
    if[not nm in .cfg.segmented;mask:mask&s=.db.getCol[i;`secid]];
    ix:where mask;
    if[count ix;
      ids:tm?at ix;
      .sch.must[all ids<count tm;"missing output timestamp"];
      done+:count ix;
      k:0;
      do[count cs;
        f:cs k;
        v:.sch.cast[types f;(out f)ids];
        changed+:.io.patch[i;f;ix;v];
        k+:1]];
    j+:1];
  .sch.must[done=sum tm>=start;"output rows changed"];
  changed
  };
