/ У одного процесса две очереди с независимыми сроками сохранения.
.cfg.delay:0D00:00:20;
.cfg.maxBytes:`history`realtime!0 0j;
.cfg.log:1b;
.cfg.every:1000;
.cfg.mode:getenv `KDBX_CALCULATIONS;
.reg.require[((.cfg.mode~"")|(.cfg.mode~"on")|.cfg.mode~"off");"KDBX_CALCULATIONS must be on or off"];
.cfg.compute:not .cfg.mode~"off";
