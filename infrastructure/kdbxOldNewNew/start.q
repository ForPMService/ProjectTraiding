\l load.q
.db.open[];
\l schema/views.q
.z.ts:.write.timer;
system "t ",string .cfg.every;
-1 "KDBX_READY partial ",string[count .reg.ready],"/",string count .reg.coverage;
