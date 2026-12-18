/ ProjectTraiding — явное применение миграций и штатное открытие KDB-X, шаг 1.3.
/ Код и файлы данных разделены. Этот файл НЕ выполняет миграции при обычном старте.
/ Размещение скриптов в репозитории и в контейнере:
/   kdbx/init.q, kdbx/storage.q, kdbx/migrations/V001__initial_schema.q
/   каталог kdbx монтируется read-only, по умолчанию /opt/projecttraiding/kdbx.
/   PTDB_SCRIPT_ROOT — иной абсолютный путь к этому каталогу внутри контейнера.
/   PTDB_VOLUME_ROOT — корень постоянного тома, по умолчанию /data.
/   PTDB_MODE: manual (только определить функции), open (обычный запуск) или apply (явная V001).
/ По умолчанию open; apply завершает процесс после успешной миграции.
/ Для первичной проверки кандидатной схемы — manual и отдельный пустой том/каталог.
/ В обычном режиме кандидатная V001 (validationPending=1b) запрещена для эксплуатации.
/ До первого утверждённого применения проверить условия типов из раздела 5 реестра v4.8.1.
/ Не запускать второй q-процесс на том же томе и не применять миграции при работающих писателях.
/ KX: https://code.kx.com/kdb-x/ref/dotq.html
/ KX: https://code.kx.com/kdb-x/how_to/interact_with_databases/loading-db.html
/ KX: https://github.com/KxSystems/dbmaint/blob/main/docs/reference.md

\d .ptdb

/ Выбор абсолютного каталога скриптов. Не привязываемся к текущему каталогу процесса q.
/ Загрузка V001 не должна сама создавать файлы или менять состояние миграций.
scriptRoot:getenv `PTDB_SCRIPT_ROOT;
if[0=count scriptRoot;scriptRoot:"/opt/projecttraiding/kdbx"];
bootMode:getenv `PTDB_MODE;
if[0=count bootMode;bootMode:"open"];
volumeText:getenv `PTDB_VOLUME_ROOT;
if[0=count volumeText;volumeText:"/data"];

/ Любая ошибка штатного запуска завершает процесс ненулевым кодом, а не оставляет
/ слушающий порт с незагруженными таблицами. В manual сохраняется диагностика q.
bootError:{[err]
 -2 "ProjectTraiding KDB-X: ",err;
 if[not bootMode~"manual";exit 1];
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

/ V001 на данный момент — единственная доступная версия в репозитории.
/ Не строим общий движок Flyway и не предполагаем, что неизвестные будущие q-скрипты
/ безопасны для автоматического исполнения. V002 добавит свой явный шаг с DBmaint.
/ Пока новая версия не реализована, неизвестные миграции являются ошибкой, а не игнорируются.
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

/ Вычислительный контур: явное подключение в manual.
/ Отпечаток формул зависит от V001, графа и вычислительных модулей, не от размеров буферов.
/ Не меняет обычный boot/open/apply и не разрешает кандидатную схему.
calcPlan:();
calcRuntimeLoaded:0b;
prepareCalcPlan:{[]
 must[bootMode~"manual";"KDB-X: calculation increment requires manual mode"];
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
 must[bootMode~"manual";"KDB-X: calculation runtime requires manual mode"];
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

/ Разрешение кандидата требует явного ручного действия и отдельного временного каталога.
/ Рабочий запуск через PTDB_MODE=open/apply всегда передаёт 0b.
checkCandidate:{[allowCandidate]
 must[-1h=type allowCandidate;"KDB-X: candidate permission must be boolean"];
 must[(not validationPending) or allowCandidate;"KDB-X: V001 validationPending; validate types before production"];
 1b
 };

/ Не начинаем создание/открытие, если на диске осталась незаконченная публикация.
/ Данные не стираются, даже если обнаружен неполный каталог. После уточнения причины
/ владелец явно завершает восстановление во временной или рабочей базе.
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

/ Проверка nullable-текста на установленном KDB-X. Это короткий эксперимент на отдельном
/ столбце, а не механизм прикладной записи. Проверяем типы и содержимое после записи на диск.
/ Отсутствие — пустой byte-вектор; пустая строка — пустой char-вектор; односимвольная
/ строка остаётся ВЕКТОРОМ, JSON не разбирается, symbol для содержимого не создаётся.
/ Проба проводится внутри staging; при ошибке файлы остаются для диагностики.
probeNullableText:{[vol]
 dir:.Q.dd[stageDir vol;`nullableProbe];
 must[not pathExists dir;"KDB-X: previous nullable text probe remains"];
 expected:(nullableTextNull;nullableTextEmpty;enlist "A";"{\"a\":1}");
 / Сначала физически пустой шаблон, затем нативная временная допись тестовых значений.
 (.Q.dd[dir;`],0 0 0i) set ([] txt:());
 .Q.dd[dir;`] upsert ([] txt:expected);
 actual:get .Q.dd[dir;`txt];
 must[4=count actual;"KDB-X: nullable text row count mismatch"];
 must[4 10 10 10h~type each actual;"KDB-X: nullable text element types changed"];
 must[all expected~'actual;"KDB-X: nullable text values changed"];
 / Не удаляем файлы базы. Только заранее известные файлы этой успешной пробы.
 / Убираем ссылку на anymap до удаления, чтобы не удерживать отображение файла.
 actual:();
 files:key dir;
 must[all files in (`.d`txt,enlist `$"txt#");"KDB-X: unexpected file in nullable probe"];
 hdel each .Q.dd[dir;] each files;
 hdel dir;
 must[not pathExists dir;"KDB-X: nullable probe cleanup failed"];
 1b
 };

/ Структурная инициализация V001. Сначала семь общих таблиц и sym во временном корне.
/ Разделы инструментов не создаём заранее; par.txt появляется при первом реальном инструменте.
/ Нет пустого фиктивного месяца, поэтому восемь логических рядов появятся после первой части.
createInitialDb:{[vol]
 dst:dbDir vol;
 stage:.Q.dd[stageDir vol;`V001];
 must[(not pathExists dst) and not pathExists stage;"KDB-X: database or V001 staging already exists"];
 makeDir stage;
 initSym stage;
 preparePhysical commonTables;
 createEmptyTable'[.Q.dd[stage;] each commonTables;commonTables];
 checkCommon[stage;1b];
 probeNullableText vol;
 / Публикуем целиком только завершённый корень. Никакой записи поверх существующего db.
 publishNew[stage;dst];
 runOs ("sync";"-f";"--";pathText vol);
 dst
 };

/ Явное применение V001. Уже применённая версия проверяется и возвращается без переписи.
/ Невозможно незаметно повторно создать db, заменить sym или присвоить applied неполной базе.
/ Если applying остался после падения, не стираем staging и не считаем миграцию завершённой.
applyV001:{[vol;allowCandidate]
 checkVolume vol;
 checkCandidate allowCandidate;
 must[not ready;"KDB-X: stop application access before applying migrations"];
 must[`=activeVolume;"KDB-X: run migrations in a fresh q session"];
 checkMigrationSet[];
 .ptdb.activeVolume::vol;
 makeDir vol;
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
openDb:{[vol;allowCandidate]
 checkVolume vol;
 checkCandidate allowCandidate;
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

/ Минимальная ПРОВЕРКА НА УСТАНОВЛЕННОМ KDB-X (не на рабочем томе):
/ 1. PTDB_MODE=manual, PTDB_SCRIPT_ROOT=/opt/projecttraiding/kdbx; загрузить init.q.
/ 2. count .ptdb.definitions / 15; sum {count cols x[`template]} each value .ptdb.definitions / 963.
/ 3. .ptdb.applyV001[`:/tmp/ptdb-check;1b]  / только чистый временный каталог.
/    Прежняя дневная V001 имеет другую контрольную сумму; для проверки нужен новый каталог,
/    не менять schemaState старого тома и не переименовывать дневные разделы.
/ 4. .ptdb.openDb[`:/tmp/ptdb-check;1b]
/ 5. .ptdb.marketMonth 2026.11.30D20:59:59.999999999 2026.11.30D21:00:00.000000000 / 2026.11 2026.12m
/    .ptdb.ensurePart[`SBER;2026.12m]; .ptdb.ensurePart[`VTBR;2026.12m]
/ 6. .ptdb.ensurePart[`SBER;2027.01m]; .ptdb.refreshDb[]
/    .Q.pf / month; .Q.PV / 2026.12 2026.12 2027.01m; .Q.PD / три соответствующих пути.
/ 7. meta moex_candles_1m; count cols moex_candles_1d / 415.
/    moex_candles_1m имеет ВИРТУАЛЬНУЮ month плюс 15 физических полей.
/ 8. .ptdb.auditVolume[`:/tmp/ptdb-check;1b]; .ptdb.statusInfo[]
/ 9. Повторно .ptdb.ensurePart[`SBER;.ptdb.marketMonth 2026.12.08D12:00:00.000000000]
/    — тот же путь /segments/SBER/2026.12, без записи.
/    .ptdb.ensurePart[`SBER;2026.12.08] — ошибка типа, дневной каталог не создаётся.
/ 10. В свежем q manual снова .ptdb.applyV001[`:/tmp/ptdb-check;1b] — без перезаписи;
/     затем .ptdb.openDb[`:/tmp/ptdb-check;1b]. Проверить партиции и значения после рестарта.
/ 11. Отдельно проверить диапазоны условных типов по реальным данным, совместимость
/     sorted/parted при дописи и .Q.li с одинаковым месяцем в разных сегментах.
/     Не считать кандидатные типы утверждёнными до завершения этих проверок.
/ При сбое проверить /tmp/ptdb-check/staging$ и /tmp/ptdb-check/migrations$/schemaState.
/ Не удалять рабочие данные и не менять applying на applied без физической проверки.

/ Режимы старта. Ошибка в open/apply завершает q; только manual не трогает диск.
/ -g 0, -s 0 задаются в Docker/команде запуска. Сжатие таблиц явно отключено в storage.q.
boot:{[]
 must[(bootMode~"manual") or (bootMode~"open") or bootMode~"apply";"KDB-X: PTDB_MODE must be manual, open or apply"];
 initDigest[];
 if[bootMode~"manual";:-1 "ProjectTraiding: manual mode, no database changes"];
 vol:hsym `$volumeText;
 if[bootMode~"apply";applyV001[vol;0b];-1 "ProjectTraiding: V001 applied";exit 0];
 openDb[vol;0b];
 -1 "ProjectTraiding: database opened";
 1b
 };
\d .

@[.ptdb.boot;(::);.ptdb.bootError];
