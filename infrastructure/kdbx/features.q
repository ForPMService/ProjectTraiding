/ ProjectTraiding: минутные признаки; без файловых операций и глобального состояния.
/ Календарь передаётся явно: UTC begin, торговая дата, сопоставимый код слота.
\d .ptcalc

minuteSource:{[]
 d:.ptdb.definitions[`moex_candles_1m];
 t:d[`template];
 flip (d[`sourceColumnCount]#cols t)#flip t
 };

minuteState:{[]
 `atr`warm`recent!(0n;`float$();([] begin:`timestamp$();close:`float$();volume:`float$()))
 };

/ Временные индексы должны соответствовать точным ожидаемым минутам, не ближайшим.
calendarPositions:{[starts;times]
 pos:starts bin times;
 .ptdb.must[all pos>=0;"KDB-X: calendar starts too late"];
 .ptdb.must[all times=(starts pos);"KDB-X: candle absent from expected calendar"];
 pos
 };

/ Календарь проверяется и компилируется один раз, а не для каждой свечи.
/ Код слота — не номер наблюдения, а стабильный идентификатор сопоставимой фазы.
/ Для данного торгового дня коды должны возрастать хронологически и быть уникальны.
prepareCalendar:{[cal]
 .ptdb.must[98h=type cal;"KDB-X: calendar must be a simple table"];
 .ptdb.must[`begin`trade_day`slot~cols cal;"KDB-X: calendar columns begin trade_day slot required"];
 .ptdb.must[12 14 6h~type each value flip cal;"KDB-X: calendar types timestamp date int required"];
 .ptdb.must[0<count cal;"KDB-X: empty calendar"];
 .ptdb.must[not any null cal[`begin];"KDB-X: null calendar timestamp"];
 .ptdb.must[not any null cal[`trade_day];"KDB-X: null trading day"];
 .ptdb.must[all (cal[`slot]>=0) and cal[`slot]<0Wi;"KDB-X: invalid calendar slot"];
 starts:cal[`begin];
 .ptdb.must[all (1 _ starts)>-1 _ starts;"KDB-X: calendar must be strictly ordered"];
 .ptdb.must[all 0=("j"$starts) mod 60000000000j;"KDB-X: unaligned calendar minute"];
 days:cal[`trade_day];
 .ptdb.must[all (1 _ days)>=-1 _ days;"KDB-X: trading day order"];
 dayRanks:(distinct days)?days;
 codes:(dayRanks*2147483648j)+"j"$cal[`slot];
 .ptdb.must[all (1 _ codes)>-1 _ codes;"KDB-X: repeated or unordered session slot"];
 `starts`rank`codes!(`s#starts;dayRanks;`s#codes)
 };

/ Получение объёма строго по ключу день+слот. Отсутствие не заменяется нулём.
slotVolume:{[codes;vol;target]
 pos:codes bin target;
 r:vol pos;
 r[where (pos<0) or not target=(codes pos)]:0n;
 r
 };

/ 20 предыдущих торговых дней без текущего. Пропущенный слот не заменяется более ранним.
/ Временный массив ограничен 20*число новых строк (не длиной всей истории).
relativeVolume20:{[codes;vol;target;current]
 shifts:2147483648j*1+til 20;
 targets:raze target -/: shifts;
 refs:.ptcalc.slotVolume[codes;vol;targets];
 windows:flip (count target) cut refs;
 den:med each windows;
 valid:{all not null x} each windows;
 den[where not valid]:0n;
 .ptcalc.safeDivide[current;den]
 };

/ Ценовые признаки и рекурсивное состояние. Отдельная функция удерживает
/ число локальных переменных ниже ограничения q (24).
priceFeatures:{[ctx;rows]
 n:count rows;
 old:ctx[`recent];
 c:"f"$rows[`close];
 pc:(last old[`close]),-1 _ c;
 tr:trueRange["f"$rows[`high];"f"$rows[`low];pc];
 wr:wilder14[ctx[`atr];ctx[`warm];tr];
 atr:wr 0;
 ret:log c%pc;
 ret[where not (c>0f) and pc>0f]:0n;
 nr:safeDivide[ret;safeDivide[atr;abs c]];
 shock:safeDivide[tr;atr];
 tail:(neg[20&count old]#old[`close]),c;
 er:neg[n]#efficiency20 tail;
 (nr;shock;er;wr 1;wr 2)
 };

/ Все 5 признаков. Вход — завершённые свечи одного инструмента, по времени.
/ ctx соответствует предыдущей ЗАПИСАННОЙ порции. Возвращаем таблицу и
/ кандидат состояния; ничего не закрепляем.
minuteFeatures:{[ctx;cal;rows]
 n:count rows;
 .ptdb.must[n>0;"KDB-X: empty calculation batch"];
 old:ctx[`recent];
 .ptdb.must[all (1 _ rows[`begin])>-1 _ rows[`begin];"KDB-X: unordered calculation batch"];
 if[0<count old;.ptdb.must[(first rows[`begin])>last old[`begin];"KDB-X: calculation requires continuation"]];
 price:priceFeatures[ctx;rows];
 new:([] begin:rows[`begin];close:"f"$rows[`close];volume:"f"$rows[`volume]);
 recent:old,new;
 p:calendarPositions[cal[`starts];recent[`begin]];
 ranks:cal[`rank] p;
 codes:cal[`codes] p;
 rvol:relativeVolume20[`s#codes;recent[`volume];neg[n]#codes;new[`volume]];
 / Приведение к float ДО арифметики: xprev заполняет начало NULL.
 tailpos:"f"$neg[n+(13&count old)]#p;
 span:1f+tailpos-13 xprev tailpos;
 miss:neg[n]#safeDivide[span-14f;span];
 vals:(price 0;price 1;rvol;price 2;miss);
 vals:{"e"$x} each vals;
 fields:`atr_normalized_log_return_1`true_range_to_atr_14`relative_volume_at_time_20d`kaufman_efficiency_ratio_20`missing_minute_share_14;
 d:.ptdb.definitions[`moex_candles_1m];
 .ptdb.must[fields~(d[`sourceColumnCount] _ cols d[`template]);"KDB-X: minute feature schema changed"];
 out:flip (flip rows),fields!vals;
 / Удерживаем 20 предыдущих торговых дней + текущий и не менее 20 наблюдений.
 keep:(ranks>=((last ranks)-20)) or (til count recent)>=(count recent)-20;
 nextctx:`atr`warm`recent!(price 3;price 4;recent[where keep]);
 (out;nextctx)
 };

\d .
