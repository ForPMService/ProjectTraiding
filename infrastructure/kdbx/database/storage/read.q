/ Перечисления дискового sym превращаются в обычные символы на границе чтения.
.db.unenum:{[v] $[(type v) within 20 76h;value v;v]};
.db.vector:{[p;c] .db.unenum get .Q.dd[p;c]};
.db.slice:{[p;cs;ix]
  t:flip cs!.Q.dd[p;`];
  a:t ix;
  flip cs!.db.unenum each value flip a
  };
.db.positions:{[p;s] where s=.db.vector[p;`secid]};
/ Двоичный поиск только внутри хронологического ряда одного инструмента.
.db.piece:{[nm;m;s;lo;hi;left;right;cs]
  p:.db.pathOf[nm;m];
  pos:.db.positions[p;s];
  if[0=count pos;:.tab.pick[.reg.empty nm;cs]];
  time:(.db.vector[p;.reg.t[nm;`clock]])pos;
  a:0|(time binr lo)-left;
  b:count[time]&(time binr hi)+right;
  if[a>=b;:.tab.pick[.reg.empty nm;cs]];
  .db.slice[p;cs;pos a+til b-a]
  };
/ Соседние месяцы читаются лишь до накопления нужного числа строк.
.db.window:{[nm;s;lo;hi;left;right;cs]
  .reg.require[nm in .reg.names;"unknown table"];
  empty:.tab.pick[.reg.empty nm;cs];
  if[not .reg.t[nm;`monthly];:.db.piece[nm;0Nm;s;lo;hi;left;right;cs]];
  ms:.db.months[];
  if[not count ms;:empty];
  low:$[lo=-0Wp;-0Wm;lo=0Wp;0Wm;.db.month lo];
  high:$[hi=0Wp;0Wm;hi=-0Wp;-0Wm;.db.month hi];
  core:ms where (ms>=low)&ms<=high;
  out:empty;i:0;
  while[i<count core;
    m:core i;i+:1;
    out,:.db.piece[nm;m;s;lo;hi;$[m=low;left;0];$[m=high;right;0];cs]];
  c:.reg.t[nm;`clock];
  before:reverse ms where ms<low;
  after:ms where ms>high;
  need:left-sum out[c]<lo;
  j:0;
  while[(need>0)&j<count before;
    block:.db.piece[nm;before j;s;0Wp;0Wp;need;0;cs];
    out:block,out;need-:count block;j+:1];
  need:right-sum out[c]>=hi;
  j:0;
  while[(need>0)&j<count after;
    block:.db.piece[nm;after j;s;-0Wp;-0Wp;0;need;cs];
    out,:block;need-:count block;j+:1];
  out
  };
.db.read:{[nm;s;lo;hi] .db.window[nm;s;lo;hi;0;0;.reg.t[nm;`all]]};
.db.tail:{[nm;s;n] .db.window[nm;s;0Wp;0Wp;n;0;.reg.t[nm;`all]]};
.db.lastTime:{[nm;s;sample]
  ks:.reg.t[nm;`keys];ms:reverse .db.periods nm;
  j:0;
  while[j<count ms;
    p:.db.pathOf[nm;ms j];j+:1;
    ix:.db.positions[p;s];
    if[(count ix)>0;
      if[3=count ks;ix:ix where (sample ks 2)=(.db.vector[p;ks 2])ix];
      if[count ix;:last (.db.vector[p;ks 1])ix]]];
  0Np
  };
