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
 if[validity[`phase]<>`replacing;setValidity[`clearing;()]];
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
  if[validity[`phase]<>`replacing;setValidity[`cleared;()]];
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
 spec:validity[`deleteSpec];
 localHead:(validity[`phase]=`rebuilding) and 0<count spec;
 if[localHead;parts:headParts spec[`ranges]];
 if[not localHead;
  parts:.ptlife.outputParts .ptdb.activeVolume;
  if[count parts;parts:parts where {x[`name]=`moex_candles_1m} each parts]];
 if[count parts;.ptdb.must[all ({x[`secid]} each parts) in key calendars;"KDB-X: missing instrument for rebuild"]];
 if[not localHead;setValidity[`rebuilding;()];resetContexts[]];
 .ptrun.job::`kind`parts`partIndex`offset`secid`state`head!(`recalculate;parts;0j;0j;`;();localHead);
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
  if[not j[`head];.ptrun.validity[`dirty]:.ptgraph.activeSecs markets];
  setValidity[`valid;()];
  .ptrun.job::();
  if[not j[`head];resetContexts[]];
  if[count validity[`dirty];:startGraph[]];
  completeHistory[];
  :`committed];
 part:j[`parts] i;
 sec:part[`secid];
 lo:j[`offset];
 if[j[`head] and 0=lo;lo:part[`lo]];
 ctx:j[`state];
 if[sec<>j[`secid];
  if[not j[`head];ctx:initialState plan];
  if[j[`head];
   if[count restoreJobs `history;restoreStep `history;:`pending];
   bound:.ptread.before[sec;(first .ptread.readColumn[part[`dir];`begin;lo;1j])];
   if[not contextReady[`history;sec;bound];:`pending];
   ctx:contexts sec]];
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
 if[j[`head];rememberContext[sec;r[`state]]];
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
removePart:{[spec;physical]
 part:withVerifyLimit physical;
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
 1b
 };
/ Сначала проверяем ВСЕ строки плана. Выбор зависит от границ конкретного ряда,
/ а не от даты последней строки по всей базе и не от границы порции.
classifyRange:{[oldest;newest;lo;hi]
 if[null newest;:`initial];
 if[lo>newest;:`append];
 if[lo<=oldest;:$[hi>newest;`whole;`tail]];
 $[hi>newest;`head;`middle]
 };
rangeKind:{[r]
 name:r[`table]; sec:r[`secid];
 newest:.ptread.edgeTime[name;sec;1b];
 oldest:$[(null newest) or r[`from]>newest;0Np;.ptread.edgeTime[name;sec;0b]];
 classifyRange[oldest;newest;r[`from];r[`to]]
 };
checkRanges:{[rs]
 .ptdb.must[98h=type rs;"KDB-X: expected a simple table of ranges"];
 .ptdb.must[`table`secid`from`to~cols rs;"KDB-X: expected table secid from to"];
 .ptdb.must[11 11 12 12h~type each value flip rs;"KDB-X: invalid range column types"];
 .ptdb.must[0<count rs;"KDB-X: empty range plan"];
 .ptdb.must[all {not any null x} each value flip rs;"KDB-X: null in range plan"];
 .ptdb.must[all rs[`table] in key .ptdb.definitions;"KDB-X: unknown table"];
 .ptdb.must[all rs[`from]<rs[`to];"KDB-X: range must be [from,to)"];
 .ptdb.marketMonth rs[`from];
 .ptdb.marketMonth rs[`to];
 pairs:flip `table`secid#flip rs;
 .ptdb.must[(count rs)=count distinct pairs;"KDB-X: duplicate series in range plan"];
 allowed:rs[`secid] in key calendars;
 allowed:allowed or (rs[`table]=`moex_futoi_5m) and rs[`secid] in .ptgraph.assets markets;
 .ptdb.must[all allowed;"KDB-X: unknown instrument in range plan"];
 ix:where rs[`table] in plan[`batch][`targets];
 .ptdb.must[all (rs[`secid] ix) in .ptgraph.activeSecs markets;"KDB-X: missing graph profile"];
 1b
 };
planHistory:{[rs]
 assertIdle[];
 .ptdb.must[validity[`phase] in `valid`cleared;"KDB-X: resume prior operation first"];
 checkRanges rs;
 kinds:rangeKind each rs;
 deep:(validity[`phase]=`cleared) or any kinds in `whole`tail`middle;
 / При первой загрузке пустой базы обход всех заполненных частей нужен один раз.
 if[all kinds=`initial;
  ns:(key .ptdb.definitions) inter tables `.;
  if[not any {0<count get x} each ns;deep:1b]];
 `ranges`kinds`globalClear!(rs;kinds;deep)
 };
/ План сохраняется до удаления. При обрыве во время приёма только явный resume
/ откроет тот же набор заново под полную повторную передачу клиентом.
openReplacement:{[spec]
 rs:spec[`ranges];
 checkRanges rs;
 .ptdb.must[(count rs)=count spec[`kinds];"KDB-X: invalid stored range plan"];
 .ptdb.must[-1h=type spec[`globalClear];"KDB-X: invalid rebuild flag"];
 setValidity[`replacing;spec];
 .ptrun.historyScope::distinct rs[`secid];
 .ptrun.historySeen::(count rs)#0b;
 .ptrun.historyMode::`replace;
 .ptrun.historyOpen::1b;
 .ptrun.finishing::0b;
 .ptrun.historyChanged::0b;
 .ptrun.job::`kind`rangeIndex`parts`partIndex!(`replace;0j;();0j);
 `pending
 };
/ Общая таблица может содержать несколько инструментов. Для следующего инструмента
/ заново получаем физические позиции после предыдущей замены каталога.
replaceStep:{[]
 j:job;
 spec:validity[`deleteSpec];
 rs:spec[`ranges];
 i:j[`rangeIndex];
 if[i=count rs;
  .ptrun.job::();
  if[spec[`globalClear];:startClear[]];
  tasks:();
  k:0;
  while[k<count rs;
   if[spec[`kinds][k]=`head;tasks,:invalidationTasks rs k];
   k+:1];
  if[count tasks;
   .ptrun.job::`kind`parts`partIndex`fieldIndex`offset`result!(`invalidate;uniqueTasks tasks;0j;0j;0j;())];
  :`pending];
 r:rs i;
 if[0=count j[`parts];
  if[r[`table] in `moex_candles_1m`moex_candles_5m;
   cp:.ptgraph.useSnapshot[r[`secid];r];
   if[0=count cp;.ptgraph.forgetSnapshot r[`secid]]];
  if[r[`table]=`moex_candles_1m;
   if[spec[`kinds][i]<>`append;forgetContext r[`secid]]];
  j[`parts]:deleteParts r];
 ix:j[`partIndex];
 if[ix<count j[`parts];
  removePart[r;j[`parts] ix];
  j[`partIndex]+:1];
 if[j[`partIndex]>=count j[`parts];
  j[`rangeIndex]+:1;
  j[`partIndex]:0j;
  j[`parts]:()];
 .ptrun.job::j;
 `pending
 };
/ На входе уже нет необработанных порций. Отдельный диапазон M1 для каждого
/ инструмента восстанавливает состояние до первого замещаемого бара.
headParts:{[rs]
 out:();
 rs:rs where rs[`table]=`moex_candles_1m;
 i:0;
 while[i<count rs;
  r:rs i;
  ps:deleteParts r;
  k:0;
  while[k<count ps;
   part:ps k;
   ab:.ptread.positions[part[`dir];r];
   .ptdb.must[ab[1]=part[`rows];"KDB-X: suffix changed during replacement"];
   out,:enlist part,(enlist `lo)!enlist first ab;
   k+:1];
  i+:1];
 out
 };
finishReplacement:{[]
 spec:validity[`deleteSpec];
 if[spec[`globalClear];
  setValidity[`rebuilding;()];
  :startRecalc[]];
 / Сохраняем нижнюю границу, даже если исходник вернулся не целиком.
 rs:spec[`ranges];
 / Единая публикация всех границ и смены фазы вместо записи на каждую пару.
 v:validity;
 i:0;
 while[i<count rs;
  r:rs i;
  secs:.ptgraph.dependents[plan;markets;r[`table];enlist r[`secid]];
  v:addChange[v;secs;r[`table];r[`from]];
  i+:1];
 v[`phase]:`rebuilding;
 .ptlife.writeValidity[.ptdb.activeVolume;v];
 .ptrun.validity::v;
 startRecalc[]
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
 if[name in `moex_candles_1m`moex_candles_5m;.ptgraph.forgetSnapshot sec];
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
 removePart[spec;j[`parts] i];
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

    cutTime:spec[`from];
    if[any ((),spec[`table]) in `moex_hi2_daily_stock`moex_hi2_daily_futures;
     daily:(markets sec)[`day];
     pos:where daily[`source_time]>=cutTime;
     if[count pos;cutTime:cutTime&daily[`begin] first pos]];
    closeTimes:sched[`end];
    startOnly:all ((),spec[`table]) in `moex_candles_1m,plan[`batch][`targets];
    at:$[startOnly;1+closeTimes bin cutTime;closeTimes binr cutTime];
    if[at>=count closeTimes;lo:hi];
    if[at<count closeTimes;
     times:get .Q.dd[dir;`begin];
     lo:.ptread.lowerTime[times;ab;sched[`begin] at]]];
   if[lo<hi;
    part:.ptwrite.partInfo[name;dir];
    out,:enlist `part`fields`lo`hi!(part;fs;lo;hi)];
   j+:1];
  i+:1];
 out
 };
/ В одном блоке инструмента все задания заканчиваются на одной строке hi.
/ Самое раннее начало каждого поля покрывает все более поздние изменения.
/ В общей таблице разные инструменты различаются правой границей блока.
uniqueTasks:{[tasks]
 if[2>count tasks;:tasks];
 dirs:{x[`part][`dir]} each tasks;
 stops:{x[`hi]} each tasks;
 starts:{x[`lo]} each tasks;
 groups:value group ([] dir:dirs;hi:stops);
 out:();
 i:0;
 while[i<count groups;
  ids:groups i;
  ids:ids iasc starts ids;
  seen:`symbol$();
  k:0;
  while[k<count ids;
   t:tasks ids k;
   fs:t[`fields] except seen;
   if[count fs;
    seen,:fs;
    t[`fields]:fs;
    out,:enlist t];
   k+:1];
  i+:1];
 out
 };
invalidationTasks:{[spec]
 secs:.ptgraph.dependents[plan;markets;spec[`table];enlist spec[`secid]];
 tasks:();
 i:0;
 while[i<count secs;tasks,:tasksFor[secs i;spec];i+:1];
 tasks
 };
startInvalidation:{[spec]
 tasks:invalidationTasks spec;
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
 if[validity[`phase]<>`replacing;setValidity[`valid;()]];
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
 / Граница у каждого источника своя. Результат вычисляем один раз на инструмент.
 tasks:();
 if[0=count delta;tasks:tasksFor[sec;()]];
 if[count delta;
  i:0;
  while[i<count delta;
   stamp0:delta[`stamp] i;
   names:enlist delta[`source] i;
   tasks,:tasksFor[sec;`table`from!(names;stamp0)];
   i+:1]];
 t0:.z.p;
 result:$[count tasks;.ptgraph.compute[plan;markets sec;sec;spec];(enlist `empty)!enlist 1b];
 recordTime[`calculate;t0];
 if[count tasks;.ptrun.calcCalls+:1];
 .ptrun.job[`parts]:uniqueTasks tasks;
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
 if[phase=`replacing;:openReplacement validity[`deleteSpec]];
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
