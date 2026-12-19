/ Исполнение достижимой части графа. Потоковые группы M1 принадлежат ptdispatch.
/ Остальные группы — векторный проход для одного затронутого инструмента.
\d .ptgraph
checkGrid:{[g]
 .ptdb.must[98h=type g;"KDB-X: expected schedule table"];
 fs:`begin`end`trade_day`session`slot`source_time;
 .ptdb.must[all fs in cols g;"KDB-X: missing schedule fields"];
 .ptdb.must[12 12 14 11 6 12h~type each (flip g) fs;"KDB-X: schedule types"];
 .ptdb.must[all {not any null x} each (flip g) -1 _ fs;"KDB-X: incomplete schedule"];
 .ptdb.must[all g[`end]>g[`begin];"KDB-X: invalid schedule interval"];
 .ptdb.must[all (1 _ g[`begin])>=-1 _ g[`end];"KDB-X: overlapping schedule"];
 .ptdb.must[all (1 _ g[`trade_day])>=-1 _ g[`trade_day];"KDB-X: nonmonotone days"];
 .ptdb.must[(count g)=count distinct flip `trade_day`session`slot#flip g;"KDB-X: repeated schedule slot"];
 if[any `from_start`from_end in cols g;
  .ptdb.must[12 12h~type each (flip g) `from_start`from_end;"KDB-X: FUTOI bounds"];
  .ptdb.must[all (g[`from_start]<=g[`begin]) and g[`from_end]<=g[`end];"KDB-X: inverted FUTOI bounds"]];
 1b
 };
profile:{[arg]
 if[98h=type arg;:`calendar`extended`asset`fingerprint!(arg;0b;`;.Q.sha1 "c"$-8!arg)];
 .ptdb.must[99h=type arg;"KDB-X: calendar profile required"];
 .ptdb.must[all `calendar`five`hour`four`day`market`asset`rub in key arg;"KDB-X: incomplete profile"];
 .ptdb.must[(-11h=type arg[`market]) and arg[`market] in `stock`futures;"KDB-X: unsupported market"];
 .ptdb.must[(-11h=type arg[`asset]) and -1h=type arg[`rub];"KDB-X: invalid asset or currency flag"];
 checkGrid each arg `five`hour`four`day;
 slots:arg[`five][`source_time];
 .ptdb.must[all 0D00:05:00.000000000=arg[`five][`end]-arg[`five][`begin];"KDB-X: expected five-minute intervals"];
 .ptdb.must[(not any null slots) and (count slots)=count distinct slots;"KDB-X: ambiguous source_time"];
 arg,`extended`fingerprint!(1b;.Q.sha1 "c"$-8!arg)
 };
validateBars:{[profiles;name;rows]
 scale:`five`hour`four`day (`moex_candles_5m`moex_candles_1h`moex_candles_4h`moex_candles_1d?name);
 groups:group rows[`secid];
 secs:key groups;
 i:0;
 while[i<count secs;
  sec:secs i;
  g:(profiles sec) scale;
  .ptdb.must[all (rows[`begin] groups sec) in g[`begin];"KDB-X: candle absent from scale calendar"];
  i+:1];
 1b
 };
assets:{[profiles]
 v:{x[`asset]} each value profiles;
 distinct v where not null v
 };
activeSecs:{[profiles] (key profiles) where {x[`extended]} each value profiles};
dependents:{[plan;profiles;name;secs]
 if[0=count plan[`batch][`routes] name;:`symbol$()];
 enabled:activeSecs profiles;
 if[name=`moex_futoi_5m;
  :enabled where ({x[`asset]} each profiles enabled) in secs];
 enabled inter secs
 };
/ Отдельно сопоставляем физическую таблицу, instrument и набор нужных колонок.
/ Общие таблицы читаются только в блоке выбранного инструмента.
readFrom:{[name;sec;fs;since]
 t:flip fs#flip .ptinput.templates name;
 if[null sec;:t];
 months:.ptread.partsFor[name;sec];
 if[(not null since) and name in .ptdb.segmentedTables;
  months:months where months>=.ptdb.marketMonth since];
 i:0;
 while[i<count months;
  dir:.ptdb.tableDir[.ptdb.activeVolume;name;sec;months i];
  ab:.ptread.span[name;dir;sec];
  lo:ab 0;
  if[not null since;
   times:get .Q.dd[dir;.ptdb.definitions[name][`eventTimeColumn]];
   lo:.ptread.lowerTime[times;ab;since]];
  while[lo<ab 1;
   n:.ptrun.config[`pageRows]&ab[1]-lo;
   .ptrun.checkBudget .ptrun.config[`workReserveBytes];
   t,:flip fs!.ptread.readColumn[dir;;lo;n] each fs;
   lo+:n];
  i+:1];
 t
 };
readSource:{[name;sec;fs] readFrom[name;sec;fs;0Np]};
/ Не переносим несопоставленную запись с предыдущего времени.
alignSource:{[name;sec;fs;times]
 t:readSource[name;sec;`source_time,fs];
 t t[`source_time]?times
 };
marketFeed:{[info;sec;five]
 grid:info[`five];
 times:grid[`source_time];
 stock:info[`market]=`stock;
 tradeName:$[stock;`moex_trade_stats_5m_stock;`moex_trade_stats_5m_futures];
 fs:`vol_b`vol_s`trades`pr_vwap;
 if[not stock;fs,:`oi_open`oi_close];
 trade:alignSource[tradeName;sec;fs;times];
 bookName:$[stock;`moex_ob_stats_5m_stock;`moex_ob_stats_5m_futures];
 fs:$[stock;`spread_bbo`imbalance_vol_bbo`vol_b`vol_s;`spread_l1`vol_b_l1`vol_s_l1`vol_b_l10`vol_s_l10];
 book:.ptmath.bookVectors[alignSource[bookName;sec;fs;times];stock];
 orders:alignSource[`moex_order_stats_5m_stock;$[stock;sec;`];`put_vol_b`put_vol_s`cancel_vol_b`cancel_vol_s;times];
 fiz:readSource[`moex_futoi_5m;$[stock;`;info[`asset]];`source_time`systime`clgroup`pos`pos_long`pos_short];
 fiz:fiz where fiz[`clgroup]="F";
 hi:readSource[$[stock;`moex_hi2_daily_stock;`moex_hi2_daily_futures];sec;`source_time`metric`value];
 ids:five[`begin]?grid[`begin];
 feed:`grid`trade`book`orders`fiz`hi`o`c!(grid;trade;book;orders;fiz;hi;five[`o] ids;five[`c] ids);
 if[count grid;
  gs:.ptmath.segments[grid;til count grid];
  rs:raze .ptmath.segmentReturns[feed;] each gs;
  days:value group grid[`trade_day];
  bad:where {any null x y}[rs;] each days;
  if[count bad;rs[raze days bad]:0n];
  feed[`season]:.ptmath.slotBase[`grid`ix!(grid;til count grid);rs;1b]];
 feed
 };
/ Контекст минутных ATR без округления или чтения сохранённых признаков.
/ В памяти остаются одна порция M1, последние четыре минуты и состояние Wilder.
/ Даже при границе порции посередине пятиминутки приращения не теряются.
minuteChunkInput:{[state;rows]
 c:"f"$rows[`close];
 if[0=count c;:state];
 pc:state[`lastClose],-1 _ c;
 tr:.ptmath.trueRange["f"$rows[`high];"f"$rows[`low];pc];
 wr:.ptmath.wilder[14;state[`atr];state[`warm];tr];
 chunk:`begin`c`v`tr`atr!(rows[`begin];c;rows[`volume];tr;wr 0);
 fields:key chunk;
 prevRows:state[`tail];
 state[`tail]:fields!{x,y}'[prevRows fields;chunk fields];
 state[`lastClose]:last c;
 state[`atr]:wr 1;
 state[`warm]:wr 2;
 state
 };
/ Снимок перед последней пятиминуткой позволяет дозаполнить её новыми минутами.
/ Точный Wilder, предыдущая цена и до 20 прошлых RV на сопоставимый слот.
/ Только память процесса. Утрата контекста приводит к чтению исходного ряда.
snapshots:(`symbol$())!();
forgetSnapshot:{[sec]
 keep:(key snapshots) except enlist sec;
 .ptgraph.snapshots::keep!snapshots keep;
 1b
 };
useSnapshot:{[sec;spec]
 if[not sec in key snapshots;:()];
 if[0=count spec;:()];
 cp:snapshots sec;
 if[spec[`from]<cp[`cursor];:()];
 cp
 };
saveSnapshot:{[sec;cp;grid;ids;values]
 ix:-1 _ ids;
 keep:`long$();
 if[count ix;
  classes:([] session:grid[`session] ix;slot:grid[`slot] ix;duration:(grid[`end] ix)-grid[`begin] ix);
  keep:asc raze {neg[20&count x]#x} each value group classes];
 cp[`ix]:ix keep;
 cp[`rv]:values keep;
 if[sec in key snapshots;forgetSnapshot sec];
 if[(count snapshots)>=.ptrun.config[`maxContexts];forgetSnapshot first key snapshots];
 .ptgraph.snapshots[sec]:cp;
 1b
 };
minuteFeatures:{[sec;b;cp]
 sr:.ptread.minuteSeries[sec;.ptrun.config[`pageRows]];
 starts:b[`begin];n:count starts;
 .ptdb.must[n>0;"KDB-X: empty M5 calculation"];
 fields:`begin`c`v`tr`atr;
 blank:fields!(`timestamp$();`float$();`float$();`float$();`float$());
 state:`tail`lastClose`atr`warm!(blank;0n;0n;`float$());
 cursor:2020.12.31D21:00:00.000000000;
 priorIx:`long$();priorRv:`float$();
 if[count cp;
  cursor:cp[`cursor];state:cp[`state];priorIx:cp[`ix];priorRv:cp[`rv]];
 anchor:last starts;
 .ptdb.must[cursor<=first starts;"KDB-X: invalid minute checkpoint"];
 finish:anchor+0D00:05:00.000000000;
 out:(`symbol$())!();
 pos:0j;
 saved:();
 while[pos<n;
  .ptrun.checkBudget .ptrun.config[`workReserveBytes];
  if[cursor=anchor;saved:`cursor`state!(anchor;state)];
  until:$[cursor<anchor;anchor;finish];
  req:`columns`from`to!(`begin`high`low`close`volume;cursor;until);
  page:.ptread.readContext[sr;req];
  .ptdb.must[page[`next]>cursor;"KDB-X: stalled M1 graph cursor"];
  cursor:page[`next];
  state:minuteChunkInput[state;page[`rows]];
  upto:starts binr cursor-0D00:04:00.000000000;
  if[upto>pos;
   fs:`begin`o`h`l;
   ix:pos+til upto-pos;
   slice:fs!{[p;n;v] (p;n) sublist v}[pos;count ix;] each b fs;
   add:.ptmath.minuteChunk[slice;state[`tail]];
   names:key add;
   if[0=pos;out:names!{[n;v] n#first 0#v}[n;] each value add];
   j:0;
   while[j<count names;f:names j;out[f;ix]:add f;j+:1];
   pos:upto];
  state[`tail]:fields!{neg[4&count x]#x} each state[`tail] fields];
 ids:priorIx,b[`ix];
 vals:priorRv,out[`rv];
 grid:b[`grid];
 rv:.ptmath.relative[`grid`ix!(grid;ids);vals];
 out[`relative_realized_variance_at_time_1m_20d]:(count priorIx) _ rv;
 .ptdb.must[0<count saved;"KDB-X: missing minute checkpoint"];
 saveSnapshot[sec;saved;grid;ids;vals];
 ((key out) except enlist `rv)#out
 };
/ При совместном изменении M1 и M5 полный блок b нужен для рекурсивных формул M5.
/ Для минутной ветви используем только суффикс. Префикс никогда не публикуется.
minuteSlice:{[sec;b;spec]
 cp:useSnapshot[sec;spec];
 if[0=count cp;:minuteFeatures[sec;b;()]];
 if[not all spec[`table] in `moex_candles_1m`moex_candles_5m;:minuteFeatures[sec;b;()]];
 lo:b[`begin] binr cp[`cursor];
 if[lo>=count b[`begin];:minuteFeatures[sec;b;()]];
 cols0:`begin`o`h`l`ix;
 sub:cols0!{x _ y}[lo;] each b cols0;
 sub[`grid]:b[`grid];
 vals:minuteFeatures[sec;sub;cp];
 (key vals)!{(x#first 0#y),y}[lo;] each value vals
 };
makeBars:{[sec;info;name;which]
 t:readSource[name;sec;`begin`open`high`low`close`volume`value];
 b:.ptmath.baseSeries[t;info which];
 if[count t;
  .ptrun.checkBudget (.ptrun.config[`workReserveBytes])+8j*(count t)*count .ptwrite.outputFields name;
  z:$[which=`five;.ptmath.price5m[b];which=`hour;.ptmath.price1h[b];which=`four;.ptmath.price4h[b];.ptmath.price1d[b;info]];
  b[`out]:z];
 b
 };
/ Сначала независимые семьи. Межмасштабные операнды берём только из текущего
/ расчёта, а не из округлённых физических real предыдущего прохода.
enrich:{[b;feed;which;plan;needShapes]
 if[0=count b[`c];:b];
 ix:.ptmath.ranges[feed[`grid];b];
 z:b[`out];
 z:z,.ptmath.paths[b;feed;which;ix];
 z:z,.ptmath.flows[b;feed;which;ix];
 if[which=`day;z:z,.ptmath.hiDaily[b;feed[`hi]]];
 if[needShapes and which in `four`day;
  z:z,.ptshape.allShapes[b;plan[`batch][`shapes] which]];
 b[`out]:z;
 b
 };
checkOutput:{[name;b;spec]
 if[0=count b[`c];:1b];
 fs:.ptwrite.outputFields name;
 .ptdb.must[all (key b[`out]) in fs;"KDB-X: unexpected graph output"];
 if[count spec;fs:.ptrun.affectedFields[spec[`table];name]];
 .ptdb.must[all fs in key b[`out];"KDB-X: incomplete graph output for ",string name];
 .ptdb.must[all (count b[`c])=count each value b[`out];"KDB-X: invalid graph length"];
 1b
 };
/ Обновление M1 касается двенадцати полей M5. Отдельная ветвь
/ исключает построение других масштабов и распознавание фигур.
minuteUpdate:{[info;sec;spec]
 name:`moex_candles_5m;
 cp:useSnapshot[sec;spec];
 since:$[count cp;cp[`cursor];0Np];
 t:readFrom[name;sec;`begin`open`high`low;since];
 grid:info[`five];
 ids:grid[`begin]?t[`begin];
 .ptdb.must[all ids<count grid;"KDB-X: M5 position not found"];
 b:`begin`o`h`l`grid`ix!(t[`begin];"f"$t[`open];"f"$t[`high];"f"$t[`low];grid;ids);
 out:minuteFeatures[sec;b;cp];
 (enlist name)!enlist `begin`out!(b[`begin];out)
 };
compute:{[plan;info;sec;spec]
 if[count spec;
  if[spec[`table]~enlist `moex_candles_1m;:minuteUpdate[info;sec;spec]]];
 names:plan[`batch][`targets];
 needShapes:1b;
 needMinutes:1b;
 if[count spec;
  routed:.ptrun.affectedFields[spec[`table];`moex_candles_4h];
  needShapes:(any routed like "*_status") or any routed like "mtf_pattern_*";
  needMinutes:`missing_minute_count in .ptrun.affectedFields[spec[`table];`moex_candles_5m]];
 five:makeBars[sec;info;names 0;`five];
 feed:marketFeed[info;sec;five];
 hour:enrich[makeBars[sec;info;names 1;`hour];feed;`hour;plan;needShapes];
 four:enrich[makeBars[sec;info;names 2;`four];feed;`four;plan;needShapes];
 day:enrich[makeBars[sec;info;names 3;`day];feed;`day;plan;needShapes];
 if[count four[`c];
  fs:$[needShapes;first each plan[`batch][`shapes][`four];`symbol$()];
  four[`out]:four[`out],.ptmath.fourLinks[four;day;fs]];
 if[count hour[`c];hour[`out]:hour[`out],.ptmath.hourLinks[hour;four;day]];
 if[count five[`c];
  if[needMinutes;five[`out]:five[`out],minuteSlice[sec;five;spec]];
  five[`out]:five[`out],.ptmath.fiveLinks[five;hour;four;day;feed]];
 bars:(five;hour;four;day);
 checkOutput[;;spec]'[names;bars];
 names!{`begin`out#x} each bars
 };
/ Приводим только готовый срез. Запрещены бесконечности и тихое насыщение.
physical:{[name;field;v]
 ty:type (flip .ptdb.definitions[name][`template]) field;
 if[ty=8h;
  r:"e"$v;
  .ptdb.must[all (null v) or (abs r)<"e"$0w;"KDB-X: real overflow"];
  :r];
 .ptdb.must[ty in 5 6h;"KDB-X: unsupported result type"];
 r:$[ty=5h;"h"$v;"i"$v];
 .ptdb.must[all ((null v) and null r) or (("f"$v)="f"$r) and (abs "f"$r)<0w;"KDB-X: integer result overflow"];
 r
 };
\d .
