/ Публичный интерфейс первого M1-инкремента. Вызывать только в manual-стенде.
/ Имена команд стабильны внутри комплекта. Внутренние .ptwrite/.ptlife не являются API.
/ Для боевого qIPC отдельная авторизация/разрешённый список будут подключены с .NET.
\d .ptapi
/ Запуск: параметры исполнения (словарь) и календарь каждого инструмента.
start:{[overrides;calendarBySec] .ptrun.start[overrides;calendarBySec]};
/ Историческая операция: scope=`mode`secids!(`append или `change;вектор символов).
beginHistory:{[scope] .ptrun.beginHistory scope};
offerHistory:{[table;rows] .ptrun.offerHistory[table;rows]};
finishHistory:{[] .ptrun.finishHistory[]};
abortHistory:{[] .ptrun.abortHistory[]};
/ Оперативный приём: только явное `final. Незакрытая свеча пока не поддержана.
offerRealtime:{[table;rows;closure] .ptrun.offerRealtime[table;rows;closure]};
/ Ручное обслуживание одной порции. Таймер вызывает тот же исполнитель.
flush:{[kind] .ptrun.flush kind};
step:{[] .ptrun.step[]};
/ Самостоятельные логические операции. pending — команда принята, но не завершена.
/ deleteRange: [from,to); внешний загрузчик предварительно исключает все запоздалые подачи.
deleteRange:{[series;fromTs;toTs] .ptrun.deleteRange[series;fromTs;toTs]};
clearFeatures:{[] .ptrun.clearFeatures[]};
recalculate:{[] .ptrun.recalculate[]};
resume:{[] .ptrun.resume[]};
/ Физическое recovery: новая manual-сессия, до открытия базы и start.
recover:{[vol]
 .ptdb.must[not .ptrun.active;"KDB-X: fresh session required for recovery"];
 if[.ptdb.pathExists .ptlife.mutationMarker vol;:.ptlife.recoverMutation vol];
 if[.ptdb.pathExists .ptlife.marker vol;:.ptlife.recover vol];
 fs:key .ptdb.stageDir vol;
 if[(count fs)=1;
  if[(first fs) in `appendPrepare.next`mutationMarker.next;
   .ptwrite.checkIsolated vol;
   .ptdb.checkVolume vol;
   .ptdb.must[`applied=.ptdb.readState[vol][`status];"KDB-X: schema not applied"];
   hdel .Q.dd[.ptdb.stageDir vol;first fs];
   .ptdb.openDb[vol;1b];
   :1b]];
 '"KDB-X: no supported physical marker; inspect staging"
 };
status:{[] .ptrun.status[]};
settings:{[] .ptrun.config};
plan:{[] .ptdb.describeCalcPlan[]};
stop:{[] .ptrun.stop[]};
\d .
