/ Управляющий контур: проверка, сортировка, P1.
/ Читает физические ключи через reader; не меняет буферы, файлы и контексты.
\d .ptinput
align:use `ptalign;
validateRows:{[sourceTemplate;calendars;rows]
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
validateCalendarRows:{[calendars;rows]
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
/ Сравнение исходных векторов: P1, точная конечная арифметика без приблизительного match.
sameColumn:{[a;b]
 .ptdb.must[(type a)=type b;"KDB-X: replay type mismatch"];
 if[(type a) in 8 9h;:0f=("f"$a)-"f"$b];
 a=b
 };

/ P1: проверка ВСЕЙ замороженной порции один раз до первой мутации.
/ Вставка/исправление — разрешены только в историческом режиме change.
/ Никакого повторного preflight остатка после каждой физической страницы.
classifyMonth:{[sourceTemplate;sec;rows;bound]
 n:count rows;
 keep:n#1b;
 changed:0b;
 if[null bound;:`rows`change!(rows;0b)];
 mth:.ptdb.marketMonth first rows[`begin];
 oldIx:where rows[`begin]<=bound;
 if[0=count oldIx;:`rows`change!(rows;0b)];
 if[not mth in .ptread.months sec;:`rows`change!(rows;1b)];
 dir:.ptdb.tableDir[.ptdb.activeVolume;`moex_candles_1m;sec;mth];
 b:get .Q.dd[dir;`begin];
 ts:rows[`begin] oldIx;
 ix:b binr ts;
 hit:(ix<count b) and ts=b ix;
 if[any not hit;changed:1b];
 matched:oldIx where hit;
 if[count matched;
  a:rows matched;
  storedRows:.ptread.readKeys[.ptread.minuteSeries[sec;count matched];cols sourceTemplate;a[`begin]];
  ap:a[`ingest_priority];
  bp:storedRows[`ingest_priority];
  eq:and/ sameColumn'[value flip a;value flip storedRows];
  .ptdb.must[not any (ap=bp) and not eq;"KDB-X: conflicting closed version"];
  keep[matched]:ap>bp;
  if[any ap>bp;changed:1b]];
 `rows`change!(rows where keep;changed)
 };
classifySeries:{[sourceTemplate;sec;rows]
 t:normalizeSeries rows;
 bound:.ptread.boundary .ptread.minuteSeries[sec;1j];
 groups:group .ptdb.marketMonth t[`begin];
 ms:key groups;
 out:sourceTemplate;
 change:0b;
 i:0;
 while[i<count ms;
  r:classifyMonth[sourceTemplate;sec;t groups ms i;bound];
  out,:r[`rows];
  change:change or r[`change];
  i+:1];
 `rows`change!(out;change)
 };
preflight:{[sourceTemplate;rows]
 out:sourceTemplate;
 change:0b;
 groups:group rows[`secid];
 secs:key groups;
 i:0;
 while[i<count secs;
  sec:secs i;
  r:classifySeries[sourceTemplate;sec;rows groups sec];
  out,:r[`rows];
  change:change or r[`change];
  i+:1];
 `rows`change!(out;change)
 };
\d .
