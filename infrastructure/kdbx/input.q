/ Вход обоих потоков. Здесь нет физических изменений и расчёта признаков.
\d .ptinput
align:use `ptalign;
calendarPositions:align[`calendarPositions];
templates:(key .ptdb.definitions)!.ptread.sourceFor each key .ptdb.definitions;
/ Считаем размер типизированных векторов. Текст учитывается отдельно.
rowWidth:{[t]
 widths:0 4 5 6 7 8 9 10 11 12 14h!8 1 2 4 8 4 8 1 8 8 4j;
 sizes:widths type each value flip t;
 .ptdb.must[not any null sizes;"KDB-X: unsupported source type"];
 sum sizes
 };
widthsByTable:(key templates)!rowWidth each value templates;
inputBytes:{[name;rows]
 total:(count rows)*widthsByTable name;
 fs:.ptdb.definitions[name][`nullableTextColumns];
 if[count fs;total+:sum {sum count each x} each (flip rows) fs];
 total
 };
validText:{[v] (10h=type v) or v~.ptdb.nullableTextNull};
validateCandles:{[kind;name;rows]
 .ptdb.must[all rows[`ingest_priority]=.ptdb.ingestPriorities kind;"KDB-X: priority/route mismatch"];
 .ptdb.must[all (rows[`end]>=rows[`begin]) and rows[`end]<0Wp;"KDB-X: invalid candle interval"];
 if[name=`moex_candles_1m;
  .ptdb.must[all 0=("j"$rows[`begin]) mod 60000000000j;"KDB-X: unaligned candle begin"];
  .ptdb.must[all rows[`end]<=rows[`begin]+0D00:01:00.000000000;"KDB-X: invalid minute interval"]];
 numeric:(flip rows) `open`close`high`low`volume`value;
 .ptdb.must[all {all (not null x) and (abs "f"$x)<0w} each numeric;"KDB-X: missing/nonfinite source number"];
 .ptdb.must[all rows[`volume]>=0f;"KDB-X: negative volume"];
 .ptdb.must[all (rows[`high]>=rows[`open]) and (rows[`high]>=rows[`close]) and (rows[`low]<=rows[`open]) and rows[`low]<=rows[`close];"KDB-X: invalid OHLC"];
 1b
 };
validateCalendarRows:{[calendars;rows]
 g:group rows[`secid];
 secs:key g;
 i:0;
 while[i<count secs;
  sec:secs i;
  calendarPositions[(calendars sec)[`starts];rows[`begin] g sec];
  i+:1];
 1b
 };
validateRows:{[kind;name;calendars;rows]
 .ptdb.must[name in key templates;"KDB-X: unknown source"];
 t:templates name;
 d:.ptdb.definitions name;
 .ptdb.must[98h=type rows;"KDB-X: source must be a simple table"];
 .ptdb.must[(cols t)~cols rows;"KDB-X: source columns mismatch"];
 .ptdb.must[(type each value flip t)~type each value flip rows;"KDB-X: source types mismatch"];
 if[0=count rows;:1b];
 allowed:key calendars;
 if[name=`moex_futoi_5m;allowed,:.ptgraph.assets .ptrun.markets];
 .ptdb.must[all rows[`secid] in allowed;"KDB-X: missing instrument calendar"];
 .ptdb.must[all {not any null x} each (flip rows) d[`logicalKey];"KDB-X: missing source key"];
 .ptdb.marketMonth rows[d[`eventTimeColumn]];
 if[d[`versionColumn]=`ingest_priority;
  validateCandles[kind;name;rows];
  if[name=`moex_candles_1m;validateCalendarRows[calendars;rows]];
  :1b];
 .ptdb.must[all (rows[`ingested_at]>-0Wp) and rows[`ingested_at]<0Wp;"KDB-X: invalid ingested_at"];
 if[`clgroup in cols rows;
  .ptdb.must[all rows[`clgroup] in value .ptdb.clgroupCodes;"KDB-X: unknown clgroup"]];
 fs:d[`nullableTextColumns];
 if[count fs;
  .ptdb.must[all {all validText each x} each (flip rows) fs;"KDB-X: invalid nullable text"]];
 1b
 };
/ Ограничение каждой строки тем интервалом, который объявлен именно для её пары.
checkRangeRows:{[scope;name;rows]
 ix:where scope[`table]=name;
 ids:(scope[`secid] ix)?rows[`secid];
 .ptdb.must[all ids<count ix;"KDB-X: undeclared series"];
 ids:ix ids;
 stamps:rows[.ptdb.definitions[name][`eventTimeColumn]];
 .ptdb.must[all (stamps>=scope[`from] ids) and stamps<scope[`to] ids;"KDB-X: row outside replacement range"];
 distinct ids
 };
/ P1. Сравнение без погрешности q-match для чисел. Два NULL равны.
/ Вложенные векторы сравниваем по отдельности, различая 0#0x00 и "".
sameColumn:{[a;b]
 .ptdb.must[(type a)=type b;"KDB-X: replay type mismatch"];
 if[0h=type a;:a~'b];
 if[(type a) in 8 9h;:((null a) and null b) or 0f=("f"$a)-"f"$b];
 a=b
 };
sameRows:{[a;storedRows]
 eq:&/[sameColumn'[value flip a;value flip storedRows]];
 eq
 };
/ На упорядоченном входе с уникальным временем сортировка не нужна.
/ Иначе один раз сортируем ряд по ключу и версии. Проверяем равенство
/ всех строк с максимальной версией внутри каждой группы одинаковых ключей.
normalizeSeries:{[d;rows]
 stamps:rows[d[`eventTimeColumn]];
 if[all (1 _ stamps)>-1 _ stamps;:rows];
 fs:1 _ d[`logicalKey];
 ver:d[`versionColumn];
 t:(fs,enlist ver) xasc rows;
 starts:|/[differ each (flip t) fs];
 if[all starts;:t];
 winners:-1+(1 _ where starts),count t;
 ix:winners ((sums "j"$starts)-1);
 vv:t[ver];
 tie:where ((til count t)<>ix) and vv=vv ix;
 if[count tie;
  .ptdb.must[all sameRows[t tie;t ix tie];"KDB-X: conflicting versions within buffer"]];
 t winners
 };
/ Вставка более раннего ключа или смена приоритета закрытой свечи
/ требует истории с явными границами. Разные ключи на вершине независимы.
classifyPart:{[name;sec;mth;rows;bound]
 if[null bound;:`rows`change!(rows;0b)];
 d:.ptdb.definitions name;
 stamps:rows[d[`eventTimeColumn]];
 if[(first stamps)>bound;:`rows`change!(rows;0b)];
 dir:.ptdb.tableDir[.ptdb.activeVolume;name;sec;mth];
 if[not .ptdb.pathExists dir;:`rows`change!(rows;1b)];
 prefix:where stamps<=bound;
 idx:.ptread.lookup[name;dir;sec;rows prefix];
 hit:where not null idx;
 keep:(count rows)#1b;
 changed:0b;
 if[count hit;
  matched:prefix hit;
  phys:idx hit;
  ver:d[`versionColumn];
  ap:rows[ver] matched;
  bp:.ptread.readIndices[dir;ver;phys];
  ties:where ap=bp;
  if[count ties;
   a:rows matched ties;
   fs:cols a;
   storedRows:flip fs!.ptread.readIndices[dir;;phys ties] each fs;
   .ptdb.must[all sameRows[a;storedRows];"KDB-X: conflicting closed version"]];
  keep[matched]:ap>bp;
  changed:(ver=`ingest_priority) and any ap>bp];
 changed:changed or any keep and stamps<bound;
 `rows`change!(rows where keep;changed)
 };
/ Нормализация и проверка одного инструмента до первой записи буфера.
classifySeries:{[name;sec;rows]
 d:.ptdb.definitions name;
 t:normalizeSeries[d;rows];
 bound:.ptread.edgeTime[name;sec;1b];
 if[name in .ptdb.commonTables;:classifyPart[name;sec;0Nm;t;bound]];
 if[null bound;:`rows`change!(t;0b)];
 if[bound<first t[d[`eventTimeColumn]];:`rows`change!(t;0b)];
 groups:group .ptdb.marketMonth t[d[`eventTimeColumn]];
 ms:key groups;
 out:templates name;
 change:0b;
 i:0;
 while[i<count ms;
  r:classifyPart[name;sec;ms i;t groups ms i;bound];
  out,:r[`rows];
  change:change or r[`change];
  i+:1];
 `rows`change!(out;change)
 };
preflight:{[name;rows]
 out:templates name;
 change:0b;
 groups:group rows[`secid];
 secs:asc key groups;
 i:0;
 while[i<count secs;
  sec:secs i;
  r:classifySeries[name;sec;rows groups sec];
  out,:r[`rows];
  change:change or r[`change];
  i+:1];
 `rows`change!(out;change)
 };
\d .
