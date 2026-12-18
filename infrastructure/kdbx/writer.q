/ Один писатель V001. Прямая допись упорядоченных сегментов без вложенных
/ полей. Структурные изменения публикуются каталогом одной физической таблицы.
\d .ptwrite
cachedPart:();
checkIsolated:{[vol]
 .ptdb.must[.ptdb.bootMode~"manual";"KDB-X: manual mode required"];
 .ptdb.checkVolume vol;
 scratch:(.ptdb.pathText vol) like "/tmp/ptdb-check-*/db-check";
 opted:(vol~`:/data) and "1"~getenv `PTDB_ALLOW_DATA_WRITE;
 .ptdb.must[scratch or opted;"KDB-X: isolated volume or explicit manual /data opt-in required"];
 1b
 };
preparePart:{[name;sec;mth]
 vol:.ptdb.activeVolume;
 checkIsolated vol;
 .ptdb.must[.ptdb.ready;"KDB-X: database not ready"];
 if[99h=type cachedPart;
  if[(cachedPart[`volume]~vol) and (cachedPart[`table]=name) and (cachedPart[`secid]=sec) and cachedPart[`month]=mth;:cachedPart]];
 if[name in .ptdb.segmentedTables;
  .ptdb.ensurePart[sec;mth];
  .ptdb.refreshDb[]];
 dir:.ptdb.tableDir[vol;name;sec;mth];
 .ptwrite.cachedPart::`volume`table`secid`month`dir!(vol;name;sec;mth;dir);
 cachedPart
 };
canAppend:{[name]
 (name in .ptdb.segmentedTables) and 0=count .ptdb.definitions[name][`nullableTextColumns]
 };
validate:{[part;rows]
 name:part[`table];
 .ptdb.must[canAppend name;"KDB-X: structural write required"];
 d:.ptdb.definitions name;
 t:d[`template];
 .ptdb.must[98h=type rows;"KDB-X: expected simple table"];
 .ptdb.must[(cols t)~cols rows;"KDB-X: physical columns mismatch"];
 .ptdb.must[(type each value flip t)~type each value flip rows;"KDB-X: physical column types mismatch"];
 .ptdb.must[0<count rows;"KDB-X: empty append"];
 .ptdb.must[all rows[`secid]=part[`secid];"KDB-X: wrong instrument"];
 b:rows[d[`eventTimeColumn]];
 .ptdb.must[all part[`month]=.ptdb.marketMonth b;"KDB-X: mixed month"];
 .ptdb.must[all (1 _ b)>=-1 _ b;"KDB-X: unordered append"];
 if[any (1 _ b)=-1 _ b;
  fs:d[`sortColumns];
  keyRows:flip fs#flip rows;
  .ptdb.must[(count keyRows)=count distinct keyRows;"KDB-X: repeated append key"];
  .ptdb.must[keyRows~fs xasc keyRows;"KDB-X: unordered compound key"]];
 1b
 };
append:{[part;rows]
 checkIsolated part[`volume];
 .ptdb.must[part[`volume]~.ptdb.activeVolume;"KDB-X: volume changed"];
 validate[part;rows];
 dir:part[`dir];
 field:.ptdb.definitions[part[`table]][`eventTimeColumn];
 stamps:rows[field];
 .ptdb.must[not .ptdb.ready;"KDB-X: append without lock"];
 mark:.Q.dd[.ptdb.stageDir part[`volume];`appendM1];
 .ptdb.must[.ptdb.pathExists mark;"KDB-X: lifecycle marker required"];
 m:get mark;
 .ptdb.must[(part[`table]=m[`table]) and `prepared=m[`phase];"KDB-X: append marker is not prepared"];
 .ptdb.must[(m[`secid]=part[`secid]) and (m[`month]=part[`month]) and m[`rowsAdded]=count rows;"KDB-X: marker/append mismatch"];
 .ptdb.must[(m[`afterBoundary])=last stamps;"KDB-X: marker boundary mismatch"];
 b:get .Q.dd[dir;field];
 n0:count b;
 .ptdb.must[n0=m[`rowsBefore];"KDB-X: append boundary changed"];
 if[n0>0;.ptdb.must[(first stamps)>last b;"KDB-X: append overlaps physical history"]];
 b:();
 .Q.dd[dir;`] upsert .Q.en[.ptdb.dbDir part[`volume];rows];
 .ptdb.must[(n0+count rows)=.ptdb.checkTable[dir;part[`table];0b];"KDB-X: append count mismatch"];
 .ptdb.must[(last stamps)=last get .Q.dd[dir;field];"KDB-X: append boundary mismatch"];
 / Проверяем только дописанную порцию, не сканируем старые значения.
 verifyAppend[dir;rows;n0];
 `count`boundary!(count rows;last stamps)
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
 if[(name in .ptdb.segmentedTables) and n>0;sec:`symbol$first get .Q.dd[dir;`secid]];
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
 .ptdb.must[(type old) in 5 6 8h;"KDB-X: unverified amend type"];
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
/ Единая перестановка для всех столбцов, включая составной ключ.
/ Новый индекс идёт после старого. При совпадении ключей оставляем новый
/ только после проверки версии на этапе preflight.
mergeIndex:{[part;rows]
 n:part[`rows];
 if[0=n;:til count rows];
 d:.ptdb.definitions part[`name];
 fs:d[`sortColumns];
 old:flip fs!.ptread.readColumn[part[`dir];;0j;n] each fs;
 both:old,flip fs#flip rows;
 t:fs,`ptIndex;
 data:flip t!((value flip both),enlist til count both);
 ordered:t xasc data;
 starts:|/[differ each (flip ordered) fs];
 winners:-1+(1 _ where starts),count ordered;
 ordered[`ptIndex] winners
 };
/ При удалении не создаём новую таблицу в куче. Индекс сохраняет порядок.
/ При добавлении применяем .Q.en только под маркером с исходной длиной sym.
removeRows:{[part;lo;hi]
 .ptdb.must[(lo>=0) and (hi>lo) and hi<=part[`rows];"KDB-X: bad deletion positions"];
 idx:(til lo),hi+til part[`rows]-hi;
 rewrite[part;.ptread.sourceFor part[`name];idx]
 };
rewrite:{[part;rows;idx]
 m:requireMutation[part;`swap];
 d:.ptdb.definitions part[`name];
 fs:cols d[`template];
 .ptdb.must[fs~m[`fields];"KDB-X: swap must cover every column"];
 .ptdb.must[m[`newRows]=count idx;"KDB-X: swap length mismatch"];
 tmp:.ptlife.mutationTemp part[`volume];
 .ptdb.must[not .ptdb.pathExists tmp;"KDB-X: unfinished table swap"];
 .ptdb.makeDir tmp;
 (.Q.dd[tmp;`.d],0 0 0i) set fs;
 src:$[count rows;.Q.en[.ptdb.dbDir part[`volume];rows];rows];
 i:0;
 while[i<count fs;
  stageColumn[part;tmp;fs i;src;idx];
  i+:1];
 .ptdb.must[(count idx)=.ptdb.checkTable[tmp;part[`name];0b];"KDB-X: staged table shape mismatch"];
 .ptdb.publishNew[part[`dir];.ptlife.mutationBackup part[`volume]];
 .ptdb.publishNew[tmp;part[`dir]];
 count idx
 };
stageColumn:{[part;tmp;field;src;idx]
 d:.ptdb.definitions part[`name];
 old:get .Q.dd[part[`dir];field];
 if[0=count src;out:old idx];
 if[count src;
  extra:$[field in cols src;src[field];(count src)#first (flip d[`template]) field];
  out:(old,extra) idx];
 old:();
 out:`#out;
 if[(field=d[`attributeColumn]) and count out;out:d[`attributeKind]#out];
 path:.Q.dd[tmp;field];
 (path,0 0 0i) set out;
 if[field in d[`nullableTextColumns];:verifyText[path;out;part[`verifyRows]]];
 verifyReplacement[path;out;part[`verifyRows]]
 };
/ Составной столбец на диске имеет тип 77h. Проверяем каждое значение,
/ в том числе различие пустого текста и отсутствия значения.
verifyText:{[path;vals;pageSize]
 actual:get path;
 .ptdb.must[(count vals)=count actual;"KDB-X: text length mismatch"];
 lo:0j;
 while[lo<count vals;
  n:pageSize&(count vals)-lo;
  a:(lo;n) sublist vals;
  b:(lo;n) sublist actual;
  .ptdb.must[all a~'b;"KDB-X: text verification failed"];
  lo+:n];
 1b
 };
\d .
