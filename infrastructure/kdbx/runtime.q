/ Управляющий контур первого M1-инкремента. Только ручной изолированный том.
/ Два независимых A0-буфера. Поддержаны закрытые свечи и append-only.
/ Backfill, corrections, preview, delete и рабочий IPC намеренно не активированы.
\d .ptrun
plan:();
config:();
calendars:(`symbol$())!();
contexts:(`symbol$())!();
buffers:();
deadlines:();
historyScope:`symbol$();
historyOpen:0b;
active:0b;
lastError:"";
committed:0j;
noops:0j;
calcCalls:0j;
dispatch:use `ptdispatch;
align:use `ptalign;
sourceTemplate:.ptread.sourceTemplate[];
typeBytes:4 5 6 7 8 9 11 12h!1 2 4 8 4 8 8 8j;
sourceBytes:sum typeBytes type each value flip sourceTemplate;
checkActive:{[]
 .ptdb.must[active and .ptdb.ready;"KDB-X: runtime or database not ready"];
 .ptdb.must[0=count lastError;"KDB-X: timer fault; inspect and restart isolated session"];
 .ptwrite.checkIsolated .ptdb.activeVolume;
 1b
 };
period:{[kind] "n"$1000000j*"j"$config[$[kind=`history;`historyPeriodMs;`realtimePeriodMs]]};
limit:{[kind] config[$[kind=`history;`historyMaxRows;`realtimeMaxRows]]};
otherKind:{$[x=`history;`realtime;`history]};
series:{[sec;n] `table`secid`limit!(`moex_candles_1m;sec;n)};
validateSettings:{[s]
 keys:`historyMaxRows`realtimeMaxRows`totalMaxBytes`pageRows`timerTickMs;
 .ptdb.must[all keys in key s;"KDB-X: explicit buffer/page/timer limits required"];
 nums:s keys;
 .ptdb.must[all {(-7h=type x) and (x>0) and x<0Wj} each nums;"KDB-X: positive finite long limits required"];
 .ptdb.must[s[`pageRows]<=min s `historyMaxRows`realtimeMaxRows;"KDB-X: page size exceeds buffer limits"];
 .ptdb.must[s[`timerTickMs]<=20000;"KDB-X: timer tick exceeds period"];
 .ptdb.must[s[`pageRows]<=s[`totalMaxBytes] div sourceBytes;"KDB-X: logical source byte limit too small"];
 1b
 };
start:{[settings;calendarBySec]
 .ptwrite.checkIsolated .ptdb.activeVolume;
 .ptdb.must[.ptdb.ready and not active;"KDB-X: start requires ready isolated database and stopped runtime"];
 .ptdb.checkNoStaging .ptdb.activeVolume;
 validateSettings settings;
 .ptdb.must[99h=type calendarBySec;"KDB-X: calendars must be keyed by instrument"];
 .ptdb.must[(11h=type key calendarBySec) and 0<count key calendarBySec;"KDB-X: instrument calendars required"];
 .ptdb.must[not any null key calendarBySec;"KDB-X: empty instrument"];
 cs:(key calendarBySec)!align.prepareCalendar each value calendarBySec;
 p:.ptdb.prepareCalcPlan[];
 .ptdb.must[5=sum count each {x[`saved]} each p[`groups];"KDB-X: M1 active coverage changed"];
 / Нельзя присоединять старые выходы неизвестной версии. Первый запуск — пустая M1 история.
 / После запуска допускается холодный контекст только для сессии с тем же durable stamp.
 .ptlife.checkPlan[.ptdb.activeVolume;p[`fingerprint];cs];
 .ptrun.plan::p;
 / Словарь config сохраняет имена периодов, а не позиционный список.
 .ptrun.config::settings,((`historyPeriodMs`realtimePeriodMs)!((p[`runtime]) `historyPeriodMs`realtimePeriodMs));
 .ptrun.calendars::cs;
 .ptrun.contexts::(`symbol$())!();
 .ptrun.buffers::`history`realtime!(sourceTemplate;sourceTemplate);
 .ptrun.deadlines::`history`realtime!(.z.p+period `history;.z.p+period `realtime);
 .ptrun.historyScope::`symbol$();
 .ptrun.historyOpen::0b;
 .ptrun.lastError::"";
 .ptrun.committed::0j;
 .ptrun.noops::0j;
 .ptrun.calcCalls::0j;
 .z.ts::{[unused] .ptrun.onTimer[]};
 system "t ",string settings[`timerTickMs];
 .ptrun.active::1b;
 1b
 };
validateRows:{[rows]
 .ptdb.must[98h=type rows;"KDB-X: source must be a simple table"];
 .ptdb.must[(cols sourceTemplate)~cols rows;"KDB-X: source columns mismatch"];
 .ptdb.must[(type each value flip sourceTemplate)~type each value flip rows;"KDB-X: source types mismatch"];
 .ptdb.must[all rows[`secid] in key calendars;"KDB-X: missing instrument calendar"];
 .ptdb.must[all rows[`ingest_priority] in 0x0001;"KDB-X: invalid source priority"];
 .ptdb.must[not any null rows[`begin];"KDB-X: missing begin"];
 .ptdb.must[not any null rows[`end];"KDB-X: missing end"];
 .ptdb.must[all 0=("j"$rows[`begin]) mod 60000000000j;"KDB-X: unaligned candle begin"];
 .ptdb.must[all (rows[`end]>=rows[`begin]) and rows[`end]<=rows[`begin]+0D00:01:00.000000000;"KDB-X: invalid candle interval"];
 numeric:(flip rows) `open`close`high`low`volume`value;
 .ptdb.must[all {all (not null x) and (abs "f"$x)<0w} each numeric;"KDB-X: missing/nonfinite source number"];
 .ptdb.must[all rows[`volume]>=0f;"KDB-X: negative volume"];
 .ptdb.must[all (rows[`high]>=rows[`open]) and (rows[`high]>=rows[`close]) and (rows[`low]<=rows[`open]) and rows[`low]<=rows[`close];"KDB-X: invalid OHLC"];
 1b
 };
validateCalendarRows:{[rows]
 .ptdb.marketMonth rows[`begin];
 g:group rows[`secid];
 secs:key g;
 i:0;
 while[i<count secs;
  sec:secs i;
  align.calendarPositions[(calendars sec)[`starts];rows[`begin] g sec];
  i+:1];
 1b
 };
/ P1: проверка точного finite-представления, не приблизительный q-match.
sameAtom:{[a;b]
 if[(type a)<>type b;:0b];
 if[(type a) in -8 -9h;:0f=("f"$a)-"f"$b];
 a~b
 };
sameRow:{[a;b] all sameAtom'[value a;value b]};
pickVersion:{[rows;idx]
 pri:rows[`ingest_priority] idx;
 best:idx where pri=max pri;
 a:rows first best;
 .ptdb.must[all sameRow[a;] each {x y}[rows;] each best;"KDB-X: conflicting versions at the same priority"];
 first best
 };
normalizeSeries:{[rows]
 if[0=count rows;:rows];
 if[all (1 _ rows[`begin])>-1 _ rows[`begin];:rows];
 t:`begin`ingest_priority xasc rows;
 inds:value group t[`begin];
 t pickVersion[t;] each inds
 };
/ До первого изменения проверяются все ключи текущего буфера. Входные порции
/ могут повторяться; новая историческая вставка или correction не поддерживается.
sameColumn:{[a;b]
 .ptdb.must[(type a)=type b;"KDB-X: replay type mismatch"];
 if[(type a) in 8 9h;:0f=("f"$a)-"f"$b];
 a=b
 };
checkOverlap:{[sec;rows]
 old:.ptread.readKeys[series[sec;count rows];cols sourceTemplate;rows[`begin]];
 .ptdb.must[(count rows)=count old;"KDB-X: historical overlap length mismatch"];
 a:rows[`ingest_priority];
 b:old[`ingest_priority];
 .ptdb.must[all a<=b;"KDB-X: higher-priority correction requires global lifecycle"];
 eq:and/ sameColumn'[value flip rows;value flip old];
 .ptdb.must[all (a<b) or eq;"KDB-X: conflicting closed version"];
 1b
 };
preflight:{[rows]
 out:sourceTemplate;
 if[0=count rows;:out];
 g:group rows[`secid];
 secs:key g;
 i:0;
 while[i<count secs;
  sec:secs i;
  t:normalizeSeries rows g sec;
  bound:.ptread.boundary series[sec;1j];
  if[null bound;out,:t];
  if[not null bound;
   overlap:where t[`begin]<=bound;
   keep:(count t)#1b;
   if[count overlap;checkOverlap[sec;t overlap];keep[overlap]:0b];
   out,:t where keep];
  i+:1];
 out
 };
beginHistory:{[scope]
 checkActive[];
 .ptdb.must[not historyOpen;"KDB-X: history operation already open"];
 .ptdb.must[scope[`mode]=`append;"KDB-X: only append history operation is enabled"];
 secs:scope[`secids];
 .ptdb.must[(11h=type secs) and 0<count secs;"KDB-X: explicit history scope required"];
 .ptdb.must[all secs in key calendars;"KDB-X: invalid history scope"];
 .ptdb.must[not any secs in (buffers `realtime)[`secid];"KDB-X: drain same-series realtime first"];
 .ptrun.historyScope::distinct secs;
 .ptrun.historyOpen::1b;
 `accepted
 };
offer:{[kind;table;rows]
 checkActive[];
 .ptdb.must[kind in `history`realtime;"KDB-X: invalid buffer"];
 .ptdb.must[table=`moex_candles_1m;"KDB-X: source table not enabled"];
 validateRows rows;
 if[0=count rows;:`accepted`pending!(0j;count buffers kind)];
 secs:distinct rows[`secid];
 validateCalendarRows rows;
 .ptdb.must[all rows[`ingest_priority]=$[kind=`history;0x01;0x00];"KDB-X: priority does not match input route"];
 if[kind=`history;.ptdb.must[historyOpen and all secs in historyScope;"KDB-X: history scope mismatch"]];
 if[(kind=`realtime) and historyOpen;.ptdb.must[not any secs in historyScope;"KDB-X: same-series history still open"]];
 / Ограниченный инкремент: независимые серии в двух буферах. Пересечение
/ по одной серии отклоняется явно, пока не реализована совместная готовность.
 .ptdb.must[not any secs in (buffers otherKind kind)[`secid];"KDB-X: same series pending in other buffer; retry after drain"];
 .ptdb.must[((count rows)+(count buffers kind))<=limit kind;"KDB-X: buffer limit; flush/retry"];
 n:(count rows)+sum count each value buffers;
 .ptdb.must[n<=config[`totalMaxBytes] div sourceBytes;"KDB-X: logical source byte limit; flush/retry"];
 .ptrun.buffers[kind],:rows;
 if[(count buffers kind)>=limit kind;.ptrun.deadlines[kind]:.z.p;flush kind];
 `accepted`pending!(count rows;count buffers kind)
 };
offerHistory:{[table;rows] offer[`history;table;rows]};
offerRealtime:{[table;rows;closure]
 .ptdb.must[closure=`final;"KDB-X: only explicitly finalized candles are enabled"];
 offer[`realtime;table;rows]
 };
restore:{[sec;bound]
 ctx:dispatch.initial plan;
 if[null bound;:ctx];
 cursor:2020.12.31D21:00:00.000000000;
 finish:bound+0D00:00:00.000000001;
 fields:`secid`begin`high`low`close`volume;
 sr:series[sec;config[`pageRows]];
 while[cursor<finish;
  req:`columns`from`to!(fields;cursor;finish);
  page:.ptread.readContext[sr;req];
  rows:page[`rows];
  if[count rows;
   work:`scale`rows`calendar!(`$"1m";rows;calendars sec);
   r:dispatch.calculate[plan;work;ctx];
   ctx:r[`state]];
  .ptdb.must[page[`next]>cursor;"KDB-X: restore cursor did not advance"];
  cursor:page[`next]];
 .ptdb.must[ctx[`boundary]=bound;"KDB-X: cold restore boundary mismatch"];
 ctx
 };
contextFor:{[sec;bound]
 if[sec in key contexts;
  ctx:contexts sec;
  if[(ctx[`boundary])~bound;:ctx]];
 restore[sec;bound]
 };
writePage:{[rows]
 sec:first rows[`secid];
 bound:.ptread.boundary series[sec;1j];
 ctx:contextFor[sec;bound];
 work:`scale`rows`calendar!(`$"1m";rows;calendars sec);
 r:dispatch.calculate[plan;work;ctx];
 .ptrun.calcCalls+:1;
 d:.ptdb.definitions[`moex_candles_1m];
 colsOut:cols d[`template];
 colsVals:(flip rows),r[`columns];
 .ptdb.must[all colsOut in key colsVals;"KDB-X: incomplete physical output"];
 out:flip colsOut!colsVals colsOut;
 part:.ptwrite.preparePart[sec;.ptdb.marketMonth first rows[`begin]];
 .ptlife.begin[part;out];
 result:.ptwrite.append[part;out];
 .ptlife.commit[part;result];
 .ptrun.contexts[sec]:r[`state];
 .ptrun.committed+:count out;
 count out
 };
flush:{[kind]
 checkActive[];
 .ptdb.must[kind in `history`realtime;"KDB-X: invalid buffer"];
 raw:buffers kind;
 if[0=count raw;
  .ptrun.deadlines[kind]:.z.p+period kind;
  :0j];
 readyRows:preflight raw;
 ignored:(count raw)-count readyRows;
 if[0=count readyRows;
  .ptrun.noops+:ignored;
  .ptrun.buffers[kind]:sourceTemplate;
  .ptrun.deadlines[kind]:.z.p+period kind;
  :0j];
 sec:first readyRows[`secid];
 mth:.ptdb.marketMonth first readyRows[`begin];
 idx:where (readyRows[`secid]=sec) and mth=.ptdb.marketMonth readyRows[`begin];
 n:config[`pageRows]&count idx;
 page:readyRows n#idx;
 done:writePage page;
 .ptrun.noops+:ignored;
 .ptrun.buffers[kind]:readyRows where not (til count readyRows) in n#idx;
 / Если остаток есть, сохраняем старый срок: следующая порция уже готова к сбросу.
 if[0=count buffers kind;.ptrun.deadlines[kind]:.z.p+period kind];
 done
 };
finishHistory:{[]
 checkActive[];
 .ptdb.must[historyOpen;"KDB-X: history not open"];
 while[count buffers `history;flush `history];
 .ptrun.historyScope::`symbol$();
 .ptrun.historyOpen::0b;
 `committed
 };
abortHistory:{[]
 checkActive[];
 .ptdb.must[historyOpen;"KDB-X: history not open"];
 / Подтверждённые append-порции остаются согласованным префиксом.
 / Отменяются только явно отозванные, ещё не подтверждённые строки.
 dropped:count buffers `history;
 .ptrun.buffers[`history]:sourceTemplate;
 .ptrun.historyOpen::0b;
 .ptrun.historyScope::`symbol$();
 .ptrun.deadlines[`history]:.z.p+period `history;
 `aborted`discardedUncommitted!(1b;dropped)
 };
timerError:{[err] .ptrun.lastError::err;system "t 0";0j};
onTimer:{[]
 if[not active;:0j];
 if[0<count lastError;:0j];
 if[not .ptdb.ready;system "t 0";:0j];
 if[.z.p>=deadlines `realtime;@[flush;`realtime;timerError]];
 if[0<count lastError;:0j];
 if[.ptdb.ready and .z.p>=deadlines `history;@[flush;`history;timerError]];
 1b
 };
stop:{[]
 .ptdb.must[active;"KDB-X: runtime stopped"];
 .ptdb.must[not historyOpen;"KDB-X: finish/abort history first"];
 .ptdb.must[0=sum count each value buffers;"KDB-X: pending rows; flush first"];
 .ptdb.must[.ptdb.ready;"KDB-X: resolve physical failure first"];
 system "t 0";
 .ptrun.active::0b;
 .ptrun.contexts::(`symbol$())!();
 1b
 };
status:{[]
 `active`databaseReady`historyOpen`pending`deadlines`committed`noops`calcCalls`lastError!(active;.ptdb.ready;historyOpen;$[active;`history`realtime!count each value buffers;()];deadlines;committed;noops;calcCalls;lastError)
 };
\d .
