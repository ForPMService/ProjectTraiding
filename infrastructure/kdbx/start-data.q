/ Один процесс на постоянном томе. При старте миграции автоматически не применяются.
\l /opt/projecttraiding/kdbx/init.q
\d .ptsite
phase:`starting;
errorText:"";
/ err уже строка. Записываем исходный стек, пока он доступен в обработчике.
fail:{[err;bt]
 .ptsite.phase::`failed;
 .ptsite.errorText::err;
 -2 "ProjectTraiding startup failed: ",err;
 -2 .Q.sbt bt;
 0b
 };
boot:{[]
 .ptdb.checkVolume `:/data;
 .ptdb.must[20=count .ptdb.v001Digest;"V001 not loaded"];
 .ptdb.must[.ptdb.isDir `:/data;"missing /data"];
 .ptdb.loadCalcRuntime[];
 if[.ptdb.pathExists .ptdb.stateFile `:/data;
  .ptdb.openDb[];
  .ptsite.phase::`open;
  :1b];
 .ptdb.must[0=count key `:/data;"untracked files on /data"];
 .ptsite.phase::`empty;
 1b
 };
/ Только первая установка утверждённой V001 в пустой /data по явному вызову.
install:{[]
 .ptdb.must[phase=`empty;"expected empty site"];
 .ptdb.must[not .ptdb.validationPending;"V001 validation pending"];
 .ptdb.must[0=count key `:/data;"nonempty /data"];
 .ptdb.must[.ptdb.calcRuntimeLoaded;"graph missing"];
 .ptsite.phase::`applying;
 .ptdb.applyV001[];
 .ptdb.openDb[];
 .ptsite.phase::`open;
 1b
 };
status:{[]
 `phase`message`node`pid`port`ready`onData`pending`modules`tables!(phase;errorText;.z.h;.z.i;system "p";.ptdb.ready;.ptdb.activeVolume~`:/data;.ptdb.validationPending;.ptdb.calcRuntimeLoaded;count tables `.)
 };
\d .
.Q.trp[.ptsite.boot;(::);.ptsite.fail];
