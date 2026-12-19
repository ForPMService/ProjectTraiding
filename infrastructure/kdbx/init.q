/ Загрузка определений KDB-X для рабочей базы /data.
/ Открытие выполняет start-data.q. При старте миграции не применяются.
\d .ptdb

/ Выбор абсолютного каталога скриптов. Не привязываемся к текущему каталогу процесса q.
/ Загрузка V001 не должна сама создавать файлы или менять состояние миграций.
scriptRoot:getenv `PTDB_SCRIPT_ROOT;
if[0=count scriptRoot;scriptRoot:"/opt/projecttraiding/kdbx"];
bootError:{[err]
 -2 "ProjectTraiding KDB-X: ",err;
 'err
 };
loadScripts:{[]
 if[not "/"=first scriptRoot;'"KDB-X: PTDB_SCRIPT_ROOT must be absolute"];
 if[not all scriptRoot in "/ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-.";'"KDB-X: invalid script root"];
 if["/"=last scriptRoot;'"KDB-X: script root must not end with slash"];
 system "l ",scriptRoot,"/migrations/V001__initial_schema.q";
 system "l ",scriptRoot,"/storage.q";
 1b
 };
\d .
@[.ptdb.loadScripts;(::);.ptdb.bootError];

\d .ptdb

/ Список миграций проверяется до открытия базы.
checkMigrationSet:{[]
 md:hsym `$scriptRoot,"/migrations";
 fs:key md;
 must[(enlist `$"V001__initial_schema.q")~asc fs where fs like "V*.q";"KDB-X: unsupported migration set; update the explicit migration sequence"];
 must[1=schemaVersion;"KDB-X: this runner expects V001"];
 1b
 };

/ Контрольная сумма именно байтов V001, включая комментарии — как у неизменяемой миграции.
/ SHA-1 используется только для обнаружения случайной правки, не для криптографической защиты.
/ Считается один раз при загрузке, а не в операциях хранения.
v001Digest:0x;
initDigest:{[]
 checkMigrationSet[];
 .ptdb.v001Digest::.Q.sha1 "c"$read1 hsym `$scriptRoot,"/migrations/V001__initial_schema.q";
 1b
 };

/ Отпечаток формул зависит от V001, графа и вычислительных модулей.
calcPlan:();
calcRuntimeLoaded:0b;
prepareCalcPlan:{[]
 if[99h=type calcPlan;:calcPlan];
 mp:scriptRoot,"/modules";
 .Q.m.SP::(enlist mp),.Q.m.SP except enlist mp;
 files:("graph.json";"modules/ptplan.q";"modules/ptdispatch.q";"modules/ptalign.q";"modules/ptindicators.q";"modules/ptminute.q";"modules/ptmath.q";"modules/ptflow.q";"modules/ptshape.q";"modules/ptlinks.q";"modules/ptgraph.q");
 paths:hsym each {`$x} each (scriptRoot,"/"),/:files;
 hashes:{.Q.sha1 "c"$read1 x} each paths;
 fp:.Q.sha1 "c"$raze (enlist v001Digest),hashes;
 graph:.j.k "c"$read1 first paths;
 api:use `ptplan;
 fn:api[`prepare];
 / Согласно API ptplan этот режим собирает потоковые группы и пакетные выходы.
 / Он не задаёт путь базы и не управляет записью.
 p:fn[graph;definitions;`development];
 .ptdb.calcPlan::p,(enlist `fingerprint)!enlist fp;
 calcPlan
 };
describeCalcPlan:{[]
 p:prepareCalcPlan[];
 api:use `ptplan;
 f:api[`describe];
 f p
 };
loadCalcRuntime:{[]
 if[calcRuntimeLoaded;:1b];
 prepareCalcPlan[];
 system "l ",scriptRoot,"/reader.q";
 system "l ",scriptRoot,"/writer.q";
 system "l ",scriptRoot,"/lifecycle.q";
 system "l ",scriptRoot,"/input.q";
 system "l ",scriptRoot,"/modules/ptmath.q";
 system "l ",scriptRoot,"/modules/ptflow.q";
 system "l ",scriptRoot,"/modules/ptshape.q";
 system "l ",scriptRoot,"/modules/ptlinks.q";
 system "l ",scriptRoot,"/modules/ptgraph.q";
 system "l ",scriptRoot,"/runtime.q";
 system "l ",scriptRoot,"/maintenance.q";
 system "l ",scriptRoot,"/api.q";
 .ptdb.calcRuntimeLoaded::1b;
 1b
 };

/ Журнал одной текущей миграции — нативный словарь q в отдельном служебном каталоге.
/ Два состояния: applying (попытка начата) и applied (проверенный результат опубликован).
/ Признак candidate != утверждённая схема. Служебный файл не загружается как рыночная таблица.
stateFile:{.Q.dd[migrationDir x;`schemaState]};
readState:{[vol]
 p:stateFile vol;
 must[pathExists p;"KDB-X: migration state missing; run explicit apply"];
 s:get p;
 must[99h=type s;"KDB-X: invalid migration state"];
 must[`version`registry`digest`status`candidate`startedAt`appliedAt~key s;"KDB-X: unexpected migration state schema"];
 must[schemaVersion=s[`version];"KDB-X: migration version mismatch"];
 must[registryVersion~s[`registry];"KDB-X: registry version mismatch"];
 must[v001Digest~s[`digest];"KDB-X: V001 checksum changed; do not edit an applied migration"];
 must[validationPending~s[`candidate];"KDB-X: candidate flag mismatch"];
 must[s[`status] in `applying`applied;"KDB-X: unknown migration status"];
 s
 };

/ Файл состояния небольшой; set атомарно заменяет отдельный файл.
/ Для защиты от сбоя питания подтверждение метаданных выполняется sync на томе.
/ Это не транзакционный журнал записи строк или универсальный WAL.
/ Сбой после физической публикации, но до отметки applied сохраняет applying.
writeState:{[vol;s]
 (stateFile[vol],0 0 0i) set s;
 must[s~get stateFile vol;"KDB-X: migration state write mismatch"];
 / sync -f синхронизирует файловую систему тома; только на редкой структурной операции.
 runOs ("sync";"-f";"--";pathText vol);
 s
 };

/ После прерванной публикации требуется восстановление на той же базе.
checkNoStaging:{[vol]
 d:stageDir vol;
 must[isDir d;"KDB-X: staging directory missing"];
 must[0=count key d;"KDB-X: unfinished staging operation; inspect staging$ before continuing"];
 1b
 };

/ Для первичной схемы sym пуст. Вызов .Q.en с путём корня связывает глобальный домен
/ sym с файлом именно этой базы; последующие ПУСТЫЕ шаблоны используют .Q.en[::;...].
initSym:{[db]
 p:symFile db;
 must[not pathExists p;"KDB-X: refusing to replace an existing sym"];
 (p,0 0 0i) set `symbol$();
 t:definitions[first commonTables][`template];
 .Q.en[db;t];
 must[11h=type get p;"KDB-X: root sym is not a symbol vector"];
 must[0=count get p;"KDB-X: new sym must be empty"];
 1b
 };

/ Подготовка первой схемы внутри /data и атомарная публикация корня db.
createInitialDb:{[vol]
 dst:dbDir vol;
 stage:.Q.dd[stageDir vol;`V001];
 must[(not pathExists dst) and not pathExists stage;"KDB-X: database or V001 staging already exists"];
 makeDir stage;
 initSym stage;
 preparePhysical commonTables;
 createEmptyTable'[.Q.dd[stage;] each commonTables;commonTables];
 checkCommon[stage;1b];
 / Публикуем целиком только завершённый корень. Никакой записи поверх существующего db.
 publishNew[stage;dst];
 runOs ("sync";"-f";"--";pathText vol);
 dst
 };

/ Явное применение V001. Уже применённая версия проверяется и возвращается без переписи.
/ Невозможно незаметно повторно создать db, заменить sym или присвоить applied неполной базе.
/ Если applying остался после падения, не стираем staging и не считаем миграцию завершённой.
applyV001:{[]
 vol:checkVolume `:/data;
 must[isDir vol;"KDB-X: missing /data"];
 must[not ready;"KDB-X: stop application access before applying migrations"];
 must[`=activeVolume;"KDB-X: run migrations in a fresh q session"];
 checkMigrationSet[];
 .ptdb.activeVolume::vol;
 if[pathExists stateFile vol;
  old:readState vol;
  must[`applied=old[`status];"KDB-X: interrupted migration (applying); inspect and recover explicitly"];
  checkNoStaging vol;
  / Подключить sym для проверки файлов enum; данные не изменяем.
  loadVolume vol;
  auditVolume[vol;1b];
  :old];
 must[not pathExists dbDir vol;"KDB-X: found untracked database; refuse to overwrite"];
 makeDir segmentDir vol;
 must[0=count key segmentDir vol;"KDB-X: untracked segments exist"];
 makeDir stageDir vol;
 checkNoStaging vol;
 makeDir migrationDir vol;
 started:`version`registry`digest`status`candidate`startedAt`appliedAt!(schemaVersion;registryVersion;v001Digest;`applying;validationPending;.z.p;0Np);
 writeState[vol;started];
 createInitialDb vol;
 / Проверка уже опубликованных файлов — после неё, а не просто после успешного set,
 / подтверждаем версию. .Q.lo не исполняет скрипты, cwd не меняет.
 loadVolume vol;
 auditVolume[vol;1b];
 checkNoStaging vol;
 finished:started;
 finished[`status]:`applied;
 finished[`appliedAt]:.z.p;
 writeState[vol;finished]
 };

/ Открыть физическую базу и убедиться, что штатный загрузчик q видит ожидаемые таблицы.
/ На пустом старте физически отсутствующие разделённые ряды не объявляются фиктивно.
/ При наличии хотя бы одной части нужны все 15 логических рядов; month — виртуальный и
/ не является одним из 963 физических столбцов V001. Схему берём только из definitions.
loadVolume:{[vol]
 .Q.lo[dbDir vol;0b;0b];
 segs:checkSegments vol;
 if[0<count segs;must[`month=.Q.pf;"KDB-X: expected monthly partition domain"]];
 expected:$[0=count segs;commonTables;commonTables,segmentedTables];
 actual:tables `.;
 must[all expected in actual;"KDB-X: expected logical tables missing after .Q.lo"];
 must[not any (segmentedTables except expected) in actual;"KDB-X: stale segmented tables in current q session"];
 { [name]
  d:definitions name;
  c:cols d[`template];
  if[name in segmentedTables;c:d[`partitionColumn],c];
  must[c~cols get name;"KDB-X: logical column order mismatch: ",string name];
  1b
  } each expected;
 .ptdb.visibleSegments::segs;
 1b
 };

/ Обычный запуск: проверить подтверждённый журнал и отсутствие незавершённых публикаций,
/ открыть базу и выполнить недорогой контроль корня и последних частей. Не читать всю историю.
/ Полный физический аудит — отдельная команда auditVolume[vol;1b] после подозрения на сбой,
/ миграции или ручного обслуживания. Новая часть проверяется полностью до публикации.
openDb:{[]
 vol:checkVolume `:/data;
 must[not ready;"KDB-X: database already open"];
 must[(`=activeVolume) or vol~activeVolume;"KDB-X: do not switch databases in a live process"];
 .ptdb.ready::0b;
 .ptdb.activeVolume::vol;
 s:readState vol;
 must[`applied=s[`status];"KDB-X: migration is not applied"];
 checkNoStaging vol;
 loadVolume vol;
 auditVolume[vol;0b];
 preparePhysical segmentedTables;
 .ptdb.topologyDirty::0b;
 .ptdb.ready::1b;
 s
 };

/ Подключение новых частей. .Q.li пока не включаем: не доказано обнаружение того же месяца
/ в другом сегменте, добавление новых par.txt-путей и всех восьми таблиц.
/ Надёжный исходный эталон — одно .Q.lo после законченной группы ensurePart, не после каждого месяца.
refreshDb:{[]
 must[ready;"KDB-X: database not ready; resolve prior error"];
 if[not topologyDirty;:0b];
 .ptdb.ready::0b;
 checkNoStaging activeVolume;
 / Подтверждение метаданных выполняется один раз на группу новых частей, не на строку.
 runOs ("sync";"-f";"--";pathText activeVolume);
 loadVolume activeVolume;
 .ptdb.topologyDirty::0b;
 .ptdb.ready::1b;
 1b
 };

/ Нативный DBmaint используется для будущих структурных изменений, НЕ вместо создания месяца.
/ 3.0.0 от 04.12.2026 исправляет segmented, добавляет plan и staging. Наш образ от 23.10.2026;
/ доступность и версию модуля нужно подтвердить. Загружаем его только по явной необходимости.
/ Не запускаем автоматически addCol/renameCol/castCol/addTab и не пишем их собственные аналоги.
maintenanceModule:{[]
 m:use `kx.dbmaint;
 must[all `plan`addTab`addCol`delCol`renameCol`reorderCols`castCol`setAttr`rmAttr`checkColFiles`checkDotDEquality`checkTabExistence in key m;"KDB-X: DBmaint 3.0.0-compatible API required"];
 m
 };

/ Наблюдаемость: текущая версия и лицензионные лимиты, куча q, базовое состояние.
/ Без отдельного кеша/сервиса; KX Dashboards может вызывать функцию через qIPC.
statusInfo:{[]
 `ready`topologyDirty`activeVolume`schemaVersion`candidate`qVersion`limits`memory!(ready;topologyDirty;activeVolume;schemaVersion;validationPending;.z.K;.Q.lim[];.Q.w[])
 };

\d .
@[.ptdb.initDigest;(::);.ptdb.bootError];
