/ Только по явной команде владельца. Полный пересчёт производных
/ на уже запущенной базе. Не вызывается при запуске или проверке пакета.
.ops.h:hopen `:127.0.0.1:5010;
.ops.state:.ops.h `status;
.ops.ready:{[s]
  if[not "1.3.0"~s`package;:0b];
  if[not "clean-1.0"~s`revision;:0b];
  if[not s`opened;:0b];
  if[not null s`clock;:0b];
  if[(0=s`rows)|0=count s`graphs;:0b];
  not any 0<s `history`unfinished`historyPending`realtimePending`historyFault`realtimeFault
  };
if[not .ops.ready .ops.state;show .ops.state;hclose .ops.h;'"rebuild refused"];
-1 "KDBX_REBUILD_BEGIN";
.ops.result:.ops.h `rebuild;
.ops.after:.ops.h `status;
hclose .ops.h;
show .ops.after;
if[(not `full=.ops.result`mode)|(.ops.after`unfinished)|.ops.after[`rows]<>.ops.state`rows;'"rebuild not confirmed"];
-1 "KDBX_REBUILD_OK jobs=",string count .ops.result`jobs;
exit 0;
