/ Восемь частых рядов делятся по инструменту и московскому месяцу.
/ У прочих таблиц одна общая часть. Имена каталогов задаёт номер части.
/ Внешняя строка инструмента никогда не становится путём файловой системы.
/ Один файловый символ на путь, без предварительного символа без двоеточия.
.db.root:`$(":",.cfg.root);
/ Считаем построения путей, а не число уникальных символов процесса.
.db.servicePaths:0j;
.db.file:{[p] .db.servicePaths+:1;`$(":",.cfg.root,"/",p)};
.db.catalogFile:.db.file "catalog";
.db.busyFile:.db.file "unfinished";
.db.revisionFile:.db.file "revision";
.db.schemaFile:.db.file "schema";
.db.symFile:.db.file "sym";
.db.templatesFile:.db.file "templates";
.db.cacheStats:{[]
  `tipHit`tipMiss`colGet`calendarGet`metadataGet`pathHit`pathMiss`calendarHit`servicePaths`partPaths`orderPaths!(.db.tipHit;.db.tipMiss;.db.colGet;.db.calendarGet;.db.metadataGet;.db.pathHit;.db.pathMiss;.db.calendarHit;.db.servicePaths;.db.partPaths;.db.orderPaths)
  };
.db.metadataGet:0j;
.db.readMeta:{[file] .db.metadataGet+:1;get file};
.db.path:{[i] "parts/",(string i),"/",string .db.parts[`nm]i};
/ Префикс хранится строкой. Ссылки на поля удерживает только последняя
/ непустая часть каждого ряда. Файлы и отображения столбцов не кэшируются.
.db.prefix:{[i]
  if[0=count .db.prefixes i;.db.prefixes[i]:":",.cfg.root,"/",.db.path[i],"/"];
  .db.prefixes i
  };
.db.partFile:{[i]
  if[null .db.partFiles i;.db.partPaths+:1;.db.partFiles[i]:`$-1 _ .db.prefix i];
  .db.partFiles i
  };
.db.partDir:{[i]
  if[null .db.partDirs i;.db.partPaths+:1;.db.partDirs[i]:`$.db.prefix i];
  .db.partDirs i
  };
.db.orderFile:{[i] .db.orderPaths+:1;`$(.db.prefix[i],".d")};
.db.col:{[i;f]
  hot:0<count .db.hot i;
  if[hot;
    x:.db.hot[i;1;f];
    if[not null x;.db.pathHit+:1;:x]];
  .db.pathMiss+:1;
  path:`$(.db.prefix[i],string f);
  if[hot;.db.hot[i;1;f]:path];
  path
  };
.db.month:{[v] "m"$"d"$(v+0D03:00:00.000000000)};
.db.parts:([]nm:`symbol$();sid:`symbol$();ym:`month$();cnt:`long$());
.db.assets:([]secid:`symbol$();market:`symbol$();rub:`boolean$();underlying:`symbol$());
.db.calKeys:([]secid:`symbol$();sc:`symbol$());
.db.emptyCal:([]begin:`timestamp$();stop:`timestamp$();day:`date$();session:`symbol$();slot:`long$());
.db.enabled:.cfg.graphs;
.db.stamp:.cfg.stamp;
.db.opened:0b;
.db.busy:0b;
.db.saved:();
.db.save:{[]
  d:`parts`assets`calKeys`enabled`stamp!(.db.parts;.db.assets;.db.calKeys;.db.enabled;.db.stamp);
  if[.db.saved~d;:1b];
  .db.catalogFile set d;
  .db.saved::d;
  1b
  };
.db.mark:{[v] .db.busyFile set v;.db.busy::v;1b};
.db.create:{[]
  .sch.must[(11h=type key .db.root)&0=count key .db.root;"init requires empty mounted directory"];
  .sch.must[not .db.opened;"already open"];
  .sch.must[all .cfg.graphs in .sch.groups;"unknown graph"];
  .sch.must[.cfg.stamp in `unknown`begin`stop;"timestamp interpretation"];
  .db.schemaFile set .sch.fields;
  .db.templatesFile set .sch.names!{.sch.defs[x]`full} each .sch.names;
  .db.symFile set `symbol$();
  .db.save[];
  .db.mark 0b;
  .db.revisionFile set .cfg.revision;
  .db.resetParts[];
  .db.opened::1b;
  1b
  };
.db.open:{[]
  .sch.must[not .db.opened;"already open"];
  .sch.must[`revision in key .db.root;"uninitialized database"];
  .sch.must[.cfg.revision~.db.readMeta .db.revisionFile;"wrong database revision"];
  .sch.must[.sch.fields~.db.readMeta .db.schemaFile;"wrong physical schema"];
  .sch.must[not .db.readMeta .db.busyFile;"interrupted write: manual check required"];
  `sym set .db.readMeta .db.symFile;
  d:.db.readMeta .db.catalogFile;
  .db.saved::d;
  .db.parts::d`parts;
  .db.assets::d`assets;
  .db.calKeys::d`calKeys;
  .db.enabled::d`enabled;
  .db.stamp::d`stamp;
  .db.resetParts[];
  .db.opened::1b;
  1b
  };
/ Индекс хранит также номера опустевших частей, чтобы заполнение
/ того же месяца не меняло номер каталога. Порядок задаётся месяцем.
.db.indexTable:{[nm]
  p:.db.parts;
  ix:where nm=p`nm;
  if[0=count ix;:(nm;(`symbol$())!())];
  ix:ix iasc p[`ym]ix;
  g:group p[`sid]ix;
  (nm;(key g)!ix value g)
  };
.db.emptyTimes:{[nm] (nm;(`symbol$())!`timestamp$())};
.db.endCal:{[]
  .db.calSec::`;
  .db.calCache::(`symbol$())!();
  1b
  };
.db.beginCal:{[s] .db.endCal[];.db.calSec::s;1b};
.db.startHot:{[i]
  nm:.db.parts[`nm]i;
  cs:key .sch.defs[nm;`types];
  .db.hot[i]:(nm;cs!count[cs]#`);
  1b
  };
.db.resetParts:{[]
  .db.endCal[];
  .db.rowIndex::(`symbol$())!();
  .db.times::.sch.names!.db.emptyTimes each .sch.names;
  .db.byTable::.sch.names!.db.indexTable each .sch.names;
  n:count .db.parts;
  .db.prefixes::n#enlist "";
  .db.partFiles::n#`;
  .db.partDirs::n#`;
  .db.hot::n#enlist `symbol$();
  live:where .db.parts[`cnt]>0;
  if[count live;
    live:live iasc .db.parts[`ym]live;
    g:group .sch.project[.db.parts live;`nm`sid];
    .db.startHot each live last each value g];
  .db.tipHit::0j;.db.tipMiss::0j;.db.colGet::0j;.db.calendarGet::0j;
  .db.partPaths::0j;.db.orderPaths::0j;
  .db.pathHit::0j;.db.pathMiss::0j;.db.calendarHit::0j;
  1b
  };
/ Состояние пустого каталога при загрузке модуля. При открытии его собирает resetParts.
.db.calSec:`;
.db.calCache:(`symbol$())!();
.db.rowIndex:(`symbol$())!();
.db.times:.sch.names!.db.emptyTimes each .sch.names;
.db.byTable:.sch.names!.db.indexTable each .sch.names;
.db.prefixes:();
.db.partFiles:`symbol$();
.db.partDirs:`symbol$();
.db.hot:();
.db.tipHit:0j;.db.tipMiss:0j;.db.colGet:0j;.db.calendarGet:0j;
.db.partPaths:0j;.db.orderPaths:0j;
.db.pathHit:0j;.db.pathMiss:0j;.db.calendarHit:0j;
.db.series:{[nm;s]
  m:.db.byTable[nm;1];
  $[s in key m;m s;`long$()]
  };
.db.slices:{[nm;s]
  ix:.db.series[nm;$[nm in .cfg.segmented;s;`]];
  ix where 0<.db.parts[`cnt]ix
  };
.db.locate:{[nm;s;m]
  ix:.db.series[nm;s];
  if[count ix;
    j:(.db.parts[`ym]ix)?m;
    if[j<count ix;:ix j]];
  i:count .db.parts;
  .db.parts::.db.parts upsert (nm;s;m;0j);
  .db.prefixes,:enlist "";
  .db.partFiles,:`;
  .db.partDirs,:`;
  .db.hot,:enlist `symbol$();
  ix,:i;
  .db.byTable[nm;1;s]:ix iasc .db.parts[`ym]ix;
  i
  };
/ Граница относится ко всему ряду. При сдвиге позиций для общей
/ части сбрасываем метки всех инструментов только этой таблицы.
.db.setTip:{[nm;s;tm]
  if[null tm;
    .db.times[nm;1]:(enlist s) _ .db.times[nm;1];
    :1b];
  .db.times[nm;1;s]:tm;
  1b
  };
.db.dropTips:{[i]
  nm:.db.parts[`nm]i;
  if[nm in .cfg.segmented;:.db.setTip[nm;.db.parts[`sid]i;0Np]];
  .db.times[nm]:.db.emptyTimes nm;
  1b
  };
.db.lastTime:{[nm;s]
  tm:.db.times[nm;1;s];
  if[not null tm;.db.tipHit+:1;:tm];
  .db.tipMiss+:1;
  ix:.db.slices[nm;s];
  if[0=count ix;:0Np];
  i:last ix;
  pos:-1;
  if[not nm in .cfg.segmented;
    rows:.db.positions[i;s];
    if[0=count rows;:0Np];
    pos:last rows];
  clock:.db.getCol[i;.sch.defs[nm;`clock]];
  tm:$[pos=-1;last clock;clock pos];
  .db.setTip[nm;s;tm];
  tm
  };
.db.rowCount:{[i;n]
  was:0<.db.parts[`cnt]i;
  .db.parts[i;`cnt]:"j"$n;
  if[was=0<n;:1b];
  / Меняем кэш путей только при смене последнего непустого месяца.
  nm:.db.parts[`nm]i;
  s:.db.parts[`sid]i;
  ix:.db.series[nm;s];
  old:ix where 0<count each .db.hot ix;
  fresh:.db.slices[nm;s];
  if[0=n;.db.dropTips i;.db.reindex nm];
  now:$[count fresh;-1#fresh;`long$()];
  if[old~now;:1b];
  if[count old;.db.hot[first old]:`symbol$()];
  if[count now;.db.startHot first now];
  1b
  };
.db.getCol:{[i;f]
  .db.colGet+:1;
  v:get .db.col[i;f];
  .sch.must[(count v)=.db.parts[`cnt]i;"column length mismatch"];
  $[(type v) within 20 76h;value v;v]
  };
.db.fetch:{[i;cs] flip cs!.db.getCol[i;] each cs};
/ Позиции общей части строятся при первом обращении, далее дополняются.
/ Блоки разных инструментов могут чередоваться. Внутри инструмента порядок ключа строгий.
.db.partsFor:{[nm;s;lo;hi]
  ix:.db.slices[nm;s];
  if[nm in .cfg.segmented;
    if[(not null lo)&lo>"p"$-0W;ix:ix where (.db.parts[`ym]ix)>=.db.month lo];
    if[(not null hi)&hi<"p"$0W;ix:ix where (.db.parts[`ym]ix)<=.db.month hi-1]];
  ix
  };
.db.positions:{[i;s]
  nm:.db.parts[`nm]i;
  if[nm in .cfg.segmented;:(::)];
  w:.db.rowIndex;
  if[not nm in key w;
    w[nm]:enlist group .db.getCol[i;`secid];
    .db.rowIndex::w];
  (first w nm)s
  };
.db.reindex:{[nm]
  if[nm in key .db.rowIndex;.db.rowIndex::(enlist nm) _ .db.rowIndex];
  1b
  };
/ Один блок общей части может содержать несколько инструментов.
/ Продлеваем существующий индекс и запоминаем последнюю метку каждого ряда.
.db.extend:{[nm;add;n]
  w:.db.rowIndex;
  ready:nm in key w;
  simple:2=count .sch.defs[nm]`k;
  if[not (ready|simple);:1b];
  if[ready;idx:first w nm];
  if[simple;ts:add .sch.defs[nm]`clock];
  groups:group add`secid;
  j:0;
  do[count groups;
    s:(key groups)j;
    at:(value groups)j;
    if[ready;idx[s]:(idx s),n+at];
    if[simple;.db.setTip[nm;s;ts last at]];
    j+:1];
  if[ready;w[nm]:enlist idx;.db.rowIndex::w];
  1b
  };
/ У числовых рядов сначала отсекаем части и находим границы двоичным поиском.
/ Время не читается дважды, secid известен по отбору.
.db.projectCol:{[i;s;tm;ts;pos;size;f]
  if[f=`secid;:size#s];
  if[(f=tm)&12h=type ts;:ts];
  (.db.getCol[i;f])pos
  };
.db.doRange:{[nm;s;cs;lo;hi]
  d:.sch.spec nm;
  .sch.must[(11h=type cs)&(count cs)=count distinct cs;"expected distinct column names"];
  .sch.must[(0<count cs)&all cs in cols d`full;"invalid projection"];
  k:d`clock;
  ix:.db.partsFor[nm;s;lo;hi];
  ans:();
  j:0;
  do[count ix;
    i:ix j;
    pos:.db.positions[i;s];
    size:$[nm in .cfg.segmented;.db.parts[`cnt]i;count pos];
    ts:();
    if[(0<size)&not (null lo)&null hi;
      ts:(.db.getCol[i;k])pos;
      a:$[null lo;0;ts binr lo];
      b:$[null hi;size;ts binr hi];
      if[(0<a)|b<size;
        size:0|b-a;
        if[size;
          loc:a+til size;
          pos:$[nm in .cfg.segmented;loc;pos loc];
          ts:ts loc]]];
    if[size;
      ans,:enlist flip cs!.db.projectCol[i;s;k;ts;pos;size;] each cs;
      .io.readRows::.io.readRows+size;
      .io.readCols::.io.readCols+count cs];
    j+:1];
  if[0=count ans;:.sch.project[d`full;cs]];
  $[1=count ans;first ans;raze ans]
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
/ Ограниченный кэш текущей операции одного инструмента. Пустое
/ расписание повторно не ищем, после завершения ссылки отпускаем.
.db.calendar:{[s;sc]
  local:(not null .db.calSec)&s=.db.calSec;
  if[local;
    if[sc in key .db.calCache;.db.calendarHit+:1;:.db.calCache sc]];
  i:where (s=.db.calKeys`secid)&sc=.db.calKeys`sc;
  c:.db.emptyCal;
  if[count i;
    .db.calendarGet+:1;
    c:get .db.file["calendar/",string first i]];
  if[local;.db.calCache[sc]:c];
  c
  };

/ Только простые ключи. Для разнесённых по дням позиций берём точные
/ индексы, без временных векторов цен и объёмов всего промежутка.
.db.doPoints:{[nm;s;cs;tm]
  d:.sch.spec nm;
  k:d`clock;
  .sch.must[(2=count d`k)&all cs in d`raw;"point projection requires simple raw key"];
  wanted:asc distinct tm where not null tm;
  if[0=count wanted;:.sch.project[d`full;cs]];
  ix:.db.partsFor[nm;s;first wanted;1+last wanted];
  seg:nm in .cfg.segmented;
  if[seg;m:.db.month wanted];
  ans:();j:0;
  do[count ix;
    i:ix j;
    j+:1;
    search:$[seg;wanted where m=.db.parts[`ym]i;wanted];
    if[count search;
      p:.db.positions[i;s];
      ts:(.db.getCol[i;k])p;
      loc:ts binr search;
      loc:loc where (ts loc)=search;
      size:count loc;
      if[size;
        pos:$[seg;loc;p loc];
        ans,:enlist flip cs!.db.projectCol[i;s;k;ts loc;pos;size;] each cs;
        .io.readRows::.io.readRows+size;
        .io.readCols::.io.readCols+count cs]]];
  if[0=count ans;:.sch.project[d`full;cs]];
  $[1=count ans;first ans;raze ans]
  };

/ Отдельное время получения проекций, включая выбор частей и сопоставление ключей.
.db.range:{[nm;s;cs;lo;hi]
  tic:.z.p;
  rows:.db.doRange[nm;s;cs;lo;hi];
  .io.readNs::.io.readNs+"j"$(.z.p-tic);
  rows
  };
.db.points:{[nm;s;cs;tm]
  tic:.z.p;
  rows:.db.doPoints[nm;s;cs;tm];
  .io.readNs::.io.readNs+"j"$(.z.p-tic);
  rows
  };
