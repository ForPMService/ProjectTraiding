/ API на одной таблице. Проверяются команды истории даже при ошибке в графах.
\l settings.q
\l schema/catalog.q
\l storage/parts.q
\l storage/write.q
\l plan/execute.q
\l control/events.q
\l api.q
\l control/ipc.q
\l tools/columns.q
.sch.must[(enlist "1")~getenv `KDBX_VERIFY;"check profile required"];
.db.create[];
.check.call[(`graphs;`symbol$())];
.check.must[.check.types[`$getenv `KDBX_TABLE];"page and erase"];
-1 "KDBX_BATCH_OK";
exit 0;
