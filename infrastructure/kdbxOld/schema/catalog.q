/ fields.csv — единственное описание физических полей и принадлежности графам.
/ Словари и пустые векторы создаются один раз на старте.
.sch.must:{[ok;msg] if[not ok;'msg];1b};
.sch.fields:("SSSCSII";enlist ",") 0: `:schema/fields.csv;
.sch.names:distinct .sch.fields`table;
.sch.scales:`m1`m5`h1`h4`d1;
.sch.byScale:.sch.scales!`moex_candles_1m`moex_candles_5m`moex_candles_1h`moex_candles_4h`moex_candles_1d;
.sch.candles:value .sch.byScale;
.sch.scale:.sch.candles!.sch.scales;
.sch.groups:`base`mtf`geometry`patterns;
.sch.blank:{[c] $[c="*";();c$()]};
.sch.byOwner:{[a;grp] a[`field] where grp=a`owner};
.sch.tableDef:{[nm]
  a:.sch.fields where nm=.sch.fields`table;
  ky:`ordkey xasc a where 0<a`ordkey;
  raw:a where `raw=a`kind;
  ver:a[`field] where 1=a`version;
  .sch.must[(1=count ver)&(count a)=count distinct a`field;"bad schema"];
  .sch.must[(raw`field)~(count raw)#a`field;"source columns must come first"];
  t:flip (a`field)!.sch.blank each a`typ;
  / Горячий путь получает готовые списки из схемы, без фильтра дочерних полей.
  own:.sch.groups!.sch.byOwner[a;] each .sch.groups;
  txt:a[`field] where "*"=a`typ;
  calc:a[`field] where `calc=a`kind;
  d:`raw`full`k`clock`ver`types`owners!(raw`field;t;ky`field;ky[1;`field];first ver;(a`field)!a`typ;(a`field)!a`owner);
  d,`owned`strings`calc`rawTypes!(own;txt;calc;type each (flip t)raw`field)
  };
.sch.defs:.sch.names!.sch.tableDef each .sch.names;
.sch.spec:{[nm] .sch.must[nm in .sch.names;"unknown table"];.sch.defs nm};
.sch.owned:{[nm;grp]
  if[1=count grp;
    g:first (),grp;
    if[g in .sch.groups;:.sch.defs[nm;`owned;g]]];
  d:.sch.defs[nm]`owners;
  (key d) where (value d) in (),grp
  };
.sch.project:{[t;cs] flip cs!(flip t)cs};
.sch.raw:{[nm] d:.sch.spec nm;.sch.project[d`full;d`raw]};
.sch.blanks:{[nm;n] n#(.sch.defs[nm]`full)};
.sch.validText:{[x] (10h=type x)|x~0x};
.sch.validate:{[nm;t]
  d:.sch.spec nm;
  .sch.must[98h=type t;"expected unkeyed table"];
  .sch.must[(cols t)~d`raw;"raw columns or order"];
  c:d`raw;
  a:flip t;
  b:d`rawTypes;
  i:0;
  do[count c;
    f:c i;v:a f;
    if[not (type v)=b i;'"input column type: ",string f];
    if["*"=(d`types)f;.sch.must[all .sch.validText each v;"expected string or 0x"]];
    if[(type v) in 8 9h;.sch.must[not any (abs v)=0w;"infinite source value"]];
    i+:1];
  checkCols:(d`k),d`ver;
  i:0;
  do[count checkCols;
    v:a checkCols i;
    if[4h<>type v;.sch.must[not any null v;"null in key or version"]];
    i+:1];
  if[nm=`moex_futoi_5m;.sch.must[all t[`clgroup] in "FY";"clgroup F or Y"]];
  if[nm in .sch.candles;
    .sch.must[all (null t`end)|(t`end)>=t`begin;"bar end before begin"]];
  1b
  };
.sch.pack:{[nm;t]
  d:.sch.defs nm;
  calc:d`calc;
  if[0=count calc;:t];
  flip (flip t),calc!{[n;typ] n#typ$()}[count t;] each (d`types)calc
  };
.sch.cast:{[c;v]
  .sch.must[(type v) in 1 4 5 6 7 8 9h;"output must be numeric vector"];
  if[c in "hi";
    lim:$[c="h";32766;2147483646];
    z:v where not null v;
    .sch.must[all (abs z)<=lim;"integer range"];
    .sch.must[all z=floor z;"fractional integer output"]];
  r:c$v;
  if[c="e";.sch.must[not any (abs r)=0w;"overflow real"]];
  .sch.must[(null v)~null r;"conversion changed null mask"];
  r
  };
.sch.must[15=count .sch.names;"table count"];
.sch.must[963=count .sch.fields;"field count"];
.sch.must[225=sum `raw=.sch.fields`kind;"source count"];
.sch.must[all .cfg.segmented in .sch.names;"unknown segmented table"];
