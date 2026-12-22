/ Изменяем только затронутые значения. Запись ключей здесь запрещена, кроме
/ случая, когда историческая вставка меняет порядок строк инструмента.
.db.replaceChanged:{[nm;p;ix;t;cs;old]
  fs:cs where not (value flip old)~' value flip .tab.pick[t;cs];
  if[not count fs;:0j];
  if[any .reg.t[nm;`types;fs] in "s*";
    a:select from get p;
    a:flip (cols a)!.db.unenum each value flip a;
    a[ix]:t;
    .db.save[p;a];
    :count fs];
  i:0;
  while[i<count fs;
    f:fs i;i+:1;
    @[.Q.dd[p;f];ix;:;t f]];
  count fs
  };
.db.replaceAt:{[nm;p;ix;t;cs]
  if[not count ix;:0j];
  .db.replaceChanged[nm;p;ix;t;cs;.db.slice[p;cs;ix]]
  };
/ Только один инструмент. Возвращаем строки, которые нужно дописать.
.db.merge:{[nm;p;pos;t]
  if[not count pos;:t];
  spec:.reg.t nm;c:spec`clock;ks:spec`keys;
  fields:spec[`all] except ks;
  lastTime:(.db.vector[p;c])last pos;
  if[(first t c)>lastTime;:t];
  if[(2=count ks)&(first t c)=lastTime;
    .db.replaceAt[nm;p;enlist last pos;1#t;fields];
    :1 _ t];
  old:.db.slice[p;ks;pos];
  k:old?.tab.key[nm;t];
  fresh:t where k=count old;
  if[count fresh;
    if[(first fresh c)<lastTime;
      ordered:.tab.combine[nm;.db.slice[p;spec`all;pos];t];
      .db.replaceAt[nm;p;pos;(count pos)#ordered;spec`all];
      :(count pos) _ ordered]];
  hit:where k<count old;
  if[count hit;.db.replaceAt[nm;p;pos k hit;t hit;fields]];
  fresh
  };
/ Одно чтение списка тикеров и одна дозапись на таблицу за месяц.
.db.writeSlice:{[nm;m;t]
  p:.db.pathOf[nm;m];
  rows:group .db.vector[p;`secid];
  bySym:group t`secid;
  add:();i:0;
  while[i<count bySym;
    s:(key bySym)i;i+:1;
    pos:$[s in key rows;rows s;0#0j];
    block:.tab.asc[t bySym s;.reg.t[nm;`clock]];
    extra:.db.merge[nm;p;pos;block];
    if[count extra;add,:enlist extra]];
  if[count add;
    a:raze add;
    if[0=count rows;.db.save[p;a]];
    if[count rows;p upsert .Q.en[.db.root;a]];
    .db.refresh[nm;m]];
  count t
  };
.db.put:{[nm;t]
  .reg.require[(.reg.t[nm;`all])~cols t;"write schema mismatch"];
  if[not count t;:0j];
  if[not .reg.t[nm;`monthly];:.db.writeSlice[nm;0Nm;t]];
  g:group .db.month t .reg.t[nm;`clock];
  .db.ensure[key g];
  i:0;
  while[i<count g;
    m:(key g)i;i+:1;
    .db.writeSlice[nm;m;t g m]];
  count t
  };
