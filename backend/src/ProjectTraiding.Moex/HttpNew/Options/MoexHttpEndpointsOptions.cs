using ProjectTraiding.Moex.Options;

namespace ProjectTraiding.Moex.HttpNew.Options;

/// <summary>
/// Параметры адресов и сертификатов нового контура из Moex:Http:Endpoints. Ключ APIM берётся из существующего Moex:AlgKey.
/// </summary>
public sealed class MoexHttpEndpointsOptions
{
    /// <summary>
    /// Абсолютный HTTPS-адрес публичного ISS; токен для него не требуется.
    /// </summary>
    public string IssBaseUrl { get; set; } = string.Empty;
    /// <summary>
    /// Абсолютный HTTPS-адрес авторизованного APIM.
    /// </summary>
    public string ApimBaseUrl { get; set; } = string.Empty;
    /// <summary>
    /// Непустой каталог доверенных сертификатов MOEX относительно каталога приложения.
    /// </summary>
    public string CertificatesDirectory { get; set; } = string.Empty;
    /// <summary>
    /// Политика проверки отзыва сертификатов из существующего перечисления MoexRevocationPolicy.
    /// </summary>
    public MoexRevocationPolicy CertificateRevocationPolicy { get; set; }
    /// <summary>
    /// Токен APIM из существующего Moex:AlgKey. Пустое значение не мешает публичному ISS и не обеспечивает доступ к APIM; токен нельзя журналировать.
    /// </summary>
    public string AlgKey { get; set; } = string.Empty;
}
