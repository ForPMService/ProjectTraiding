/ Календарь передаётся явно. Никаких обращений к MOEX.
require:{[ok;msg] if[not ok;'msg];1b};
prepareCalendar:{[cal]
 require[98h=type cal;"KDB-X: calendar must be a simple table"];
 require[`begin`trade_day`slot~cols cal;"KDB-X: calendar columns"];
 require[12 14 6h~type each value flip cal;"KDB-X: calendar types"];
 require[0<count cal;"KDB-X: empty calendar"];
 require[not any null cal[`begin];"KDB-X: null calendar timestamp"];
 require[not any null cal[`trade_day];"KDB-X: null trading day"];
 require[all (cal[`slot]>=0) and cal[`slot]<0Wi;"KDB-X: invalid slot"];
 starts:cal[`begin];
 require[all (1 _ starts)>-1 _ starts;"KDB-X: unordered calendar"];
 require[all 0=("j"$starts) mod 60000000000j;"KDB-X: unaligned calendar"];
 days:cal[`trade_day];
 require[all (1 _ days)>=-1 _ days;"KDB-X: unordered trading days"];
 dayRanks:(distinct days)?days;
 codes:(dayRanks*2147483648j)+"j"$cal[`slot];
 require[all (1 _ codes)>-1 _ codes;"KDB-X: repeated/unordered slot"];
 slots:asc distinct cal[`slot];
 `starts`dayRanks`slots`slotRanks`fingerprint!(`s#starts;dayRanks;slots;slots?cal[`slot];.Q.sha1 "c"$-8!cal)
 };
calendarPositions:{[starts;times]
 pos:starts bin times;
 require[all pos>=0;"KDB-X: calendar starts too late"];
 require[all times=starts pos;"KDB-X: candle absent from calendar"];
 pos
 };
/ Обратная карта активного M1: причинные окна/рекурсия не затрагивают префикс
/ при удалении строгого суффикса. Для хвоста/середины действует глобальная политика.
mapAffected:{[change]
 .ptdb.must[change[`scale]=`$"1m";"KDB-X: reverse map not implemented for scale"];
 globalClear:(change[`from]<=change[`oldest]) or change[`to]<=change[`newest];
 `globalClear`remainingM1!(globalClear;$[globalClear;`all;`none])
 };
export:`prepareCalendar`calendarPositions`mapAffected!(prepareCalendar;calendarPositions;mapAffected);
