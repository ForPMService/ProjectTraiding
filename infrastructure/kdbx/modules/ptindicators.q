/ Общие численные примитивы. Расчёт в Float64.
safeDivide:{[num;den]
 d:den;
 d[where (null d) or d=0f]:0n;
 r:num%d;
 r[where not (abs r)<0w]:0n;
 r
 };
trueRange:{[hi;lo;pc]
 r:(hi-lo)|(abs hi-pc)|abs lo-pc;
 r[where null pc]:0n;
 r
 };
wilder:{[period;previous;warm;tr]
 out:(count tr)#0n;
 if[0=count tr;:(out;previous;warm)];
 offset:0;
 if[null first tr;offset:1];
 vals:offset _ tr;
 if[any null vals;'"KDB-X: unexpected missing TR"];
 if[0=count vals;:(out;previous;warm)];
 if[not null previous;
  r:1 _ (1%period) ema previous,vals;
  out[offset+til count r]:r;
  :(out;last r;`float$())];
 need:period-count warm;
 if[(count vals)<need;:(out;0n;warm,vals)];
 seed:avg warm,need#vals;
 r:(1%period) ema seed,need _ vals;
 out[(offset+need-1)+til count r]:r;
 (out;last r;`float$())
 };
efficiency:{[period;prices]
 steps:abs prices-prev prices;
 den:period msum steps;
 r:safeDivide[abs prices-period xprev prices;den];
 r[where period<>period mcount steps]:0n;
 r
 };
wilder14:{[previous;warm;tr] wilder[14;previous;warm;tr]};
efficiency20:{efficiency[20;x]};
export:`safeDivide`trueRange`wilder`efficiency`wilder14`efficiency20!(safeDivide;trueRange;wilder;efficiency;wilder14;efficiency20);
