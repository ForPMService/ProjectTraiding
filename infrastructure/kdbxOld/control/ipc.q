/ Синхронный двоичный запрос qIPC — символ команды или список (команда;аргументы...).
/ Маршруты привязаны к функциям напрямую. Присланный текст не исполняется.
.wire.names:`status`schema`input`read`profile`calendar`begin`history`realtime`complete`confirm`endRealtime`erase`rebuild`graphs`recalculate`stamp`metrics`diagnose`cancel`buffers`advance`rejectLive`memory`maintenance`endSeries;
.wire.argc:.wire.names!0 0 1 5 4 3 0 2 2 5 1 0 4 0 1 1 1 0 1 0 0 1 2 0 0 0;
.wire.calls:.wire.names!(.api.status;.api.schema;.api.input;.api.read;.api.profile;.api.calendar;.api.begin;.api.history;.api.realtime;.api.complete;.api.confirm;.api.endRealtime;.api.erase;.api.rebuild;.api.graphs;.api.recalculate;.api.stamp;.api.metrics;.api.diagnose;.api.cancel;.api.buffers;.api.advance;.api.rejectLive;.maint.memory;.maint.status;.maint.request);
/ Три строки из панели KX Dashboards «Динамика v3.3» служат только идентификаторами.
/ Сравниваем целиком. Входной текст не исполняется и не передаётся оболочке.
.mon.idHistoryNative:"{mem:.Q.w[];ipc:.z.W;([]sample_time:enlist .z.p;q_used_mib:enlist (mem`used)%1048576f;q_heap_mib:enlist (mem`heap)%1048576f;q_peak_mib:enlist (mem`peak)%1048576f;q_symw_mib:enlist (mem`symw)%1048576f;ipc_count:enlist count key ipc;ipc_queue_bytes:enlist sum value ipc)}[]";
.mon.idHistoryProcess:"{raw:system \"(set --; for f in /proc/\",string[.z.i],\"/status /proc/\",string[.z.i],\"/io /proc/\",string[.z.i],\"/stat; do if test -r \\\"$f\\\"; then set -- \\\"$@\\\" \\\"$f\\\"; fi; done; if test \\\"$#\\\" -gt 0; then awk 'BEGIN { OFS=\\\"\\\\t\\\" }  /^VmRSS:/ { printf \\\"rss_mib\\\\t%.6f\\\\n\\\",$2/1024 }  /^RssAnon:/ { printf \\\"rss_anon_mib\\\\t%.6f\\\\n\\\",$2/1024 }  /^RssFile:/ { printf \\\"rss_file_mib\\\\t%.6f\\\\n\\\",$2/1024 }  /^VmHWM:/ { printf \\\"rss_peak_mib\\\\t%.6f\\\\n\\\",$2/1024 }  /^VmSwap:/ { printf \\\"swap_mib\\\\t%.6f\\\\n\\\",$2/1024 }  /^read_bytes:/ { printf \\\"read_mib\\\\t%.6f\\\\n\\\",$2/1048576 }  /^write_bytes:/ { printf \\\"write_mib\\\\t%.6f\\\\n\\\",$2/1048576 }  FILENAME ~ /\\\\/stat$/ { sub(/^.*\\\\) /,\\\"\\\",$0); if (NF>=13) { printf \\\"cpu_user_ticks\\\\t%.0f\\\\ncpu_sys_ticks\\\\t%.0f\\\\n\\\",$12,$13 } } ' \\\"$@\\\"; fi)\";proc:(`symbol$())!`float$();if[count raw;p:(\"SF\";\"\\t\") 0:raw;proc:(p 0)!p 1];([]sample_time:enlist .z.p;rss_mib:enlist proc`rss_mib;rss_anon_mib:enlist proc`rss_anon_mib;rss_file_mib:enlist proc`rss_file_mib;rss_peak_mib:enlist proc`rss_peak_mib;swap_mib:enlist proc`swap_mib;cpu_user_ticks:enlist proc`cpu_user_ticks;cpu_sys_ticks:enlist proc`cpu_sys_ticks;read_mib:enlist proc`read_mib;write_mib:enlist proc`write_mib)}[]";
.mon.idHistoryRows:"{ns:(enlist `.),{`$\".\",string x} each (key `) where 1<count each string key `;tn:raze {.Q.dd[x] each (tables x) except system \"b \",string x} each ns;if[0=count tn;:([]sample_time:enlist .z.p;ordinary_rows:enlist 0j;ordinary_tables:enlist 0j)];nr:{[nm] tb:get nm;$[0~.Q.qp tb;\"j\"$count tb;0Nj]} each tn;([]sample_time:enlist .z.p;ordinary_rows:enlist sum nr;ordinary_tables:enlist count where not null nr)}[]";

.mon.native:{[]
  mem:.Q.w[];
  ipc:.z.W;
  ([]sample_time:enlist .z.p;
     q_used_mib:enlist (mem`used)%1048576f;
     q_heap_mib:enlist (mem`heap)%1048576f;
     q_peak_mib:enlist (mem`peak)%1048576f;
     q_symw_mib:enlist (mem`symw)%1048576f;
     ipc_count:enlist count key ipc;
     ipc_queue_bytes:enlist sum value ipc)
  };
.mon.number:{[lines;name]
  field:lines where lines like name,":*";
  if[0=count field;:0n];
  "F"$(last ":" vs first field) except " \tkB"
  };
.mon.process:{[]
  / В /proc размер файлов равен нулю. Читаем одним вызовом cat только свой PID.
  pid:string .z.i;
  lines:system "cat /proc/",pid,"/status /proc/",pid,"/io /proc/",pid,"/stat";
  ram:(.mon.number[lines;] each ("VmRSS";"RssAnon";"RssFile";"VmHWM";"VmSwap"))%1024f;
  io:(.mon.number[lines;] each ("read_bytes";"write_bytes"))%1048576f;
  / После последней закрывающей скобки в stat нумерация начинается с поля 3.
  stat:" " vs last ") " vs last lines;
  ticks:"F"$stat 11 12;
  ([]sample_time:enlist .z.p;
     rss_mib:enlist ram 0;
     rss_anon_mib:enlist ram 1;
     rss_file_mib:enlist ram 2;
     rss_peak_mib:enlist ram 3;
     swap_mib:enlist ram 4;
     cpu_user_ticks:enlist ticks 0;
     cpu_sys_ticks:enlist ticks 1;
     read_mib:enlist io 0;
     write_mib:enlist io 1)
  };
/ Как в панели, считаем строки обычных таблиц в памяти, включая служебные.
/ Данные частей на диске не считываются. Их общее число строк возвращает status.
.mon.rows:{[]
  ns:(enlist `.),{`$".",string x} each (key `) where 1<count each string key `;
  tn:raze {.Q.dd[x] each (tables x) except system "b ",string x} each ns;
  if[0=count tn;:([]sample_time:enlist .z.p;ordinary_rows:enlist 0j;ordinary_tables:enlist 0j)];
  nr:{[nm] tb:get nm;$[0~.Q.qp tb;"j"$count tb;0Nj]} each tn;
  ([]sample_time:enlist .z.p;ordinary_rows:enlist sum nr;ordinary_tables:enlist count where not null nr)
  };
/ Диагностика подключения. Содержимое посторонних запросов не сохраняется.
.mon.n:0 0 0 0;
.mon.counts:{[]
  ([]native:enlist .mon.n 0;process:enlist .mon.n 1;ordinary:enlist .mon.n 2;rejected:enlist .mon.n 3)
  };
.mon.hit:{[i;t] .mon.n[i]+:1;t};
.mon.reject:{[] .mon.n[3]+:1;'"binary command expected"};
/ Три разрешённые строки панели. Никакой интерпретации кода, полученного по сети.
/ Для неизвестных форматов фиксируются только типы, размер и адрес отправителя.
.mon.rx:0 0 0 0;
/ Только фактически отправленные непустые ответы в обёртке Dashboards.
/ Проверка соединения 1+1 и запросы локального наблюдателя сюда не входят.
.mon.delivered:0 0 0;
.mon.queries:(".mon.native[]";".mon.process[]";".mon.catalog[]");
/ При замене данных целиком у линии должны остаться предыдущие точки.
/ Только три запроса «Динамики v3.4», по 180 реальных замеров на каждый.
/ Никаких таймеров, чтения биржевых рядов и накопления в отсутствие запросов.
.mon.samples:(();();());
.mon.window:{[txt;t;lim]
  i:.mon.queries?.mon.trim txt;
  if[i=3;:$[null lim;t;lim sublist t]];
  a:.mon.samples i;
  if[0=count a;a:0#t];
  a:a,t;
  if[180<count a;a:-180#a];
  .mon.samples[i]:a;
  if[(null lim)|0=lim;:a];
  (neg (count a)&abs "j"$lim) sublist a
  };
.mon.sent:{[msg;reply]
  if[98h<>type last reply;:0b];
  if[0=count last reply;:0b];
  txt:.mon.trim msg[4;1];
  / У прежней панели другой третий запрос. Он не подтверждает работу новой.
  k:.mon.queries?txt;
  if[k<3;.mon.delivered[k]+:1];
  1b
  };
.mon.trim:{[x]
  if[10h<>type x;:""];
  i:where not x in " \t\n\r";
  if[0=count i;:""];
  (first i;1+(last i)-first i) sublist x
  };
.mon.kind:{[x]
  if[10h<>type x;:0j];
  x:.mon.trim x;
  if[x~".mon.native[]";:1j];
  if[x~".mon.process[]";:2j];
  if[(x~".mon.rows[]")|x~".mon.catalog[]";:3j];
  if[x~.mon.idHistoryNative;:1j];
  if[x~.mon.idHistoryProcess;:2j];
  if[x~.mon.idHistoryRows;:3j];
  0j
  };
.mon.short:{[x]
  t:type x;
  if[10h=t;:("C",string count x),"/",string .mon.kind x];
  if[0h=t;:"list",string count x];
  "t",string t
  };
.mon.describe:{[x]
  if[0h<>type x;:.mon.short x];
  "(",(" " sv .mon.short each (8&count x)#x),")"
  };
.mon.note:{[via;x]
  -1 "KDBX_PANEL ",(string via)," ",("." sv string "i"$0x00 vs .z.a)," ",.mon.describe x;
  0b
  };
.mon.rejectSync:{[msg]
  .mon.rx[3]+:1;
  if[.mon.rx[3]<=12;.[.mon.note;(`syncOther;msg);{0b}]];
  .mon.reject[]
  };
/ KX Dashboards присылает (функция;проекция;w;r;(лимит;текст);пользователь).
/ value применяется только к проекции типа 104 для чтения привязанного номера o.
/ Обе присланные функции игнорируем. Возвращаем ответ только на исходное соединение.
.mon.dashShape:{[x]
  if[0h<>type x;:0b];
  if[6<>count x;:0b];
  if[not 100 104 -6 -6 0 -11h~type each x;:0b];
  2=count x 4
  };
.mon.dashReply:{[x]
  o:last value x 1;
  w:x 2;
  r:x 3;
  lim:x[4;0];
  txt:x[4;1];
  if[not (type o) in -6 -7 -11h;:(`.dash.snd_err;w;r;"unsupported dashboard id")];
  if[not (type lim) in -6 -7h;:(`.dash.snd_err;w;r;"invalid dashboard limit")];
  if[txt~"1+1";:(`.dash.rcv_msg;w;o;r;2j)];
  if[0=.mon.kind txt;:(`.dash.snd_err;w;r;"unsupported dashboard query")];
  result:.mon.read txt;
  result:.mon.window[txt;result;lim];
  (`.dash.rcv_msg;w;o;r;result)
  };
.mon.dashNote:{[tag;x]
  -1 "KDBX_PANEL ",(string tag)," ",("." sv string "i"$0x00 vs .z.a)," ",.mon.describe x 4;
  0b
  };
.mon.send:{[reply] neg[.z.w] reply;1b};
.mon.async:{[msg]
  .mon.rx[0]+:1;
  x:msg;
  if[0h=type x;if[1=count x;x:first x]];
  if[.mon.dashShape x;
    reply:@[.mon.dashReply;x;(`.dash.snd_err;x 2;x 3;"dashboard read failed")];
    sent:@[.mon.send;reply;0b];
    if[sent&(`.dash.rcv_msg~first reply);
      .mon.sent[x;reply];
      .mon.rx[1]+:1;
      if[.mon.rx[1]<=3;.[.mon.dashNote;(`dashSent;x);{0b}]];
      :1b];
    .mon.rx[2]+:1;
    .mon.n[3]+:1;
    if[.mon.rx[2]<=12;.[.mon.dashNote;($[sent;`dashRejected;`dashSendFailed];x);{0b}]];
    :0b];
  if[0=.mon.kind x;
    .mon.rx[2]+:1;
    if[.mon.rx[2]<=12;.[.mon.note;(`asyncOther;msg);{0b}]];
    :0b];
  result:.mon.read x;
  neg[.z.w] result;
  .mon.rx[1]+:1;
  1b
  };
.mon.traffic:{[]
  ([]asyncSeen:enlist .mon.rx 0;asyncSent:enlist .mon.rx 1;asyncOther:enlist .mon.rx 2;syncOther:enlist .mon.rx 3)
  };
.mon.catalog:{[]
  ([]sample_time:enlist .z.p;stored_rows:enlist sum .db.parts`cnt;stored_parts:enlist "j"$sum .db.parts[`cnt]>0)
  };
.mon.read:{[msg]
  k:.mon.kind msg;
  if[k=1;:.mon.hit[0;.mon.native[]]];
  if[k=2;:.mon.hit[1;.mon.process[]]];
  if[k=3;:.mon.hit[2;$[".mon.catalog[]"~.mon.trim msg;.mon.catalog[];.mon.rows[]]]];
  .mon.rejectSync msg
  };

/ Разрешение только на один запрос. Его выдаёт владелец Docker внутри этого контейнера.
/ Само наличие файла ничего не запускает. У пути только один переменный компонент, 32 hex.
.test2.data:"/data";
.test2.truncate:{[auth;priorRows;priorParts;writeNs]
  .ctl.setup[];
  .maint.release[];
  .sch.must[-11h=type auth;"invalid local confirmation"];
  token:string auth;
  .sch.must[(32=count token)&all token in "0123456789abcdef";"invalid local confirmation"];
  permit:hsym `$"/tmp/projecttraiding-test2-",token;
  lines:read0 permit;
  .sch.must[(enlist token)~lines;"missing local confirmation"];
  hdel permit;
  .sch.must[(.cfg.root~getenv `KDBX_DATA)&(.cfg.root~.test2.data);"wrong data directory"];
  .sch.must[(.cfg.revision~"clean-1.0")&(.cfg.revision~get .db.file "revision");"wrong storage version"];
  cat:get .db.file "catalog";
  .sch.must[.db.parts~cat`parts;"catalog changed"];
  .sch.must[not get .db.file "unfinished";"unfinished operation"];
  .sch.must[all .db.parts[`nm] in .sch.names;"unknown table in catalog"];
  rows:sum .db.parts`cnt;
  n:count .db.parts;
  .sch.must[(rows~priorRows)&(n~priorParts)&(writeNs~.meter.counts`writeNs);"database changed after preflight"];
  / Удаляется только штатный каталог столбцов, включая вложенные поля и пустые части.
  / Для оболочки заданы константы. Значения из сообщения не входят в команду.
  check:system "set -eu; cd -- \"$KDBX_DATA\"; test -f ./catalog; test -f ./schema; test ! -L ./parts; test ! -e ./parts || test -d ./parts; echo CHECKED";
  .sch.must[(enlist "CHECKED")~check;"invalid parts directory"];
  .db.mark 1b;
  .db.parts::0#.db.parts;
  .db.resetParts[];
  .io.resetParts[];
  .db.save[];
  .sch.must[.db.parts~(get .db.file "catalog")`parts;"catalog not cleared"];
  done:system "set -eu; cd -- \"$KDBX_DATA\"; test -f ./catalog; test -f ./schema; test ! -L ./parts; rm -rf -- ./parts; test ! -e ./parts; echo CLEARED";
  .sch.must[(enlist "CLEARED")~done;"parts not cleared"];
  .db.rowIndex::(`symbol$())!();
  .io.tips::0#.io.tips;
  .io.blanks::(`long$())!();
  .io.allText::`long$();
  .plan.reset .sch.groups;
  .plan.log::0#.plan.log;
  .db.mark 0b;
  `mode`removed`parts!(`truncate;rows;n)
  };

/ Снимок для локальной страницы Test2 читает только метаданные.
.mon.live:{[]
  w:.Q.w[];
  ipc:.z.W;
  ks:`used`heap`peak`symw`syms`mmap;
  a:0^"j"$w ks;
  b:((sum .db.parts`cnt);(sum .db.parts[`cnt]>0);.buf.accepted 0;.io.readRows;.io.changed;count key ipc;sum value ipc);
  c:$[.db.opened;count get `sym;0j];
  vals:a,("j"$b),c,.mon.delivered,.mon.rx[2],("j"$.ctl.history),("j"$.db.busy);
  names:ks,`rows`parts`historyAccepted`readRows`changed`ipcCount`queue`domain`kxNative`kxProcess`kxRows`kxErrors`history`busy;
  flip names!enlist each vals
  };
.wire.names: .wire.names,enlist `panelLive;
.wire.argc: .wire.argc,(enlist `panelLive)!enlist 0;
.wire.calls: .wire.calls,(enlist `panelLive)!enlist .mon.live;
.wire.names: .wire.names,`panelCounts`truncateTest2;
.wire.argc: .wire.argc,`panelCounts`truncateTest2!0 4;
.wire.calls: .wire.calls,`panelCounts`truncateTest2!(.mon.counts;.test2.truncate);
.wire.names:.wire.names,`panelTraffic;
.wire.argc:.wire.argc,(enlist `panelTraffic)!enlist 0;
.wire.calls:.wire.calls,(enlist `panelTraffic)!enlist .mon.traffic;
.wire.receive:{[msg]
  if[10h=type msg;:.mon.read msg];
  if[0h=type msg;if[count msg;if[10h=type first msg;
    if[1=count msg;:.mon.read first msg];
    :.mon.rejectSync msg]]];
  req:$[-11h=type msg;enlist msg;msg];
  .sch.must[(type req) in 0 11h;"binary command expected"];
  .sch.must[0<count req;"empty command"];
  verb:first req;
  if[-11h<>type verb;:.mon.rejectSync msg];
  .sch.must[verb in .wire.names;"unknown command"];
  .sch.must[(count req)=1+.wire.argc verb;"command arity"];
  f:.wire.calls verb;
  if[1=count req;:f[]];
  f . 1 _ req
  };
.z.pg:.wire.receive;
.z.ps:.mon.async;
.z.ph:{[msg] '"HTTP disabled"};
.z.pp:{[msg] '"HTTP disabled"};
