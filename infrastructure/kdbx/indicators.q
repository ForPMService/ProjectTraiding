/ ProjectTraiding: общие математические примитивы первого инкремента.
/ Формулы: реестр v4.8.2, раздел 1.2. Расчёт в float (64 бита).
\d .ptcalc

/ Нулевой или отсутствующий знаменатель не порождает число.
safeDivide:{[num;den]
 d:den;
 d[where (null d) or d=0f]:0n;
 r:num%d;
 r[where not (abs r)<0w]:0n;
 r
 };

/ Истинный диапазон требует предыдущего закрытия. Первый TR без него отсутствует.
trueRange:{[hi;lo;pc]
 r:(hi-lo)|(abs hi-pc)|abs lo-pc;
 r[where null pc]:0n;
 r
 };

/ Wilder(14): начальное среднее 14 полных TR, далее штатная ema с alpha=1/14.
/ warm — ещё не накопившиеся 14 TR; previous — точный ATR, не сохранённый real.
/ На входе допускается только один начальный NULL (нет предыдущего закрытия).
wilder14:{[previous;warm;tr]
 out:(count tr)#0n;
 offset:0;
 if[null first tr;offset:1];
 vals:offset _ tr;
 .ptdb.must[not any null vals;"KDB-X: unexpected missing TR"];
 if[0=count vals;:(out;previous;warm)];
 if[not null previous;
  r:1 _ (1%14) ema previous,vals;
  out[offset+til count r]:r;
  :(out;last r;`float$())];
 need:14-count warm;
 if[(count vals)<need;:(out;0n;warm,vals)];
 seed:avg warm,need#vals;
 r:(1%14) ema seed,need _ vals;
 out[(offset+need-1)+til count r]:r;
 (out;last r;`float$())
 };

/ 20 изменений требуют 21 закрытия. Окно включает текущий бар.
efficiency20:{[prices]
 steps:abs prices-prev prices;
 den:20 msum steps;
 r:safeDivide[abs prices-20 xprev prices;den];
 r[where 20<>20 mcount steps]:0n;
 r
 };

\d .
