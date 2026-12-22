\l load.q
.db.open[];
.z.ts:.write.timer;
system "t ",string .cfg.every;
-1 $[.cfg.compute;"KDBX_READY partial ",string[count .calc.ready],"/",string count .calc.coverage;"KDBX_READY database-only"];
