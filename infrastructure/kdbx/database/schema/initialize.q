/ Первое создание. Повторный запуск только проверяет уже открытую схему.
.db.init:{[]
  files:key .db.parent;
  if[`hdb in files;: .db.open[]];
  if[count files;
    .reg.require[all `definition`catalog`sym in files;"unknown data layout"];
    .reg.require[not count files except `definition`catalog`sym`parts;"unexpected data files"];
    .reg.require[0=count get .Q.dd[.db.parent;`catalog];"legacy data exists, initialization refused"];
    if[`parts in files;.reg.require[0=count key .Q.dd[.db.parent;`parts];"legacy parts exist"]]];
  .db.symFile set `symbol$();
  `sym set `symbol$();
  .db.seed[.db.common;0Nm];
  .db.open[]
  };
