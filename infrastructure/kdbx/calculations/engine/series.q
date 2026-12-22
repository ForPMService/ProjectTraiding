/ Вычисления в float. Неполные окна и недопустимые знаменатели дают типизированное пустое значение.
.math.div:{[x;y] z:x%y;?[((abs z)<0w)&not null z;z;0n]};
.math.ret:{[x;y] ?[(x>0)&y>0;log x%y;0n]};
.math.sq:{x*x};
.math.lag:{[n;x] $[n>=count x;count[x]#0n;n xprev x]};
.math.ok:{[n;x] n=n msum not null x};
.math.sum:{[n;x] ?[.math.ok[n;x];n msum x;0n]};
.math.mean:{[n;x] .math.sum[n;x]%n};
.math.hi:{[n;x] ?[.math.ok[n;x];n mmax x;0n]};
.math.lo:{[n;x] ?[.math.ok[n;x];n mmin x;0n]};
.math.sd:{[n;x] ?[.math.ok[n;x];(sqrt n%(n-1))*n mdev x;0n]};
.math.tr:{[h;l;c]
  p:prev c;
  ok:(not null h)&(not null l)&not null p;
  ?[ok;(h-l)|(abs h-p)|abs l-p;0n]
  };
/ Уайлдер и EMA. После разрыва начальное значение снова требует полной выборки.
.ma.fresh:{[n;w;x]
  r:count[x]#0n;
  if[n>count x;:r];
  a:where (not null x)&null prev x;
  b:1+where (not null x)&null next x;
  i:0;
  while[i<count a;
    j:a i;stop:b i;i+:1;
    if[n<=stop-j;
      k:j+n-1;
      seed:avg x j+til n;
      r[k+til stop-k]:w ema seed,x (k+1)+til stop-k+1]];
  r
  };
.ma.skip:0;
.ma.saved:()!();
.ma.next:()!();
.ma.reset:{[] .ma.skip::0j;.ma.saved::()!();.ma.next::()!();1b};
.ma.series:{[label;n;w;x]
  skip:.ma.skip;
  if[(skip>=n)&label in key .ma.saved;
    old:skip#.ma.saved label;
    if[(not null last old)&not any null skip _ x;
      z:old,1 _ w ema (last old),skip _ x;
      .ma.next[label]:(neg .calc.rows&count z)#z;
      :z]];
  z:.ma.fresh[n;w;x];
  .ma.next[label]:(neg .calc.rows&count z)#z;
  z
  };
.ma.wild:{[label;n;x] .ma.series[label;n;1f%n;x]};
.ma.exp:{[label;n;x] .ma.series[label;n;2f%1+n;x]};
.math.nm:{[prefix;n;suffix] `$(prefix,string[n],suffix)};
.math.z:{[n;x]
  y:prev x;
  .math.div[x-.math.mean[n;y];.math.sd[n;y]]
  };
.math.age:{[n;x;y]
  out:count[x]#0n;
  is:where not null y;
  if[count is;out[is]:"f"${[v;m;k;j] (reverse v (1+j-k)+til k)?m j}[x;y;n;] each is];
  out
  };
.math.reg:{[n;x]
  i:"f"$til count x;
  mid:i-0.5*n-1;
  cv:.math.mean[n;i*x]-mid*.math.mean[n;x];
  vx:((n*n)-1)%12f;
  (cv%vx;.math.div[cv*cv;vx*.math.sq n mdev x])
  };
.math.run:{[d]
  z:signum d;
  ix:til count d;
  at:maxs ?[(0=z)|z<>prev z;ix;0j];
  v:?[null d;0n;"f"$z*1+ix-at];
  k:.ma.skip;
  if[(k>0)&`runs in key .ma.saved;
    old:k#.ma.saved `runs;
    v[til k]:old;
    if[(k<count z)&not null last old;
      if[(z k)=signum last old;
        n:(not (k _ z)=z k)?1b;
        step:til n;
        v[k+step]:(last old)+(z k)*1+step]]];
  .ma.next[`runs]:(neg .calc.rows&count v)#v;
  v
  };
