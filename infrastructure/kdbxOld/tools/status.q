/ Только чтение состояния уже запущенного процесса на штатном порту.
\c 120 160
.ops.h:hopen `:127.0.0.1:5010;
.ops.state:.ops.h `status;
show .ops.state;
if[not "1.3.0"~.ops.state`package;hclose .ops.h;'"expected KDB-X package 1.3.0"];
-1 "BUFFERS";
show flip .ops.h `buffers;
-1 "MAINTENANCE";
show first .ops.h `maintenance;
-1 "MEMORY";
show first .ops.h `memory;
hclose .ops.h;
-1 "KDBX_STATUS_OK";
exit 0;
