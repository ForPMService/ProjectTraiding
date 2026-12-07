using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Options;
using ProjectTraiding.Moex.Options;
using ProjectTraiding.Moex.Realtime.Receiver;
using ProjectTraiding.Moex.StorageBase.ClickHouse;
using ProjectTraiding.Moex.StorageBase.Postgres;

namespace ProjectTraiding.Moex.Infrastructure.DependencyInjection
{
    /// <summary>
    /// Регистрация включаемого контура реального времени: читатель инструментов,
    /// писатели курсора и ClickHouse, а также независимые фоновые службы
    /// сделок, стакана и свечей.
    /// </summary>
    public static class MoexRealtimeReceiverServiceCollectionExtensions
    {
        public static IServiceCollection AddMoexRealtimeReceiver(
            this IServiceCollection services,
            IConfiguration configuration)
        {
            // Писатель подписок регистрируется безусловно: операторские команды включения
            // и отключения работают и при выключенном приёмнике.
            services.AddTransient<RealtimeSubscriptionWriter>();

            if (!configuration.GetValue<bool>("Moex:Realtime:Enabled"))
                return services;

            services.AddSingleton<MoexReceiverInstrumentReader>();
            services.AddSingleton<StreamCursorWriter>();
            int candlesBatchSize = configuration.GetValue<int>(
                "ClickHouse:CandlesBatchSize", 10_000);

            /* Временно отключено по решению от 07.12.2026. Реализацию не удалять. Вернуться к оценке применимости на этапе разработки торговых признаков.
            services.AddHostedService(sp =>
            {
                MoexRealtimeOptions opt = sp.GetRequiredService<IOptions<MoexRealtimeOptions>>().Value;
                MoexRealtimeSeriesOptions series = sp.GetRequiredService<IOptionsMonitor<MoexRealtimeSeriesOptions>>().Get("trades");
                return new TradesReceiverService(
                    sp.GetRequiredService<IServiceScopeFactory>(),
                    sp.GetRequiredService<ILogger<TradesReceiverService>>(),
                    series, opt.RealtimeStalePollIntervals);
            });

            services.AddHostedService(sp =>
            {
                MoexRealtimeOptions opt = sp.GetRequiredService<IOptions<MoexRealtimeOptions>>().Value;
                MoexRealtimeSeriesOptions series = sp.GetRequiredService<IOptionsMonitor<MoexRealtimeSeriesOptions>>().Get("orderbook");
                return new OrderbookReceiverService(
                    sp.GetRequiredService<IServiceScopeFactory>(),
                    sp.GetRequiredService<ILogger<OrderbookReceiverService>>(),
                    series, opt.RealtimeStalePollIntervals);
            });
            */

            services.AddHostedService(sp =>
            {
                MoexRealtimeOptions opt = sp.GetRequiredService<IOptions<MoexRealtimeOptions>>().Value;
                MoexRealtimeSeriesOptions series = sp.GetRequiredService<IOptionsMonitor<MoexRealtimeSeriesOptions>>().Get("candles");
                return new CandlesReceiverService(
                    sp.GetRequiredService<IServiceScopeFactory>(),
                    sp.GetRequiredService<ILogger<CandlesReceiverService>>(),
                    series, opt.RealtimeStalePollIntervals,
                    candlesBatchSize);
            });

            return services;
        }
    }
}
