/ Два независимых накопителя. Временная граница и объём принадлежат
/ маршруту, а не инструменту, таблице, файлу или сетевому запросу.
/ 0 — история, 1 — реальное время. Приём не подтверждает запись на диск.
.buf.routes:`history`realtime;
.buf.capacity:.cfg.bufferBytes;
.sch.must[(2=count .buf.capacity)&all .buf.capacity>0;"invalid buffer budgets"];
.buf.names:{[prefix] .sch.names!`$prefix,/:string .sch.names};
.buf.tabs:(.buf.names ".histRows.";.buf.names ".liveRows.");
.buf.fixed:{[nm]
  d:.sch.defs nm;
  widths:"sxchijepfd*"!8 1 1 2 4 8 4 8 8 4 24;
  v:widths (d`types)d`raw;
  .sch.must[not any null v;"unpriced column type"];
  sum v
  };
.buf.width:.sch.names!.buf.fixed each .sch.names;
.buf.blank:.sch.names!.sch.raw each .sch.names;
.buf.boot:{[nm]
  (.buf.tabs[0;nm]) set .buf.blank nm;
  (.buf.tabs[1;nm]) set .buf.blank nm;
  1b
  };
.buf.init:all .buf.boot each .sch.names;
.buf.usedNames:(`symbol$();`symbol$());
.buf.opened:2#0Np;
.buf.dead:2#0Np;
.buf.bytes:0 0j;
.buf.rows:0 0j;
.buf.accepted:0 0j;
.buf.prepared:0 0j;
.buf.committed:0 0j;
.buf.lastCommit:0 0j;
.buf.discarded:0 0j;
.buf.windows:0 0j;
.buf.timed:0 0j;
.buf.pressure:0 0j;
.buf.reason:`none`none;
.buf.peak:0 0j;
.buf.jobCount:0 0j;
.buf.actual:0 0j;
.buf.waitNs:0 0j;
.buf.runNs:0 0j;
.buf.lastAt:2#0Np;
.buf.error:("";"");
.buf.failed:00b;
.buf.sim:0Np;
.buf.ends:([]nm:`symbol$();secid:`symbol$();lo:`timestamp$();hi:`timestamp$();n:`long$());
.buf.clock:{[] $[null .buf.sim;.z.p;.buf.sim]};
.buf.idle:{[]
  (not .ctl.history|.ctl.applying|.db.busy)&(not any .buf.failed)&not any .buf.rows>0
  };
.buf.status:{[]
  faults:.buf.failed;
  faults[0]:.hist.failed|faults 0;
  ([]route:.buf.routes;firstAt:.buf.opened;deadline:.buf.dead;pending:.buf.rows;bytes:.buf.bytes;
    budget:.buf.capacity;peakBytes:.buf.peak;accepted:.buf.accepted;prepared:.buf.prepared;
    committed:.buf.committed;lastCommit:.buf.lastCommit;discarded:.buf.discarded;windows:.buf.windows;timerCount:.buf.timed;
    limitCount:.buf.pressure;lastReason:.buf.reason;lastAt:.buf.lastAt;jobs:.buf.jobCount;
    changed:.buf.actual;delayNs:.buf.waitNs;runNs:.buf.runNs;failed:faults;detail:.buf.error)
  };
.buf.clear:{[i]
  a:.buf.usedNames i;
  j:0;
  do[count a;
    nm:a j;
    (.buf.tabs[i;nm]) set .buf.blank nm;
    j+:1];
  .buf.usedNames[i]:`symbol$();
  .buf.opened[i]:0Np;
  .buf.dead[i]:0Np;
  .buf.bytes[i]:0j;
  .buf.rows[i]:0j;
  .buf.error[i]:"";
  .buf.failed[i]:0b;
  1b
  };
/ Группировка один раз при закрытии. Исходная очередность повторов сохраняется.
.buf.apply:{[i]
  names:.buf.usedNames i;
  items:();j:0;
  do[count names;
    nm:names j;
    t:get .buf.tabs[i;nm];
    ix:group t`secid;
    k:0;
    do[count ix;
      s:(key ix)k;
      a:$[1=count ix;t;t (value ix)k];
      $[i=0;.hist.stage[nm;s;a];items,:enlist (nm;s;a)];
      k+:1];
    j+:1];
  $[i=0;.hist.pending .buf.rows i;.ctl.applyLive items]
  };
.buf.fail:{[i;e]
  .buf.failed[i]:1b;
  .buf.error[i]:e;
  -1 "KDBX_BUFFER_ERROR ",(string .buf.routes i)," ",e;
  'e
  };
.buf.account:{[i;ans;n]
  .buf.committed[i]+:n;
  .buf.lastCommit[i]:.buf.windows i;
  .buf.jobCount[i]+:count ans`jobs;
  .buf.actual[i]+:ans`net;
  ans
  };
.buf.close:{[i;why;ts]
  .sch.must[not .buf.failed i;"buffer fault, inspect buffers"];
  if[0=.buf.rows i;:.ctl.none[]];
  .ctl.check[];
  tic:.z.p;
  ans:@[.buf.apply;i;.buf.fail[i;]];
  .buf.runNs[i]+:"j"$(.z.p-tic);
  .buf.waitNs[i]+:0|"j"$(ts-.buf.dead i);
  .buf.prepared[i]+:.buf.rows i;
  .buf.windows[i]+:1;
  if[i=1;.buf.account[i;ans;.buf.rows i]];
  .buf.reason[i]:why;
  .buf.lastAt[i]:ts;
  if[why=`timer;.buf.timed[i]+:1];
  if[why=`limit;.buf.pressure[i]+:1];
  .buf.clear i;
  ans
  };
.buf.expire:{[i;ts]
  if[(not .buf.failed i)&(0<.buf.rows i)&ts>=.buf.dead i;.buf.close[i;`timer;ts]];
  1b
  };
/ Ошибка одного маршрута видна через buffers. Она не обнуляет второй.
.buf.due:{[ts]
  if[.db.busy|.ctl.applying;:0b];
  if[0<.buf.rows 1;.[.buf.expire;(1;ts);{0b}]];
  if[(not .db.busy)&0<.buf.rows 0;.[.buf.expire;(0;ts);{0b}]];
  1b
  };
.buf.timer:{[ts]
  if[null .buf.sim;.buf.due ts];
  .maint.tick[];
  1b
  };
/ Часы ускоренного воспроизведения. Переключение возможно только между сериями.
/ Направление времени не меняется. На обычном маршруте работают часы процесса.
.buf.advance:{[ts]
  .ctl.check[];
  .sch.must[-12h=type ts;"timestamp expected"];
  if[not null ts;.sch.must[(abs "j"$ts)<9223372036854775806j-.cfg.windowNs;"clock out of range"]];
  if[(null ts)|null .buf.sim;.sch.must[.buf.idle[];"clock change while active"]];
  if[not null ts;
    .sch.must[(null .buf.sim)|ts>=.buf.sim;"clock moved backwards"]];
  .buf.sim::ts;
  if[not null ts;.buf.due ts];
  .buf.status[]
  };
/ Разрешаем пересечение маршрутов только вне заявленного замещения.
.buf.guard:{[i;nm;t]
  w:.hist.spans;
  if[0=count w;:1b];
  w:w where nm=w`nm;
  if[0=count w;:1b];
  ids:distinct t`secid;
  w:w where w[`secid] in ids;
  if[0=count w;:1b];
  j:0;
  do[count w;
    r:w j;
    s:r`secid;
    ts:(t .sch.defs[nm]`clock) where s=t`secid;
    inSpan:(ts>=r`lo)&ts<r`hi;
    if[i=1;.sch.must[not any inSpan;"realtime overlaps replacement"]];
    if[i<>1;
      .sch.must[all inSpan;"outside replacement"];
      .sch.must[not any (nm=.buf.ends`nm)&s=.buf.ends`secid;"closed series"]];
    j+:1];
  1b
  };
.buf.append:{[i;nm;t;n;size;ts]
  if[0=.buf.rows i;
    .buf.opened[i]:ts;
    .buf.dead[i]:ts+.cfg.windowNs];
  if[not nm in .buf.usedNames i;.buf.usedNames[i]:(.buf.usedNames i),nm];
  (.buf.tabs[i;nm]) upsert t;
  .buf.accepted[i]+:n;
  .buf.rows[i]+:n;
  .buf.bytes[i]+:size;
  .buf.peak[i]:(.buf.peak i)|.buf.bytes i;
  if[.buf.bytes[i]=.buf.capacity i;.buf.close[i;`limit;ts]];
  1b
  };
/ У колонок фиксированной длины разрез вычисляется делением. Для вложенного
/ текста ищем границу по префиксной сумме длин. Сетевой блок не меняет окна.
.buf.split:{[i;nm;t;ts;cost]
  pos:0;
  n:count t;
  uniform:-7h=type cost;
  if[not uniform;cost:sums cost];
  while[pos<n;
    room:.buf.capacity[i]-.buf.bytes i;
    if[uniform;
      k:(n-pos)&room div cost;
      sz:k*cost];
    if[not uniform;
      base:$[pos=0;0j;cost pos-1];
      k:(1+cost bin base+room)-pos;
      sz:$[k>0;(cost (pos+k)-1)-base;0j]];
    if[0=k;
      .sch.must[0<.buf.rows i;"row larger than buffer"];
      .buf.close[i;`limit;ts]];
    if[k>0;
      .buf.append[i;nm;(pos;k) sublist t;k;sz;ts];
      pos+:k]];
  1b
  };
.buf.offer:{[i;nm;t]
  .ctl.check[];
  .sch.must[-11h=type nm;"table symbol expected"];
  .sch.validate[nm;t];
  n:count t;
  .sch.must[n>0;"empty input"];
  if[i=0;.sch.must[.ctl.history;"call begin first"]];
  ts:.buf.clock[];
  .buf.due ts;
  .ctl.check[];
  .sch.must[not .buf.failed i;"buffer fault, inspect buffers"];
  if[i=0;.sch.must[not .hist.failed;"history failed, cancel before retry"]];
  .buf.guard[i;nm;t];
  cost:.buf.width nm;
  txt:.sch.defs[nm]`strings;
  if[count txt;
    j:0;
    do[count txt;
      cost:cost+count each t txt j;
      j+:1]];
  .sch.must[(max cost)<=.buf.capacity i;"row larger than buffer"];
  sz:$[-7h=type cost;n*cost;sum cost];
  $[.buf.capacity[i]>=sz+.buf.bytes i;
    .buf.append[i;nm;t;n;sz;ts];
    .buf.split[i;nm;t;ts;cost]];
  `mode`received`accepted`committed`pending`windows!(`accepted;n;.buf.accepted i;.buf.committed i;.buf.rows i;.buf.windows i)
  };
.buf.begin:{[]
  .ctl.begin[];
  .buf.ends::0#.buf.ends;
  1b
  };
.buf.erase:{[nm;s;lo;hi]
  .ctl.check[];
  if[not .ctl.history;
    .ctl.setup[];
    :.ctl.receive .io.remove[nm;s;lo;hi]];
  .sch.must[(0=.buf.rows 0)&0=.hist.staged;"declare all replacements before input"];
  .sch.must[(-11h=type nm)&-11h=type s;"series expected"];
  d:.sch.spec nm;
  if[nm in .buf.usedNames 1;
    t:get .buf.tabs[1;nm];
    ts:(t d`clock) where s=t`secid;
    .sch.must[not any (ts>=lo)&ts<hi;"pending realtime overlaps replacement"]];
  .hist.erase[nm;s;lo;hi]
  };
/ Завершение объявленного ряда не сбрасывает остальные строки буфера.
.buf.complete:{[nm;s;lo;hi;n]
  .ctl.check[];
  .sch.must[.ctl.history;"no history operation"];
  .sch.must[(-11h=type nm)&-11h=type s;"series expected"];
  .sch.must[(type n) in -6 -7h;"row count expected"];
  r:.hist.span[nm;s];
  .sch.must[1=count r;"unknown replacement series"];
  a:first r;
  .sch.must[(lo~a`lo)&hi~a`hi;"replacement span mismatch"];
  got:a`received;
  if[nm in .buf.usedNames 0;
    t:get .buf.tabs[0;nm];
    got+:sum s=t`secid];
  .sch.must[n=got;"replacement row count mismatch"];
  if[not any (nm=.buf.ends`nm)&s=.buf.ends`secid;
    .buf.ends::.buf.ends upsert (nm;s;lo;hi;"j"$n)];
  1b
  };
.buf.finish:{[n]
  .ctl.check[];
  .sch.must[.ctl.history;"no history operation"];
  .sch.must[(type n) in -6 -7h;"row count expected"];
  .sch.must[n=.hist.staged+.buf.rows 0;"incomplete history"];
  .sch.must[(count .buf.ends)=count .hist.spans;"missing complete for replacement series"];
  .buf.due .buf.clock[];
  .hist.final::1b;
  .buf.close[0;`end;.buf.clock[]];
  .sch.must[n=.hist.staged;"prepared rows mismatch"];
  j:0;
  do[count .buf.ends;
    a:.buf.ends j;
    .hist.complete[a`nm;a`secid;a`lo;a`hi;a`n];
    j+:1];
  tic:.z.p;
  ans:@[.ctl.finish;(::);.buf.fail[0;]];
  .buf.runNs[0]+:"j"$(.z.p-tic);
  .buf.ends::0#.buf.ends;
  .buf.account[0;ans;n]
  };
.buf.cancel:{[]
  .ctl.check[];
  .sch.must[.ctl.history;"no history operation"];
  .hist.cancel[];
  .buf.discarded[0]:.buf.accepted[0]-.buf.committed 0;
  .buf.ends::0#.buf.ends;
  .buf.clear 0
  };
.buf.endLive:{[]
  .ctl.check[];
  ts:.buf.clock[];
  .buf.close[1;$[(0<.buf.rows 1)&ts>=.buf.dead 1;`timer;`end];ts]
  };
/ Только после отказа до записи. Сверяем счётчики, чтобы не выбросить новый ввод.
.buf.rejectLive:{[accepted;pending]
  .ctl.check[];
  .sch.must[.buf.failed 1;"no rejected window"];
  .sch.must[(accepted~.buf.accepted 1)&pending~.buf.rows 1;"buffer changed"];
  .buf.discarded[1]+:.buf.rows 1;
  .buf.clear 1
  };
