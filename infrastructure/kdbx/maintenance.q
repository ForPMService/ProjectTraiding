/ Продолжение .ptrun: только сценарии обслуживания.
/ Владельцы состояния те же, что в runtime.q. Нет второго исполнителя или таймера.
\d .ptrun
/ Операции обслуживания. Инициализация формирует только план и durable invalid.
/ Ни одна публичная команда не обходит все физические части с мутациями за вызов.
assertIdle:{[]
 checkActive[];
 .ptdb.must[(not historyOpen) and 0=count job;"KDB-X: another operation is open"];
 .ptdb.must[0=sum value rowCounts;"KDB-X: drain input buffers first"];
 if[validity[`phase]=`valid;.ptdb.must[0=count validity[`dirty];"KDB-X: pending calculations must finish first"]];
 .ptdb.must[0=sum count each value restoreJobs;"KDB-X: restore is pending"];
 1b
 };
startClear:{[]
 .ptdb.must[0=count job;"KDB-X: maintenance already active"];
 parts:.ptlife.outputParts .ptdb.activeVolume;
 setValidity[`clearing;()];
 resetContexts[];
 .ptrun.job::`kind`parts`partIndex`fieldIndex!(`clear;parts;0j;0j);
 `pending
 };
clearFeatures:{[]
 assertIdle[];
 .ptdb.must[validity[`phase] in `valid`cleared`rebuilding`clearing;"KDB-X: resume deletion first"];
 if[validity[`phase]=`cleared;:`noop];
 startClear[]
 };
clearStep:{[]
 j:job;
 i:j[`partIndex];
 if[i>=count j[`parts];
  .ptrun.validity[`dirty]:`symbol$();
  .ptrun.validity[`changes]:.ptlife.emptyChanges;
  setValidity[`cleared;()];
  .ptrun.job::();
  :`cleared];
 part:withVerifyLimit j[`parts] i;
 fs:.ptwrite.outputFields part[`name];
 pos:j[`fieldIndex];
 fields:(config[`maintenanceMaxColumns]&((count fs)-pos))#(pos _ fs);
 / Векторная замена только изменяемых колонок; preimage максимум этой группы.
 checkBudget (config[`workReserveBytes])+16j*part[`rows];
 t0:.z.p;
 .ptlife.beginMutation[part;`replace;fields;0j;0j;part[`rows]];
 recordTime[`lifecycle;t0];
 t0:.z.p;
 .ptwrite.clearOutput[part;] each fields;
 recordTime[`clear;t0];
 t0:.z.p;
 .ptlife.commitMutation part[`volume];
 recordTime[`lifecycle;t0];
 j[`fieldIndex]:pos+count fields;
 if[j[`fieldIndex]>=count fs;j[`partIndex]:i+1;j[`fieldIndex]:0j];
 .ptrun.job::j;
 `pending
 };
/ Полный пересчёт самостоятельный: требуется уже очищенная/незавершённая база.
/ Использует тот же диспетчер и D2, исходные колонки не переписывает.
startRecalc:{[]
 .ptdb.must[0=count job;"KDB-X: maintenance already active"];
 .ptdb.must[validity[`phase] in `cleared`rebuilding;"KDB-X: clear features first"];
 .ptdb.must[0=sum value rowCounts;"KDB-X: drain inputs before recalc"];
 parts:.ptlife.outputParts .ptdb.activeVolume;
 parts:parts where {x[`name]=`moex_candles_1m} each parts;
 .ptdb.must[all ({x[`secid]} each parts) in key calendars;"KDB-X: missing calendar for rebuild"];
 setValidity[`rebuilding;()];
 resetContexts[];
 .ptrun.job::`kind`parts`partIndex`offset`secid`state!(`recalculate;parts;0j;0j;`;());
 `pending
 };
recalculate:{[]
 assertIdle[];
 startRecalc[]
 };
recalcStep:{[]
 j:job;
 i:j[`partIndex];
 if[i>=count j[`parts];
  .ptrun.validity[`dirty]:.ptgraph.activeSecs markets;
  setValidity[`valid;()];
  .ptrun.job::();
  resetContexts[];
  if[count validity[`dirty];:startGraph[]];
  completeHistory[];
  :`committed];
 part:j[`parts] i;
 sec:part[`secid];
 ctx:$[sec=j[`secid];j[`state];initialState plan];
 lo:j[`offset];
 n:config[`pageRows]&part[`rows]-lo;
 checkBudget config[`workReserveBytes];
 fs:`secid`begin`high`low`close`volume;
 rows:flip fs!.ptread.readColumn[part[`dir];;lo;n] each fs;
 .ptdb.must[all rows[`secid]=sec;"KDB-X: mixed series in rebuild"];
 t0:.z.p;
 r:calculateMinute[plan;`scale`rows`calendar!(`$"1m";rows;calendars sec);ctx];
 recordTime[`calculate;t0];
 outputValues:r[`columns];
 .ptdb.must[(asc key outputValues)~asc .ptwrite.outputFields part[`name];"KDB-X: incomplete rebuild outputs"];
 t0:.z.p;
 .ptlife.beginMutation[part;`amend;key outputValues;lo;n;part[`rows]];
 recordTime[`lifecycle;t0];
 t0:.z.p;
 .ptwrite.amend[part;key outputValues;lo;value outputValues];
 recordTime[`amend;t0];
 t0:.z.p;
 .ptlife.commitMutation part[`volume];
 recordTime[`lifecycle;t0];
 .ptrun.calcCalls+:1;
 j[`state]:r[`state];
 j[`secid]:sec;
 j[`offset]:lo+n;
 if[j[`offset]>=part[`rows];j[`partIndex]:i+1;j[`offset]:0j];
 .ptrun.job::j;
 `pending
 };
/ План удаления учитывает ВСЕ подполя ключа, но диапазон [from,to)
/ охватывает все группы одного инструмента с указанным временем события.
deleteParts:{[spec]
 name:spec[`table];sec:spec[`secid];
 ms:.ptread.partsFor[name;sec];
 if[name in .ptdb.segmentedTables;
  ms:ms where (ms>=.ptdb.marketMonth spec[`from]) and ms<=.ptdb.marketMonth spec[`to]];
 out:();
 i:0;
 while[i<count ms;
  dir:.ptdb.tableDir[.ptdb.activeVolume;name;sec;ms i];
  ab:.ptread.positions[dir;spec];
  if[ab[1]>ab[0];out,:enlist .ptwrite.partInfo[name;dir]];
  i+:1];
 out
 };
deleteRange:{[sr;fromTs;toTs]
 assertIdle[];
 .ptdb.must[validity[`phase] in `valid`cleared;"KDB-X: resume maintenance before deletion"];
 name:sr[`table];sec:sr[`secid];
 .ptdb.must[(-11h=type name) and name in key .ptdb.definitions;"KDB-X: unknown table"];
 allowed:key calendars;
 if[name=`moex_futoi_5m;allowed,:.ptgraph.assets markets];
 .ptdb.must[(-11h=type sec) and sec in allowed;"KDB-X: unknown instrument"];
 .ptdb.must[(-12h=type fromTs) and (-12h=type toTs) and fromTs<toTs;"KDB-X: invalid deletion range"];
 .ptdb.must[not any null (fromTs;toTs);"KDB-X: null deletion bound"];
 spec:`table`secid`from`to`globalClear`priorPhase!(name;sec;fromTs;toTs;0b;validity[`phase]);
 parts:deleteParts spec;
 if[0=count parts;:`noop];
 oldest:.ptread.edgeTime[name;sec;0b];
 newest:.ptread.edgeTime[name;sec;1b];
 spec[`globalClear]:(fromTs<=oldest) or toTs<=newest;
 setValidity[`deleting;spec];
 if[spec[`globalClear];resetContexts[]];
 if[(not spec[`globalClear]) and name=`moex_candles_1m;forgetContext sec];
 .ptrun.job::`kind`parts`partIndex`spec!(`delete;parts;0j;spec);
 `pending
 };
deleteStep:{[]
 j:job;
 spec:j[`spec];
 i:j[`partIndex];
 if[i>=count j[`parts];
  .ptrun.job::();
  if[spec[`globalClear] and spec[`priorPhase]<>`cleared;startClear[];:`pending];
  if[spec[`priorPhase]=`valid;:startInvalidation spec];
  setValidity[spec[`priorPhase];()];
  :`committed];
 part:withVerifyLimit j[`parts] i;
 bounds:.ptread.positions[part[`dir];spec];
 lo:bounds 0;
 hi:bounds 1;
 if[hi>lo;
  checkBudget (config[`workReserveBytes])+32j*part[`rows];
  fs:cols .ptdb.definitions[part[`name]][`template];
  t0:.z.p;
  .ptlife.beginMutation[part;`swap;fs;lo;hi-lo;part[`rows]-(hi-lo)];
  recordTime[`lifecycle;t0];
  t0:.z.p;
  .ptwrite.removeRows[part;lo;hi];
  recordTime[`remove;t0];
  t0:.z.p;
  .ptlife.commitMutation part[`volume];
  recordTime[`lifecycle;t0]];
 j[`partIndex]:i+1;
 .ptrun.job::j;
 `pending
 };
/ Проекция обратного маршрута на поля V001. При удалении вершины
/ удаляем только зависимые результаты, формулы не запускаем.
affectedFields:{[source;target]
 g:plan[`batch];
 ids:distinct raze g[`routes] (),source;
 pos:where (g[`tables]=target) and g[`features] in ids;
 g[`fields] pos
 };
/ Опись частей для одного инструмента. У общих таблиц локальный индекс
/ рассчитываем относительно блока secid, а в файле записываем абсолютный.
tasksFor:{[sec;spec]
 names:plan[`batch][`targets];
 out:();
 i:0;
 while[i<count names;
  name:names i;
  fs:$[count spec;affectedFields[spec[`table];name];.ptwrite.outputFields name];
  ms:.ptread.partsFor[name;sec];
  j:0;
  while[(0<count fs) and j<count ms;
   dir:.ptdb.tableDir[.ptdb.activeVolume;name;sec;ms j];
   ab:.ptread.span[name;dir;sec];
   lo:ab 0;hi:ab 1;
   if[(lo<hi) and 0<count spec;
    sched:(markets sec) (`five`hour`four`day i);
    b:.ptread.readColumn[dir;`begin;lo;hi-lo];
    ids:sched[`begin]?b;
    .ptdb.must[all ids<count sched;"KDB-X: invalidation outside schedule"];
    cutTime:spec[`from];
    if[any ((),spec[`table]) in `moex_hi2_daily_stock`moex_hi2_daily_futures;
     daily:(markets sec)[`day];
     pos:where daily[`source_time]>=cutTime;
     if[count pos;cutTime:cutTime&daily[`begin] first pos]];
    closeTimes:sched[`end][ids];
    startOnly:all ((),spec[`table]) in `moex_candles_1m,plan[`batch][`targets];
    lo+:$[startOnly;1+closeTimes bin cutTime;closeTimes binr cutTime]];
   if[lo<hi;
    part:.ptwrite.partInfo[name;dir];
    out,:enlist `part`fields`lo`hi!(part;fs;lo;hi)];
   j+:1];
  i+:1];
 out
 };
startInvalidation:{[spec]
 secs:.ptgraph.dependents[plan;markets;spec[`table];enlist spec[`secid]];
 tasks:();
 i:0;
 while[i<count secs;tasks,:tasksFor[secs i;spec];i+:1];
 .ptrun.job::`kind`parts`partIndex`fieldIndex`offset`result!(`invalidate;tasks;0j;0j;0j;());
 `pending
 };
startGraph:{[]
 .ptdb.must[0=count job;"KDB-X: calculation already active"];
 .ptdb.must[all validity[`dirty] in .ptgraph.activeSecs markets;"KDB-X: incomplete market profiles"];
 .ptrun.job::`kind`parts`partIndex`fieldIndex`offset`result!(`graph;();0j;0j;0j;());
 `pending
 };
/ Физическая публикация ограничена числом полей и диапазоном строк.
/ Сравниваем в конечном типе. Совпадающие векторы не требуют записи.
publishSlice:{[task;lo;n;fs;result]
 part:task[`part];name:part[`name];
 checkBudget config[`workReserveBytes];
 if[count result;
  times:.ptread.readColumn[part[`dir];`begin;lo;n];
  r:result name;
  pos:r[`begin]?first times;
  .ptdb.must[times~(pos;n) sublist r[`begin];"KDB-X: output cursor mismatch"];
  vals:{[name;r;pos;n;f] .ptgraph.physical[name;f;(pos;n) sublist r[`out] f]}[name;r;pos;n;] each fs];
 if[0=count result;
  template:flip .ptdb.definitions[name][`template];
  vals:{[n;v] n#first v}[n;] each template fs];
 old:.ptread.readColumn[part[`dir];;lo;n] each fs;
 changes:where not {(-8!x)~(-8!y)}'[vals;old];
 if[0=count changes;:0j];
 fields:fs changes;
 t0:.z.p;
 .ptlife.beginMutation[part;`amend;fields;lo;n;part[`rows]];
 .ptwrite.amend[part;fields;lo;vals changes];
 .ptlife.commitMutation part[`volume];
 recordTime[`amend;t0];
 count fields
 };
publishStep:{[]
 j:job;
 task:j[`parts] j[`partIndex];
 lo:task[`lo]+j[`offset];
 n:config[`pageRows]&task[`hi]-lo;
 fs:(0|j[`fieldIndex]) _ task[`fields];
 fs:(config[`maintenanceMaxColumns]&count fs)#fs;
 publishSlice[task;lo;n;fs;j[`result]];
 j[`fieldIndex]+:count fs;
 if[j[`fieldIndex]>=count task[`fields];
  j[`fieldIndex]:0j;
  j[`offset]+:n;
  if[(lo+n)>=task[`hi];j[`offset]:0j;j[`partIndex]+:1]];
 .ptrun.job::j;
 `pending
 };
invalidateStep:{[]
 if[job[`partIndex]<count job[`parts];:publishStep[]];
 setValidity[`valid;()];
 .ptrun.job::();
 `committed
 };
graphStep:{[]
 if[job[`partIndex]<count job[`parts];:publishStep[]];
 if[count job[`result];
  v:validity;
  delta:v[`changes];
  v[`changes]:delta where delta[`secid]<>first v[`dirty];
  v[`dirty]:1 _ v[`dirty];
  .ptlife.writeValidity[.ptdb.activeVolume;v];
  .ptrun.validity::v;
  .ptrun.job[`result]:();
  :`pending];
 if[0=count validity[`dirty];
  .ptrun.job::();
  if[historyOpen and finishing;completeHistory[]];
  :`committed];
 sec:first validity[`dirty];
 delta:validity[`changes];
 delta:delta where delta[`secid]=sec;
 spec:$[count delta;`table`from!(distinct delta[`source];min delta[`stamp]);()];
 tasks:tasksFor[sec;spec];
 t0:.z.p;
 result:$[count tasks;.ptgraph.compute[plan;markets sec;sec;spec];(enlist `empty)!enlist 1b];
 recordTime[`calculate;t0];
 if[count tasks;.ptrun.calcCalls+:1];
 .ptrun.job[`parts]:tasks;
 .ptrun.job[`partIndex]:0j;
 .ptrun.job[`result]:result;
 `pending
 };
/ После прерывания процесса оператор сначала восстанавливает физическую мутацию.
/ Затем resume явно продолжает логическую операцию. Никакой математики при старте.
resume:{[]
 checkActive[];
 if[(validity[`phase]=`valid) and 0<count validity[`dirty];
  .ptdb.must[(not historyOpen) and 0=sum value rowCounts;"KDB-X: inputs pending"];
  :startGraph[]];
 assertIdle[];
 phase:validity[`phase];
 if[phase=`clearing;:startClear[]];
 if[phase=`rebuilding;:startRecalc[]];
 if[phase=`deleting;
  spec:validity[`deleteSpec];
  if[not `table in key spec;spec[`table]:`moex_candles_1m];
  .ptrun.job::`kind`parts`partIndex`spec!(`delete;deleteParts spec;0j;spec);
  :`pending];
 `noop
 };
\d .
