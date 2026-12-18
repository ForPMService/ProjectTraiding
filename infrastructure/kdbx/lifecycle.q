/ Маркеры прямой дописи сегмента и изменения физической таблицы V001.
/ Имена файлов сохраняют совместимость с незавершёнными операциями M1.
/ При ошибке маркер остаётся, обычное открытие запрещено.
\d .ptlife
marker:{[vol] .Q.dd[.ptdb.stageDir vol;`appendM1]};
rollbackTemp:{[vol] .Q.dd[.ptdb.stageDir vol;`appendRollbackColumn]};
commitTemp:{[vol] .Q.dd[.ptdb.stageDir vol;`appendCommit.next]};
begin:{[part;rows]
 vol:part[`volume];
 .ptwrite.checkIsolated vol;
 .ptdb.must[.ptdb.ready;"KDB-X: database not ready"];
 .ptdb.checkNoStaging vol;
 .ptwrite.validate[part;rows];
 field:.ptdb.definitions[part[`table]][`eventTimeColumn];
 b:get .Q.dd[part[`dir];field];
 if[count b;.ptdb.must[(first rows[field])>last b;"KDB-X: append overlap"]];
 m:`version`phase`digest`table`secid`month`rowsBefore`rowsAdded`beforeBoundary`afterBoundary`symBefore!(1;`prepared;.ptdb.v001Digest;part[`table];part[`secid];part[`month];count b;count rows;last b;last rows[field];count get .ptdb.symFile .ptdb.dbDir vol);
 p:marker vol;
 .ptdb.ready::0b;
 publishState[p;.Q.dd[.ptdb.stageDir vol;`appendPrepare.next];m];
 m
 };
commit:{[part;result]
 vol:part[`volume];
 p:marker vol;
 m:get p;
 .ptdb.must[(result[`count]=m[`rowsAdded]) and result[`boundary]=m[`afterBoundary];"KDB-X: unexpected append result"];
 / append уже проверил физические столбцы и границу; здесь W0 loadVolume.
 .ptdb.loadVolume vol;
 / Фаза committed публикуется до удаления маркера. После process exit
 / восстановление различает законченную запись и незавершённую мутацию.
 m[`phase]:`committed;
 tmp:commitTemp vol;
 .ptdb.must[not .ptdb.pathExists tmp;"KDB-X: previous commit marker remains"];
 (tmp,0 0 0i) set m;
 .ptdb.must[m~get tmp;"KDB-X: commit marker write mismatch"];
 .ptdb.runOs ("mv";"-T";"--";.ptdb.pathText tmp;.ptdb.pathText p);
 .ptdb.must[m~get p;"KDB-X: commit marker publication failed"];
 hdel p;
 .ptdb.checkNoStaging vol;
 .ptdb.ready::1b;
 result
 };
/ Переписывается только столбец, удлинённый прерванной дописью. Старые строки
/ не менялись upsert; для rollback достаточно границы префикса, не копии тома.
truncateColumn:{[dir;field;n0;tmp;attrCol;attrKind]
 p:.Q.dd[dir;field];
 v:get p;
 .ptdb.must[(count v)>=n0;"KDB-X: append recovery found shortened prefix"];
 if[n0=count v;:0b];
 prefix:n0#v;
 if[(field=attrCol) and attrKind=`s;prefix:`s#prefix];
 (tmp,0 0 0i) set prefix;
 prefix:();v:();
 .ptdb.runOs ("mv";"-T";"--";.ptdb.pathText tmp;.ptdb.pathText p);
 .ptdb.must[n0=count get p;"KDB-X: truncate failed"];
 1b
 };
recover:{[vol]
 .ptwrite.checkIsolated vol;
 .ptdb.checkVolume vol;
 .ptdb.must[not .ptdb.ready;"KDB-X: recovery requires closed database"];
 .ptdb.must[(`=.ptdb.activeVolume) or vol~.ptdb.activeVolume;"KDB-X: volume changed"];
 .ptdb.must[`applied=.ptdb.readState[vol][`status];"KDB-X: schema not applied"];
 p:marker vol;
 tmp:rollbackTemp vol;
 .ptdb.must[.ptdb.pathExists p;"KDB-X: no supported append marker"];
 .ptdb.must[all (key .ptdb.stageDir vol) in `appendM1`appendRollbackColumn`appendCommit.next`symRollback.next;"KDB-X: unsupported staging operation"];
 m:get p;
 .ptdb.must[99h=type m;"KDB-X: invalid recovery marker"];
 .ptdb.must[`version`phase`digest`table`secid`month`rowsBefore`rowsAdded`beforeBoundary`afterBoundary`symBefore~key m;"KDB-X: marker fields mismatch"];
 .ptdb.must[(1=m[`version]) and m[`digest]~.ptdb.v001Digest;"KDB-X: recovery version mismatch"];
 .ptdb.must[m[`phase] in `prepared`committed;"KDB-X: unsupported recovery phase"];
 .ptdb.must[(-7h=type m[`rowsAdded]) and (m[`rowsAdded]>0) and m[`rowsAdded]<0Wj;"KDB-X: invalid added row count"];
 .ptdb.must[.ptwrite.canAppend m[`table];"KDB-X: unsupported marker table"];
 dir:.ptdb.tableDir[vol;m[`table];m[`secid];m[`month]];
 n0:m[`rowsBefore];
 .ptdb.must[(-7h=type n0) and (n0>=0) and n0<0Wj;"KDB-X: invalid pre-state count"];
 / Для декодирования enum требуется именно домен восстанавливаемого тома.
 `sym set get .ptdb.symFile .ptdb.dbDir vol;
 d:.ptdb.definitions[m[`table]];
 fields:cols d[`template];
 .ptdb.must[fields~get .Q.dd[dir;`.d];"KDB-X: changed physical schema"];
 b:get .Q.dd[dir;d[`eventTimeColumn]];
 .ptdb.must[(count b)>=n0;"KDB-X: damaged begin prefix"];
 if[n0>0;.ptdb.must[m[`beforeBoundary]=b n0-1;"KDB-X: changed prefix boundary"]];
 b:();
 / Предварительно проверить ВСЕ длины до первого изменения.
 sizes:{count get .Q.dd[x;y]}[dir;] each fields;
 n1:n0+m[`rowsAdded];
 .ptdb.must[(n1>n0) and n1<0Wj;"KDB-X: invalid post-state count"];
 .ptdb.must[all (sizes>=n0) and sizes<=n1;"KDB-X: damaged prefix or unexpected append length"];
 if[m[`phase]=`committed;
  .ptdb.must[all sizes=n1;"KDB-X: committed append is incomplete"];
  .ptdb.must[m[`afterBoundary]=last get .Q.dd[dir;d[`eventTimeColumn]];"KDB-X: committed boundary mismatch"];
  .ptdb.must[n1=.ptdb.checkTable[dir;m[`table];0b];"KDB-X: committed physical check failed"]];
 if[m[`phase]=`prepared;
  truncateColumn[dir;;n0;tmp;d[`attributeColumn];d[`attributeKind]] each fields;
  .ptdb.must[n0=.ptdb.checkTable[dir;m[`table];0b];"KDB-X: rollback count mismatch"];
  rollbackSym[vol;m[`symBefore]]];
 if[.ptdb.pathExists tmp;hdel tmp];
 nextMarker:commitTemp vol;
 if[.ptdb.pathExists nextMarker;hdel nextMarker];
 .ptdb.loadVolume vol;
 hdel p;
 .ptdb.checkNoStaging vol;
 .ptwrite.cachedPart::();
 .ptdb.openDb[vol;1b];
 1b
 };
/ Долговечный допуск конкретной версии M1. Не означает valid всей базы.
planStamp:{[vol] .Q.dd[.Q.dd[vol;`$"lifecycle$"];`m1Plan]};
emptyMinute:{[vol]
 segs:.ptdb.registeredSegments vol;
 i:0;
 while[i<count segs;
  seg:segs i;
  parts:.Q.dd[seg;] each key seg;
  if[any 0<{count get .Q.dd[.Q.dd[x;`moex_candles_1m];`begin]} each parts;:0b];
  i+:1];
 1b
 };
checkPlan:{[vol;digest;cals]
 .ptwrite.checkIsolated vol;
 .ptdb.must[.ptdb.ready;"KDB-X: database not ready"];
 p:planStamp vol;
 secs:asc key cals;
 hashes:{x[`fingerprint]} each cals secs;
 expected:`version`digest`calendars!(1;digest;secs!hashes);
 if[.ptdb.pathExists p;
  .ptdb.must[expected~get p;"KDB-X: M1 plan/calendar changed; explicit rebuild required"];
  :1b];
 .ptdb.must[emptyMinute vol;"KDB-X: existing M1 has no compatible plan stamp"];
 .ptdb.makeDir .Q.dd[vol;`$"lifecycle$"];
 (p,0 0 0i) set expected;
 .ptdb.must[expected~get p;"KDB-X: plan stamp mismatch"];
 1b
 };

/ Корневой sym расширяется только в одном процессе. После rollback строк
/ удаляем только добавленный суффикс словаря, сохраняя все старые индексы enum.
rollbackSym:{[vol;n0]
 p:.ptdb.symFile .ptdb.dbDir vol;
 syms:get p;
 .ptdb.must[(n0>=0) and n0<=count syms;"KDB-X: bad sym prefix"];
 tmp:.Q.dd[.ptdb.stageDir vol;`symRollback.next];
 if[n0<count syms;publishState[p;tmp;n0#syms]];
 if[.ptdb.pathExists tmp;hdel tmp];
 `sym set get p;
 1b
 };
/ Одна защищённая физическая мутация. Маркер содержит только изменяемую часть.
/ replace: старые файлы изменённых колонок перемещаются в backup.
/ amend: preimage только диапазона, без копии месячной части.
/ swap: рабочий каталог становится резервным после проверки всей новой части.
mutationMarker:{[vol] .Q.dd[.ptdb.stageDir vol;`mutationM1]};
mutationBackup:{[vol] .Q.dd[.ptdb.stageDir vol;`mutationBackup]};
mutationTemp:{[vol] .Q.dd[.ptdb.stageDir vol;`mutationColumn.next]};
mutationNext:{[vol] .Q.dd[.ptdb.stageDir vol;`mutationMarker.next]};
/ Публикация небольшого управляющего словаря через rename на том же томе.
publishState:{[dst;tmp;data]
 (tmp,0 0 0i) set data;
 .ptdb.must[data~get tmp;"KDB-X: state write mismatch"];
 .ptdb.runOs ("mv";"-T";"--";.ptdb.pathText tmp;.ptdb.pathText dst);
 .ptdb.must[data~get dst;"KDB-X: state publication failed"];
 1b
 };
beginMutation:{[part;kind;fields;lo;n;newRows]
 vol:part[`volume];
 .ptwrite.checkIsolated vol;
 .ptdb.must[.ptdb.ready;"KDB-X: database not ready"];
 .ptdb.checkNoStaging vol;
 .ptdb.must[kind in `replace`amend`swap;"KDB-X: unknown physical mutation"];
 .ptdb.must[(count fields)>0;"KDB-X: empty mutation"];
 .ptdb.must[(count fields)=count distinct fields;"KDB-X: duplicate fields"];
 .ptdb.must[all fields in cols .ptdb.definitions[part[`name]][`template];"KDB-X: unknown mutation field"];
 .ptdb.must[part[`rows]=.ptdb.checkTable[part[`dir];part[`name];0b];"KDB-X: stale physical part"];
 if[kind=`swap;
  .ptdb.must[fields~cols .ptdb.definitions[part[`name]][`template];"KDB-X: incomplete swap"];
  .ptdb.must[(newRows>=0) and newRows<0Wj;"KDB-X: invalid swap size"]];
 pre:();
 if[kind=`amend;
  .ptdb.must[(lo>=0) and (n>0) and (lo+n)<=part[`rows];"KDB-X: bad amend bounds"];
  .ptdb.must[newRows=part[`rows];"KDB-X: amend cannot change length"];
  pre:.ptread.readColumn[part[`dir];;lo;n] each fields];
 m:`version`phase`digest`kind`part`fields`lo`n`newRows`pre`symBefore!(1;`prepared;.ptdb.v001Digest;kind;part;fields;lo;n;newRows;pre;count get .ptdb.symFile .ptdb.dbDir vol);
 .ptdb.ready::0b;
 publishState[mutationMarker vol;mutationNext vol;m];
 if[kind=`replace;.ptdb.makeDir mutationBackup vol];
 1b
 };
/ Удаляем только известные V001 файлы внутри выделенного служебного каталога.
/ Прерывание уборки безопасно, маркер остаётся до её завершения.
discardSwapDir:{[dir;name]
 if[not .ptdb.pathExists dir;:1b];
 .ptdb.must[.ptdb.isDir dir;"KDB-X: invalid swap directory"];
 d:.ptdb.definitions name;
 fields:cols d[`template];
 extras:`$(string each d[`nullableTextColumns]),\:"#";
 fs:key dir;
 .ptdb.must[all fs in (`.d,fields,extras);"KDB-X: unexpected swap files"];
 if[.ptdb.pathExists .Q.dd[dir;`.d];fs:distinct fs,`.d];
 i:0;
 while[i<count fs;
  hdel .Q.dd[dir;fs i];
  i+:1];
 hdel dir;
 1b
 };
/ При сбое до commit остаётся либо исходный каталог, либо его полная копия
/ под именем backup. Второй сбой при возврате не уничтожает старую часть.
settleSwap:{[vol;part;rollback]
 dst:part[`dir];
 name:part[`name];
 bak:mutationBackup vol;
 tmp:mutationTemp vol;
 if[rollback;
  if[.ptdb.pathExists bak;
   .ptdb.must[part[`rows]=.ptdb.checkTable[bak;name;0b];"KDB-X: invalid table backup"];
   if[.ptdb.pathExists dst;.ptdb.publishNew[dst;tmp]];
   .ptdb.publishNew[bak;dst]];
  .ptdb.must[part[`rows]=.ptdb.checkTable[dst;name;0b];"KDB-X: swap rollback mismatch"];
  discardSwapDir[tmp;name];
  :1b];
 .ptdb.must[not .ptdb.pathExists tmp;"KDB-X: committed swap has temporary files"];
 discardSwapDir[bak;name]
 };
/ Уборка backup после commit, либо возврат только реально перемещённых файлов.
settleMutation:{[vol;m;rollback]
 part:m[`part];
 if[m[`kind]=`swap;:settleSwap[vol;part;rollback]];
 if[(m[`kind]=`amend) and rollback;
  .ptwrite.writeSlice[part;;m[`lo];]'[m[`fields];m[`pre]]];
 bak:mutationBackup vol;
 if[.ptdb.pathExists bak;
  fs:key bak;
  .ptdb.must[all fs in m[`fields];"KDB-X: unexpected preimage file"];
  if[rollback;
   d:.ptdb.definitions part[`name];
   ty:type each (flip d[`template]) fs;
   sizes:.ptdb.checkColumn[bak;;;d[`attributeColumn];d[`attributeKind]]'[fs;ty];
   .ptdb.must[all sizes=part[`rows];"KDB-X: invalid preimage length"]];
  i:0;
  while[i<count fs;
   p:.Q.dd[bak;fs i];
   dst:.Q.dd[part[`dir];fs i];
   if[rollback;.ptdb.runOs ("mv";"-T";"--";.ptdb.pathText p;.ptdb.pathText dst)];
   if[not rollback;hdel p];
   i+:1];
  hdel bak];
 tmp:mutationTemp vol;
 if[.ptdb.pathExists tmp;hdel tmp];
 1b
 };
commitMutation:{[vol]
 p:mutationMarker vol;
 m:get p;
 .ptdb.must[m[`phase]=`prepared;"KDB-X: mutation not prepared"];
 part:m[`part];
 .ptdb.must[m[`newRows]=.ptdb.checkTable[part[`dir];part[`name];0b];"KDB-X: mutation shape mismatch"];
 .ptdb.loadVolume vol;
 m[`phase]:`committed;
 publishState[p;mutationNext vol;m];
 settleMutation[vol;m;0b];
 hdel p;
 .ptdb.checkNoStaging vol;
 .ptwrite.cachedPart::();
 .ptdb.ready::1b;
 1b
 };
/ При recovery проверяем, что маркер ссылается только на реально
/ зарегистрированную часть текущего тома, а не произвольный путь.
knownPart:{[vol;part]
 name:part[`name];
 .ptdb.must[name in key .ptdb.definitions;"KDB-X: unknown physical table"];
 .ptdb.must[(part[`volume]~vol) and name=part[`table];"KDB-X: wrong physical part"];
 if[name in .ptdb.commonTables;:part[`dir]~.ptdb.tableDir[vol;name;`;0Nm]];
 segs:.ptdb.checkSegments vol;
 i:0;
 while[i<count segs;
  seg:segs i;
  ms:.Q.dd[seg;] each key seg;
  if[part[`dir] in .Q.dd[;name] each ms;:1b];
  i+:1];
 0b
 };
/ Восстановление только в новой manual-сессии. Логическая invalid сохраняется.
recoverMutation:{[vol]
 .ptwrite.checkIsolated vol;
 .ptdb.checkVolume vol;
 .ptdb.must[not .ptdb.ready;"KDB-X: recovery requires closed database"];
 .ptdb.must[(`=.ptdb.activeVolume) or vol~.ptdb.activeVolume;"KDB-X: wrong recovery volume"];
 .ptdb.must[`applied=.ptdb.readState[vol][`status];"KDB-X: schema not applied"];
 p:mutationMarker vol;
 .ptdb.must[.ptdb.pathExists p;"KDB-X: missing mutation marker"];
 .ptdb.must[all (key .ptdb.stageDir vol) in `mutationM1`mutationBackup`mutationColumn.next`mutationMarker.next`symRollback.next;"KDB-X: unrelated staging files"];
 m:get p;
 .ptdb.must[99h=type m;"KDB-X: malformed mutation marker"];
 .ptdb.must[`version`phase`digest`kind`part`fields`lo`n`newRows`pre`symBefore~key m;"KDB-X: mutation marker schema mismatch"];
 .ptdb.must[(1=m[`version]) and m[`digest]~.ptdb.v001Digest;"KDB-X: mutation version mismatch"];
 .ptdb.must[m[`phase] in `prepared`committed;"KDB-X: unknown mutation phase"];
 .ptdb.must[m[`kind] in `replace`amend`swap;"KDB-X: unknown mutation kind"];
 part:m[`part];
 .ptdb.must[knownPart[vol;part];"KDB-X: unregistered mutation part"];
 .ptdb.must[all m[`fields] in cols .ptdb.definitions[part[`name]][`template];"KDB-X: unexpected mutation fields"];
 `sym set get .ptdb.symFile .ptdb.dbDir vol;
 rollback:m[`phase]=`prepared;
 if[not rollback;.ptdb.must[m[`newRows]=.ptdb.checkTable[part[`dir];part[`name];0b];"KDB-X: committed mutation shape mismatch"]];
 settleMutation[vol;m;rollback];
 if[rollback;rollbackSym[vol;m[`symBefore]]];
 expected:$[rollback;part[`rows];m[`newRows]];
 .ptdb.must[expected=.ptdb.checkTable[part[`dir];part[`name];0b];"KDB-X: recovery shape mismatch"];
 tmp:mutationNext vol;
 if[.ptdb.pathExists tmp;hdel tmp];
 .ptdb.loadVolume vol;
 hdel p;
 .ptdb.checkNoStaging vol;
 .ptwrite.cachedPart::();
 .ptdb.openDb[vol;1b];
 1b
 };
/ Долговечное логическое состояние НЕ равно .ptdb.ready.
/ valid разрешает чтение выходов только при пустом списке dirty.
emptyChanges:([] secid:`symbol$();source:`symbol$();stamp:`timestamp$());
/ clearing/cleared/rebuilding/deleting — никакой публикации действительных признаков.
validityFile:{[vol] .Q.dd[.Q.dd[vol;`$"lifecycle$"];`validityM1]};
readValidity:{[vol]
 p:validityFile vol;
 if[not .ptdb.pathExists p;
  .ptdb.must[emptyMinute vol;"KDB-X: existing history without validity record; use new volume"];
  :`phase`deleteSpec`dirty`changes!(`valid;();`symbol$();emptyChanges)];
 v:get p;
 if[`phase`deleteSpec~key v;v[`dirty]:`symbol$();v[`changes]:emptyChanges];
 .ptdb.must[11h=type v[`dirty];"KDB-X: invalid dirty scope"];
 .ptdb.must[`phase`deleteSpec`dirty`changes~key v;"KDB-X: invalid validity record"];
 .ptdb.must[(0#v[`changes])~emptyChanges;"KDB-X: invalid changed sources"];
 .ptdb.must[v[`phase] in `valid`clearing`cleared`rebuilding`deleting;"KDB-X: unknown validity phase"];
 v
 };
writeValidity:{[vol;state]
 .ptwrite.checkIsolated vol;
 p:validityFile vol;
 tmp:.Q.dd[.Q.dd[vol;`$"lifecycle$"];`validityM1.next];
 publishState[p;tmp;state]
 };
/ Реальные физические части с производными. Инвентарь — только метаданные.
/ Порядок стабильный: инструмент, месяц, таблица. Не держим файлы отображёнными.
outputParts:{[vol]
 out:();
 common:.ptdb.commonTables where 0<count each .ptwrite.outputFields each .ptdb.commonTables;
 i:0;
 while[i<count common;
  name:common i;
  out,:enlist .ptwrite.partInfo[name;.ptdb.tableDir[vol;name;`;0Nm]];
  i+:1];
 names:.ptdb.segmentedTables where 0<count each .ptwrite.outputFields each .ptdb.segmentedTables;
 segs:asc .ptdb.checkSegments vol;
 i:0;
 while[i<count segs;
  seg:segs i;
  ms:asc key seg;
  j:0;
  while[j<count ms;
   dir:.Q.dd[seg;ms j];
   out,:.ptwrite.partInfo'[names;.Q.dd[dir;] each names];
   j+:1];
  i+:1];
 out where {x[`rows]>0} each out
 };
\d .
