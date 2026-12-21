/ Обслуживание памяти выполняется внутри процесса базы по отдельному разрешению.
/ Метрики среды читаются по запросу и при попытке сборки. Опрос не разрешает сборку.
/ Параметры контейнера и режима q остаются без изменений.
.maint.qkeys:`used`heap`peak`syms`symw`mmap;
.maint.oskeys:`rss`rssAnon`rssFile`rssPeak`rssSwap`cgVersion`cgRead`current`limit`high`unlimited`highUnlimited`anon`file`kernel`slab`slabReclaim`slabUnreclaim`activeFile`inactiveFile`dirty`writeback`mapped`shmem`swap`swapLimit`swapUnlimited`eventLow`eventHigh`eventMax`oom`oomKill`failCount`dockerEstimate;
.maint.unknown:.maint.oskeys!((count .maint.oskeys)#0Nj);
.maint.unknown[`cgRead]:0j;
.maint.gcMode:@[system;"g";0Ni];
.maint.system:{[cmd] @[system;cmd;{()}]};

/ Верхний каталог из mountinfo может быть корнем именованного пространства
/ контейнера. В режиме host добавляем остаток пути процесса относительно корня.
/ Путь приходит только от ядра. Не поддерживаем экранирование и переходы вверх.
.maint.anchor:{[base;mount;rel]
  if[not all (base,mount,rel) in "/._-+:@0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";:""];
  if[not all "/"=first each (base;mount;rel);:""];
  if[count (base,"/",mount,"/",rel,"/") ss "/../";:""];
  if[(rel~enlist "/")|rel~base;:mount];
  if[base~enlist "/";:mount,rel];
  if[not (base,"/")~(1+count base)#rel;:""];
  mount,(count base) _ rel
  };
.maint.resolve:{[cg;mi]
  ver:0Nj;
  path:"";
  j:0;
  do[count cg;
    a:":" vs cg j;
    j+:1;
    if[2<count a;
      if[((enlist "0")~a 0)&null ver;ver:2j;path:":" sv 2 _ a];
      if["memory" in "," vs a 1;ver:1j;path:":" sv 2 _ a]]];
  if[null ver;:(ver;"")];
  j:0;
  do[count mi;
    line:mi j;
    j+:1;
    if[count line ss " - cgroup";
      halves:" - " vs line;
      head:" " vs first halves;
      tail:" " vs last halves;
      if[(5<=count head)&3<=count tail;
        good:$[1=ver;("cgroup"~first tail)&"memory" in "," vs tail 2;"cgroup2"~first tail];
        if[good;
          root:.maint.anchor[head 3;head 4;path];
          if[count root;:(ver;root)]]]]];
  (ver;"")
  };

/ Виртуальные файлы имеют особую длину. За один вызов оболочки читаем только
/ /proc своего процесса и фиксированный набор файлов выбранной группы памяти.
/ Имена полей ядра разбираются как строки, в пул символов они не попадают.
.maint.command:{[loc]
  s:"p=/proc/",(string .z.i),"/status; if test -r \"$p\"; then while read -r k n rest; do case \"$k\" in VmRSS:|RssAnon:|RssFile:|VmHWM:|VmSwap:) echo \"$k $n\";; esac; done < \"$p\"; fi";
  if[0=count loc 1;:s];
  files:$[2=first loc;"current max high stat events swap.current swap.max";"usage_in_bytes limit_in_bytes soft_limit_in_bytes stat failcnt kmem.usage_in_bytes"];
  s,"; for f in ",files,"; do p='",(loc 1),"/memory.'$f; if test -r \"$p\"; then while read -r k n rest; do if test -n \"$n\"; then echo \"$f.$k $n\"; else echo \"$f $k\"; fi; done < \"$p\"; fi; done"
  };
.maint.cg:();
.maint.cmd:"";
.maint.flags:{[v] ?[null v;0Nj;"j"$0W=v]};
.maint.parse:{[v;lines]
  r:.maint.unknown;
  r[`cgVersion]:v;
  if[0=count lines;:r];
  fields:" " vs/:lines;
  fields:fields where 2=count each fields;
  if[0=count fields;:r];
  raw:fields[;1];
  / На этом шаге max служит признаком отсутствия верхней границы.
  values:"J"$raw;
  values[where raw like "max"]:0W;
  d:fields[;0]!values;
  r[`rss`rssAnon`rssFile`rssPeak`rssSwap]:1024*d ("VmRSS:";"RssAnon:";"RssFile:";"VmHWM:";"VmSwap:");
  if[2=v;
    r[`current`limit`high]:d ("current";"max";"high");
    r[`anon`file`kernel`slab`slabReclaim`slabUnreclaim]:d ("stat.anon";"stat.file";"stat.kernel";"stat.slab";"stat.slab_reclaimable";"stat.slab_unreclaimable");
    r[`activeFile`inactiveFile`dirty`writeback`mapped`shmem]:d ("stat.active_file";"stat.inactive_file";"stat.file_dirty";"stat.file_writeback";"stat.file_mapped";"stat.shmem");
    r[`swap`swapLimit]:d ("swap.current";"swap.max");
    r[`eventLow`eventHigh`eventMax`oom`oomKill]:d ("events.low";"events.high";"events.max";"events.oom";"events.oom_kill");
    ix:`limit`high`swapLimit;
    r[`unlimited`highUnlimited`swapUnlimited]:.maint.flags r ix;
    r[ix where 0W=r ix]:0Nj];
  if[1=v;
    r[`current`limit`high`kernel`failCount]:d ("usage_in_bytes";"limit_in_bytes";"soft_limit_in_bytes";"kmem.usage_in_bytes";"failcnt");
    r[`anon`file`activeFile`inactiveFile`dirty`writeback`mapped`shmem`swap]:d ("stat.total_rss";"stat.total_cache";"stat.total_active_file";"stat.total_inactive_file";"stat.total_dirty";"stat.total_writeback";"stat.total_mapped_file";"stat.total_shmem";"stat.total_swap")];
  r[`cgRead]:"j"$not null r`current;
  if[not any null r `current`inactiveFile;
    r[`dockerEstimate]:$[r[`current]>r`inactiveFile;r[`current]-r`inactiveFile;r`current]];
  r
  };
.maint.readOS:{[ignored]
  if[0=count .maint.cmd;
    .maint.cg::.maint.resolve[.maint.system "cat /proc/1/cgroup";.maint.system "cat /proc/1/mountinfo"];
    .maint.cmd::.maint.command .maint.cg];
  .maint.parse[first .maint.cg;.maint.system .maint.cmd]
  };
.maint.os:{[] @[.maint.readOS;0;.maint.unknown]};
.maint.memory:{[]
  w:.Q.w[];
  qmem:(.maint.qkeys,`gcMode)!(("j"$w .maint.qkeys),"j"$.maint.gcMode);
  flip ((key qmem),key .maint.unknown)!enlist each (value qmem),value .maint.os[]
  };

/ Новая серия открывается первой операцией и остаётся открытой до явной
/ команды. Повторный вызов после завершения только возвращает прежний статус.
.maint.chunk:67108864j;
.maint.series:0j;
.maint.active:0b;
.maint.pending:0b;
.maint.basis:0Nj;
.maint.relStart:0Nj;
.maint.released:0j;
.maint.tries:0j;
.maint.failures:0j;
.maint.result:`idle;
.maint.prev:`none;
.maint.err:"";
.maint.lastKeys:`lastSeries`lastBasis`lastReleased`returned`elapsedNs`whenNs;
.maint.last:.maint.lastKeys!((count .maint.lastKeys)#0Nj);
.maint.snapKeys:`used`heap`peak`syms`symw`mmap`rss`rssAnon`rssFile`current`anon`file`kernel`slab`dirty`writeback;
.maint.beforeKeys:`usedBefore`heapBefore`peakBefore`symsBefore`symwBefore`mmapBefore`rssBefore`rssAnonBefore`rssFileBefore`currentBefore`anonBefore`fileBefore`kernelBefore`slabBefore`dirtyBefore`writebackBefore;
.maint.afterKeys:`usedAfter`heapAfter`peakAfter`symsAfter`symwAfter`mmapAfter`rssAfter`rssAnonAfter`rssFileAfter`currentAfter`anonAfter`fileAfter`kernelAfter`slabAfter`dirtyAfter`writebackAfter;
.maint.empty:(count .maint.snapKeys)#0Nj;
.maint.before:.maint.empty;
.maint.after:.maint.empty;
.maint.status:{[]
  ks:`result`lastResult`series`active`pending`basis`released`tries`failures`gcMode;
  vals:(.maint.result;.maint.prev;.maint.series;"j"$.maint.active;"j"$.maint.pending;.maint.basis;.maint.released;.maint.tries;.maint.failures;"j"$.maint.gcMode);
  ks:ks,.maint.lastKeys,.maint.beforeKeys,.maint.afterKeys;
  vals:vals,(value .maint.last),.maint.before,.maint.after;
  flip ks!enlist each vals
  };
.maint.checkRelease:{[]
  if[not null .maint.relStart;
    .maint.released::.maint.released|.maint.relStart-.Q.w[]`used;
    .maint.relStart::0Nj];
  1b
  };
.maint.work:{[]
  if[not .maint.active;
    .maint.series::1+.maint.series;
    .maint.basis::.Q.w[]`heap;
    .maint.active::1b;
    .maint.released::0j;
    .maint.result::`active];
  if[.maint.pending;
    .maint.pending::0b;
    .maint.result::`revoked];
  if[not null .maint.relStart;.maint.checkRelease[]];
  1b
  };
/ Только для отмены и явного массового удаления. Сравнение на следующем
/ входе, когда уже освобождены ссылки на объекты предыдущей операции.
.maint.release:{[]
  .maint.work[];
  .maint.relStart::.Q.w[]`used;
  1b
  };
.maint.request:{[]
  if[.maint.active&not .maint.pending;
    .maint.pending::.buf.idle[];
    .maint.result::$[.maint.pending;`pending;`busy]];
  .maint.status[]
  };
.maint.allow:{[base;freed;heap;used]
  if[any null (base;freed;heap;used);:0b];
  ((heap-used)>=.maint.chunk)&((freed>=.maint.chunk)|(heap-base)>=.maint.chunk)
  };
.maint.snapshot:{[]
  w:.Q.w[];
  mem:(.maint.qkeys!("j"$w .maint.qkeys)),.maint.os[];
  mem .maint.snapKeys
  };
.maint.complete:{[tag]
  .maint.result::tag;
  .maint.prev::tag;
  tag=`done
  };
.maint.collect:{[] .Q.gc[]};
.maint.attempt:{[ignored]
  / Повторная проверка в таймере. Сигнал не может сработать позднее сам.
  if[not .buf.idle[];.maint.result::`busy;:0b];
  .maint.active::0b;
  .maint.err::"";
  .maint.before::.maint.empty;
  .maint.after::.maint.empty;
  .maint.last::.maint.lastKeys!(.maint.series;.maint.basis;.maint.released;0Nj;0Nj;"j"$.z.p);
  .maint.checkRelease[];
  .maint.last[`lastReleased]:.maint.released;
  w:.Q.w[];
  if[not .maint.allow[.maint.basis;.maint.released;w`heap;w`used];
    .maint.before[0 1]:w `used`heap;
    :.maint.complete `belowThreshold];
  .maint.before::.maint.snapshot[];
  .maint.tries::1+.maint.tries;
  start:.z.p;
  n:.maint.collect[];
  dt:"j"$.z.p-start;
  .maint.last[`returned`elapsedNs]:("j"$n),dt;
  .maint.after::.maint.snapshot[];
  .maint.complete `done
  };
.maint.failed:{[msg]
  .maint.active::0b;
  .maint.err::256 sublist msg;
  .maint.failures::1+.maint.failures;
  .maint.complete `failed
  };
.maint.tick:{[]
  if[not .maint.pending;:0b];
  .maint.pending::0b;
  @[.maint.attempt;0;.maint.failed]
  };
