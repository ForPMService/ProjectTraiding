namespace ProjectTraiding.Moex.HttpNew.Clients;

/// <summary>
/// Имена независимых подключений фабрики. Имена Options остаются отдельными значениями.
/// </summary>
internal static class MoexHttpClientNames
{
    internal const string History = "MoexHistory";
    internal const string Realtime = "MoexRealtime";
    internal const string CatalogIss = "MoexCatalogIss";
    internal const string CatalogApim = "MoexCatalogApim";
}
