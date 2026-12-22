/ Подтверждённые экстремумы. Для минимумов меняется знак цены.
/ На плато разрешено равенство слева, справа требуется строгое превосходство.
/ Возвращаем индексы опор с нуля. Индекс подтверждения каждой опоры равен p+k.
.swing.confirmed:{[k;v]
  n:count v;
  w:1+2*k;
  if[n<w;:0#0j];
  p:k+til n-2*k;
  leftMax:k mmax v;
  rightMax:reverse k mmax reverse v;
  full:w=w msum not null v;
  p where full[p+k]&(v[p]>=leftMax[p-1])&(v[p]>rightMax[p+1])
  };

.swing.run:{[scale;t]
  if[not scale in `h4`d1;'"swing.scale"];
  k:$[scale=`h4;2;3];
  hi:.swing.confirmed[k;"f"$t`high];
  lo:.swing.confirmed[k;neg "f"$t`low];
  `k`hi`lo`atr!(k;hi;lo;.base.atr[14;t])
  };

/ Проверка непрерывности именно окна пивота. Одинакова для обоих графов.
/ Без внешнего календаря опираемся на последовательность полученных свечей.
/ Индексы остаются индексами исходного ряда, свечи из ряда не удаляются.
.swing.cover:{[piv;t;cal]
  if[(0=count cal)|(`blockStart in key piv);:piv];
  k:piv`k;
  pos:(cal`begin)?t`begin;
  pos:?[pos<count cal;pos;0N];
  firstIx:fills ?[(null pos)|(1<>pos-prev pos);til count t;0N];
  hi:piv`hi;
  lo:piv`lo;
  piv[`hi]:hi where (hi-k)>=firstIx[hi+k];
  piv[`lo]:lo where (lo-k)>=firstIx[lo+k];
  piv[`blockStart]:firstIx;
  piv
  };

/ У предварительной точки левое окно полное. Справа используем только
/ доступные цены до i включительно. На один вызов не более k кандидатов.
.swing.partial:{[k;v;i;sg]
  out:0#0j;
  j:k|1+i-k;
  while[j<=i;
    seg:sg*"f"$((j-k);1+k+i-j) sublist v;
    if[not any null seg;
      if[(seg[k]>=max k#seg)&(seg[k]>max (1+k)_seg);out,:j]];
    j+:1];
  out
  };

.swing.live:{[piv;t;i]
  k:piv`k;
  hi:.swing.partial[k;t`high;i;1f];
  lo:.swing.partial[k;t`low;i;-1f];
  if[`blockStart in key piv;
    a:k+(piv`blockStart)[i];
    hi:hi where hi>=a;
    lo:lo where lo>=a];
  `hi`lo!(hi;lo)
  };

/ На голове обе ветви используют одну проверку опор и один ATR.
/ Если перед новой строкой ATR не прогрет, восстановить прогрев можно
/ из последних 13 диапазонов. При разрыве первый NULL обрывает рекурсию.
.swing.atrNext:{[sc;t;cal;seed]
  n:count seed;
  timed:(sc=`d1)&0<count cal;
  if[0=n;:$[timed;.base.atrOn[14;sc;t;cal];.base.atr[14;t]]];
  x:$[timed;.base.validRange[.base.grid[sc;.base.position[t;cal]];t];.base.range t];
  if[null last seed;
    pre:13&n;
    :seed,pre _ .base.wild[14;(n-pre) _ x]];
  x:n _ x;
  b:(null x)?1b;
  a:1 _ (1f%14) ema (last seed),b#x;
  if[b<count x;a,:.base.wild[14;b _ x]];
  seed,a
  };

/ Для новой части проверяем только впервые подтверждаемые экстремумы.
/ Отсутствие календаря сохраняет исходное правило последовательности.
.swing.block:{[sc;t;cal;seed]
  k:$[sc=`h4;2;3];
  n:count seed`atr;
  b:0|n-2*k;
  h:b+.swing.confirmed[k;"f"$b _ t`high];
  l:b+.swing.confirmed[k;neg "f"$b _ t`low];
  atr:.swing.atrNext[sc;t;cal;seed`atr];
  z:.swing.cover[`k`hi`lo`atr!(k;h;l;atr);t;cal];
  z[`hi]:(seed`hi),z`hi;
  z[`lo]:(seed`lo),z`lo;
  z
  };
.swing.empty:`hi`lo`atr!(0#0j;0#0j;0#0f);
.swing.retain:{[piv;b;n]
  edge:n-piv`k;
  h:piv`hi;l:piv`lo;
  h:h where (h>=b)&h<edge;
  l:l where (l>=b)&l<edge;
  `hi`lo`atr!(h-b;l-b;(b;n-b) sublist piv`atr)
  };
