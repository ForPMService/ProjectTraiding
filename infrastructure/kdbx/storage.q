/ ProjectTraiding — физическая организация KDB-X, шаг 1.3.
/ Загрузить ПОСЛЕ migrations/V001__initial_schema.q. Этот файл не применяет миграции.
/ Один процесс q, один писатель, один домен sym. Все имена/типы/режимы — из .ptdb.definitions.
/ Каталоги относятся к Linux-тому Docker. Все каталоги публикации находятся на одном томе.
/ Не содержит загрузчика, буферов, алгоритмов изменения строк, расчёта признаков.
/ KX: https://code.kx.com/kdb-x/ref/dotq.html
/ KX: https://code.kx.com/kdb-x/how_to/interact_with_databases/atomicity.html
/ KX: https://code.kx.com/kdb-x/how_to/interact_with_databases/splayed-tables.html
/ KX: https://code.kx.com/kdb-x/modules/os/os.html

\d .ptdb

/ Прервать операцию с конкретным объяснением; не подменять отсутствие/повреждение пустотой.
must:{[ok;msg] if[not ok;'msg];1b};

/ Получить состав режимов из единственного реестра, а не перечислять имена таблиц повторно.
layoutModes:{x[`storageMode]} each value definitions;
commonTables:(key definitions) where layoutModes=`splayed;
segmentedTables:(key definitions) where layoutModes=`segmented;
must[7=count commonTables;"KDB-X: expected seven common tables"];
must[8=count segmentedTables;"KDB-X: expected eight segmented tables"];

/ Состояние только текущего процесса. Физические данные и версии живут на томе.
/ ready=0b после ошибки создания/открытия; работа с прежним представлением запрещена.
/ topologyDirty=1b означает, что физические части созданы, но логическое представление ещё не обновлено.
/ Создавать несколько частей можно последовательно; refreshDb[] вызывается один раз в конце группы.
ready:0b;
topologyDirty:0b;
activeVolume:`;
visibleSegments:`symbol$();
physicalTemplates:(`symbol$())!();

/ OS — штатный модуль; в документации есть короткое имя os, в DBmaint 3.0.0 — kx.os.
/ Требуется только proc.start: не конструируем оболочечные команды из инструментов или путей.
osApi:@[{use x};`kx.os;{use `os}];

/ Проверить код выхода утилиты Linux. Аргументы передаются отдельно, без shell.
runOs:{[argv]
 opts:`stdin`stdout`stderr!`discard`discard`text;
 r:osApi.proc.start[argv;opts];
 / В q аргументы функции вычисляются заранее. Не собираем сообщение при успешном выходе.
 / Скобки ограничивают sv; .Q.s1 выводит stderr независимо от формы пустого/непустого списка.
 if[0<>r[`status];
  msg:"KDB-X: OS command failed: ",(" " sv argv),"; status=",(string r[`status]),"; stderr=",.Q.s1 r[`stderr];
  'msg];
 1b
 };

/ Файловый символ существующего каталога имеет key типа 11h (даже пустой каталог).
/ Отсутствующий путь даёт (), существующий файл — символ. Не проверять через count key.
pathExists:{not ()~key x};
isDir:{11h=type key x};
pathText:{1 _ string x};

/ Корень тома задаёт администратор при запуске, НЕ клиент загрузчика.
/ Абсолютный путь без конца '/', пробелов, управляющих символов и компонентов . / .. .
checkVolume:{[vol]
 must[-11h=type vol;"KDB-X: volume must be a file symbol"];
 txt:string vol;
 must[(count txt)>2;"KDB-X: volume cannot be filesystem root"];
 must[":/"~2#txt;"KDB-X: absolute volume path is required"];
 must["/"<>last txt;"KDB-X: trailing slash in volume"];
 must[all txt in ":/ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-.";"KDB-X: unsafe volume path"];
 must[not any (".";"..";"") in 1 _ "/" vs pathText vol;"KDB-X: invalid volume component"];
 vol
 };

/ Все JOIN-пути — штатная .Q.dd. Завершающий / добавляется только для splayed set/get.
dbDir:{.Q.dd[x;`db]};
segmentDir:{.Q.dd[x;`segments]};
stageDir:{.Q.dd[x;`$"staging$"]};
migrationDir:{.Q.dd[x;`$"migrations$"]};
parFile:{.Q.dd[dbDir x;`par.txt]};
symFile:{.Q.dd[x;`sym]};

/ Сохранить только внутри указанного тома; mkdir -p безопасен для имеющегося каталога.
makeDir:{[dir]
 if[not isDir dir;runOs ("mkdir";"-p";"--";pathText dir)];
 must[isDir dir;"KDB-X: not a directory: ",pathText dir];
 dir
 };

/ Новая часть публикуется одним переименованием. -T исключает перенос внутрь каталога,
/ --no-clobber исключает замену существующего назначения. Проверяем результат даже при status=0.
/ ВАЖНО: один процесс-писатель; src и dst на одной файловой системе (один том Docker).
publishNew:{[src;dst]
 must[pathExists src;"KDB-X: staging source missing: ",pathText src];
 must[not pathExists dst;"KDB-X: destination already exists: ",pathText dst];
 runOs ("mv";"-T";"--no-clobber";"--";pathText src;pathText dst);
 must[(not pathExists src) and pathExists dst;"KDB-X: publication did not complete: ",pathText dst];
 dst
 };

/ Название инструмента — symbol как в V001. Обычные коды оставляем читаемыми.
/ Для прочих байтов UTF-8 применяем обратимое hex-кодирование с префиксом '~'.
/ Префикс запрещён в обычных именах, поэтому разные secid не сливаются; .Q.id здесь не подходит.
segmentName:{[sec]
 must[-11h=type sec;"KDB-X: secid must be a symbol atom"];
 txt:string sec;
 must[0<count txt;"KDB-X: empty secid"];
 if[all txt in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-";:sec];
 v:"i"$"x"$txt;
 hex:"0123456789ABCDEF";
 `$"~",raze flip (hex[v div 16];hex[v mod 16])
 };

/ Московская календарная дата события: не вычислять её из момента записи или имени файла.
/ Для текущей истории МОЕХ (с 2021 года) Москва = UTC+03:00. Проверка нижней границы
/ исключает молчаливое применение этого смещения к старым периодам с другой зоной.
marketDate:{[stamp]
 must[(type stamp) in -12 12h;"KDB-X: expected UTC timestamp"];
 must[not any null stamp;"KDB-X: null market timestamp"];
 must[all (stamp>=2020.12.31D21:00:00.000000000) and stamp<0Wp;"KDB-X: unsupported pre-2021 Moscow timestamp"];
 "d"$stamp+0D03:00:00.000000000
 };

/ Месяц раздела определяется по исходному UTC eventTimeColumn, а не по ingested_at.
marketMonth:{[stamp] "m"$marketDate stamp};

/ q month в API (2026.12m), имя каталога строго YYYY.MM без суффикса m.
monthName:{[mth]
 must[-13h=type mth;"KDB-X: partition month must be a month atom"];
 must[(not null mth) and (mth>=2021.01m) and mth<0Wm;"KDB-X: invalid partition month"];
 txt:string mth;
 if["m"=last txt;txt:-1 _ txt];
 must[7=count txt;"KDB-X: invalid month directory name"];
 `$txt
 };

/ Физический путь для одной таблицы. sec/month обязательны только для segmented.
/ Никаких .Q.par: штатная маршрутизация распределяет разделы, а нам необходим secid.
tableDir:{[vol;name;sec;mth]
 must[name in key definitions;"KDB-X: unknown table: ",string name];
 if[name in commonTables;:.Q.dd[dbDir vol;name]];
 .Q.dd[.Q.dd[.Q.dd[segmentDir vol;segmentName sec];monthName mth];name]
 };

/ Тип физического столбца: symbol -> enum домена sym (20h); текст -> anymap (77h).
/ Для пустого общего списка допускаем пустое нативное представление 0h, но совместимость
/ последующей дописи проверяется отдельно перед введением писателя (см. init.q).
/ Атрибут проверяем по реальному физическому вектору, а не по meta логической таблицы.
/ Сам атрибут не доказывает правильность группировки данных: это обязанность будущего писателя.
/ Функция возвращает только длину; ссылки на отображённый файл не удерживаются в реестре.
checkColumn:{[dir;col;expected;attrCol;attrKind]
 p:.Q.dd[dir;col];
 v:get p;
 ty:type v;
 n:count v;
 ok:$[expected=11h;ty=20h;expected=0h;(ty=77h) or (n=0) and ty=0h;expected=ty];
 must[ok;"KDB-X: physical column type mismatch: ",pathText p];
 if[expected=11h;must[symbolDomain=key v;"KDB-X: wrong enum domain: ",pathText p]];
 if[ty=77h;must[pathExists .Q.dd[dir;`$string[col],"#"];"KDB-X: missing anymap data file: ",pathText p]];
 if[col=attrCol;
  a:attr v;
  must[(a=attrKind) or ((n=0) and a=`);"KDB-X: attribute mismatch: ",pathText p]];
 if[col<>attrCol;must[`=attr v;"KDB-X: unexpected attribute: ",pathText p]];
 n
 };

/ Проверить .d, комплектность файлов, нативные типы, длину и требуемый атрибут.
/ Не загружаем всю таблицу в RAM: .d мал, каждый столбец проверяется отдельно через get.
/ Не считать длину первого столбца достаточной проверкой целостности таблицы.
checkTable:{[dir;name;emptyRequired]
 must[isDir dir;"KDB-X: table directory missing: ",pathText dir];
 d:definitions name;
 t:d[`template];
 cs:cols t;
 must[cs~get .Q.dd[dir;`.d];"KDB-X: .d mismatch: ",pathText dir];
 files:key dir;
 must[all cs in files;"KDB-X: missing physical columns: ",pathText dir];
 / Единственные допустимые вспомогательные файлы — # для составных текстовых столбцов.
 / ## с дополнительным доменом не нужны: nullableTextColumns не содержат symbol.
 extras:`$(string each d[`nullableTextColumns]),\:"#";
 must[all files in (`.d,cs,extras);"KDB-X: unexpected table files: ",pathText dir];
 / Сопоставление типов из шаблона, без второго реестра типов.
 ns:checkColumn[dir;;;d[`attributeColumn];d[`attributeKind]]'[cs;type each value flip t];
 must[1=count distinct ns;"KDB-X: unequal column lengths: ",pathText dir];
 if[emptyRequired;must[0=first ns;"KDB-X: expected empty table: ",pathText dir]];
 first ns
 };

/ Создание физического пустого шаблона. sym уже загружен из корневого файла (см. init.q).
/ .Q.en[::;...] использует домен в памяти, не переписывает sym для каждого пустого раздела.
/ Кодирование один раз на таблицу достаточно: новых значений в пустых векторах нет.
emptyPhysical:{[name]
 d:definitions name;
 t:.Q.en[::;d[`template]];
 / Пустой вектор уже упорядочен. Для него не вызываем xasc/.Q.dpft.
 / s# пробуем сохранить сразу; p# назначается при появлении фактических групп secid.
 / На пустом векторе нет групп, поэтому не создаём лишнюю поисковую структуру.
 if[`s=d[`attributeKind];:@[t;d[`attributeColumn];`s#]];
 t
 };

/ Подготовленные пустые физические таблицы переиспользуются при создании разделов.
/ При открытии нужен только сегментированный набор; при первой миграции — общий.
preparePhysical:{[names]
 .ptdb.physicalTemplates::names!emptyPhysical each names;
 1b
 };

/ Создаём файлы через нативный splayed set; 0 0 0i — без сжатия, не зависит от .z.zd.
/ Только новый каталог в staging; существующие таблицы никогда не перезаписываем.
createEmptyTable:{[dir;name]
 must[not pathExists dir;"KDB-X: refusing to overwrite table: ",pathText dir];
 must[name in key physicalTemplates;"KDB-X: physical template is not prepared"];
 (.Q.dd[dir;`],0 0 0i) set physicalTemplates name;
 checkTable[dir;name;1b];
 dir
 };

/ Восемь таблиц одного месяца создаются как неделимый комплект, в том числе пустые таблицы
/ неподходящего рынка. Это сохраняет единый логический набор без .Q.bv/.Q.bvi и .Q.chk.
checkPartDirs:{[part]
 must[isDir part;"KDB-X: partition directory missing: ",pathText part];
 must[(asc segmentedTables)~asc key part;"KDB-X: incomplete partition: ",pathText part];
 must[all isDir each .Q.dd[part;] each segmentedTables;"KDB-X: non-directory table in partition: ",pathText part];
 part
 };
createPartFiles:{[dir]
 must[not pathExists dir;"KDB-X: staging partition already exists: ",pathText dir];
 makeDir dir;
 createEmptyTable'[.Q.dd[dir;] each segmentedTables;segmentedTables];
 checkPartDirs dir
 };

/ В par.txt только абсолютные пути видимых сегментов. Скрытые/временные разделы сюда не входят.
/ Сегменты читаются с диска при открытии и регистрации нового инструмента, не при каждой записи.
registeredSegments:{[vol]
 p:parFile vol;
 if[not pathExists p;:`symbol$()];
 lines:read0 p;
 must[0<count lines;"KDB-X: empty par.txt is not used"];
 must[all 0<count each lines;"KDB-X: empty line in par.txt"];
 must[(count lines)=count distinct lines;"KDB-X: duplicate segment in par.txt"];
 hsym `$lines
 };

/ Проверяем, что нет сегментов вне par.txt (например, после сбоя между mv и публикацией par.txt).
/ Полностью записанный, но незарегистрированный сегмент не скрываем и не присоединяем автоматически.
checkSegments:{[vol]
 base:segmentDir vol;
 must[isDir base;"KDB-X: segment root missing"];
 roots:`symbol$.Q.dd[base;] each key base;
 listed:registeredSegments vol;
 must[(asc roots)~asc listed;"KDB-X: par.txt differs from physical segments; inspect recovery state"];
 must[all isDir each roots;"KDB-X: segment root contains a file"];
 listed
 };

/ par.txt публикуется после физической части. Записываем текст во временный файл на том же
/ томе, затем заменяем один файл rename/mv -T. Никогда не дописываем par.txt построчно.
writePar:{[vol;roots]
 must[0<count roots;"KDB-X: cannot publish an empty segment list"];
 p:parFile vol;
 tmp:.Q.dd[stageDir vol;`par.next];
 must[not pathExists tmp;"KDB-X: interrupted par.txt publication; inspect par.next"];
 tmp 0: pathText each roots;
 runOs ("mv";"-T";"--";pathText tmp;pathText p);
 must[(not pathExists tmp) and roots~registeredSegments vol;"KDB-X: par.txt publication failed"];
 p
 };

/ Создать часть для инструмента и месяца. Это операция хранения (НЕ миграция схемы).
/ Путь получен только из параметров, декларации и проверенного корня активной базы.
/ Уже существующая часть возвращается без переписи/сортировки/полной проверки столбцов.
/ При ошибке ready остаётся 0b: продолжать работу через этот API нельзя до проверки.
/ После успешной новой части вызвать .ptdb.refreshDb[] (можно один раз после группы).
ensurePart:{[sec;mth]
 must[ready;"KDB-X: database is not ready"];
 vol:activeVolume;
 / Проверяем имя инструмента и месяц, даже если на диске уже есть нужная часть.
 partName:monthName mth;
 seg:.Q.dd[segmentDir vol;segmentName sec];
 part:.Q.dd[seg;partName];
 newSegment:not pathExists seg;
 .ptdb.ready::0b;
 if[not newSegment;
  must[isDir seg;"KDB-X: segment path is not a directory"];
  must[seg in visibleSegments;"KDB-X: unregistered segment"];
  if[pathExists part;checkPartDirs part;.ptdb.ready::1b;:part]];
 .ptdb.topologyDirty::1b;
 staging:.Q.dd[stageDir vol;`newPart];
 must[not pathExists staging;"KDB-X: previous staging operation is incomplete"];
 if[newSegment;
  / Публикуем весь новый инструмент одним mv, затем регистрируем его в par.txt.
  roots:checkSegments vol;
  makeDir staging;
  createPartFiles .Q.dd[staging;partName];
  publishNew[staging;seg];
  writePar[vol;roots,enlist seg];
  .ptdb.visibleSegments::roots,enlist seg];
 if[not newSegment;
  / Новый месяц уже известного инструмента: атомарно публикуем каталог месяца целиком.
  createPartFiles staging;
  publishNew[staging;part]];
 checkPartDirs part;
 .ptdb.ready::1b;
 part
 };

/ Явная проверка физического состояния всей базы (после миграции/восстановления).
/ При обычном открытии достаточно контрольного состояния, корневых таблиц и топологии;
/ полный обход миллионов файлов не выполнять на каждом пакете или каждом обновлении.
checkCommon:{[db;emptyRequired]
 checkTable'[.Q.dd[db;] each commonTables;commonTables;(count commonTables)#emptyRequired];
 1b
 };
checkSegment:{[seg;deep]
 names:key seg;
 must[0<count names;"KDB-X: empty registered segment: ",pathText seg];
 ms:{"M"$string x} each names;
 must[all (not null ms) and (ms>=2021.01m) and ms<0Wm;"KDB-X: invalid partition month in segment: ",pathText seg];
 must[names~monthName each ms;"KDB-X: invalid month directory: ",pathText seg];
 / При обычном открытии проверяем последний месяц каждого инструмента полностью.
 selected:$[deep;names;enlist monthName max ms];
 {checkPartDirs x;checkTable'[.Q.dd[x;] each segmentedTables;segmentedTables;(count segmentedTables)#0b];1b} each .Q.dd[seg;] each selected;
 1b
 };
auditVolume:{[vol;deep]
 must[isDir dbDir vol;"KDB-X: database directory missing"];
 must[11h=type get symFile dbDir vol;"KDB-X: invalid root sym file"];
 checkCommon[dbDir vol;0b];
 roots:checkSegments vol;
 checkSegment'[roots;(count roots)#deep];
 1b
 };

\d .
