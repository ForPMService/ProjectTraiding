/ Нативная база лежит в отдельной директории единственного тома KDBX_DATA.
.db.path:getenv `KDBX_DATA;
.reg.require[0<count .db.path;"KDBX_DATA is required"];
.reg.require["/"=first .db.path;"absolute KDBX_DATA required"];
.db.parent:hsym `$.db.path;
.db.root:.Q.dd[.db.parent;`hdb];
.db.symFile:.Q.dd[.db.root;`sym];
.db.monthly:.reg.names where {.reg.t[x;`monthly]} each .reg.names;
.db.common:.reg.names except .db.monthly;
.db.month:{[ts] `month$(ts+0D03:00)};
.db.months:{[]
  if[not `pv in key `.Q;:`month$()];
  if[0=count .Q.pv;:`month$()];
  .reg.require[13h=type .Q.pv;"expected month partitions"];
  .Q.pv
  };
.db.periods:{[nm] $[.reg.t[nm;`monthly];.db.months[];enlist 0Nm]};
.db.pathOf:{[nm;m] $[null m;.Q.dd[.db.root;nm];.Q.par[.db.root;m;nm]]};
.db.save:{[p;t] (.Q.dd[p;`]) set .Q.en[.db.root;t];1b};
.db.seed:{[names;m]
  i:0;
  while[i<count names;
    nm:names i;i+:1;
    .db.save[.db.pathOf[nm;m];.reg.empty nm]];
  1b
  };
.db.open:{[]
  .reg.require[all (`sym,.db.common) in key .db.root;"run init.q first"];
  .Q.lo[.db.root;0b;0b];
  if[0=count .db.months[];{x set .reg.empty x} each .db.monthly];
  .reg.require[all .reg.names in tables[];"missing native tables"];
  .reg.require[not any .reg.names in views[];"view masks a native table"];
  .reg.require[all {.reg.t[x;`all]~(cols get x) except enlist `month} each .reg.names;"schema mismatch"];
  1b
  };
.db.ensure:{[ms]
  todo:(distinct ms) except .db.months[];
  if[not count todo;:1b];
  i:0;
  while[i<count todo;
    m:todo i;i+:1;
    .reg.require[not (`$string m) in key .db.root;"unexpected existing partition"];
    .db.seed[.db.monthly;m]];
  .db.open[]
  };
/ Размеры секционированных таблиц q запоминает при первом запросе.
.db.refresh:{[nm;m]
  if[null m;:1b];
  if[not all `PN`pn`PV in key `.Q;:.db.open[]];
  ns:enlist nm;
  p:.db.pathOf[nm;m];
  .[`.Q.PN;(ns;.Q.PV?m);:;enlist count get .Q.dd[p;`secid]];
  @[`.Q.pn;ns;:;enlist ()];
  1b
  };
