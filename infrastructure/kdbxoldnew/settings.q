/ Каталог уже должен существовать. Только отдельный том этой базы.
.cfg.root:$[count getenv `KDBX_DATA;getenv `KDBX_DATA;"/data"];
.cfg.graphs:enlist `base;
/ Метка статистики. Допустимы unknown, begin, stop. Календарь хранит [begin,stop).
.cfg.stamp:`unknown;
.cfg.revision:"clean-1.0";
.cfg.segmented:`moex_candles_1m`moex_candles_5m`moex_trade_stats_5m_stock`moex_trade_stats_5m_futures`moex_ob_stats_5m_stock`moex_ob_stats_5m_futures`moex_order_stats_5m_stock`moex_futoi_5m;
/ Бюджет полезной нагрузки по маршрутам. Резерв потока история не занимает.
/ Вектор значений в байтах. Сюда не входят рабочие векторы графов и файловый кэш.
.cfg.bufferBytes:16777216 4194304j;
.cfg.windowNs:20000000000j;
