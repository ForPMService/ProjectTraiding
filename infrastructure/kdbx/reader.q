/ Ограниченный I2 для физического M1. Не создаёт части и не изменяет данные.
\d .ptread
/ Общий дескриптор логического ряда M1, применяется во всех сценариях.
minuteSeries:{[sec;n] `table`secid`limit!(`moex_candles_1m;sec;n)};
sourceTemplate:{[]
 d:.ptdb.definitions[`moex_candles_1m];
 t:d[`template];
 flip (d[`sourceColumnCount]#cols t)#flip t
 };
months:{[sec]
 seg:.Q.dd[.ptdb.segmentDir .ptdb.activeVolume;.ptdb.segmentName sec];
 if[not .ptdb.pathExists seg;:`month$()];
 .ptdb.must[seg in .ptdb.visibleSegments;"KDB-X: unregistered instrument"];
 asc {"M"$string x} each key seg
 };
checkSeries:{[series]
 .ptdb.must[.ptdb.ready;"KDB-X: database not ready"];
 .ptdb.must[`moex_candles_1m=series[`table];"KDB-X: reader supports M1 only"];
 .ptdb.must[-11h=type series[`secid];"KDB-X: invalid instrument"];
 .ptdb.must[(series[`limit]>0) and series[`limit]<0Wj;"KDB-X: invalid page limit"];
 1b
 };
boundary:{[series]
 checkSeries series;
 sec:series[`secid];
 ms:reverse months sec;
 i:0;
 while[i<count ms;
  dir:.ptdb.tableDir[.ptdb.activeVolume;series[`table];sec;ms i];
  b:get .Q.dd[dir;`begin];
  if[count b;:last b];
  i+:1];
 0Np
 };
readColumn:{[dir;field;lo;n]
 v:get .Q.dd[dir;field];
 r:(lo;n) sublist v;
 if[20h=type r;r:`symbol$r];
 r
 };
/ Один ограниченный срез, не вся история. Следующая точка — last begin + 1 ns.
readRange:{[series;columns;fromTs;toTs]
 checkSeries series;
 .ptdb.must[(fromTs<toTs) and not any null (fromTs;toTs);"KDB-X: invalid time range"];
 .ptdb.must[`begin in columns;"KDB-X: begin required for continuation"];
 t:sourceTemplate[];
 .ptdb.must[all columns in cols t;"KDB-X: requested column absent from M1 sources"];
 out:flip columns!((flip t) columns);
 sec:series[`secid];
 ms:months sec;
 ms:ms where (ms>=.ptdb.marketMonth fromTs) and ms<=.ptdb.marketMonth toTs;
 i:0;
 while[i<count ms;
  dir:.ptdb.tableDir[.ptdb.activeVolume;series[`table];sec;ms i];
  b:get .Q.dd[dir;`begin];
  lo:b binr fromTs;
  hi:b binr toTs;
  n:(hi-lo)&(series[`limit]-count out);
  if[n>0;out,:flip columns!readColumn[dir;;lo;n] each columns];
  if[(count out)=series[`limit];:`rows`next`done!(out;(last out[`begin])+0D00:00:00.000000001;0b)];
  i+:1];
 `rows`next`done!(out;toTs;1b)
 };
/ Точный набор уже существующих ключей. Используется P1; отсутствующий ключ
/ внутри исторического префикса не является допустимой дописью.
readIndices:{[dir;field;idx]
 v:get .Q.dd[dir;field];
 r:$[(count idx)=1+(last idx)-first idx;((first idx);count idx) sublist v;v idx];
 if[20h=type r;r:`symbol$r];
 r
 };
readKeys:{[series;columns;times]
 checkSeries series;
 .ptdb.must[(count times)>0;"KDB-X: empty key request"];
 .ptdb.must[(count times)<=series[`limit];"KDB-X: key request exceeds limit"];
 .ptdb.must[all (1 _ times)>-1 _ times;"KDB-X: unordered key request"];
 t:sourceTemplate[];
 .ptdb.must[all columns in cols t;"KDB-X: requested column absent from M1 sources"];
 out:flip columns!((flip t) columns);
 sec:series[`secid];
 groups:group .ptdb.marketMonth times;
 ms:key groups;
 .ptdb.must[all ms in months sec;"KDB-X: backfill requires global lifecycle"];
 i:0;
 while[i<count ms;
  mth:ms i;
  ts:times groups mth;
  dir:.ptdb.tableDir[.ptdb.activeVolume;series[`table];sec;mth];
  b:get .Q.dd[dir;`begin];
  idx:b binr ts;
  .ptdb.must[all idx<count b;"KDB-X: missing historical key"];
  .ptdb.must[all ts=b idx;"KDB-X: missing historical key"];
  out,:flip columns!readIndices[dir;;idx] each columns;
  i+:1];
 out
 };
/ Физический интервал [from,to); обе границы через binr.
positions:{[dir;field;fromTs;toTs]
 v:get .Q.dd[dir;field];
 (v binr fromTs;v binr toTs)
 };
readContext:{[series;request]
 readRange[series;request[`columns];request[`from];request[`to]]
 };
\d .
