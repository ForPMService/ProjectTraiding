/ Компиляция один раз. Физические определения передаются из V001.
minute:use `ptminute;
require:{[ok;msg] if[not ok;'msg];1b};
records:{[x] $[98h=type x;{x y}[x;] each til count x;x]};
col:{[r;f] {x y}[;f] each r};
symcol:{[r;f] {`$x} each col[r;f]};
pair:{[t;f] `$ (string t),"/",string f};
/ Граф на числовых индексах. Каждый узел обрабатывается один раз по волнам.
topologicalOrder:{[n;src;dst]
 remain:til n;
 order:`long$();
 while[count remain;
  incoming:dst where src in remain;
  ready:remain except incoming;
  require[0<count ready;"KDB-X: dependency cycle"];
  order,:ready;
  remain:remain except ready];
 order
 };
routeIndex:{[n;src;dst]
 g:group src;
 { [g;dst;i] $[i in key g;dst g i;`long$()] }[g;dst;] each til n
 };
/ Однократный маршрут источника по прямым рёбрам, в топологическом порядке.
reachable:{[forward;start;order]
 seen:enlist start;
 wave:seen;
 while[count wave;
  wave:(distinct raze forward wave) except seen;
  seen,:wave];
 order where order in seen
 };
physicalOutputs:{[definitions]
 names:key definitions;
 ks:`symbol$();
 physicalTypes:`short$();
 i:0;
 while[i<count names;
  name:names i;
  d:definitions name;
  t:d[`template];
  k:d[`sourceColumnCount];
  fields:k _ cols t;
  types:k _ type each value flip t;
  if[count fields;
   ks,:pair'[count[fields]#name;fields];
   physicalTypes,:types];
  i+:1];
 ks!physicalTypes
 };
validateSource:{[graph;definitions]
 bindings:records graph[`execution][`sources];
 binding:first bindings where (symcol[bindings;`id])=`$"src.ISS_1m";
 require[`moex_candles_1m=`$binding[`table];"KDB-X: unexpected M1 source"] ;
 d:definitions[`moex_candles_1m];
 required:`secid`begin`high`low`close`volume;
 require[(asc required)~asc {`$x} each binding[`columns];"KDB-X: M1 binding fields mismatch"] ;
 require[all required in d[`sourceColumnCount]#cols d[`template];"KDB-X: M1 input absent from physical schema"] ;
 1b
 };
validateSchema:{[nodes;definitions]
 f:nodes where `feature=symcol[nodes;`kind];
 tableNames:symcol[f;`table];
 fields:symcol[f;`field];
 outputKeys:pair'[tableNames;fields];
 require[(count outputKeys)=count distinct outputKeys;"KDB-X: duplicate feature output"];
 physical:physicalOutputs definitions;
 require[(asc outputKeys)~asc key physical;"KDB-X: feature/schema names mismatch"];
 typeMap:({`$x} each ("`real` / 4";"`short` / 2";"`int` / 4"))!8 5 6h;
 declared:symcol[f;`q_type];
 require[all declared in key typeMap;"KDB-X: unsupported graph output type"];
 require[(typeMap declared)~physical outputKeys;"KDB-X: graph/schema output types mismatch"];
 outputKeys!physical outputKeys
 };
/ Доверенный модуль и экспорт. Никакого value/eval формулы из JSON.
bind:{[g;field]
 require[`ptminute=`$g[`module];"KDB-X: unregistered module"];
 ex:`$g field;
 require[ex in key minute;"KDB-X: missing export"];
 minute ex
 };
validateGroup:{[g]
 require[`ptminute=`$g[`module];"KDB-X: unsupported module"];
 require[(`$"1m")=`$g[`scale];"KDB-X: unsupported group scale"];
 ex:`$g[`export];
 require[ex in `price`volume`coverage;"KDB-X: unsupported group export"];
 require[g[`initial]~((string ex),"Initial");"KDB-X: initial/export mismatch"];
 p:g[`params];
 / JSON может вернуть число как float. Проверяем перед приведением периода к long.
 expected:$[ex=`price;`atrPeriod`efficiencyPeriod!14 20j;ex=`volume;(enlist `days)!enlist 20j;(enlist `bars)!enlist 14j];
 require[99h=type p;"KDB-X: group parameters must be a dictionary"];
 require[(asc key p)~asc key expected;"KDB-X: unexpected group parameters"];
 actual:p key expected;
 require[all {(type x) in -6 -7 -8 -9h} each actual;"KDB-X: nonnumeric group parameter"];
 require[all 0f=("f"$actual)-"f"$value expected;"KDB-X: M1 periods differ from physical feature definition"];
 require[1=g[`version];"KDB-X: unsupported group formula version"];
 expected
 };
/ Вычисляем границу семейства из рёбер, не из второго списка выходов.
compileGroup:{[g;ids;kinds;src;dst;owner;types;nodes]
 gid:`$g[`id];
 members:where owner=gid;
 require[0<count members;"KDB-X: empty group"];
 require[(asc ids members)~asc {`$x} each g[`nodes];"KDB-X: group membership mismatch"];
 params:validateGroup g;
 ins:distinct src where (dst in members) and not src in members;
 ex:`$g[`export];
 expected:$[ex=`price;enlist `$"bar.1m";`$("bar.1m";"src.calendar")];
 require[(asc ids ins)~asc expected;"KDB-X: unsupported M1 group input boundary"];
 outs:distinct (members where `feature=kinds members),src where (src in members) and not dst in members;
 / Физические типы проверяем только для сохраняемых выходов.
 saved:outs where `feature=kinds outs;
 f:nodes saved;
 physical:types (pair'[symcol[f;`table];symcol[f;`field]]);
 `id`scale`members`inputs`outputs`saved`physicalTypes`fields`params`run`initial`version!(gid;`$g[`scale];members;ins;outs;saved;physical;symcol[f;`field];params;bind[g;`export];bind[g;`initial];g[`version])
 };
prepare:{[graph;definitions;mode]
 require[mode in `development`full;"KDB-X: unknown plan mode"];
 require[1=graph[`executionVersion];"KDB-X: execution version"];
 require[graph[`schema]~("v",.ptdb.registryVersion);"KDB-X: graph registry version"];
 ns:records graph[`nodes];
 ids:symcol[ns;`id];
 require[(count ids)=count distinct ids;"KDB-X: duplicate node id"];
 kinds:symcol[ns;`kind];
 require[all kinds in `source`selector`bar`intermediate`pattern`feature;"KDB-X: unknown node kind"];
 es:records graph[`edges];
 st:records graph[`state_edges];
 src:ids?symcol[es;`from];
 dst:ids?symcol[es;`to];
 stateFrom:ids?symcol[st;`from];
 sd:ids?symcol[st;`to];
 require[all (src,dst,stateFrom,sd)<count ids;"KDB-X: unknown edge endpoint"];
 require[(count src)=count distinct flip (src;dst);"KDB-X: duplicate ordinary edge"];
 require[(count stateFrom)=count distinct flip (stateFrom;sd);"KDB-X: duplicate state edge"];
 require[all stateFrom=sd;"KDB-X: unsupported state topology"];
 order:topologicalOrder[count ids;src;dst];
 types:validateSchema[ns;definitions];
 validateSource[graph;definitions];
 p:buildPlan[graph;`nodes`ids`kinds`src`dst`stateSrc`order!(ns;ids;kinds;src;dst;stateFrom;order);types;mode];
 p,(enlist `batch)!enlist batchPlan[graph;ns;p;definitions]
 };
/ Векторный проход отделён от потокового состояния M1. Раскрываем физические
/ входы, достижимые выходы, порядок опор и реальные имена полей один раз.
shapeFields:{[ns;scale]
 shapes:ns where `pattern=symcol[ns;`kind];
 shapes:shapes where scale=symcol[shapes;`scale];
 ids:symcol[ns;`id];
 { [ns;ids;shape]
  pos:ids?{`$x} each shape[`outputs];
  require[all pos<count ids;"KDB-X: unknown shape output"];
  symcol[ns pos;`field]
  }[ns;ids;] each shapes
 };
batchPlan:{[graph;ns;p;definitions]
 cfg:graph[`execution][`batch];
 require[(cfg[`mode]~"candidate") and (cfg[`shapeTables]~("4h";"1d"));"KDB-X: unexpected batch profile"];
 require[(1=cfg[`version]) and cfg[`patternParameters]~"0.1";"KDB-X: unsupported batch version"];
 rows:records cfg[`inputs];
 names:symcol[rows;`table];
 require[(asc names)~asc key definitions;"KDB-X: incomplete input bindings"];
 ids:p[`ids];
 seeds:ids?symcol[rows;`start];
 require[all seeds<count ids;"KDB-X: unknown graph input"];
 targets:{`$x} each cfg[`targets];
 require[targets~`moex_candles_5m`moex_candles_1h`moex_candles_4h`moex_candles_1d;"KDB-X: invalid batch targets"];
 fi:where (p[`kinds]=`feature) and p[`status]=`pending;
 fields:symcol[ns fi;`field];
 tablesOut:symcol[ns fi;`table];
 require[all tablesOut in targets;"KDB-X: unmapped feature scale"];
 routes:reachable[p[`forward];;p[`order]] each seeds;
 projected:{x where x in y}[fi;] each routes;
 shapes:`four`day!(shapeFields[ns;`$"4h"];shapeFields[ns;`$"1d"]);
 require[14 36~count each value shapes;"KDB-X: invalid pattern bindings"];
 `inputs`targets`routes`features`fields`tables`shapes!(names;targets;names!projected;fi;fields;tablesOut;shapes)
 };
/ Активные группы обязаны иметь реализованные входы и правила.
buildPlan:{[graph;index;types;mode]
 ns:index[`nodes];
 ids:index[`ids];
 kinds:index[`kinds];
 src:index[`src];
 dst:index[`dst];
 owner:symcol[ns;`executionGroup];
 status:symcol[ns;`executionStatus];
 require[all status in `implemented`binding`pending;"KDB-X: invalid node status"];
 require[all (owner<>`) = (status=`implemented);"KDB-X: inconsistent group status"];
 require[all (status<>`binding) or ids in ({`$x} each ("src.ISS_1m";"src.calendar";"bar.1m"));"KDB-X: unsupported active binding"];
 executionSpec:graph[`execution];
 gs:records executionSpec[`groups];
 gids:symcol[gs;`id];
 require[(count gids)=count distinct gids;"KDB-X: duplicate group id"];
 require[not any gids in ids;"KDB-X: group/node id collision"];
 require[all (owner=`) or owner in gids;"KDB-X: unknown group"];
 enabled:col[gs;`enabled];
 implemented:col[gs;`implemented];
 require[all (not enabled) or implemented;"KDB-X: enabled group not implemented"];
 require[all (owner=`) or owner in (gids where enabled);"KDB-X: implemented node not enabled"];
 if[mode=`full;require[not any status=`pending;"KDB-X: full plan incomplete"]];
 validateBindings[executionSpec;ns;src;dst;graph];
 active:where enabled;
 compiled:compileGroup[;ids;kinds;src;dst;owner;types;ns] each gs active;
 gorder:groupOrder[gids active;ids;owner;src;dst];
 compiled:compiled gorder;
 forward:routeIndex[count ids;src;dst];
 sourceIx:where kinds=`source;
 sourceRoutes:(ids sourceIx)!reachable[forward;;index[`order]] each sourceIx;
 `ids`kinds`status`order`forward`reverse`stateNodes`consumerCounts`sourceRoutes`groups`pending`mode!(ids;kinds;status;index[`order];forward;routeIndex[count ids;dst;src];index[`stateSrc];count each forward;sourceRoutes;compiled;ids where status=`pending;mode)
 };
validateBindings:{[executionSpec;ns;src;dst;graph]
 ids:symcol[ns;`id];
 kinds:symcol[ns;`kind];
 status:symcol[ns;`executionStatus];
 bindings:records executionSpec[`sources];
 bIds:symcol[bindings;`id];
 require[(count bIds)=count distinct bIds;"KDB-X: duplicate source binding"];
 require[(asc bIds)~asc ids where kinds=`source;"KDB-X: source binding coverage"];
 require[(symcol[bindings;`status])~status (ids?bIds);"KDB-X: source status mismatch"];
 active:where (status dst)<>`pending;
 require[all (status (src active))<>`pending;"KDB-X: active node depends on pending node"];
 rules:col[records graph[`edges];`rule];
 require[all col[rules active;`implemented];"KDB-X: active edge rule missing"];
 allowed:`current`previous_observation`calendar_slot_20d`window_20_changes`calendar_span_14_observations;
 require[all (symcol[rules active;`kind]) in allowed;"KDB-X: active edge rule unsupported"];
 / M1 реализует эти конкретные правила, а не произвольное их сочетание.
 relationMap:(`$("текущий бар / совпадающий диапазон";"закрытия t и t−1";"H,L и предыдущее C";"текущий и 20 предшествующих сопоставимых дней";"t и t−1";"20 изм. +"))!`current`previous_observation`previous_observation`calendar_slot_20d`previous_observation`window_20_changes;
 rel:symcol[records graph[`edges];`relation] active;
 require[all rel in key relationMap;"KDB-X: unsupported active relation"];
 expected:relationMap rel;
 expected[where (ids dst active)=`$"f.1m.missing_minute_share_14"]:`calendar_span_14_observations;
 require[expected~symcol[rules active;`kind];"KDB-X: active relation/rule mismatch"];
 / Рекурсия M1: отдельная связь состояния, не обычное ребро.
 states:records graph[`state_edges];
 states:states where (status (ids?symcol[states;`from]))<>`pending;
 require[all symcol[states;`from] in enlist `$"i.1m.ATR_14";"KDB-X: unsupported active state"];
 require[all col[col[states;`rule];`implemented];"KDB-X: active state rule missing"];
 require[all (symcol[col[states;`rule];`kind])=`wilder;"KDB-X: unsupported active state rule"];
 1b
 };
groupOrder:{[gids;ids;owner;src;dst]
 / Стягиваем семейства, сохраняя остальные узлы как отдельные вершины.
 / Цикл через промежуточный негрупповой узел тоже обязан блокировать план.
 qids:owner;
 ix:where qids=`;
 qids[ix]:ids ix;
 vertices:distinct qids;
 a:vertices?qids src;
 b:vertices?qids dst;
 ok:a<>b;
 ord:vertices topologicalOrder[count vertices;a where ok;b where ok];
 gids?ord where ord in gids
 };
describe:{[plan]
 ids:plan[`ids];
 groups:plan[`groups];
 `nodes`features`ordinaryEdges`stateEdges`activeGroups`pendingNodes`batchOutputs`groups`mode!(count ids;sum `feature=plan[`kinds];sum plan[`consumerCounts];count plan[`stateNodes];count groups;count plan[`pending];count plan[`batch][`features];{`id`inputs`outputs`fields#x} each groups;plan[`mode])
 };
/ Возврат уже подготовленного маршрута для диагностики, без повторного обхода графа.
route:{[plan;sourceId]
 routes:plan[`sourceRoutes];
 require[sourceId in key routes;"KDB-X: unknown source node"];
 (plan[`ids]) routes sourceId
 };
export:`prepare`describe`route!(prepare;describe;route);
