/ Управляющий контур. Один процесс q, одна физическая мутация за раз.
/ Сценарий хранит курсор; каждый вызов step выполняет один ограниченный шаг.
/ Внешние вызовы — .ptapi.*, не прямое управление физическими файлами.
\d .ptrun
plan:();
config:();
calendars:(`symbol$())!();
contexts:(`symbol$())!();
contextOrder:`symbol$();
buffers:();
prepared:();
bufferOffsets:();
deadlines:();
historyScope:`symbol$();
historyMode:`append;
historyOpen:0b;
historyChanged:0b;
finishing:0b;
active:0b;
lastError:"";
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
align:use `ptalign;
sourceTemplate:.ptread.sourceTemplate[];
sourceBytes:sum (4 5 6 7 8 9 11 12h!1 2 4 8 4 8 8 8j) type each value flip sourceTemplate;
checkActive:{[]
 .ptdb.must[active and .ptdb.ready;"KDB-X: runtime or database not ready"];
 .ptdb.must[0=count lastError;"KDB-X: fault; restart isolated session"];
 .ptwrite.checkIsolated .ptdb.activeVolume;
 1b
 };
period:{[kind] "n"$1000000j*config[$[kind=`history;`historyPeriodMs;`realtimePeriodMs]]};
limit:{[kind] config[$[kind=`history;`historyMaxRows;`realtimeMaxRows]]};
otherKind:{$[x=`history;`realtime;`history]};
series:{[sec;n] .ptread.minuteSeries[sec;n]};
/ Конфигурация: один JSON при запуске, явные параметры стенда переопределяют null.
/ Бюджет — контрольная граница кучи q, НЕ гарантированный предел RSS/mmap.
loadSettings:{[overrides]
 .ptdb.must[99h=type overrides;"KDB-X: settings overrides must be a dictionary"];
 defaults:.j.k "c"$read1 hsym `$ .ptdb.scriptRoot,"/settings.json";
 names:`historyPeriodMs`realtimePeriodMs`historyMaxRows`realtimeMaxRows`totalMaxBytes`pageRows`timerTickMs`maxContexts`workReserveBytes`maintenanceMaxColumns;
 .ptdb.must[(asc names)~asc key defaults;"KDB-X: settings schema mismatch"];
 .ptdb.must[all (key overrides) in names;"KDB-X: unknown setting"];
 cfg:defaults,overrides;
 nums:cfg names;
 .ptdb.must[all {(type x) in -6 -7 -8 -9h} each nums;"KDB-X: explicit numeric limits required"];
 longs:"j"$nums;
 .ptdb.must[all (0<longs) and longs<0Wj;"KDB-X: positive limits required"];
 .ptdb.must[all 0f=("f"$nums)-"f"$longs;"KDB-X: integer settings required"];
 cfg:names!longs;
 .ptdb.must[cfg[`pageRows]<=min cfg `historyMaxRows`realtimeMaxRows;"KDB-X: page exceeds buffers"];
 .ptdb.must[cfg[`timerTickMs]<=min cfg `historyPeriodMs`realtimePeriodMs;"KDB-X: timer tick exceeds period"];
 .ptdb.must[cfg[`maxContexts]>=2;"KDB-X: two streams require at least two context slots"];
 .ptdb.must[cfg[`workReserveBytes]<cfg[`totalMaxBytes];"KDB-X: reserve exceeds budget"];
 cfg
 };
/ Проверяем запас до новой работы; одна колонка структурной операции может
/ потребовать больше страницы. Точный предел RSS подтверждается на стенде.
withVerifyLimit:{[part] part,(enlist `verifyRows)!enlist config[`pageRows]};
checkBudget:{[extra]
 used:(.Q.w[])[`used];
 .ptdb.must[extra>=0;"KDB-X: invalid memory estimate"];
 .ptdb.must[(used+extra)<=config[`totalMaxBytes];"KDB-X: q heap budget exceeded"];
 1b
 };
/ Накопленное время участков в наносекундах. Состояние, не отдельный журнал.
/ Замеры wall time .z.p; CPU/RSS и аллокации снимает внешний стенд.
recordTime:{[stage;t0] .ptrun.timings[stage]+:"j"$.z.p-t0;1b};
setValidity:{[phase;spec]
 v:`phase`deleteSpec!(phase;spec);
 .ptlife.writeValidity[.ptdb.activeVolume;v];
 .ptrun.validity::v;
 1b
 };
resetContexts:{[]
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
 .ptwrite.checkIsolated .ptdb.activeVolume;
 .ptdb.must[.ptdb.ready and not active;"KDB-X: start requires ready isolated database"];
 .ptdb.checkNoStaging .ptdb.activeVolume;
 cfg:loadSettings overrides;
 .ptdb.must[99h=type calendarBySec;"KDB-X: calendar dictionary required"];
 .ptdb.must[(11h=type key calendarBySec) and 0<count key calendarBySec;"KDB-X: instrument calendars required"];
 .ptdb.must[not any null key calendarBySec;"KDB-X: empty instrument"];
 cs:(key calendarBySec)!align.prepareCalendar each value calendarBySec;
 p:.ptdb.prepareCalcPlan[];
 .ptdb.must[5=sum count each {x[`saved]} each p[`groups];"KDB-X: active M1 coverage changed"];
 .ptlife.checkPlan[.ptdb.activeVolume;p[`fingerprint];cs];
 v:.ptlife.readValidity .ptdb.activeVolume;
 .ptlife.writeValidity[.ptdb.activeVolume;v];
 .ptrun.plan::p;
 .ptrun.config::cfg;
 .ptrun.calendars::cs;
 .ptrun.validity::v;
 resetContexts[];
 .ptrun.buffers::`history`realtime!(sourceTemplate;sourceTemplate);
 .ptrun.prepared::`history`realtime!00b;
 .ptrun.bufferOffsets::`history`realtime!0 0j;
 .ptrun.deadlines::`history`realtime!(.z.p+period `history;.z.p+period `realtime);
 .ptrun.historyScope::`symbol$();
 .ptrun.historyOpen::0b;
 .ptrun.historyChanged::0b;
 .ptrun.finishing::0b;
 .ptrun.job::();
 .ptrun.lastError::"";
 .ptrun.committed::0j;
 .ptrun.noops::0j;
 .ptrun.calcCalls::0j;
 .ptrun.restoreCalls::0j;
 .ptrun.timings::(key timings)!(count timings)#0j;
 .ptrun.lastKind::`history;
 checkBudget cfg[`workReserveBytes];
 .z.ts::{[unused] .ptrun.onTimer[]};
 system "t ",string cfg[`timerTickMs];
 .ptrun.active::1b;
 1b
 };
/ Входной контракт: история явно открывается; оперативные свечи явно final.
/ При занятом буфере клиент повторяет подачу, строки не приняты.
/ P2 остаётся обязательством загрузчика, а не идентификатором в таблице.
beginHistory:{[scope]
 checkActive[];
 .ptdb.must[(not historyOpen) and 0=count job;"KDB-X: operation already open"];
 .ptdb.must[validity[`phase] in `valid`cleared;"KDB-X: resume maintenance first"];
 .ptdb.must[scope[`mode] in `append`change;"KDB-X: invalid history mode"];
 secs:scope[`secids];
 .ptdb.must[(11h=type secs) and 0<count secs;"KDB-X: explicit scope required"];
 .ptdb.must[all secs in key calendars;"KDB-X: unknown instrument"];
 .ptdb.must[not any secs in (buffers `realtime)[`secid];"KDB-X: drain same-series realtime first"];
 if[(validity[`phase]=`cleared) or scope[`mode]=`change;.ptdb.must[0=count buffers `realtime;"KDB-X: drain realtime first"]];
 .ptrun.historyScope::distinct secs;
 .ptrun.historyMode::scope[`mode];
 .ptrun.historyOpen::1b;
 .ptrun.historyChanged::0b;
 .ptrun.finishing::0b;
 `accepted
 };
offer:{[kind;table;rows]
 checkActive[];
 .ptdb.must[kind in `history`realtime;"KDB-X: unknown buffer"];
 .ptdb.must[table=`moex_candles_1m;"KDB-X: source not enabled"];
 if[(0<count job) or prepared kind;:`status`accepted!(`busy;0j)];
 if[(kind=`realtime) and ((validity[`phase]<>`valid) or (historyOpen and historyMode=`change));:`status`accepted!(`busy;0j)];
 .ptinput.validateRows[sourceTemplate;calendars;rows];
 if[0=count rows;:`status`accepted!(`accepted;0j)];
 secs:distinct rows[`secid];
 .ptinput.validateCalendarRows[calendars;rows];
 .ptdb.must[all rows[`ingest_priority]=$[kind=`history;0x01;0x00];"KDB-X: priority/route mismatch"];
 if[kind=`history;.ptdb.must[historyOpen and (not finishing) and all secs in historyScope;"KDB-X: history not accepting"]];
 if[(kind=`realtime) and historyOpen;.ptdb.must[not any secs in historyScope;"KDB-X: same-series history open"]];
 .ptdb.must[not any secs in (buffers otherKind kind)[`secid];"KDB-X: same series pending in other buffer"];
 if[((count rows)+count buffers kind)>limit kind;
  if[count buffers kind;.ptrun.deadlines[kind]:.z.p];
  :`status`accepted!(`busy;0j)];
 checkBudget (config[`workReserveBytes])+sourceBytes*count rows;
 .ptrun.buffers[kind],:rows;
 if[(count buffers kind)>=limit kind;.ptrun.deadlines[kind]:.z.p];
 `status`accepted!(`accepted;count rows)
 };
offerHistory:{[table;rows] offer[`history;table;rows]};
offerRealtime:{[table;rows;closure]
 .ptdb.must[closure=`final;"KDB-X: preview not implemented"];
 offer[`realtime;table;rows]
 };
/ Замораживаем буфер. При глобальном изменении сначала invalid + очистка,
/ потом запись источников; ни одной формулы до окончания истории.
prepareBuffer:{[kind]
 if[prepared kind;:1b];
 raw:buffers kind;
 checkBudget config[`workReserveBytes];
 t0:.z.p;
 r:.ptinput.preflight[sourceTemplate;raw];
 recordTime[`prepare;t0];
 if[r[`change];
  .ptdb.must[(kind=`history) and historyMode=`change;"KDB-X: historical change requires explicit change scope"];
  .ptdb.must[0=count buffers `realtime;"KDB-X: drain realtime before global change"];
  if[validity[`phase]=`valid;startClear[]]];
 .ptrun.noops+:(count raw)-count r[`rows];
 .ptrun.buffers[kind]:r[`rows];
 .ptrun.prepared[kind]:1b;
 .ptrun.bufferOffsets[kind]:0j;
 .ptrun.deadlines[kind]:.z.p;
 1b
 };
/ Холодное восстановление: один шаг чтения и расчёта, никакой записи.
/ Контекст job привязан к инструменту и границе, не продвигает физическую историю.
startRestore:{[kind;sec;bound]
  .ptrun.restoreJobs[kind]:`secid`bound`cursor`state!(sec;bound;2020.12.31D21:00:00.000000000;dispatch.initial plan);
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
  r:dispatch.calculate[plan;`scale`rows`calendar!(`$"1m";rows;calendars sec);ctx];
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
 if[null bound;rememberContext[sec;dispatch.initial plan];:1b];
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
rawRows:{[rows]
 d:.ptdb.definitions[`moex_candles_1m];
 t:d[`template];
 fs:.ptwrite.outputFields `moex_candles_1m;
 vals:{[n;v] n#first v}[count rows;] each (flip t) fs;
 flip (flip rows),fs!vals
 };
/ Общий индекс для вставки/замены. Старые и новые ключи объединяются один раз.
/ Структурная операция ограничена физической месячной частью, не всей базой.
mergePage:{[rows;part]
 part:withVerifyLimit part;
 checkBudget (config[`workReserveBytes])+64j*(part[`rows]+count rows);
 old:get .Q.dd[part[`dir];`begin];
 newTimes:rows[`begin];
 ts:asc distinct old,newTimes;
 oi:old?ts;
 ni:newTimes?ts;
 ni[where ni=count newTimes]:-1j;
 oi[where oi=count old]:0Nj;
 fs:cols .ptdb.definitions[part[`name]][`template];
 checkBudget (config[`workReserveBytes])+64j*count ts;
 t0:.z.p;
 .ptlife.beginMutation[part;`replace;fs;0j;0j;count ts];
 recordTime[`lifecycle;t0];
 t0:.z.p;
 n:.ptwrite.mergeRows[part;rows;oi;ni];
 recordTime[`merge;t0];
 t0:.z.p;
 .ptlife.commitMutation part[`volume];
 recordTime[`lifecycle;t0];
 n
 };
writePage:{[kind;rows]
 checkBudget config[`workReserveBytes];
 sec:first rows[`secid];
 bound:.ptread.boundary series[sec;1j];
 good:validity[`phase]=`valid;
 if[good;if[not contextReady[kind;sec;bound];:0j]];
 part:.ptwrite.preparePart[sec;.ptdb.marketMonth first rows[`begin]];
 if[not good;
  if[(not null bound) and (first rows[`begin])<=bound;
   info:.ptwrite.partInfo[part[`table];part[`dir]];
   mergePage[rows;info];
   .ptrun.committed+:count rows;
   :count rows];
  appendPage[part;rawRows rows];
  .ptrun.committed+:count rows;
  :count rows];
 ctx:contexts sec;
 t0:.z.p;
 r:dispatch.calculate[plan;`scale`rows`calendar!(`$"1m";rows;calendars sec);ctx];
 recordTime[`calculate;t0];
 .ptrun.calcCalls+:1;
 fs:cols .ptdb.definitions[`moex_candles_1m][`template];
 outputValues:(flip rows),r[`columns];
 .ptdb.must[all fs in key outputValues;"KDB-X: incomplete output"];
 out:flip fs!outputValues fs;
 n:appendPage[part;out];
 rememberContext[sec;r[`state]];
 .ptrun.committed+:n;
 n
 };
/ Один flush: один физический месяц/серия/страница либо один шаг подготовки.
/ Оставшиеся строки не проходят повторный preflight. Срок другого буфера неизменен.
flush:{[kind]
 checkActive[];
 .ptdb.must[kind in `history`realtime;"KDB-X: invalid buffer"];
 if[0<count job;:0j];
 if[0=count buffers kind;resetBuffer kind;:0j];
 if[(kind=`realtime) and validity[`phase]<>`valid;:0j];
 if[0<count restoreJobs kind;restoreStep kind;:0j];
 prepareBuffer kind;
 if[0<count job;:0j];
 rows:buffers kind;
 if[0=count rows;resetBuffer kind;:0j];
 / Замороженный буфер уже сгруппирован preflight по инструменту и месяцу.
 / Передаём ограниченный A3-срез, остаток НЕ копируем. До полного сброса
 / хранится исходный ограниченный снимок и один числовой курсор.
 lo:bufferOffsets kind;
 n:config[`pageRows]&((count rows)-lo);
 page:(lo;n) sublist rows;
 sec:first page[`secid];
 mth:.ptdb.marketMonth first page[`begin];
 mismatch:where (page[`secid]<>sec) or mth<>.ptdb.marketMonth page[`begin];
 if[count mismatch;page:(first mismatch)#page];
 done:writePage[kind;page];
 if[done=0;:0j];
 if[kind=`history;.ptrun.historyChanged::1b];
 .ptrun.bufferOffsets[kind]+:done;
 if[(bufferOffsets kind)=count rows;resetBuffer kind];
 done
 };
resetBuffer:{[kind]
 .ptrun.buffers[kind]:sourceTemplate;
 .ptrun.prepared[kind]:0b;
 .ptrun.bufferOffsets[kind]:0j;
 .ptrun.deadlines[kind]:.z.p+period kind;
 1b
 };
/ finishHistory — запрос завершения, НЕ синхронный цикл. step продолжает работу.
finishHistory:{[]
 checkActive[];
 .ptdb.must[historyOpen;"KDB-X: no history operation"];
 .ptrun.finishing::1b;
 .ptrun.deadlines[`history]:.z.p;
 `pending
 };
completeHistory:{[]
 if[not (historyOpen and finishing);:0b];
 if[count buffers `history;:0b];
 if[(validity[`phase]=`cleared) and historyChanged;startRecalc[];:0b];
 if[not validity[`phase] in `valid`cleared;:0b];
 .ptrun.historyOpen::0b;
 .ptrun.historyChanged::0b;
 .ptrun.finishing::0b;
 .ptrun.historyScope::`symbol$();
 1b
 };
abortHistory:{[]
 checkActive[];
 .ptdb.must[historyOpen and 0=count job;"KDB-X: cannot abort active maintenance"];
 dropped:(count buffers `history)-bufferOffsets `history;
 resetBuffer `history;
 resetContexts[];
 .ptrun.historyOpen::0b;
 .ptrun.historyChanged::0b;
 .ptrun.finishing::0b;
 .ptrun.historyScope::`symbol$();
 `status`discardedUncommitted!(`aborted;dropped)
 };

/ Один исполнитель. При двух готовых буферах чередуем, начиная с realtime.
/ Это выбранная простая политика справедливости для стенда; не измеренный оптимум.
chooseKind:{[]
 h:(0<count buffers `history) and ((.z.p>=deadlines `history) or finishing);
 r:(validity[`phase]=`valid) and (0<count buffers `realtime) and .z.p>=deadlines `realtime;
 if[h and r;:$[lastKind=`realtime;`history;`realtime]];
 $[r;`realtime;h;`history;`]
 };
step:{[]
 checkActive[];
 if[0<count job;
  k:job[`kind];
  if[k=`clear;:clearStep[]];
  if[k=`recalculate;:recalcStep[]];
  if[k=`delete;:deleteStep[]];
  '"KDB-X: unknown maintenance operation"];
 if[not validity[`phase] in `valid`cleared;:`resumeRequired];
 / Завершение уже опустевшей истории не должно голодать за realtime.
 if[(historyOpen and finishing) and 0=count buffers `history;
  if[completeHistory[];:`committed];
  :`pending];
 k:chooseKind[];
 if[k<>`;
  .ptrun.lastKind::k;
  flush k;
  :`pending];
 if[historyOpen and finishing;completeHistory[];:`pending];
 `idle
 };
/ Ошибка таймера не маскирует незавершённую запись. Остановить новые команды.
timerError:{[err] .ptrun.lastError::err;system "t 0";`fault};
onTimer:{[]
 if[(not active) or 0<count lastError;:`idle];
 if[not .ptdb.ready;system "t 0";:`fault];
 @[step;(::);timerError]
 };
stop:{[]
 assertIdle[];
 system "t 0";
 .ptrun.active::0b;
 resetContexts[];
 1b
 };
status:{[]
 `active`databaseReady`validity`historyOpen`finishing`pending`bufferRows`deadlines`committed`noops`calcCalls`restoreCalls`maintenance`timingsNs`memory`lastError!(active;.ptdb.ready;validity;historyOpen;finishing;$[active;`history`realtime!((count each value buffers)-value bufferOffsets);()];$[active;`history`realtime!count each value buffers;()];deadlines;committed;noops;calcCalls;restoreCalls;$[0<count job;`kind`partIndex#job;()];timings;.Q.w[];lastError)
 };
\d .
