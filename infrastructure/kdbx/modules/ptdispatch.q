/ Исполнитель активного подграфа M1. Не владеет состоянием и не пишет файлы.
/ plan подготовлен один раз; work содержит векторы одной серии; state — подтверждённый префикс.
align:use `ptalign;
calendarPositions:align[`calendarPositions];
mapAffected:align[`mapAffected];
require:{[ok;msg] if[not ok;'msg];1b};
initialGroup:{[g] f:g[`initial];f[g[`params]]};
initial:{[plan]
 gs:plan[`groups];
 `boundary`secid`calendarHash`groups!(0Np;`;`byte$();({x[`id]} each gs)!initialGroup each gs)
 };
/ В первом инкременте поддерживается только M1 и полный явный календарь.
/ Другие масштабы отвергаются, а не превращаются в NULL якобы готовых результатов.
calculate:{[plan;work;state]
 rows:work[`rows];
 require[work[`scale]=`$"1m";"KDB-X: unsupported work scale"];
 require[98h=type rows;"KDB-X: expected source table"];
 require[0<count rows;"KDB-X: empty calculation batch"];
 require[1=count distinct rows[`secid];"KDB-X: mixed series"];
 require[all (1 _ rows[`begin])>-1 _ rows[`begin];"KDB-X: unordered batch"];
 require[(null state[`boundary]) or (first rows[`begin])>state[`boundary];"KDB-X: calculation requires continuation"];
 cal:work[`calendar];
 sec:first rows[`secid];
 require[(state[`secid]=`) or sec=state[`secid];"KDB-X: context belongs to another instrument"];
 require[(0=count state[`calendarHash]) or (state[`calendarHash])~cal[`fingerprint];"KDB-X: calendar context changed"];
 pos:calendarPositions[cal[`starts];rows[`begin]];
 inputs:`rows`calendar`positions!(rows;cal;pos);
 groups:plan[`groups];
 ids:plan[`ids];
 ctx:state[`groups];
 out:(`symbol$())!();
 interim:(`symbol$())!();
 i:0;
 while[i<count groups;
  g:groups i;
  require[g[`scale]=work[`scale];"KDB-X: unsupported active scale"];
  r:invoke[g;inputs;ctx g[`id];ids;count rows];
  vals:r[`outputs];
  saved:ids g[`saved];
  out:out,g[`fields]!vals saved;
  intermediate:(key vals) except saved;
  / Пока M5 не реализован, ATR не удерживаем после расчёта порции.
  / Возвращаем точный Float64 для внешней проверки, runtime его не кеширует.
  interim:interim,intermediate!vals intermediate;
  ctx[g[`id]]:r[`state];
  i+:1];
 `columns`intermediate`state!(out;interim;`boundary`secid`calendarHash`groups!(last rows[`begin];sec;cal[`fingerprint];ctx))
 };
invoke:{[g;inputs;state;ids;n]
 f:g[`run];
 r:f[inputs;state;g[`params]];
 require[99h=type r;"KDB-X: invalid group result (including projection)"];
 require[all `outputs`state in key r;"KDB-X: missing group result fields"];
 vals:r[`outputs];
 require[99h=type vals;"KDB-X: invalid group outputs"];
 require[(asc key vals)~asc ids g[`outputs];"KDB-X: output nodes mismatch"];
 require[all n=count each value vals;"KDB-X: output lengths mismatch"];
 require[(g[`physicalTypes])~type each vals (ids g[`saved]);"KDB-X: output types mismatch"];
 r
 };
/ Структурный маршрут и обратное отображение разделены. Pending-узлы не
/ считаются реализованными, а их физические выходы требуют отдельного допуска.
affected:{[plan;change]
 require[change[`source]=`$"src.ISS_1m";"KDB-X: unsupported changed source"];
 impact:mapAffected change;
 route:(plan[`sourceRoutes]) change[`source];
 ids:plan[`ids];
 pending:ids route where ((plan[`status]) route)=`pending;
 impact,(enlist `pendingNodes)!enlist pending
 };
export:`initial`calculate`affected!(initial;calculate;affected);
