/ Восемь частых рядов делятся по инструменту и московскому месяцу.
/ У прочих таблиц одна общая часть. Имена каталогов задаёт номер части.
/ Внешняя строка инструмента никогда не становится путём файловой системы.
.db.root:hsym `$.cfg.root;
.db.file:{[p] hsym `$(.cfg.root,"/",p)};
.db.path:{[i] "parts/",(string i),"/",string .db.parts[`nm]i};
.db.col:{[i;f] .db.file[(.db.path i),"/",string f]};
.db.month:{[v] "m"$"d"$(v+0D03:00:00.000000000)};
.db.parts:([]nm:`symbol$();sid:`symbol$();ym:`month$();cnt:`long$());
.db.assets:([]secid:`symbol$();market:`symbol$();rub:`boolean$();underlying:`symbol$());
.db.calKeys:([]secid:`symbol$();sc:`symbol$());
.db.emptyCal:([]begin:`timestamp$();stop:`timestamp$();day:`date$();session:`symbol$();slot:`long$());
.db.enabled:.cfg.graphs;
.db.stamp:.cfg.stamp;
.db.opened:0b;
.db.busy:0b;
.db.save:{[]
  (.db.file "catalog") set `parts`assets`calKeys`enabled`stamp!(.db.parts;.db.assets;.db.calKeys;.db.enabled;.db.stamp);
  1b
  };
.db.mark:{[v] (.db.file "unfinished") set v;.db.busy::v;1b};
.db.create:{[]
  .sch.must[(11h=type key .db.root)&0=count key .db.root;"init requires empty mounted directory"];
  .sch.must[not .db.opened;"already open"];
  .sch.must[all .cfg.graphs in .sch.groups;"unknown graph"];
  .sch.must[.cfg.stamp in `unknown`begin`stop;"timestamp interpretation"];
  (.db.file "schema") set .sch.fields;
  (.db.file "templates") set .sch.names!{.sch.defs[x]`full} each .sch.names;
  (.db.file "sym") set `symbol$();
  .db.save[];
  .db.mark 0b;
  (.db.file "revision") set .cfg.revision;
  .db.opened::1b;
  1b
  };
.db.open:{[]
  .sch.must[not .db.opened;"already open"];
  .sch.must[`revision in key .db.root;"uninitialized database"];
  .sch.must[.cfg.revision~get .db.file "revision";"wrong database revision"];
  .sch.must[.sch.fields~get .db.file "schema";"wrong physical schema"];
  .sch.must[not get .db.file "unfinished";"interrupted write: manual check required"];
  `sym set get .db.file "sym";
  d:get .db.file "catalog";
  .db.parts::d`parts;
  .db.assets::d`assets;
  .db.calKeys::d`calKeys;
  .db.enabled::d`enabled;
  .db.stamp::d`stamp;
  .db.opened::1b;
  1b
  };
.db.slices:{[nm;s]
  p:.db.parts;
  ix:where (p[`nm]=nm)&p[`cnt]>0;
  if[nm in .cfg.segmented;ix:ix where s=p[`sid]ix];
  ix iasc p[`ym]ix
  };
.db.locate:{[nm;s;m]
  p:.db.parts;
  hit:where (nm=p`nm)&(s=p`sid)&m=p`ym;
  if[count hit;:first hit];
  i:count p;
  .db.parts::p upsert (nm;s;m;0j);
  i
  };
.db.getCol:{[i;f]
  v:get .db.col[i;f];
  .sch.must[(count v)=.db.parts[`cnt]i;"column length mismatch"];
  $[(type v) within 20 76h;value v;v]
  };
.db.fetch:{[i;cs] flip cs!.db.getCol[i;] each cs};
.db.range:{[nm;s;cs;lo;hi]
  d:.sch.spec nm;
  .sch.must[(11h=type cs)&(count cs)=count distinct cs;"expected distinct column names"];
  .sch.must[(0<count cs)&all cs in cols d`full;"invalid projection"];
  k:d`clock;
  ix:.db.slices[nm;s];
  if[nm in .cfg.segmented;
    ms:.db.parts[`ym]ix;
    if[not null lo;ix:ix where ms>=.db.month lo];
    if[not null hi;ix:ix where (.db.parts[`ym]ix)<=.db.month hi]];
  ans:enlist .sch.project[d`full;cs];
  j:0;
  do[count ix;
    i:ix j;
    tm:.db.getCol[i;k];
    ok:(count tm)#1b;
    if[not nm in .cfg.segmented;ok:ok&s=.db.getCol[i;`secid]];
    if[not null lo;ok:ok&tm>=lo];
    if[not null hi;ok:ok&tm<hi];
    if[any ok;ans,:enlist (.db.fetch[i;cs]) where ok];
    j+:1];
  raze ans
  };
.db.readRaw:{[nm;s] .db.range[nm;s;.sch.defs[nm]`raw;0Np;0Np]};
.db.instruments:{[]
  p:.db.parts;
  a:distinct p[`sid] where (p[`nm] in .sch.candles)&p[`cnt]>0;
  a:a except enlist `;
  ix:where (p[`nm] in .sch.candles except .cfg.segmented)&p[`cnt]>0;
  if[count ix;a:distinct a,raze .db.getCol[;`secid] each ix];
  a
  };
.db.asset:{[s]
  k:.db.assets[`secid]?s;
  if[k=count .db.assets;:`market`rub`underlying!(`;0b;`)];
  .db.assets k
  };
.db.calendar:{[s;sc]
  i:where (s=.db.calKeys`secid)&sc=.db.calKeys`sc;
  $[count i;get .db.file["calendar/",string first i];.db.emptyCal]
  };
