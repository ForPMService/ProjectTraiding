using ProjectTraiding.Moex.Options;

namespace ProjectTraiding.Moex.HttpNew.Options;

public sealed class MoexHttpEndpointsOptions
{
    public string IssBaseUrl { get; set; } = string.Empty;
    public string ApimBaseUrl { get; set; } = string.Empty;
    public string CertificatesDirectory { get; set; } = string.Empty;
    public MoexRevocationPolicy CertificateRevocationPolicy { get; set; }
    public string AlgKey { get; set; } = string.Empty;
}
