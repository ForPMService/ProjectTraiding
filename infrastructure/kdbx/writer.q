/ ProjectTraiding: первый инкремент писателя. Ручной режим, только временный том.
/ Не запускать на рабочем томе. Не изменяет init.q, storage.q или V001.
/ Поддерживает только продолжение ряда завершённых свечей 1m одного инструмента.
\d .ptwrite

instrument:`;
limit:0j;
volumeRoot:`;
context:();
calendar:();
buffer:.ptcalc.minuteSource[];
lastWritten:0Np;

checkActive:{[]
 .ptdb.must[not `=instrument;"KDB-X: start minute writer first"];
 .ptdb.must[.ptdb.ready and volumeRoot~.ptdb.activeVolume;"KDB-X: database not ready or switched"];
 1b
 };

/ Проверяем весь физический диапазон инструмента при старте. В первом инкременте
/ восстановление после рестарта ещё не реализовано, поэтому непустая история запрещена.
start:{[sec;maxRows;cal]
 .ptdb.must[.ptdb.bootMode~"manual";"KDB-X: manual mode required"];
 .ptdb.must[.ptdb.ready;"KDB-X: open temporary database first"];
 vol:.ptdb.activeVolume;
 .ptdb.must[(.ptdb.pathText vol) like "/tmp/ptdb-check-*/db-check";"KDB-X: use isolated /tmp/ptdb-check-*/db-check volume"];
 .ptdb.must[`=instrument;"KDB-X: writer already started"];
 .ptdb.must[-11h=type sec;"KDB-X: symbol instrument required"];
 .ptdb.must[sec<>`;"KDB-X: empty instrument"];
 .ptdb.must[(-7h=type maxRows) and (maxRows>0) and maxRows<0Wj;"KDB-X: positive long maxRows required"];
 seg:.Q.dd[.ptdb.segmentDir vol;.ptdb.segmentName sec];
 if[.ptdb.isDir seg;
  paths:.Q.dd[seg;] each key seg;
  sizes:{count get .Q.dd[.Q.dd[x;`moex_candles_1m];`begin]} each paths;
  .ptdb.must[0=sum sizes;"KDB-X: nonempty minute history; restoration is not implemented in increment 01"]];
 newcal:.ptcalc.prepareCalendar cal;
 .ptwrite.instrument::sec;
 .ptwrite.volumeRoot::vol;
 .ptwrite.limit::maxRows;
 .ptwrite.calendar::newcal;
 .ptwrite.context::.ptcalc.minuteState[];
 1b
 };

/ Типы и порядок определены действующей V001, не дублируем их списком.
validate:{[rows]
 .ptdb.must[98h=type rows;"KDB-X: source must be a simple table"];
 .ptdb.must[(cols buffer)~cols rows;"KDB-X: source columns mismatch"];
 .ptdb.must[(type each value flip buffer)~type each value flip rows;"KDB-X: source column types mismatch"];
 .ptdb.must[all rows[`secid]=instrument;"KDB-X: wrong instrument"];
 .ptdb.must[all rows[`ingest_priority] in 0x0001;"KDB-X: invalid source priority"];
 .ptdb.must[not any null rows[`begin];"KDB-X: missing begin"];
 .ptdb.must[not any null rows[`end];"KDB-X: missing end"];
 .ptdb.must[all 0=("j"$rows[`begin]) mod 60000000000j;"KDB-X: unaligned candle begin"];
 .ptdb.must[all (rows[`end]>=rows[`begin]) and rows[`end]<=rows[`begin]+0D00:01:00.000000000;"KDB-X: invalid candle interval"];
 numeric:(flip rows) `open`close`high`low`volume`value;
 .ptdb.must[all {all (not null x) and (abs "f"$x)<0w} each numeric;"KDB-X: missing or nonfinite source number"];
 .ptdb.must[all rows[`volume]>=0f;"KDB-X: negative volume"];
 .ptdb.must[all (rows[`high]>=rows[`open]) and (rows[`high]>=rows[`close]) and (rows[`low]<=rows[`open]) and rows[`low]<=rows[`close];"KDB-X: invalid OHLC"];
 if[not null lastWritten;.ptdb.must[all rows[`begin]>lastWritten;"KDB-X: historical change or replacement is not supported in increment 01"]];
 1b
 };

offer:{[rows]
 checkActive[];
 validate rows;
 .ptdb.must[limit>=(count buffer)+count rows;"KDB-X: buffer limit; flush first"];
 / Проверка завершённости/полноты исходного диапазона — контракт вызывающей стороны.
 .ptwrite.buffer,:rows;
 count buffer
 };

/ Идентичные повторы удаляем. Из версий выбираем максимальный приоритет.
/ При различающихся строках одинакового максимального приоритета — явная ошибка,
/ пока правило равноприоритетной коррекции не реализовано.
normalize:{[rows]
 if[all (1 _ rows[`begin])>-1 _ rows[`begin];:rows];
 t:`begin`ingest_priority xasc distinct rows;
 g:group t[`begin];
 inds:last each value g;
 previnds:inds-1;
 clash:(previnds>=0) and ((t[`begin] inds)=(t[`begin] previnds)) and (t[`ingest_priority] inds)=(t[`ingest_priority] previnds);
 .ptdb.must[not any clash;"KDB-X: conflicting versions at the same priority"];
 t inds
 };

/ Физическая допись. Маркер незавершённой операции обнаруживается штатным openDb
/ через checkNoStaging. Это не WAL и не гарантия восстановления после сбоя питания.
/ В первом инкременте полный контроль таблицы и повторное открытие логических рядов
/ выполняются при каждом РУЧНОМ flush; в горячий путь переносить их без измерения нельзя.
appendMonth:{[mth;out]
 name:`moex_candles_1m;
 .ptdb.ensurePart[instrument;mth];
 .ptdb.refreshDb[];
 dir:.ptdb.tableDir[volumeRoot;name;instrument;mth];
 dst:.Q.dd[dir;`];
 n0:count get .Q.dd[dir;`begin];
 if[n0>0;
  .ptdb.must[(first out[`begin])>last get .Q.dd[dir;`begin];"KDB-X: append overlaps physical history"]];
 mark:.Q.dd[.ptdb.stageDir volumeRoot;`minuteAppend];
 .ptdb.must[not .ptdb.pathExists mark;"KDB-X: previous append incomplete"];
 mark set `table`secid`month`rowsBefore`rowsAdded!(name;instrument;mth;n0;count out);
 .ptdb.ready::0b;
 dst upsert .Q.en[.ptdb.dbDir volumeRoot;out];
 .ptdb.must[(n0+count out)=.ptdb.checkTable[dir;name;0b];"KDB-X: append row count mismatch"];
 .ptdb.must[(last out[`begin])=last get .Q.dd[dir;`begin];"KDB-X: append tail mismatch"];
 .ptdb.loadVolume volumeRoot;
 hdel mark;
 .ptdb.must[not .ptdb.pathExists mark;"KDB-X: incomplete marker cleanup"];
 .ptdb.ready::1b;
 count out
 };

flush:{[]
 checkActive[];
 if[0=count buffer;:0j];
 rows:normalize buffer;
 mths:distinct .ptdb.marketMonth rows[`begin];
 .ptdb.must[1=count mths;"KDB-X: increment 01 flush must contain one calendar month"];
 result:.ptcalc.minuteFeatures[context;calendar;rows];
 out:result 0;
 n:appendMonth[first mths;out];
 / Состояние закрепляется только после успешной записи и проверки.
 .ptwrite.context::result 1;
 .ptwrite.lastWritten::last rows[`begin];
 .ptwrite.buffer::.ptcalc.minuteSource[];
 n
 };

\d .
