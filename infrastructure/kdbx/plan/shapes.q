/ Рабочая память ограничена последним окном свечей, опорами линий и
/ состояниями кандидатов до и после текущей последней строки.
.plan.shapeStats:`shapeBlocks`swingRows`geometryRows`patternRows`agreementRows`shapeWarmRows!6#0j;
.plan.shapeCols:`begin`high`low`close;
.plan.statusCols:first each 14#.patterns.fields;
.plan.shapeNone:(`symbol$())!();
.plan.resetShapes:{[]
  .plan.shapeCache::`d1`h4!2#enlist .plan.shapeNone;
  .plan.dailyHead::.plan.shapeNone;
  1b
  };
.plan.shapeCache:`d1`h4!2#enlist .plan.shapeNone;
.plan.dailyHead:.plan.shapeNone;
.plan.setShape:{[s;sc;z]
  cache:.plan.shapeCache;
  c:cache sc;
  $[count z;c[s]:z;c:(enlist s) _ c];
  cache[sc]:c;
  .plan.shapeCache::cache;
  1b
  };
/ При выключении одного графа сохраняем рассчитанную вторую ветвь.
/ Если остаётся только геометрия, достаточно 16 наблюдений для опор и ATR.
.plan.dropBranch:{[z;drop]
  z[`enabled]:(z`enabled) except drop;
  if[`geometry in drop;
    z[`geo]:.geo.zero;z[`prevGeo]:.geo.zero];
  if[`patterns in drop;
    z[`pat]:();z[`prevPat]:();
    n:count z`t;b:0|n-16;
    if[b;
      sw:.swing.retain[z`sw;b;n];
      sw[`k]:z[`sw;`k];
      z[`sw]:sw;z[`t]:b _ z`t;z[`offset]+:b]];
  z
  };
.plan.switchShapes:{[off;run]
  drop:`geometry`patterns inter off,run;
  if[0=count drop;:1b];
  if[2=count drop;:.plan.resetShapes[]];
  if[`patterns in drop;.plan.dailyHead::.plan.shapeNone];
  cache:.plan.shapeCache;
  j:0;
  do[2;
    sc:(key cache)j;j+:1;
    c:cache sc;
    names:key c;
    i:0;
    do[count names;
      s:names i;i+:1;z:c s;
      if[any drop in z`enabled;
        $[count (z`enabled) except drop;
          c[s]:.plan.dropBranch[z;drop];
          c:(enlist s) _ c]]];
    cache[sc]:c];
  .plan.shapeCache::cache;
  1b
  };
/ Пересчитанную ветвь присоединяем к уцелевшей на том же последнем баре.
/ Общие свечи, опоры и смещение берём из более длинного окна фигур.
.plan.joinShape:{[s;sc;z]
  if[1<>count z`enabled;:z];
  if[not s in key .plan.shapeCache sc;:z];
  old:.plan.shapeCache[sc;s];
  if[0=count old`t;:z];
  if[(last z[`t;`begin])<>last old[`t;`begin];:z];
  enabled:`geometry`patterns inter .db.enabled;
  if[(2<>count enabled)|not all enabled in (z`enabled),old`enabled;:z];
  g:$[`geometry in z`enabled;z;old];
  p:$[`patterns in z`enabled;z;old];
  p[`geo]:g`geo;p[`prevGeo]:g`prevGeo;p[`enabled]:enabled;
  p
  };
.plan.setDay:{[s;t]
  c:.plan.dailyHead;
  $[count t;c[s]:-1#t;c:(enlist s) _ c];
  .plan.dailyHead::c;
  1b
  };

/ У H4 читаем только ожидаемые статусы D1. Отсутствующая дневная
/ свеча не замещается более старой. Время определяется календарём.
.plan.agreeH:{[s;t;cal;res;dc]
  .plan.shapeStats[`agreementRows]+:count t;
  if[(0=count dc)|0=count cal;:.patterns.agree[t;cal;res;()]];
  j:(cal`begin)?t`begin;
  day:(dc`stop) bin (cal`stop) j;
  dates:distinct (dc`begin) day where (j<count cal)&day>=0;
  if[0=count dates;:.patterns.agree[t;cal;res;()]];
  cached:0b;
  if[(s in key .plan.dailyHead)&1=count dates;
    bars:.plan.dailyHead s;
    cached:dates~bars`begin];
  if[not cached;
    bars:.db.range[.sch.byScale `d1;s;`begin,.plan.statusCols;min dates;1+max dates]];
  daily:`bars`results`cal!(bars;flip bars;dc);
  .patterns.agree[t;cal;res;daily]
  };

/ После изменения D1 у уже записанной H4 меняются только три счётчика.
/ H4, рассчитанные в том же плане, второй раз сюда не попадают.
.plan.dailyLinks:{[s;lo;hi;skipFrom]
  nm:.sch.byScale `h4;
  if[0=count .db.slices[nm;s];:0b];
  hc:.db.calendar[s;`h4];
  if[0=count hc;:0b];
  dc:.db.calendar[s;`d1];
  / Закрытия H4 от первого изменившегося закрытия D1 до следующего
  / неизменившегося. Оба календаря упорядочены, правая граница исключена.
  a:(dc`begin) binr lo;
  b:$[null hi;count dc;(dc`begin) binr hi];
  if[b<=a;:0b];
  left:(hc`stop) binr (dc`stop)[a];
  right:$[b=count dc;count hc;(hc`stop) binr (dc`stop)[b]];
  if[not null skipFrom;right&:(hc`begin) binr skipFrom];
  if[right<=left;:0b];
  slots:(left;right-left) sublist hc;
  bars:.db.range[nm;s;`begin,.plan.statusCols;first slots`begin;1+last slots`begin];
  bars:bars where bars[`begin] in slots`begin;
  if[0=count bars;:0b];
  out:.plan.agreeH[s;bars;slots;flip bars;dc];
  .plan.put[s;`h4;`patterns;bars`begin;out;first bars`begin];
  1b
  };

.plan.emptyShape:{[sc;enabled]
  t:.sch.project[.sch.raw .sch.byScale sc;.plan.shapeCols];
  / Отключённые фигуры не требуют выделения состояний их кандидатов.
  pat:$[`patterns in enabled;.patterns.zero sc;()];
  `t`sw`geo`pat`offset`enabled!(t;.swing.empty;.geo.zero;pat;0;enabled)
  };
.plan.shapeSeed:{[s;sc;lo;enabled]
  if[(null lo)|not s in key .plan.shapeCache sc;:.plan.emptyShape[sc;enabled]];
  z:.plan.shapeCache[sc;s];
  if[not all enabled in z`enabled;:.plan.emptyShape[sc;enabled]];
  edge:last z[`t;`begin];
  if[lo<edge;:.plan.emptyShape[sc;enabled]];
  if[lo=edge;
    z[`t]:-1 _ z`t;
    z[`sw]:.swing.retain[z`sw;0;count z`t];
    if[`geometry in enabled;z[`geo]:z`prevGeo];
    if[`patterns in enabled;z[`pat]:z`prevPat]];
  z
  };
.plan.shapeSave:{[z;t;piv;geo;pat;enabled]
  n:count t;
  / 150 позиций поиска, предшествующий тренд и предыдущая свеча.
  keep:$[`patterns in enabled;154+.patterns.trend;16];
  b:0|n-keep;
  z[`t]:b _ t;
  z[`offset]+:b;
  z[`sw]:.swing.retain[piv;b;n];
  z[`sw;`k]:piv`k;
  z[`enabled]:enabled;
  if[`geometry in enabled;z[`geo]:geo`after;z[`prevGeo]:geo`before];
  if[`patterns in enabled;z[`pat]:pat`after;z[`prevPat]:pat`before];
  z
  };

.plan.shapeBlock:{[s;sc;rows;c;z;lo;enabled]
  start:count z`t;
  t:(z`t),rows;
  piv:.swing.block[sc;t;c;z`sw];
  emit:where (rows`begin)>=lo;
  tm:rows[`begin]emit;
  .plan.shapeStats[`shapeBlocks]+:1;
  .plan.shapeStats[`swingRows]+:count rows;
  .plan.shapeStats[`shapeWarmRows]+:(count rows)-count emit;
  geo:();pat:();
  if[`geometry in enabled;
    .plan.shapeStats[`geometryRows]+:count rows;
    geo:.geo.block[t;piv;start;z`offset;z`geo];
    if[count emit;
      g:geo`data;
      if[(count emit)<count rows;g:flip (flip g)emit];
      .plan.put[s;sc;`geometry;tm;g;lo]]];
  if[`patterns in enabled;
    .plan.shapeStats[`patternRows]+:count rows;
    pat:.patterns.block[sc;t;piv;start;z`offset;z`pat];
    a:pat`data;
    if[sc=`d1;
      / Кэш нужен лишь для последней даты. Историю статусов читаем из столбцов.
      daily:flip (`begin,.plan.statusCols)!(enlist -1#rows`begin),(-1#) each a .plan.statusCols;
      .plan.setDay[s;daily]];
    if[count emit;
      if[(count emit)<count rows;a:flip (flip a)emit];
      if[sc=`h4;a,:.plan.agreeH[s;rows emit;c;a;.db.calendar[s;`d1]]];
      .plan.put[s;sc;`patterns;tm;a;lo]]];
  .plan.shapeSave[z;t;piv;geo;pat;enabled]
  };

/ При удалении остаток ряда уже рассчитан. Удаляем устаревшие состояния.
/ Без пригодного состояния прогреваемся от начала, публикуем лишь хвост.
.plan.shapeScale:{[s;sc;lo;enabled]
  z:.plan.shapeSeed[s;sc;lo;enabled];
  beginFrom:$[count z`t;lo;0Np];
  rows:.db.range[.sch.byScale sc;s;.plan.shapeCols;beginFrom;0Np];
  .plan.shapeRows[s;sc;lo;enabled;z;rows;.db.calendar[s;sc]]
  };
.plan.shapeRows:{[s;sc;lo;enabled;z;rows;c]
  if[(0=count rows)|lo>last rows`begin;
    if[(sc=`d1)&`patterns in enabled;.plan.setDay[s;()]];
    .plan.setShape[s;sc;()];
    :0b];
  j:0;
  while[j<count rows;
    z:.plan.shapeBlock[s;sc;(j;1024) sublist rows;c;z;lo;enabled];
    j+:1024];
  if[null lo;z:.plan.joinShape[s;sc;z]];
  .plan.setShape[s;sc;z]
  };
/ Полный проход использует уже прочитанные свечи и календарь того же инструмента.
.plan.shapeInputs:{[s;on;bars;cals]
  if[0=count on;:0b];
  j:0;
  do[2;
    sc:`d1`h4 j;j+:1;
    rows:.sch.project[bars sc;.plan.shapeCols];
    .plan.shapeRows[s;sc;0Np;on;.plan.emptyShape[sc;on];rows;cals sc]];
  1b
  };

.plan.shapes:{[s;targets;bounds;enabled]
  on:`geometry`patterns inter enabled;
  if[0=count on;:0b];
  wanted:`d1`h4 inter targets;
  if[0=count wanted;:0b];
  .plan.shapeScale[s;;;on]'[wanted;bounds wanted];
  1b
  };

.plan.shapeChanged:{[ev;sc]
  u:ev where (ev`nm)=.sch.byScale sc;
  if[0=count u;:u];
  u where (u[`kind]<>`edit)|{any x in .plan.shapeCols} each u`fields
  };
.plan.shapeDelta:{[s;sc;events;on]
  if[all events[`kind]=`cut;
    if[(sc=`d1)&`patterns in on;.plan.setDay[s;()]];
    :.plan.setShape[s;sc;()]];
  .plan.shapeScale[s;sc;min events`lo;on]
  };
/ Для трёх сопоставлений значимы только NULL и пробои вверх или вниз.
.plan.breaks:{[day]
  v:raze (flip day).plan.statusCols;
  ?[null v;0N;?[v in 3 4;v;0]]
  };
.plan.shapeHead:{[s;ev;enabled]
  on:`geometry`patterns inter enabled;
  if[0=count on;:0b];
  d:.plan.shapeChanged[ev;`d1];
  h:.plan.shapeChanged[ev;`h4];
  if[(0=count d)&0=count h;:0b];
  prevDay:();
  if[s in key .plan.dailyHead;prevDay:.plan.dailyHead s];
  if[count d;.plan.shapeDelta[s;`d1;d;on]];
  loH:0Np;
  if[count h;loH:min h`lo;.plan.shapeDelta[s;`h4;h;on]];
  if[(0<count d)&`patterns in on;
    if[(1=sum d`n)&(all d[`kind]=`edit)&s in key .plan.dailyHead;
      if[count prevDay;
        if[(first prevDay`begin)=min d`lo;
          if[(.plan.breaks prevDay)~.plan.breaks .plan.dailyHead s;:1b]]]];
    .plan.dailyLinks[s;min d`lo;max d`hi;loH]];
  1b
  };
