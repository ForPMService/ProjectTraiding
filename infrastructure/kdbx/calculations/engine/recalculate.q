/ Данные всех графов берём с диска, от старших свечей к младшим.
/ Для прогрева формул читаем предысторию, возвращаем только выбранные строки.
.calc.rebuild:{[nm;s;rows]
  lo:first rows`begin;
  front:.context.read[nm;s;lo;lo;.calc.rows;0;cols rows];
  ix:count[front]+til count rows;
  (.calc.apply[nm;s;front,rows;ix;.calc.available])ix
  };
.calc.walk:{[syms;lo;hi]
  names:reverse .reg.candles;
  n:0j;i:0;
  while[i<count names;
    name:names i;i+:1;
    fs:exec field from .calc.ready where nm=name;
    if[count fs;n+:.context.walk[name;syms;lo;hi;fs;.calc.rebuild]]];
  n
  };
.calc.reset:{[syms]
  .calc.offline:0b;
  .ma.reset[];
  .window.reset syms
  };
.calc.onError:{[syms;err] .calc.reset syms;'err};
.calc.calculateScope:{[syms;lo;hi]
  .context.checkEnd[syms;hi];
  .calc.forget syms;
  .calc.offline:1b;
  n:.[.calc.walk;(syms;lo;hi);.calc.onError[syms;]];
  .calc.reset syms;
  `status`rows`fieldsWithCode`fieldsPending!(`partial;n;count .calc.ready;count[.calc.coverage]-count .calc.ready)
  };
.calc.calculateRange:{[s;lo;hi] .calc.calculateScope[.context.scope[s;lo;hi];lo;hi]};
.calc.calculate:{[s] .calc.calculateRange[s;-0Wp;0Wp]};
.calc.recalculateAll:{[] .calc.calculateScope[`;-0Wp;0Wp]};
