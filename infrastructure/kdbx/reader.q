/ Физические ключи V001. Чтение не создаёт отсутствующие месяцы.
\d .ptread
sourceFor:{[name]
 d:.ptdb.definitions name;
 t:d[`template];
 flip (d[`sourceColumnCount]#cols t)#flip t
 };
/ Совместимость с проверкой M1 и чтением контекста расчёта.
sourceTemplate:{[] sourceFor `moex_candles_1m};
minuteSeries:{[sec;n] `table`secid`limit!(`moex_candles_1m;sec;n)};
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
/ Для общей таблицы временной порядок действует только внутри блока secid.
/ Для сегмента границы инструмента совпадают с границами физической части.
span:{[name;dir;sec]
 if[name in .ptdb.segmentedTables;
  :0j,count get .Q.dd[dir;.ptdb.definitions[name][`eventTimeColumn]]];
 ids:get .Q.dd[dir;`secid];
 ix:where ids=sec;
 if[0=count ix;:0 0j];
 .ptdb.must[(count ix)=1+(last ix)-first ix;"KDB-X: non-contiguous secid"];
 (first ix;1+last ix)
 };
/ Месяц 0Nm обозначает единственный каталог общей таблицы.
partsFor:{[name;sec]
 $[name in .ptdb.commonTables;enlist 0Nm;months sec]
 };
edgeTime:{[name;sec;newest]
 ms:partsFor[name;sec];
 if[newest;ms:reverse ms];
 field:.ptdb.definitions[name][`eventTimeColumn];
 i:0;
 while[i<count ms;
  dir:.ptdb.tableDir[.ptdb.activeVolume;name;sec;ms i];
  ab:span[name;dir;sec];
  if[ab[1]>ab[0];
   b:get .Q.dd[dir;field];
   :b $[newest;ab[1]-1;ab[0]]];
  i+:1];
 0Np
 };
/ Последняя сохранённая минута строго до cutTime. Не читаем значения признаков.
before:{[sec;cutTime]
 ms:reverse months sec;
 ms:ms where ms<=.ptdb.marketMonth cutTime;
 i:0;
 while[i<count ms;
  dir:.ptdb.tableDir[.ptdb.activeVolume;`moex_candles_1m;sec;ms i];
  b:get .Q.dd[dir;`begin];
  pos:b binr cutTime;
  if[pos>0;:b pos-1];
  i+:1];
 0Np
 };
boundary:{[series]
 checkSeries series;
 edgeTime[series[`table];series[`secid];1b]
 };
/ Поиск в пределах одного инструмента без копии столбца времён общей таблицы.
lowerTime:{[times;ab;stamp]
 lo:ab 0;
 hi:ab 1;
 if[(0=lo) and hi=count times;:times binr stamp];
 while[lo<hi;
  mid:lo+(hi-lo) div 2;
  $[stamp>times mid;lo:mid+1;hi:mid]];
 lo
 };
positions:{[dir;spec]
 name:spec[`table];
 ab:span[name;dir;spec[`secid]];
 b:get .Q.dd[dir;.ptdb.definitions[name][`eventTimeColumn]];
 (lowerTime[b;ab;spec[`from]];lowerTime[b;ab;spec[`to]])
 };
readColumn:{[dir;field;lo;n]
 v:get .Q.dd[dir;field];
 r:(lo;n) sublist v;
 / Снимаем перечисление только с уже выбранного среза secid.
 if[20h=type r;r:value r];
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
readIndices:{[dir;field;idx]
 v:get .Q.dd[dir;field];
 r:$[(count idx)=1+(last idx)-first idx;((first idx);count idx) sublist v;v idx];
 / Снимаем перечисление только с уже выбранного среза secid.
 if[20h=type r;r:value r];
 r
 };
/ Читаем только ключи перекрытия. Для ключа из двух полей хватает binr.
/ Возвращаем абсолютные номера строк. Промах обозначается 0Nj.
lookup:{[name;dir;sec;rows]
 d:.ptdb.definitions name;
 fs:1 _ d[`logicalKey];
 ts:rows[first fs];
 ab:span[name;dir;sec];
 b:get .Q.dd[dir;first fs];
 if[(1=count fs) and name in .ptdb.segmentedTables;
  ix:b binr ts;
  ix[where ts<>b ix]:0Nj;
  :ix];
 lo:lowerTime[b;ab;first ts];
 hi:lowerTime[b;ab;(last ts)+0D00:00:00.000000001];
 if[lo=hi;:(count rows)#0Nj];
 old:flip fs!readColumn[dir;;lo;hi-lo] each fs;
 ix:old?flip fs#flip rows;
 ix[where ix=count old]:0Nj;
 lo+ix
 };
readContext:{[series;request]
 readRange[series;request[`columns];request[`from];request[`to]]
 };
\d .
