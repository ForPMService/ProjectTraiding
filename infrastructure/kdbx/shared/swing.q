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
  }

.swing.run:{[scale;t]
  if[not scale in `h4`d1;'"swing.scale"];
  k:$[scale=`h4;2;3];
  hi:.swing.confirmed[k;"f"$t`high];
  lo:.swing.confirmed[k;neg "f"$t`low];
  `k`hi`lo`atr!(k;hi;lo;.base.atr[14;t])
  }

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
  }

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
  }

.swing.live:{[piv;t;i]
  k:piv`k;
  hi:.swing.partial[k;t`high;i;1f];
  lo:.swing.partial[k;t`low;i;-1f];
  if[`blockStart in key piv;
    a:k+(piv`blockStart)[i];
    hi:hi where hi>=a;
    lo:lo where lo>=a];
  `hi`lo!(hi;lo)
  }
