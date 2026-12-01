using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.DependencyInjection.Extensions;
using Microsoft.Extensions.Options;
using ProjectTraiding.Moex.HttpNew.Options;
using ProjectTraiding.Moex.Realtime.CurrentDay;
using ProjectTraiding.Moex.Series;
using ProjectTraiding.Moex.StorageBase.ClickHouse;
using ProjectTraiding.Moex.StorageBase.Postgres;

namespace ProjectTraiding.Moex.Infrastructure.DependencyInjection;

public static class MoexAlgopackCurrentDayServiceCollectionExtensions
{
    public static IServiceCollection AddMoexAlgopackCurrentDay(
        this IServiceCollection services,
        IConfiguration configuration)
    {
        if (!configuration.GetValue<bool>("Moex:Realtime:Enabled"))
            return services;

        services.TryAddSingleton<MoexReceiverInstrumentReader>();
        services.TryAddSingleton<StreamCursorWriter>();
        int batchSize = configuration.GetValue<int>("ClickHouse:CandlesBatchSize", 10000);
        services.AddHostedService(sp => new AlgopackCurrentDayService(
            sp.GetRequiredService<MoexReceiverInstrumentReader>(),
            sp.GetRequiredService<MoexPageReader>(),
            sp.GetRequiredService<ClickHouseInsertExecutor>(),
            sp.GetRequiredService<StreamCursorWriter>(),
            sp.GetRequiredService<FutoiSubjectReader>(),
            batchSize,
            sp.GetRequiredService<IOptionsMonitor<MoexRealtimeSeriesOptions>>(),
            sp.GetRequiredService<ILogger<AlgopackCurrentDayService>>()));

        return services;
    }
}
