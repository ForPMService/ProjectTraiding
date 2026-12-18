/ Три семейства M1. Состояние передаётся явно, кандидаты не закрепляются здесь.
ind:use `ptindicators;
safeDivide:ind[`safeDivide];
trueRange:ind[`trueRange];
wilder:ind[`wilder];
efficiency:ind[`efficiency];
require:{[ok;msg] if[not ok;'msg];1b};
priceInitial:{[params_] `atr`warm`close!(0n;`float$();`float$())};
volumeInitial:{[params_] `day`grid`width!(0Nj;();0j)};
coverageInitial:{[params_] (enlist `positions)!enlist `float$()};
price:{[inputs;state;params]
 rows:inputs[`rows];
 n:count rows;
 c:"f"$rows[`close];
 old:state[`close];
 pc:(last old),-1 _ c;
 tr:trueRange["f"$rows[`high];"f"$rows[`low];pc];
 wr:wilder[params[`atrPeriod];state[`atr];state[`warm];tr];
 atr:wr 0;
 ret:log c%pc;
 ret[where not (c>0f) and pc>0f]:0n;
 nr:safeDivide[ret;safeDivide[atr;abs c]];
 shock:safeDivide[tr;atr];
 tail:old,c;
 er:neg[n]#efficiency[params[`efficiencyPeriod];tail];
 ids:{`$x} each ("i.1m.ATR_14";"f.1m.atr_normalized_log_return_1";"f.1m.true_range_to_atr_14";"f.1m.kaufman_efficiency_ratio_20");
 vals:ids!(atr;"e"$nr;"e"$shock;"e"$er);
 nextState:`atr`warm`close!(wr 1;wr 2;neg[params[`efficiencyPeriod]&count tail]#tail);
 `outputs`state!(vals;nextState)
 };
/ Плотная матрица: D предшествующих торговых дней и текущий день.
/ Обрабатываем целый торговый день в порции, не сдвигаем сетку на каждой минуте.
emptyGrid:{[days;width] (days+1)#enlist width#0n};
volumeDay:{[state;day;slots;vol;days;width]
 grid:state[`grid];
 if[null state[`day];grid:emptyGrid[days;width]];
 if[not null state[`day];
  require[day>=state[`day];"KDB-X: volume calendar moved backwards"];
  require[width=state[`width];"KDB-X: calendar width changed"];
  delta:(days+1)&day-state[`day];
  if[delta>0;grid:(delta _ grid),delta#enlist width#0n]];
 hist:{x y}[;slots] each -1 _ grid;
 windows:flip hist;
 den:med each windows;
 den[where not {all not null x} each windows]:0n;
 result:safeDivide[vol;den];
 cur:last grid;
 cur[slots]:vol;
 grid[(count grid)-1]:cur;
 (result;`day`grid`width!(day;grid;width))
 };
volume:{[inputs;state;params]
 rows:inputs[`rows];
 cal:inputs[`calendar];
 pos:inputs[`positions];
 ranks:cal[`dayRanks] pos;
 slots:cal[`slotRanks] pos;
 vol:"f"$rows[`volume];
 width:count cal[`slots];
 days:params[`days];
 out:(count rows)#0n;
 groups:group ranks;
 ds:key groups;
 ctx:state;
 i:0;
 while[i<count ds;
  idx:groups ds i;
  r:volumeDay[ctx;ds i;slots idx;vol idx;days;width];
  out[idx]:r 0;
  ctx:r 1;
  i+:1];
 vals:(enlist `$"f.1m.relative_volume_at_time_20d")!enlist "e"$out;
 `outputs`state!(vals;ctx)
 };
coverage:{[inputs;state;params]
 n:count inputs[`rows];
 p:state[`positions],"f"$inputs[`positions];
 bars:params[`bars];
 span:1f+p-(bars-1) xprev p;
 miss:neg[n]#safeDivide[span-bars;span];
 vals:(enlist `$"f.1m.missing_minute_share_14")!enlist "e"$miss;
 nextState:(enlist `positions)!enlist neg[(bars-1)&count p]#p;
 `outputs`state!(vals;nextState)
 };
export:`price`volume`coverage`priceInitial`volumeInitial`coverageInitial!(price;volume;coverage;priceInitial;volumeInitial;coverageInitial);
