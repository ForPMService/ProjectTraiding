/ Только одна база. Идентификатор раздела никогда не зависит от текста тикера.
.require[0<count .cfg.path;"KDBX_DATA is required"];
.require["/"=first .cfg.path;"absolute KDBX_DATA required"];
.db.root:`$(":",.cfg.path);
.db.file:{[tail] `$(":",.cfg.path,"/",tail)};
.db.indexFile:.db.file "catalog";
.db.symFile:.db.file "sym";
.db.definition:.db.file "definition";
.db.parts:([]nm:`symbol$();sid:`symbol$();ym:`month$();rows:`long$());
kdbxGeneration:0j;
.db.changed:{[] .db.indexFile set .db.parts;`kdbxGeneration set kdbxGeneration+1;1b};
.db.create:{[]
  .require[0=count key .db.root;"init requires an empty directory"];
  .db.definition set .reg.fields;
  .db.symFile set `symbol$();
  .db.changed[]
  };
.db.open:{[]
  .require[all `definition`catalog`sym in key .db.root;"not initialized"];
  .require[.reg.fields~get .db.definition;"schema mismatch"];
  `sym set get .db.symFile;
  .db.parts::get .db.indexFile;
  1b
  };
.db.month:{[ts] `month$(ts+.cfg.offset)};
.db.ids:{[name;s]
  a:.db.parts;
  ix:where (name=a`nm)&(0<a`rows);
  if[.reg.t[name;`monthly];ix:ix where s=a[`sid]ix;ix:ix iasc a[`ym]ix];
  ix
  };
.db.id:{[name;s;m]
  a:.db.parts;
  ix:where name=a`nm;
  if[.reg.t[name;`monthly];ix:ix where (s=a[`sid]ix)&m=a[`ym]ix];
  if[count ix;:first ix];
  id:count a;
  if[not .reg.t[name;`monthly];s:`;m:0Nm];
  .db.parts,:enlist (name;s;m;0j);
  id
  };
.db.path:{[id] "parts/",string[id],"/",string .db.parts[`nm]id};
.db.dir:{[id] .db.file .db.path[id],"/"};
.db.unenum:{[v] $[(type v) within 20 76h;value v;v]};
.db.pick:{[id;cs]
  d:.db.dir id;
  t:select from flip cs!d;
  .require[(.db.parts[`rows]id)=count t;"partition length mismatch"];
  flip cs!.db.unenum each value flip t
  };
.db.part:{[id] .db.pick[id;.reg.t[.db.parts[`nm]id;`all]]};
.db.save:{[id;t]
  d:.db.dir id;
  d set .Q.en[.db.root;t];
  .db.parts[id;`rows]:count t;
  1b
  };
.db.slice:{[id;cs;ix]
  d:.db.dir id;
  t:flip cs!d;
  a:t ix;
  flip cs!.db.unenum each value flip a
  };
/ Ряд по инструменту в одном разделе. Общие таблицы могут содержать другие тикеры.
.db.positions:{[id;s]
  if[.reg.t[.db.parts[`nm]id;`monthly];:til .db.parts[`rows]id];
  where s=(.db.pick[id;enlist `secid])`secid
  };
.db.limit:{[ids;n]
  if[n=0;:0#ids];
  k:1+sum (sums .db.parts[`rows]ids)<n;
  (k&count ids)#ids
  };
/ Границы [lo,hi) и число наблюдений слева и справа.
.db.window:{[nm;s;lo;hi;left;right;cs]
  ids:.db.ids[nm;s];
  c:.reg.t[nm;`clock];
  if[.reg.t[nm;`monthly];
    ms:.db.parts[`ym]ids;
    m1:$[lo=-0Wp;-0Wm;lo=0Wp;0Wm;.db.month lo];
    m2:$[hi=0Wp;0Wm;.db.month hi];
    prevIds:reverse .db.limit[reverse ids where ms<m1;left];
    nextIds:.db.limit[ids where ms>m2;right];
    ids:prevIds,(ids where (ms>=m1)&ms<=m2),nextIds];
  out:.tab.pick[.reg.empty nm;cs];
  if[not count ids;:out];
  rev:hi=0Wp;
  if[rev;ids:reverse ids];
  i:0;pre:0j;post:0j;
  while[i<count ids;
    id:ids i;i+:1;
    pos:.db.positions[id;s];
    if[count pos;
      times:((.db.pick[id;enlist c])c)pos;
      a:times binr lo;b:times binr hi;
      l:0|a-left;r:count[times]&b+right;
      if[l<r;
        block:.db.slice[id;cs;pos l+til r-l];
        out:$[rev;block,out;out,block]];
      pre+:a-l;post+:r-b;
      if[rev&(pre>=left)&(a>0);i:count ids];
      if[(not rev)&(post>=right)&(b<count times);i:count ids]]];
  ts:out c;
  a:0|(ts binr lo)-left;
  b:count[out]&(ts binr hi)+right;
  out a+til b-a
  };
.db.read:{[nm;s;lo;hi] .db.window[nm;s;lo;hi;0;0;.reg.t[nm;`all]]};
.db.tail:{[nm;s;n] .db.window[nm;s;0Wp;0Wp;n;0;.reg.t[nm;`all]]};
.db.all:{[name]
  a:.db.parts;
  ids:where (name=a`nm)&0<a`rows;
  if[0=count ids;:.reg.empty name];
  ids:ids iasc a[`ym]ids;
  raze .db.part each ids
  };
/ Исходные столбцы и признаки храним вместе. Актуальный формат создаётся без сжатия и атрибутов.
.db.edit:{[id;nm;ix;t]
  m:.reg.t nm;
  cs:m[`all] except m`keys;
  old:.db.slice[id;cs;ix];
  fs:cs where not (value flip old)~' value flip .tab.pick[t;cs];
  if[not count fs;:0j];
  if[any (m[`types]fs) in "s*";:-1j];
  j:0;
  while[j<count fs;
    f:fs j;j+:1;
    file:.db.file .db.path[id],"/",string f;
    @[file;ix;:;t f]];
  count fs
  };
.db.replace:{[id;nm;s;t]
  allRows:.db.part id;
  idx:where allRows[`secid]=s;
  block:.tab.combine[nm;allRows idx;t];
  if[.reg.t[nm;`monthly];:.db.save[id;block]];
  extra:(count block)-count idx;
  if[extra>0;
    idx,:count[allRows]+til extra;
    allRows,:extra#block];
  allRows[idx]:block;
  .db.save[id;allRows]
  };
/ На упорядоченном входе достаточно сравнения с последним ключом ряда.
.db.append:{[id;fresh]
  if[0=count fresh;:1b];
  file:.db.file .db.path id;
  file upsert .Q.en[.db.root;fresh];
  .db.parts[id;`rows]+:count fresh;
  1b
  };
.db.writeOne:{[nm;s;m;t]
  id:.db.id[nm;s;m];
  if[0=.db.parts[`rows]id;:.db.save[id;t]];
  spec:.reg.t nm;
  clock:spec`clock;
  if[2=count spec`keys;
    lastPos:$[spec`monthly;.db.parts[id;`rows]-1;last .db.positions[id;s]];
    if[null lastPos;:.db.append[id;t]];
    headTime:first .db.slice[id;enlist clock;enlist lastPos]clock;
    if[headTime<first t clock;:.db.append[id;t]];
    if[headTime=first t clock;
      if[0>.db.edit[id;nm;enlist lastPos;1#t];:.db.replace[id;nm;s;t]];
      :.db.append[id;1 _ t]]];
  pos:.db.positions[id;s];
  old:(.db.pick[id;spec`keys])pos;
  k:old?.tab.key[nm;t];
  upd:where k<count old;
  fresh:t where k=count old;
  if[(count[old]>0)&(count[fresh]>0);
    if[(first fresh clock)<last old clock;:.db.replace[id;nm;s;t]]];
  if[count upd;
    if[0>.db.edit[id;nm;pos k upd;t upd];:.db.replace[id;nm;s;t]]];
  .db.append[id;fresh]
  };
.db.put:{[nm;t]
  if[0=count t;:0j];
  clock:.reg.t[nm;`clock];
  sy:distinct t`secid;
  i:0;
  while[i<count sy;
    s:sy i;i+:1;
    a:.tab.asc[.tab.of[t;s];clock];
    if[not .reg.t[nm;`monthly];.db.writeOne[nm;s;0Nm;a]];
    if[.reg.t[nm;`monthly];
      g:group .db.month a clock;
      j:0;
      while[j<count g;
        ym:(key g)j;j+:1;
        .db.writeOne[nm;s;ym;a g ym]]]];
  .db.changed[];
  count t
  };
