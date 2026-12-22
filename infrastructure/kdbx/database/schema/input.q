/ Пустая таблица для формирования входного пакета в порядке исходных полей.
.input.empty:{[nm] .tab.raw[nm;.reg.empty nm]};
/ Вложенная строка. "" означает NULL, непустой вектор начинается с маркера V.
.input.reference:{[present;v]
  if[not present;:""];
  .reg.require[(abs type v)=10h;"expected text"];
  (enlist "V"),v
  };
/ У отсутствующего кода нулевой символ. Подчёркивание экранируется.
.input.asset:{[present;v]
  if[not present;:`];
  .reg.require[(abs type v)=10h;"expected text"];
  a:"",v;
  if[0=count a;:`$enlist "_"];
  `$ $["_"=first a;"_",a;a]
  };
