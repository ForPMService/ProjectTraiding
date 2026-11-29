using ProjectTraiding.Moex.Clients;
using ProjectTraiding.Moex.Infrastructure.Telemetry;

namespace ProjectTraiding.Moex.HttpNew.Clients;

/// <summary>
/// Имена независимых подключений фабрики. Имена Options остаются отдельными значениями.
/// </summary>
public static class MoexHttpClientNames
{
    public const string History = "MoexHistory";
    public const string Realtime = "MoexRealtime";
    public const string CatalogIss = "MoexCatalogIss";
    public const string CatalogApim = "MoexCatalogApim";

    internal static (string Profile, bool IsApim, string Flow, string Source) GetConfiguration(
        string clientName) => clientName switch
    {
        History => ("History", true, MoexFlows.History, MoexLogSources.Algopack),
        Realtime => ("Realtime", true, MoexFlows.Realtime, MoexLogSources.RealtimeRest),
        CatalogIss => ("Catalog", false, MoexFlows.History, MoexLogSources.Iss),
        CatalogApim => ("Catalog", true, MoexFlows.History, MoexLogSources.Algopack),
        _ => throw new ArgumentOutOfRangeException(
            nameof(clientName), clientName, "Unknown MOEX HTTP client name."),
    };
}
