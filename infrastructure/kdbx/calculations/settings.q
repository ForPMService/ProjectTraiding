/ Размер расчётного окна на один инструмент в каждой таблице.
.calc.rows:500j;
.calc.enabled:enlist `base;
.calc.coverage:("SSSS";enlist ",") 0: `:calculations/coverage.csv;
.calc.ready:select from .calc.coverage where state<>`pending;
.calc.available:distinct .calc.ready`owner;
.reg.require[all .calc.enabled in .calc.available;"graph not implemented"];
.reg.require[(select nm,field,owner from .reg.fields where owner<>`raw)~select nm,field,owner from .calc.coverage;"coverage mismatch"];
