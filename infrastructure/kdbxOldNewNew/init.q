/ Явная инициализация пустого каталога. Существующую базу не перезаписываем.
\l settings.q
\l schema/load.q
\l storage.q
.db.create[];
-1 "KDBX_INIT_OK";
exit 0;
