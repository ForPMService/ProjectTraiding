/ Кандидат в j-w становится известен в j. При равенстве выбирается правая точка.
.pivots.high:{[w;h]
  x:.math.lag[w;h];
  (not null x)&(x=.math.hi[1+2*w;h])&x>.math.hi[w;h]
  };
.pivots.add:{[p;idx;top;price]
  if[count p;
    if[top=last p`top;
      if[$[top;price<last p`price;price>last p`price];:p];
      p:-1 _ p]];
  if[12=count p;p:1 _ p];
  p,enlist (idx;top;price)
  };
.pivots.apply:{[nm;t;ix;work;at;graphs]
  if[not `geometry in graphs;:t];
  w:$[nm=`moex_candles_4h;2;3];
  h:"f"$work`high;l:"f"$work`low;c:"f"$work`close;
  upFlag:.pivots.high[w;h];downFlag:.pivots.high[w;neg l];
  candidates:where upFlag<>downFlag;
  p:([]idx:`long$();top:`boolean$();price:`float$());
  out:count[at]#enlist 18#0n;
  k:0;i:0;
  while[i<count at;
    j:at i;
    while[(k<count candidates)&j>=candidates k;
      ix0:candidates k;k+:1;
      isHigh:upFlag ix0;
      p:.pivots.add[p;ix0-w;isHigh;$[isHigh;h;l] ix0-w]];
    out[i]:.geo.row[p;h;l;c j;.ma.atr j;j];
    i+:1];
  own:.reg.t[nm;`owner];
  names:(key own) where (value own)=`geometry;
  .calc.patch[nm;t;ix;names!flip out]
  };
