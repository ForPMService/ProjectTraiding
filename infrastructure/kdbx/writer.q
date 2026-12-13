/ Физический append-only M1. Внешний приём и формулы находятся в runtime/dispatch.
/ Работа только с отдельным временным томом и под маркером lifecycle.
\d .ptwrite
/ Кеш последнего подтверждённого маршрута; сбрасывается при изменении топологии.
cachedPart:();
checkIsolated:{[vol]
 .ptdb.must[.ptdb.bootMode~"manual";"KDB-X: manual mode required"];
 .ptdb.must[(.ptdb.pathText vol) like "/tmp/ptdb-check-*/db-check";"KDB-X: isolated volume required"];
 1b
 };
preparePart:{[sec;mth]
 vol:.ptdb.activeVolume;
 checkIsolated vol;
 .ptdb.must[.ptdb.ready;"KDB-X: database not ready"];
 if[99h=type cachedPart;
  if[(cachedPart[`volume]~vol) and (cachedPart[`secid]=sec) and cachedPart[`month]=mth;:cachedPart]];
 .ptdb.ensurePart[sec;mth];
 .ptdb.refreshDb[];
 dir:.ptdb.tableDir[vol;`moex_candles_1m;sec;mth];
 .ptwrite.cachedPart::`volume`table`secid`month`dir!(vol;`moex_candles_1m;sec;mth;dir);
 cachedPart
 };
validate:{[part;rows]
 t:.ptdb.definitions[part[`table]][`template];
 .ptdb.must[98h=type rows;"KDB-X: expected simple table"];
 .ptdb.must[(cols t)~cols rows;"KDB-X: physical columns mismatch"];
 .ptdb.must[(type each value flip t)~type each value flip rows;"KDB-X: physical column types mismatch"];
 .ptdb.must[0<count rows;"KDB-X: empty append"];
 .ptdb.must[all rows[`secid]=part[`secid];"KDB-X: wrong instrument"];
 .ptdb.must[all part[`month]=.ptdb.marketMonth rows[`begin];"KDB-X: mixed month"];
 .ptdb.must[all (1 _ rows[`begin])>-1 _ rows[`begin];"KDB-X: unordered append"];
 1b
 };
append:{[part;rows]
 checkIsolated part[`volume];
 .ptdb.must[part[`volume]~.ptdb.activeVolume;"KDB-X: volume changed"];
 validate[part;rows];
 dir:part[`dir];
 mark:.Q.dd[.ptdb.stageDir part[`volume];`appendM1];
 .ptdb.must[.ptdb.pathExists mark;"KDB-X: lifecycle marker required"];
 m:get mark;
 .ptdb.must[`prepared=m[`phase];"KDB-X: append marker is not prepared"];
 .ptdb.must[(m[`secid]=part[`secid]) and (m[`month]=part[`month]) and m[`rowsAdded]=count rows;"KDB-X: marker/append mismatch"];
 .ptdb.must[(m[`afterBoundary])=last rows[`begin];"KDB-X: marker boundary mismatch"];
 b:get .Q.dd[dir;`begin];
 n0:count b;
 .ptdb.must[n0=m[`rowsBefore];"KDB-X: append boundary changed"];
 if[n0>0;.ptdb.must[(first rows[`begin])>last b;"KDB-X: append overlaps physical history"]];
 b:();
 .Q.dd[dir;`] upsert .Q.en[.ptdb.dbDir part[`volume];rows];
 .ptdb.must[(n0+count rows)=.ptdb.checkTable[dir;part[`table];0b];"KDB-X: append count mismatch"];
 .ptdb.must[(last rows[`begin])=last get .Q.dd[dir;`begin];"KDB-X: append boundary mismatch"];
 / Проверяем только дописанную порцию, не сканируем старые значения.
 verifyAppend[dir;rows;n0];
 `count`boundary!(count rows;last rows[`begin])
 };

/ Сравнение точного представления дописанных векторов, включая NULL.
/ Атрибуты проверены checkTable, enum декодируется в symbol читателем.
verifyAppend:{[dir;rows;lo]
 fs:cols rows;
 i:0;
 while[i<count fs;
  field:fs i;
  actual:.ptread.readColumn[dir;field;lo;count rows];
  .ptdb.must[(-8!`#actual)~(-8!`#rows[field]);"KDB-X: appended column values mismatch"];
  i+:1];
 1b
 };
/ Производные определяются только из V001. Не перечисляем признаки вручную.
outputFields:{[name]
 d:.ptdb.definitions name;
 d[`sourceColumnCount] _ cols d[`template]
 };
/ Физический описатель без изменения файлов, общий для очистки/пересчёта/удаления.
partInfo:{[name;dir]
 d:.ptdb.definitions name;
 n:count get .Q.dd[dir;d[`eventTimeColumn]];
 sec:`;
 if[(name=`moex_candles_1m) and n>0;sec:`symbol$first get .Q.dd[dir;`secid]];
 `name`table`dir`rows`secid`volume!(name;name;dir;n;sec;.ptdb.activeVolume)
 };
/ Проверяем разрешение текущей физической операции. Маркер публикует lifecycle.
requireMutation:{[part;kind]
 checkIsolated part[`volume];
 .ptdb.must[not .ptdb.ready;"KDB-X: mutation without lifecycle lock"];
 m:get .ptlife.mutationMarker part[`volume];
 .ptdb.must[(m[`phase]=`prepared) and (m[`kind]=kind) and (m[`part]~part);"KDB-X: mutation marker mismatch"];
 m
 };
/ D2: конкретный непрерывный срез поддерживаемых производных типов.
/ Preimage среза уже сохранён; размер физического файла не меняется.
amend:{[part;fields;lo;vals]
 m:requireMutation[part;`amend];
 .ptdb.must[(m[`fields]~fields) and m[`lo]=lo;"KDB-X: amend request changed"];
 .ptdb.must[all fields in outputFields part[`name];"KDB-X: source amend forbidden here"];
 i:0;
 while[i<count fields;
  f:fields i;
  v:vals i;
  .ptdb.must[(count v)=m[`n];"KDB-X: amend length mismatch"];
  writeSlice[part;f;lo;v];
  i+:1];
 m[`n]
 };
writeSlice:{[part;field;lo;vals]
 p:.Q.dd[part[`dir];field];
 old:get p;
 n:count vals;
 .ptdb.must[(type vals)=type old;"KDB-X: amend type mismatch"];
 .ptdb.must[(type old) =8h;"KDB-X: unverified amend type"];
 .ptdb.must[(lo>=0) and (lo+n)<=count old;"KDB-X: invalid slice"];
 .ptdb.must[(lo+n)<=2147483647j;"KDB-X: int32 amend limit"];
 .ptdb.must[`=attr old;"KDB-X: attributed output amend forbidden"];
 old:();
 idx:"i"$lo+til n;
 @[p;idx;:;vals];
 .ptdb.must[(-8!vals)~(-8!(lo;n) sublist get p);"KDB-X: amend verification failed"];
 n
 };
/ Замена одного столбца. Старый файл перемещается, а не копируется.
/ Временный новый файл публикуется только после подготовки и проверки.
replaceColumn:{[part;field;vals]
 vol:part[`volume];
 src:.Q.dd[part[`dir];field];
 backup:.Q.dd[.ptlife.mutationBackup vol;field];
 tmp:.ptlife.mutationTemp vol;
 .ptdb.must[not .ptdb.pathExists tmp;"KDB-X: temporary column exists"];
 (tmp,0 0 0i) set vals;
 verifyReplacement[tmp;vals;part[`verifyRows]];
 .ptdb.publishNew[src;backup];
 .ptdb.publishNew[tmp;src];
 1b
 };
/ Проверяем байты по ограниченным срезам, не сериализуем целый месячный столбец.
verifyReplacement:{[path;vals;pageSize]
 actual:get path;
 .ptdb.must[(type vals)=type actual;"KDB-X: replacement type mismatch"];
 .ptdb.must[(count vals)=count actual;"KDB-X: replacement length mismatch"];
 .ptdb.must[(attr vals)=attr actual;"KDB-X: replacement attribute mismatch"];
 .ptdb.must[pageSize>0;"KDB-X: verify slice limit required"];
 lo:0j;
 while[lo<count vals;
  n:pageSize&(count vals)-lo;
  .ptdb.must[(-8!(lo;n) sublist vals)~(-8!(lo;n) sublist actual);"KDB-X: replacement value mismatch"];
  lo+:n];
 1b
 };
/ D3: очистка одного физического столбца. Типизированный NULL из пустого шаблона.
clearOutput:{[part;field]
 m:requireMutation[part;`replace];
 .ptdb.must[field in m[`fields];"KDB-X: clear field mismatch"];
 .ptdb.must[field in outputFields part[`name];"KDB-X: cannot clear source"];
 v:(flip .ptdb.definitions[part[`name]][`template]) field;
 .ptdb.must[(type v) in 5 6 8h;"KDB-X: unsupported output type"];
 replaceColumn[part;field;part[`rows]#first v];
 / replaceColumn уже сравнил точные байты ограниченными срезами.
 1b
 };
/ Удаление строк: один общий диапазон для ВСЕХ столбцов части.
/ Не рассчитываем признаки, не создаём новых частей, не меняем .d.
removeRows:{[part;lo;hi]
 m:requireMutation[part;`replace];
 .ptdb.must[(lo>=0) and (hi>lo) and hi<=part[`rows];"KDB-X: bad deletion positions"];
 .ptdb.must[m[`newRows]=part[`rows]-(hi-lo);"KDB-X: deletion count mismatch"];
 fs:cols .ptdb.definitions[part[`name]][`template];
 .ptdb.must[fs~m[`fields];"KDB-X: deletion must cover every column"];
 i:0;
 while[i<count fs;
  removeColumn[part;fs i;lo;hi];
  i+:1];
 m[`newRows]
 };
removeColumn:{[part;field;lo;hi]
 v:get .Q.dd[part[`dir];field];
 out:(lo#v),hi _ v;
 v:();
 d:.ptdb.definitions part[`name];
 if[field=d[`attributeColumn];out:`s#out];
 replaceColumn[part;field;out]
 };
/ Вставка/коррекция M1. Внешний план: перестановка по ключу, старые и новые строки.
/ Новый источник побеждает только после проверки P1; все производные уже invalid.
mergeRows:{[part;rows;oldIdx;newIdx]
 m:requireMutation[part;`replace];
 fs:cols .ptdb.definitions[part[`name]][`template];
 .ptdb.must[fs~m[`fields];"KDB-X: merge must cover every column"];
 .ptdb.must[m[`newRows]=count oldIdx;"KDB-X: merge plan length mismatch"];
 / Для каждого выходного ключа либо индекс старого вектора, либо индекс новой строки.
 i:0;
 while[i<count fs;
  mergeColumn[part;fs i;rows;oldIdx;newIdx];
  i+:1];
 m[`newRows]
 };
mergeColumn:{[part;field;rows;oldIdx;newIdx]
 d:.ptdb.definitions part[`name];
 old:get .Q.dd[part[`dir];field];
 out:old oldIdx;
 ix:where newIdx>=0;
 if[field in cols rows;
  v:rows[field] newIdx ix;
  if[11h=type v;
   v:$[count old;(count v)#first old;(.Q.en[.ptdb.dbDir part[`volume];([] secid:v)])[`secid]]];
  out[ix]:v];
 if[not field in cols rows;out[ix]:first (flip d[`template]) field];
 old:();
 if[field=d[`attributeColumn];out:`s#out];
 replaceColumn[part;field;out]
 };
\d .
