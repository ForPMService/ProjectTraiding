/ Продолжение .ptrun: только сценарии обслуживания.
/ Владельцы состояния те же, что в runtime.q. Нет второго исполнителя или таймера.
\d .ptrun
/ Операции обслуживания. Инициализация формирует только план и durable invalid.
/ Ни одна публичная команда не обходит все физические части с мутациями за вызов.
assertIdle:{[]
 checkActive[];
 .ptdb.must[(not historyOpen) and 0=count job;"KDB-X: another operation is open"];
 .ptdb.must[0=sum count each value buffers;"KDB-X: drain input buffers first"];
 .ptdb.must[0=sum count each value restoreJobs;"KDB-X: restore is pending"];
 1b
 };
startClear:{[]
 .ptdb.must[0=count job;"KDB-X: maintenance already active"];
 parts:.ptlife.outputParts .ptdb.activeVolume;
 setValidity[`clearing;()];
 resetContexts[];
 .ptrun.job::`kind`parts`partIndex`fieldIndex!(`clear;parts;0j;0j);
 `pending
 };
clearFeatures:{[]
 assertIdle[];
 .ptdb.must[validity[`phase] in `valid`cleared`rebuilding`clearing;"KDB-X: resume deletion first"];
 if[validity[`phase]=`cleared;:`noop];
 startClear[]
 };
clearStep:{[]
 j:job;
 i:j[`partIndex];
 if[i>=count j[`parts];
  setValidity[`cleared;()];
  .ptrun.job::();
  :`cleared];
 part:withVerifyLimit j[`parts] i;
 fs:.ptwrite.outputFields part[`name];
 pos:j[`fieldIndex];
 fields:(config[`maintenanceMaxColumns]&((count fs)-pos))#(pos _ fs);
 / Векторная замена только изменяемых колонок; preimage максимум этой группы.
 checkBudget (config[`workReserveBytes])+16j*part[`rows];
 t0:.z.p;
 .ptlife.beginMutation[part;`replace;fields;0j;0j;part[`rows]];
 recordTime[`lifecycle;t0];
 t0:.z.p;
 .ptwrite.clearOutput[part;] each fields;
 recordTime[`clear;t0];
 t0:.z.p;
 .ptlife.commitMutation part[`volume];
 recordTime[`lifecycle;t0];
 j[`fieldIndex]:pos+count fields;
 if[j[`fieldIndex]>=count fs;j[`partIndex]:i+1;j[`fieldIndex]:0j];
 .ptrun.job::j;
 `pending
 };
/ Полный пересчёт самостоятельный: требуется уже очищенная/незавершённая база.
/ Использует тот же диспетчер и D2, исходные колонки не переписывает.
startRecalc:{[]
 .ptdb.must[0=count job;"KDB-X: maintenance already active"];
 .ptdb.must[validity[`phase] in `cleared`rebuilding;"KDB-X: clear features first"];
 .ptdb.must[0=sum count each value buffers;"KDB-X: drain inputs before recalc"];
 parts:.ptlife.outputParts .ptdb.activeVolume;
 parts:parts where {x[`name]=`moex_candles_1m} each parts;
 .ptdb.must[all ({x[`secid]} each parts) in key calendars;"KDB-X: missing calendar for rebuild"];
 setValidity[`rebuilding;()];
 resetContexts[];
 .ptrun.job::`kind`parts`partIndex`offset`secid`state!(`recalculate;parts;0j;0j;`;());
 `pending
 };
recalculate:{[]
 assertIdle[];
 startRecalc[]
 };
recalcStep:{[]
 j:job;
 i:j[`partIndex];
 if[i>=count j[`parts];
  setValidity[`valid;()];
  .ptrun.job::();
  resetContexts[];
  completeHistory[];
  :`committed];
 part:j[`parts] i;
 sec:part[`secid];
 ctx:$[sec=j[`secid];j[`state];dispatch.initial plan];
 lo:j[`offset];
 n:config[`pageRows]&part[`rows]-lo;
 checkBudget config[`workReserveBytes];
 fs:`secid`begin`high`low`close`volume;
 rows:flip fs!.ptread.readColumn[part[`dir];;lo;n] each fs;
 .ptdb.must[all rows[`secid]=sec;"KDB-X: mixed series in rebuild"];
 t0:.z.p;
 r:dispatch.calculate[plan;`scale`rows`calendar!(`$"1m";rows;calendars sec);ctx];
 recordTime[`calculate;t0];
 outputValues:r[`columns];
 .ptdb.must[(asc key outputValues)~asc .ptwrite.outputFields part[`name];"KDB-X: incomplete rebuild outputs"];
 t0:.z.p;
 .ptlife.beginMutation[part;`amend;key outputValues;lo;n;part[`rows]];
 recordTime[`lifecycle;t0];
 t0:.z.p;
 .ptwrite.amend[part;key outputValues;lo;value outputValues];
 recordTime[`amend;t0];
 t0:.z.p;
 .ptlife.commitMutation part[`volume];
 recordTime[`lifecycle;t0];
 .ptrun.calcCalls+:1;
 j[`state]:r[`state];
 j[`secid]:sec;
 j[`offset]:lo+n;
 if[j[`offset]>=part[`rows];j[`partIndex]:i+1;j[`offset]:0j];
 .ptrun.job::j;
 `pending
 };
/ Удаление [from,to), классификация по ВСЕМУ логическому ряду, не по месяцу.
/ oldest (хвост) и середина инвалидируют всё; newest (вершина) — только
/ реальные зависимые остатки. В M1 рекурсивные формулы причинны, оставшийся
/ префикс не затронут. При наличии других масштабов обратная карта пока неполна.
deleteParts:{[spec]
 sec:spec[`secid];
 ms:.ptread.months sec;
 ms:ms where (ms>=.ptdb.marketMonth spec[`from]) and ms<=.ptdb.marketMonth spec[`to];
 out:();
 i:0;
 while[i<count ms;
  dir:.ptdb.tableDir[.ptdb.activeVolume;`moex_candles_1m;sec;ms i];
  bounds:.ptread.positions[dir;`begin;spec[`from];spec[`to]];
  if[(bounds 1)>bounds 0;out,:enlist .ptwrite.partInfo[`moex_candles_1m;dir]];
  i+:1];
 out
 };
firstBoundary:{[sec]
 ms:.ptread.months sec;
 i:0;
 while[i<count ms;
  dir:.ptdb.tableDir[.ptdb.activeVolume;`moex_candles_1m;sec;ms i];
  b:get .Q.dd[dir;`begin];
  if[count b;:first b];
  i+:1];
 0Np
 };
deleteRange:{[sr;fromTs;toTs]
 assertIdle[];
 .ptdb.must[validity[`phase] in `valid`cleared;"KDB-X: resume maintenance before deletion"];
 .ptdb.must[sr[`table]=`moex_candles_1m;"KDB-X: deletion supports M1 only"];
 sec:sr[`secid];
 .ptdb.must[sec in key calendars;"KDB-X: unknown instrument"];
 .ptdb.must[(-12h=type fromTs) and (-12h=type toTs) and fromTs<toTs;"KDB-X: invalid deletion range"];
 .ptdb.must[not any null (fromTs;toTs);"KDB-X: null deletion bound"];
 spec:`secid`from`to`globalClear`priorPhase!(sec;fromTs;toTs;0b;validity[`phase]);
 parts:deleteParts spec;
 if[0=count parts;:`noop];
 oldest:firstBoundary sec;
 newest:.ptread.boundary series[sec;1j];
 impact:dispatch.affected[plan;`source`scale`from`to`oldest`newest!(`$"src.ISS_1m";`$"1m";fromTs;toTs;oldest;newest)];
 globalClear:impact[`globalClear];
 if[not globalClear;
  .ptdb.must[not any {x[`name]<>`moex_candles_1m} each .ptlife.outputParts .ptdb.activeVolume;"KDB-X: vertex reverse mapping for other scales not implemented"]];
 spec[`globalClear]:globalClear;
 setValidity[`deleting;spec];
 if[globalClear;resetContexts[]];
 if[not globalClear;forgetContext sec];
 .ptrun.job::`kind`parts`partIndex`spec!(`delete;parts;0j;spec);
 `pending
 };
deleteStep:{[]
 j:job;
 spec:j[`spec];
 i:j[`partIndex];
 if[i>=count j[`parts];
  .ptrun.job::();
  if[spec[`globalClear] and spec[`priorPhase]<>`cleared;startClear[];:`pending];
  setValidity[spec[`priorPhase];()];
  :`committed];
 part:withVerifyLimit j[`parts] i;
 bounds:.ptread.positions[part[`dir];`begin;spec[`from];spec[`to]];
 lo:bounds 0;
 hi:bounds 1;
 if[hi>lo;
  checkBudget (config[`workReserveBytes])+32j*part[`rows];
  fs:cols .ptdb.definitions[part[`name]][`template];
  t0:.z.p;
  .ptlife.beginMutation[part;`replace;fs;lo;hi-lo;part[`rows]-(hi-lo)];
  recordTime[`lifecycle;t0];
  t0:.z.p;
  .ptwrite.removeRows[part;lo;hi];
  recordTime[`remove;t0];
  t0:.z.p;
  .ptlife.commitMutation part[`volume];
  recordTime[`lifecycle;t0]];
 j[`partIndex]:i+1;
 .ptrun.job::j;
 `pending
 };
/ После прерывания процесса оператор сначала восстанавливает физическую мутацию.
/ Затем resume явно продолжает логическую операцию. Никакой математики при старте.
resume:{[]
 assertIdle[];
 phase:validity[`phase];
 if[phase=`clearing;:startClear[]];
 if[phase=`rebuilding;:startRecalc[]];
 if[phase=`deleting;
  spec:validity[`deleteSpec];
  .ptrun.job::`kind`parts`partIndex`spec!(`delete;deleteParts spec;0j;spec);
  :`pending];
 `noop
 };
\d .
