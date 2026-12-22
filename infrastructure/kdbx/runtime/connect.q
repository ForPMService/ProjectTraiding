/ Единое место подключения расчётов. Формулы не зависят от файловой структуры базы.
.context.read:.db.window;
.context.pending:.buf.current;
.context.overlay:.buf.overlay;
.context.walk:.db.transform;
.context.scope:.db.scope;
.context.checkEnd:.db.checkEnd;
/ Если получены входы для уже существующей строки другой таблицы, сохраняем владельца записи.
.context.publish:{[r;nm;t]
  other:.buf.peer r;
  p:.buf.rows[other;nm];
  k:.tab.key[nm;t];
  if[count p;
    loc:(.tab.key[nm;p])?k;
    hit:where loc<count p;
    if[count hit;p[loc hit]:t hit;.buf.rows[other;nm]:p];
    left:where loc=count p];
  if[not count p;left:til count t];
  if[count left;
    s:first t`secid;
    b:.buf.target r;
    .buf.swap[b;nm;s;.tab.combine[nm;.buf.pending[b;nm;s];t left]];
    if[null .buf.since r;.buf.since[r]:.z.p]];

  .calc.patchWindow[nm;t]
  };
if[.cfg.compute;system "l calculations/module.q"];
