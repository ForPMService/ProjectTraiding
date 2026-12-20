/ Управляющий контур. Один процесс q, одна физическая мутация за раз.
/ Сценарий хранит курсор; каждый вызов step выполняет один ограниченный шаг.
/ Внешние вызовы — .ptapi.*, не прямое управление физическими файлами.
\d .ptrun
plan:();
config:();
calendars:(`symbol$())!();
contexts:(`symbol$())!();
contextOrder:`symbol$();
hBuffer:();
rBuffer:();
rowCounts:`history`realtime!0 0j;
workIndex:`history`realtime!0 0j;
workLists:();
emptyWork:([] name:`symbol$();lo:`long$();size:`long$());
markets:();
prepared:();
bufferOffsets:();
deadlines:();
historyScope:`symbol$();
historySeen:`boolean$();
historyMode:`append;
historyOpen:0b;
historyChanged:0b;
finishing:0b;
active:0b;
lastError:"";
lastTrace:"";
committed:0j;
noops:0j;
calcCalls:0j;
restoreCalls:0j;
timings:`prepare`restore`calculate`append`merge`clear`amend`remove`lifecycle!(9#0j);
lastKind:`history;
/ Отдельно долговечная действительность выходов и временный курсор работы.
validity:();
job:();
restoreJobs:();
dispatch:use `ptdispatch;
initialState:dispatch[`initial];
calculateMinute:dispatch[`calculate];
align:use `ptalign;
prepareCalendar:align[`prepareCalendar];
buffer:{[kind] $[kind=`history;hBuffer;rBuffer]};
setBuffer:{[kind;b] $[kind=`history;.ptrun.hBuffer::b;.ptrun.rBuffer::b];1b};
pendingSecs:{[kind] distinct raze {x[`secid]} each value buffer kind};
checkActive:{[]
 .ptdb.must[active;"KDB-X: runtime not started"];
 if[count lastError;'lastError];
 .ptdb.requireOpen[]
 };
period:{[kind] "n"$1000000j*config[$[kind=`history;`historyPeriodMs;`realtimePeriodMs]]};
otherKind:{$[x=`history;`realtime;`history]};
series:{[sec;n] .ptread.minuteSeries[sec;n]};
/ Конфигурация: один JSON при запуске, явные параметры запуска переопределяют null.
/ Бюджет — контрольная граница кучи q, НЕ гарантированный предел RSS/mmap.
loadSettings:{[overrides]
 .ptdb.must[99h=type overrides;"KDB-X: settings overrides must be a dictionary"];
 defaults:.j.k "c"$read1 hsym `$ .ptdb.scriptRoot,"/settings.json";
 names:`historyPeriodMs`realtimePeriodMs`totalMaxBytes`pageRows`timerTickMs`maxContexts`workReserveBytes`maintenanceMaxColumns;
 .ptdb.must[(asc names)~asc key defaults;"KDB-X: settings schema mismatch"];
 .ptdb.must[all (key overrides) in names;"KDB-X: unknown setting"];
 cfg:defaults,overrides;
 nums:cfg names;
 .ptdb.must[all {(type x) in -6 -7 -8 -9h} each nums;"KDB-X: explicit numeric limits required"];
 longs:"j"$nums;
 .ptdb.must[all (0<longs) and longs<0Wj;"KDB-X: positive limits required"];
 .ptdb.must[all 0f=("f"$nums)-"f"$longs;"KDB-X: integer settings required"];
 cfg:names!longs;
 .ptdb.must[cfg[`timerTickMs]<=min cfg `historyPeriodMs`realtimePeriodMs;"KDB-X: timer tick exceeds period"];
 .ptdb.must[cfg[`maxContexts]>=2;"KDB-X: two streams require at least two context slots"];
 .ptdb.must[cfg[`workReserveBytes]<cfg[`totalMaxBytes];"KDB-X: reserve exceeds budget"];
 cfg
 };
/ Проверяем запас до новой работы; одна колонка структурной операции может
/ потребовать больше страницы.
withVerifyLimit:{[part] part,(enlist `verifyRows)!enlist config[`pageRows]};
checkBudget:{[extra]
 used:(.Q.w[])[`used];
 .ptdb.must[extra>=0;"KDB-X: invalid memory estimate"];
 .ptdb.must[(used+extra)<=config[`totalMaxBytes];"KDB-X: q heap budget exceeded"];
 1b
 };
/ Накопленное время участков в наносекундах. Состояние, не отдельный журнал.
/ Учитывается фактическая длительность операции по .z.p.
recordTime:{[stage;t0] @[`.ptrun.timings;stage;+;"j"$.z.p-t0];1b};
setValidity:{[phase;spec]
 v:validity;
 v[`phase]:phase;
 v[`deleteSpec]:spec;
 .ptlife.writeValidity[.ptdb.activeVolume;v];
 .ptrun.validity::v;
 1b
 };
resetContexts:{[]
 .ptgraph.snapshots::(`symbol$())!();
 .ptrun.contexts::(`symbol$())!();
 .ptrun.contextOrder::`symbol$();
 .ptrun.restoreJobs::`history`realtime!(();());
 1b
 };
/ Контекст переносится только после подтверждения. Ограничиваем число активных
/ серий; вытесненный контекст восстанавливается порционно из исходных данных.
forgetContext:{[sec]
 ks:(key contexts) except enlist sec;
 .ptrun.contexts::ks!contexts ks;
 .ptrun.contextOrder::contextOrder except enlist sec;
 1b
 };
rememberContext:{[sec;ctx]
 .ptrun.contexts[sec]:ctx;
 .ptrun.contextOrder::(contextOrder except enlist sec),enlist sec;
 if[(count contextOrder)>config[`maxContexts];
  gone:first contextOrder;
  forgetContext gone];
 1b
 };
start:{[overrides;calendarBySec]
 .ptdb.requireOpen[];
 .ptdb.must[not active;"KDB-X: runtime already started"];
 .ptdb.checkNoStaging .ptdb.activeVolume;
 cfg:loadSettings overrides;
 .ptdb.must[99h=type calendarBySec;"KDB-X: calendar dictionary required"];
 .ptdb.must[(11h=type key calendarBySec) and 0<count key calendarBySec;"KDB-X: instrument calendars required"];
 .ptdb.must[not any null key calendarBySec;"KDB-X: empty instrument"];
 profiles:(key calendarBySec)!.ptgraph.profile each value calendarBySec;
 cs:(key profiles)!{.ptrun.prepareCalendar x[`calendar]} each value profiles;
 .ptrun.markets::profiles;
 p:.ptdb.prepareCalcPlan[];
 .ptdb.must[5=sum count each {x[`saved]} each p[`groups];"KDB-X: active M1 coverage changed"];
 .ptlife.checkPlan[.ptdb.activeVolume;p[`fingerprint];profiles];
 v:.ptlife.readValidity .ptdb.activeVolume;
 .ptlife.writeValidity[.ptdb.activeVolume;v];
 .ptrun.plan::p;
 .ptrun.config::cfg;
 .ptrun.calendars::cs;
 .ptrun.validity::v;
 resetContexts[];
 .ptrun.hBuffer::.ptinput.templates;
 .ptrun.rBuffer::.ptinput.templates;
 .ptrun.rowCounts::`history`realtime!0 0j;
 .ptrun.workLists::`history`realtime!(emptyWork;emptyWork);
 .ptrun.workIndex::`history`realtime!0 0j;
 .ptrun.prepared::`history`realtime!00b;
 .ptrun.bufferOffsets::`history`realtime!0 0j;
 .ptrun.deadlines::`history`realtime!2#0Np;
 .ptrun.historyScope::`symbol$();
 .ptrun.historySeen::`boolean$();
 .ptrun.historyOpen::0b;
 .ptrun.historyMode::`append;
 .ptrun.historyChanged::0b;
 .ptrun.finishing::0b;
 .ptrun.job::();
 .ptrun.lastError::"";
 .ptrun.lastTrace::"";
 .ptrun.committed::0j;
 .ptrun.noops::0j;
 .ptrun.calcCalls::0j;
 .ptrun.restoreCalls::0j;
 .ptrun.timings::(key timings)!(count timings)#0j;
 .ptrun.lastKind::`history;
 checkBudget cfg[`workReserveBytes];
 .z.ts::{[time_] .ptrun.onTimer[]};
 system "t ",string cfg[`timerTickMs];
 .ptrun.active::1b;
 1b
 };
/ Входной контракт: история явно открывается; оперативные свечи явно final.
/ При занятом буфере клиент повторяет подачу, строки не приняты.
/ P2 остаётся обязательством загрузчика, а не идентификатором в таблице.
beginHistory:{[scope]
 assertIdle[];
 if[98h=type scope;:openReplacement planHistory scope];
 .ptdb.must[99h=type scope;"KDB-X: expected range table or append scope"];
 .ptdb.must[all `mode`secids in key scope;"KDB-X: missing history scope"];
 .ptdb.must[(scope[`mode]~`append) and 2=count key scope;"KDB-X: pass table/secid/from/to for replacement"];
 .ptdb.must[validity[`phase] in `valid`cleared;"KDB-X: resume maintenance first"];
 secs:scope[`secids];
 .ptdb.must[(11h=type secs) and 0<count secs;"KDB-X: explicit scope required"];
 .ptdb.must[all secs in ((key calendars),.ptgraph.assets markets);"KDB-X: unknown instrument"];
 .ptrun.historyScope::distinct secs;
 .ptrun.historyMode::`append;
 .ptrun.historyOpen::1b;
 .ptrun.historyChanged::0b;
 .ptrun.finishing::0b;
 `accepted
 };
offer:{[kind;table;rows]
 checkActive[];
 .ptdb.must[kind in `history`realtime;"KDB-X: unknown buffer"];
 .ptdb.must[(-11h=type table) and table in key .ptdb.definitions;"KDB-X: unknown source"];
 if[(0<count job) or prepared kind;:`status`accepted!(`busy;0j)];
 if[kind=`history;
  .ptdb.must[historyOpen and not finishing;"KDB-X: history not accepting"];
  if[not validity[`phase] in `valid`cleared`replacing;:`status`accepted!(`busy;0j)]];
 if[kind=`realtime;
  if[historyOpen or validity[`phase]<>`valid;:`status`accepted!(`busy;0j)]];
 .ptinput.validateRows[kind;table;calendars;rows];
 if[0=count rows;:`status`accepted!(`accepted;0j)];
 secs:distinct rows[`secid];
 if[table in plan[`batch][`targets];
  .ptdb.must[all secs in .ptgraph.activeSecs markets;"KDB-X: extended calendar required for this scale"];
  .ptgraph.validateBars[markets;table;rows]];
 if[kind=`history;
  .ptdb.must[all secs in historyScope;"KDB-X: instrument outside history"];
  if[historyMode=`replace;matched:.ptinput.checkRangeRows[validity[`deleteSpec][`ranges];table;rows]]];
 estimate:(config[`workReserveBytes])+.ptinput.inputBytes[table;rows];
 if[(estimate+(.Q.w[])[`used])>config[`totalMaxBytes];
  .ptdb.must[0<sum value rowCounts;"KDB-X: input cannot fit available heap budget"];
  .ptrun.deadlines[where rowCounts>0]:.z.p;
  :`status`accepted!(`busy;0j)];
 if[0=rowCounts kind;.ptrun.deadlines[kind]:.z.p+period kind];
 $[kind=`history;.ptrun.hBuffer[table],:rows;.ptrun.rBuffer[table],:rows];
 .ptrun.rowCounts[kind]+:count rows;
 if[(kind=`history) and historyMode=`replace;@[`.ptrun.historySeen;matched;:;1b]];
 `status`accepted!(`accepted;count rows)
 };
offerHistory:{[table;rows] offer[`history;table;rows]};
offerRealtime:{[table;rows;closure]
 .ptdb.must[closure=`final;"KDB-X: preview not implemented"];
 offer[`realtime;table;rows]
 };
/ Курсор охватывает физическую таблицу. У общих таблиц все блоки secid
/ объединяются одной перестановкой. У сегментов разделитель — инструмент и месяц.
workFor:{[name;rows]
 if[0=count rows;:emptyWork];
 starts:enlist 0j;
 if[name in .ptdb.segmentedTables;
  ts:rows[.ptdb.definitions[name][`eventTimeColumn]];
  starts:where (differ rows[`secid]) or differ .ptdb.marketMonth ts];
 ([] name:(count starts)#name;lo:starts;size:((1 _ starts),count rows)-starts)
 };
prepareBuffer:{[kind]
 if[prepared kind;:1b];
 raw:buffer kind;
 checkBudget config[`workReserveBytes];
 t0:.z.p;
 names:(key raw) where 0<count each value raw;
 result:.ptinput.templates;
 tasks:emptyWork;
 change:0b;
 i:0;
 while[i<count names;
  name:names i;
  r:.ptinput.preflight[name;raw name];
  result[name]:r[`rows];
  tasks,:workFor[name;r[`rows]];
  change:change or r[`change];
  i+:1];
 recordTime[`prepare;t0];
 / При замещении база уже удалила старый диапазон. Порции могут идти с конца.
 / При обычной дописи нельзя неявно превращать сообщение в изменение истории.
 if[change;.ptdb.must[(kind=`history) and historyMode=`replace;"KDB-X: replacement requires explicit ranges"]];
 n:sum tasks[`size];
 .ptrun.noops+:(rowCounts kind)-n;
 setBuffer[kind;result];
 .ptrun.rowCounts[kind]:n;
 .ptrun.workLists[kind]:tasks;
 .ptrun.workIndex[kind]:0j;
 .ptrun.prepared[kind]:1b;
 .ptrun.bufferOffsets[kind]:0j;
 .ptrun.deadlines[kind]:.z.p;
 1b
 };
/ Холодное восстановление: один шаг чтения и расчёта, никакой записи.
/ Контекст job привязан к инструменту и границе, не продвигает физическую историю.
startRestore:{[kind;sec;bound]
 jobState:`secid`bound`cursor`state!(sec;bound;2020.12.31D21:00:00.000000000;initialState plan);
 @[`.ptrun.restoreJobs;kind;:;jobState];
 1b
 };
restoreStep:{[kind]
 checkBudget config[`workReserveBytes];
 t0:.z.p;
 j:restoreJobs kind;
 sec:j[`secid];
 finish:j[`bound]+0D00:00:00.000000001;
 req:`columns`from`to!(`secid`begin`high`low`close`volume;j[`cursor];finish);
 page:.ptread.readContext[series[sec;config[`pageRows]];req];
 rows:page[`rows];
 ctx:j[`state];
 if[count rows;
  r:calculateMinute[plan;`scale`rows`calendar!(`$"1m";rows;calendars sec);ctx];
  ctx:r[`state];
  .ptrun.restoreCalls+:1];
 .ptdb.must[page[`next]>j[`cursor];"KDB-X: restore cursor stalled"];
 j[`cursor]:page[`next];
 j[`state]:ctx;
 .ptrun.restoreJobs[kind]:j;
 recordTime[`restore;t0];
 if[j[`cursor]>=finish;
  .ptdb.must[ctx[`boundary]=j[`bound];"KDB-X: restore boundary mismatch"];
  rememberContext[sec;ctx];
  .ptrun.restoreJobs[kind]:();
  :1b];
 0b
 };
contextReady:{[kind;sec;bound]
 if[null bound;rememberContext[sec;initialState plan];:1b];
 if[sec in key contexts;if[(contexts sec)[`boundary]~bound;:1b]];
 if[0=count restoreJobs kind;startRestore[kind;sec;bound]];
 0b
 };
/ Допись. Писатель получает уже готовую полную физическую таблицу.
/ При invalid исходники дописываются с типизированными NULL, без математики.
appendPage:{[part;out]
 t0:.z.p;
 .ptlife.begin[part;out];
 recordTime[`lifecycle;t0];
 t0:.z.p;
 r:.ptwrite.append[part;out];
 recordTime[`append;t0];
 t0:.z.p;
 .ptlife.commit[part;r];
 recordTime[`lifecycle;t0];
 count out
 };
rawRows:{[name;rows]
 d:.ptdb.definitions name;
 fs:.ptwrite.outputFields name;
 if[0=count fs;:rows];
 vals:{[n;v] n#first v}[count rows;] each (flip d[`template]) fs;
 flip (flip rows),fs!vals
 };
mergePage:{[rows;part]
 part:withVerifyLimit part;
 checkBudget (config[`workReserveBytes])+128j*(part[`rows]+count rows);
 idx:.ptwrite.mergeIndex[part;rows];
 fs:cols .ptdb.definitions[part[`name]][`template];
 t0:.z.p;
 .ptlife.beginMutation[part;`swap;fs;0j;0j;count idx];
 recordTime[`lifecycle;t0];
 t0:.z.p;
 .ptwrite.rewrite[part;rows;idx];
 recordTime[`merge;t0];
 t0:.z.p;
 .ptlife.commitMutation part[`volume];
 recordTime[`lifecycle;t0];
 count rows
 };
/ Перед первой физической записью сохраняем область зависимых расчётов.
/ При остановке между источниками и результатом можно повторить работу.
addChange:{[v;secs;name;stamp]
 if[0=count secs;:v];
 v[`dirty]:distinct v[`dirty],secs;
 delta:v[`changes];
 i:0;
 while[i<count secs;
  sec:secs i;
  ix:where (delta[`secid]=sec) and delta[`source]=name;
  if[count ix;delta[first ix;`stamp]:stamp&delta[`stamp] first ix];
  if[0=count ix;delta,:enlist `secid`source`stamp!(sec;name;stamp)];
  i+:1];
 v[`changes]:delta;
 v
 };
markDirty:{[secs;name;stamp]
 v:addChange[validity;secs;name;stamp];
 if[v~validity;:1b];
 .ptlife.writeValidity[.ptdb.activeVolume;v];
 .ptrun.validity::v;
 1b
 };
writePage:{[kind;name;rows]
 checkBudget config[`workReserveBytes];
 sec:first rows[`secid];
 field:.ptdb.definitions[name][`eventTimeColumn];
 mth:$[name in .ptdb.commonTables;0Nm;.ptdb.marketMonth first rows[field]];
 minute:(name=`moex_candles_1m) and validity[`phase]=`valid;
 if[minute;
  bound:.ptread.boundary series[sec;1j];
  if[not contextReady[kind;sec;bound];:0j]];
 part:.ptwrite.preparePart[name;sec;mth];
 if[validity[`phase]=`valid;
  secs:.ptgraph.dependents[plan;markets;name;distinct rows[`secid]];
  markDirty[secs;name;min rows[field]]];
 direct:.ptwrite.canAppend name;
 if[direct;
  ts:get .Q.dd[part[`dir];field];
  if[count ts;direct:(first rows[field])>last ts];
  ts:()];
 if[not minute;
  if[direct;:appendPage[part;rawRows[name;rows]]];
  :mergePage[rows;.ptwrite.partInfo[name;part[`dir]]]];
 .ptdb.must[direct;"KDB-X: unexpected M1 overlap"];
 ctx:contexts sec;
 t0:.z.p;
 r:calculateMinute[plan;`scale`rows`calendar!(`$"1m";rows;calendars sec);ctx];
 recordTime[`calculate;t0];
 .ptrun.calcCalls+:1;
 fs:cols .ptdb.definitions[`moex_candles_1m][`template];
 outputValues:(flip rows),r[`columns];
 .ptdb.must[all fs in key outputValues;"KDB-X: incomplete output"];
 out:flip fs!outputValues fs;
 n:appendPage[part;out];
 rememberContext[sec;r[`state]];
 n
 };
flush:{[kind]
 checkActive[];
 .ptdb.must[kind in `history`realtime;"KDB-X: invalid buffer"];
 if[0<count job;:0j];
 if[0=rowCounts kind;resetBuffer kind;:0j];
 if[(kind=`realtime) and validity[`phase]<>`valid;:0j];
 if[0<count restoreJobs kind;restoreStep kind;:0j];
 prepareBuffer kind;
 if[0<count job;:0j];
 if[0=rowCounts kind;resetBuffer kind;:0j];
 task:(workLists kind) workIndex kind;
 name:task[`name];
 t:(buffer kind) name;
 rows:(task[`lo];task[`size]) sublist t;
 done:writePage[kind;name;rows];
 if[done=0;:0j];
 .ptdb.must[done=count rows;"KDB-X: incomplete write"];
 if[kind=`history;.ptrun.historyChanged::1b];
 .ptrun.committed+:done;
 .ptrun.bufferOffsets[kind]+:done;
 .ptrun.workIndex[kind]+:1;
 if[(bufferOffsets kind)=rowCounts kind;resetBuffer kind];
 done
 };
resetBuffer:{[kind]
 setBuffer[kind;.ptinput.templates];
 .ptrun.rowCounts[kind]:0j;
 .ptrun.workIndex[kind]:0j;
 .ptrun.workLists[kind]:emptyWork;
 .ptrun.prepared[kind]:0b;
 .ptrun.bufferOffsets[kind]:0j;
 .ptrun.deadlines[kind]:0Np;
 1b
 };
/ finishHistory — запрос завершения, НЕ синхронный цикл. step продолжает работу.
finishHistory:{[]
 checkActive[];
 .ptdb.must[historyOpen and not finishing;"KDB-X: no accepting history operation"];
 if[historyMode=`replace;
  .ptdb.must[0=count job;"KDB-X: replacement preparation in progress"];
  .ptdb.must[all historySeen;"KDB-X: incomplete replacement, at least one series missing"];
  .ptdb.must[historyChanged or 0<rowCounts `history;"KDB-X: empty replacement, use deleteRange for pure deletion"]];
 .ptrun.finishing::1b;
 .ptrun.deadlines[`history]:.z.p;
 `pending
 };
completeHistory:{[]
 if[not (historyOpen and finishing);:0b];
 if[rowCounts `history;:0b];
 if[validity[`phase]=`replacing;finishReplacement[];:0b];
 if[(validity[`phase]=`cleared) and historyChanged;startRecalc[];:0b];
 if[not validity[`phase] in `valid`cleared;:0b];
 if[(validity[`phase]=`valid) and 0<count validity[`dirty];startGraph[];:0b];
 .ptrun.historyOpen::0b;
 .ptrun.historyChanged::0b;
 .ptrun.finishing::0b;
 .ptrun.historyScope::`symbol$();
 .ptrun.historySeen::`boolean$();
 1b
 };
abortHistory:{[]
 checkActive[];
 .ptdb.must[historyOpen and 0=count job;"KDB-X: cannot abort active maintenance"];
 dropped:(rowCounts `history)-bufferOffsets `history;
 resetBuffer `history;
 resetContexts[];
 .ptrun.historyOpen::0b;
 .ptrun.historyChanged::0b;
 .ptrun.finishing::0b;
 .ptrun.historyScope::`symbol$();
 .ptrun.historySeen::`boolean$();
 `status`discardedUncommitted!(`aborted;dropped)
 };

/ Один исполнитель. При двух готовых буферах чередуем, начиная с realtime.
chooseKind:{[]
 h:(0<rowCounts `history) and ((.z.p>=deadlines `history) or finishing);
 r:(validity[`phase]=`valid) and (0<rowCounts `realtime) and .z.p>=deadlines `realtime;
 if[h and r;:$[lastKind=`realtime;`history;`realtime]];
 $[r;`realtime;h;`history;`]
 };
step:{[]
 checkActive[];
 if[0<count job;
  k:job[`kind];
  if[k=`clear;:clearStep[]];
  if[k=`recalculate;:recalcStep[]];
  if[k=`graph;:graphStep[]];
  if[k=`invalidate;:invalidateStep[]];
  if[k=`delete;:deleteStep[]];
  if[k=`replace;:replaceStep[]];
  '"KDB-X: unknown maintenance operation"];
 if[not validity[`phase] in `valid`cleared;
  if[not (historyOpen and validity[`phase]=`replacing);:`resumeRequired]];
 / Завершение уже опустевшей истории не должно голодать за realtime.
 if[(historyOpen and finishing) and 0=rowCounts `history;
  if[completeHistory[];:`committed];
  :`pending];
 k:chooseKind[];
 if[k<>`;
  .ptrun.lastKind::k;
  flush k;
  :`pending];
 if[historyOpen and finishing;completeHistory[];:`pending];
 if[(not historyOpen) and (validity[`phase]=`valid) and 0<count validity[`dirty];:startGraph[]];
 `idle
 };
/ Ошибка таймера не маскирует незавершённую запись. Остановить новые команды.
timerError:{[err;bt]
 .ptrun.lastError::err;
 system "t 0";
 / Сохраняем место исключения, пока стек доступен, без копии таблиц.
 txt:.Q.sbt bt;
 .ptrun.lastTrace::(2048&count txt)#txt;
 `fault
 };
onTimer:{[]
 if[(not active) or 0<count lastError;:`idle];
 if[not .ptdb.ready;system "t 0";:`fault];
 .Q.trp[step;(::);timerError]
 };
stop:{[]
 assertIdle[];
 system "t 0";
 .ptrun.active::0b;
 resetContexts[];
 1b
 };
status:{[]
 canOffer:$[active;historyOpen and (not finishing) and (0=count job) and (not prepared `history) and .ptdb.ready and 0=count lastError;0b];
 `active`databaseReady`outputsReady`validity`historyOpen`finishing`pending`bufferRows`deadlines`committed`noops`calcCalls`restoreCalls`maintenance`timingsNs`memory`lastError`acceptingHistory`errorTrace!(active;.ptdb.ready;$[active;.ptdb.ready and (not historyOpen) and (0=count job) and (0=count lastError) and (validity[`phase]=`valid) and 0=count validity[`dirty];0b];validity;historyOpen;finishing;$[active;rowCounts-bufferOffsets;()];$[active;rowCounts;()];deadlines;committed;noops;calcCalls;restoreCalls;$[0<count job;`kind`partIndex#job;()];timings;.Q.w[];lastError;canOffer;lastTrace)
 };
\d .
