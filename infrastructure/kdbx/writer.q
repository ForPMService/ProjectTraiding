/ Физический append-only M1. Внешний приём и формулы находятся в runtime/dispatch.
/ Работа только с отдельным временным томом и под маркером lifecycle.
\d .ptwrite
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
 `count`boundary!(count rows;last rows[`begin])
 };
\d .
