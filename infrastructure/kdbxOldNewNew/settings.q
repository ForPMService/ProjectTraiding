/ Параметры одного процесса. Каталог выбирается только через окружение.
.cfg.path:getenv `KDBX_DATA;
.cfg.delay:0D00:00:20;
.cfg.rows:500j;
.cfg.maxBytes:`history`realtime!0 0j;
.cfg.graphs:enlist `base;
.cfg.log:1b;
.cfg.every:1000;
.cfg.offset:0D03:00;
