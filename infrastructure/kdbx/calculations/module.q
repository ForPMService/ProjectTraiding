/ Внешние операции модуля. Этот файл подключается ровно один раз.
\l calculations/settings.q
\l calculations/engine/series.q
\l calculations/engine/windows.q
\l calculations/graphs/base.q
\l calculations/graphs/minutes.q
\l calculations/graphs/mtf.q
\l calculations/graphs/geometry.q
\l calculations/graphs/pivots.q
\l calculations/engine/run.q
\l calculations/engine/refresh.q
\l calculations/engine/recalculate.q
.calc.frame:{[r;nm;s;t] $[r=`history;.window.history[nm;s;t];.window.live[nm;s]]};
.calc.snapshot:{[] (.calc.saved;.window.data)};
.calc.restore:{[state]
  .calc.saved::state 0;.window.data::state 1;
  .ma.reset[]
  };

/ Обработку зависимых рядов начинаем после помещения исходной строки в очередь.
.calc.commit:{[r;nm;s;frame;changed]
  .window.store[r;nm;s;frame];
  .link.update[r;nm;s;frame changed]
  };
.calc.windowValues:{[b] value .window.data b};
.calc.clearWindow:.window.clear;
.calc.resetWindows:.window.reset;
.calc.patchWindow:.window.patch;
