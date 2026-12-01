using Microsoft.Extensions.Options;
using ProjectTraiding.Moex.Loading;
using ProjectTraiding.Moex.HttpNew.Options;
using ProjectTraiding.Moex.Series;
using ProjectTraiding.Moex.StorageBase.ClickHouse;
using ProjectTraiding.Moex.StorageBase.Postgres;
using System;
using System.Collections.Generic;
using System.Text;

namespace ProjectTraiding.Moex.Infrastructure.DependencyInjection
{
    /// <summary>
    /// Регистрация всего контура исторической загрузки: исполнитель вставки, писатели по видам
    /// и карты столбцов, читатель и писатели задач, координатор и фоновый исполнитель.
    /// Вынесено из точки входа,
    /// чтобы та оставалась тонкой. Размер пачки берётся из настроек (ClickHouse:CandlesBatchSize).
    /// </summary>
    public static class MoexLoadingServiceCollectionExtensions
    {
        public static IServiceCollection AddMoexLoading(
            this IServiceCollection services,
            IConfiguration configuration)
        {
            int batchSize = configuration.GetValue<int>("ClickHouse:CandlesBatchSize", 10000);

            // Исполнитель вставки не хранит состояния: у него только клиент ClickHouse
            // и журнал, оба одиночки. Создавать его заново на каждое обращение незачем.
            services.AddSingleton<ClickHouseInsertExecutor>();
            services.AddTransient<MoexInstrumentWriter>();
            services.AddTransient<MoexInstrumentSyncLoader>();
            services.AddTransient<InstrumentClickHouseDataDeleter>();
            services.AddTransient<SeriesRangeDeleter>();
            services.AddTransient<InstrumentPostgresDataDeleter>();
            services.AddSingleton<InstrumentDeletionQueueReader>();
            services.AddTransient<InstrumentDeletionStatusReader>();
            services.AddTransient<InstrumentDeletionGuardReader>();
            services.AddTransient<InstrumentDeletionWriter>();
            services.AddTransient<ProjectTraiding.Moex.Deletion.InstrumentDataDeletionRunner>();
            services.AddTransient<FutoiSubjectReader>();
            services.AddTransient<ProjectTraiding.Moex.Loading.Planning.MoexLoadPlanner>();
            services.AddTransient<MoexPageReader>();

            services.AddScoped(sp => new SpecLoadHandler(
                sp.GetRequiredService<MoexPageReader>(),
                sp.GetRequiredService<SeriesRangeDeleter>(),
                sp.GetRequiredService<ClickHouseInsertExecutor>(),
                sp.GetRequiredService<ILogger<SpecLoadHandler>>(),
                batchSize));

            // Читатель и писатели задач, диспетчер и координатор.
            // Читатель задач состояния не хранит: у него только источник данных-одиночка.
            // Одиночкой он нужен фоновому исполнителю, который захватывает задачу до создания
            // области — пока очередь пуста, область не создаётся вовсе.
            services.AddSingleton<MoexLoadTaskReader>();
            services.AddTransient<MoexLoadTaskWriter>();
            services.AddTransient<LoadTaskCommandWriter>();
            services.AddScoped<LoadRunner>();

            // Фоновый исполнитель: интервал опроса и число дорожек — из настроек.
            services.AddHostedService(sp =>
            {
                MoexLoadingOptions loading = sp.GetRequiredService<IOptions<MoexLoadingOptions>>().Value;
                return new MoexLoadBackgroundService(
                    sp.GetRequiredService<IServiceScopeFactory>(),
                    sp.GetRequiredService<MoexLoadTaskReader>(),
                    sp.GetRequiredService<ILogger<MoexLoadBackgroundService>>(),
                    loading.TaskQueuePollInterval,
                    sp.GetRequiredService<IOptions<MoexHistoryOptions>>().Value.LoadWorkerConcurrency);
            });

            services.AddHostedService(sp =>
            {
                MoexLoadingOptions loading = sp.GetRequiredService<IOptions<MoexLoadingOptions>>().Value;
                return new ProjectTraiding.Moex.Deletion.InstrumentDeletionBackgroundService(
                    sp.GetRequiredService<IServiceScopeFactory>(),
                    sp.GetRequiredService<InstrumentDeletionQueueReader>(),
                    sp.GetRequiredService<ILogger<ProjectTraiding.Moex.Deletion.InstrumentDeletionBackgroundService>>(),
                    loading.TaskQueuePollInterval);
            });

            return services;
        }
    }
}
