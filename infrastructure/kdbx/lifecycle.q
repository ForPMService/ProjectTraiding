/ Защищённая допись одной ограниченной порции M1. Не универсальный WAL.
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
 b:get .Q.dd[part[`dir];`begin];
 if[count b;.ptdb.must[(first rows[`begin])>last b;"KDB-X: append overlap"]];
 m:`version`phase`digest`table`secid`month`rowsBefore`rowsAdded`beforeBoundary`afterBoundary!(1;`prepared;.ptdb.v001Digest;part[`table];part[`secid];part[`month];count b;count rows;last b;last rows[`begin]);
 p:marker vol;
 .ptdb.ready::0b;
 (p,0 0 0i) set m;
 .ptdb.must[m~get p;"KDB-X: marker write mismatch"];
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
 .ptdb.must[all (key .ptdb.stageDir vol) in `appendM1`appendRollbackColumn`appendCommit.next;"KDB-X: unsupported staging operation"];
 m:get p;
 .ptdb.must[99h=type m;"KDB-X: invalid recovery marker"];
 .ptdb.must[`version`phase`digest`table`secid`month`rowsBefore`rowsAdded`beforeBoundary`afterBoundary~key m;"KDB-X: marker fields mismatch"];
 .ptdb.must[(1=m[`version]) and m[`digest]~.ptdb.v001Digest;"KDB-X: recovery version mismatch"];
 .ptdb.must[m[`phase] in `prepared`committed;"KDB-X: unsupported recovery phase"];
 .ptdb.must[(-7h=type m[`rowsAdded]) and (m[`rowsAdded]>0) and m[`rowsAdded]<0Wj;"KDB-X: invalid added row count"];
 .ptdb.must[`moex_candles_1m=m[`table];"KDB-X: unsupported marker table"];
 dir:.ptdb.tableDir[vol;m[`table];m[`secid];m[`month]];
 n0:m[`rowsBefore];
 .ptdb.must[(-7h=type n0) and (n0>=0) and n0<0Wj;"KDB-X: invalid pre-state count"];
 / Для декодирования enum требуется именно домен восстанавливаемого тома.
 `sym set get .ptdb.symFile .ptdb.dbDir vol;
 d:.ptdb.definitions[m[`table]];
 fields:cols d[`template];
 .ptdb.must[fields~get .Q.dd[dir;`.d];"KDB-X: changed physical schema"];
 b:get .Q.dd[dir;`begin];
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
  .ptdb.must[m[`afterBoundary]=last get .Q.dd[dir;`begin];"KDB-X: committed boundary mismatch"];
  .ptdb.must[n1=.ptdb.checkTable[dir;m[`table];0b];"KDB-X: committed physical check failed"]];
 if[m[`phase]=`prepared;
  truncateColumn[dir;;n0;tmp;d[`attributeColumn];d[`attributeKind]] each fields;
  .ptdb.must[n0=.ptdb.checkTable[dir;m[`table];0b];"KDB-X: rollback count mismatch"]];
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
\d .
