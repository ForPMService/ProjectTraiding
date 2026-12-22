/ Схема версии 4.8.2. Один раз читается из локального реестра.
.require:{[ok;msg] if[not ok;'msg];1b};
.reg.fields:("SSCSIII";enlist ",") 0: `:schema/fields.csv;
.reg.names:distinct .reg.fields`nm;
.reg.graphs:`base`geometry`patterns`mtf;
.reg.coverage:("SSSS";enlist ",") 0: `:schema/coverage.csv;
.reg.ready:select from .reg.coverage where state<>`pending;
.reg.available:distinct .reg.ready`owner;
.reg.make:{[kind;n] $[kind="*";n#enlist "";n#first kind$()]};
.reg.meta:{[name]
  a:select from .reg.fields where nm=name;
  fs:a`field;
  .require[count[fs]=count distinct fs;"duplicate field"];
  raw:fs where a[`owner]=`raw;
  ks:exec field from (`ordkey xasc a) where ordkey>0;
  .require[(`secid=first ks)&all ks in raw;"bad key"];
  zero:flip fs!{.reg.make[x;0]} each a`kind;
  `all`raw`keys`clock`monthly`types`owner`empty!(fs;raw;ks;ks 1;1=first a`monthly;fs!a`kind;fs!a`owner;zero)
  };
.reg.t:.reg.names!.reg.meta each .reg.names;
.reg.empty:{[nm] .reg.t[nm;`empty]};
.reg.features:{[nm] .reg.t[nm;`all] except .reg.t[nm;`raw]};
.reg.candles:.reg.names where {0<count .reg.features x} each .reg.names;
.require[(15=count .reg.names)&963=count .reg.fields;"invalid schema"];
.require[all .cfg.graphs in .reg.available;"graph not implemented"];
.require[(select nm,field,owner from .reg.fields where owner<>`raw)~select nm,field,owner from .reg.coverage;"coverage mismatch"];
.tab.pick:{[t;cs] ?[t;();0b;cs!cs]};
.tab.raw:{[nm;t] .tab.pick[t;.reg.t[nm;`raw]]};
.tab.key:{[nm;t] .tab.pick[t;.reg.t[nm;`keys]]};
.tab.expand:{[nm;t]
  m:.reg.t nm;
  d:flip t;
  fs:m[`all] except key d;
  if[count fs;d:d,fs!{[sz;typ].reg.make[typ;sz]}[count t;] each m[`types]fs];
  flip m[`all]!d m`all
  };
.tab.asc:{[t;c]
  x:t c;
  if[(2>count x)|all (1 _ x)>=-1 _ x;:t];
  t iasc x
  };
.tab.combine:{[nm;a;b]
  if[not count b;:a];
  if[not count a;:.tab.asc[b;.reg.t[nm;`clock]]];
  k:.reg.t[nm;`keys];
  t:0!(k xkey a) upsert k xkey b;
  .tab.asc[t;.reg.t[nm;`clock]]
  };
.tab.of:{[t;s] t where t[`secid]=s};
.tab.without:{[t;s] t where t[`secid]<>s};
