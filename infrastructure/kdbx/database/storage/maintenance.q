/ Одни и те же границы для диска и очередей. Пустой список запрещён.
.db.scope:{[s;lo;hi]
  .reg.require[11h=abs type s;"expected a ticker or a symbol list"];
  syms:distinct $[-11h=type s;enlist s;s];
  .reg.require[(0<count syms)&not any null syms;"instrument required"];
  .reg.require[(-12h=type lo)&-12h=type hi;"expected timestamp bounds"];
  .reg.require[(not null lo)&(not null hi)&lo<hi;"invalid range"];
  syms
  };
.db.rangeMonths:{[nm;lo;hi]
  ms:.db.periods nm;
  if[.reg.t[nm;`monthly];
    if[lo<>-0Wp;ms:ms where ms>=.db.month lo];
    if[hi<>0Wp;ms:ms where ms<=.db.month hi-1]];
  ms
  };
.db.mask:{[ids;syms;ts;lo;hi]
  hit:ids in syms;
  if[(lo=-0Wp)&hi=0Wp;:hit];
  hit&(ts>=lo)&ts<hi
  };
.db.diskMask:{[nm;p;syms;lo;hi]
  ids:.db.vector[p;`secid];
  hit:ids in syms;
  if[(not any hit)|((lo=-0Wp)&hi=0Wp);:hit];
  ts:.db.vector[p;.reg.t[nm;`clock]];
  hit&(ts>=lo)&ts<hi
  };
/ Один индекс на весь раздел таблицы. Перечисления остаются привязанными к sym.
/ Вложенный reference записывается штатной операцией set вместе с его данными.
.db.compact:{[p;cs;keep]
  i:0;
  while[i<count cs;
    f:.Q.dd[p;cs i];i+:1;
    f set (get f)keep];
  1b
  };
.db.remove:{[nm;syms;lo;hi]
  n:0j;ms:.db.rangeMonths[nm;lo;hi];i:0;
  while[i<count ms;
    m:ms i;i+:1;
    p:.db.pathOf[nm;m];
    hit:.db.diskMask[nm;p;syms;lo;hi];
    if[any hit;
      .db.compact[p;.reg.t[nm;`all];where not hit];
      .db.refresh[nm;m];
      n+:sum hit]];
  n
  };
/ Для всех полей одного числового типа достаточно одного вектора пустых значений.
.db.clearColumns:{[p;ix;fs;kind]
  v:.reg.make[kind;count ix];
  k:0;
  while[k<count fs;
    @[.Q.dd[p;fs k];ix;:;v];
    k+:1];
  1b
  };
.db.eraseFeatures:{[syms;lo;hi]
  i:0;n:0j;
  while[i<count .reg.candles;
    nm:.reg.candles i;i+:1;
    fs:.reg.features nm;
    groups:group .reg.t[nm;`types;fs];
    ms:.db.rangeMonths[nm;lo;hi];j:0;
    while[j<count ms;
      p:.db.pathOf[nm;ms j];j+:1;
      ix:where .db.diskMask[nm;p;syms;lo;hi];
      if[count ix;
        k:0;
        while[k<count groups;
          kind:(key groups)k;k+:1;
          .db.clearColumns[p;ix;fs groups kind;kind]];
        n+:count ix]]];
  n
  };
/ Конечная правая граница должна включать последнюю свечу. Проверка до первой записи.
.db.checkEnd:{[syms;hi]
  if[hi=0Wp;:1b];
  i:0;
  while[i<count .reg.candles;
    nm:.reg.candles i;i+:1;
    ms:reverse .db.rangeMonths[nm;hi;0Wp];j:0;
    while[j<count ms;
      p:.db.pathOf[nm;ms j];j+:1;
      .reg.require[not any .db.diskMask[nm;p;syms;hi;0Wp];"range excludes newer candles"]]];
  1b
  };
/ При расчёте для одного тикера группы остальных инструментов не нужны.
/ Только внутренний вызов для всей базы передаёт пустой символ.
.db.byTicker:{[p;syms]
  ids:.db.vector[p;`secid];
  if[syms~`;:group ids];
  if[1=count syms;:syms!enlist where ids=first syms];
  g:group ids;
  (syms inter key g)#g
  };
.db.transform:{[nm;syms;lo;hi;fs;fn]
  ms:.db.rangeMonths[nm;lo;hi];i:0;n:0j;
  cs:.reg.t[nm;`raw],fs;
  while[i<count ms;
    p:.db.pathOf[nm;ms i];i+:1;
    g:.db.byTicker[p;syms];j:0;
    while[j<count g;
      s:(key g)j;j+:1;
      ix:g s;
      if[(0<count ix)&((lo<>-0Wp)|hi<>0Wp);
        ts:(.db.vector[p;.reg.t[nm;`clock]])ix;
        ix:(ts binr lo) _ (ts binr hi)#ix];
      if[count ix;
        t:.db.slice[p;cs;ix];
        a:fn[nm;s;t];
        .reg.require[(.tab.key[nm;t])~.tab.key[nm;a];"unexpected key change"];
        .db.replaceChanged[nm;p;ix;a;fs;.tab.pick[t;fs]];
        n+:count ix]]];
  n
  };
