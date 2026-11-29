using ProjectTraiding.Moex.Options;
using System;
using System.Collections.Generic;
using System.IO;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;

namespace ProjectTraiding.Moex.HttpNew.Clients;

/// <summary>
/// Единственный владелец сертификатов нового HTTP-контура. Загруженные сертификаты
/// живут до остановки DI-контейнера; каждая APIM-цепочка получает собственную политику.
/// </summary>
internal sealed class MoexCertificateTrust : IDisposable
{
    private static readonly string[] ExpectedRootHashes =
    [
        // Russian Trusted Root CA, 02.03.2022 — 28.02.2032.
        "D26D2D0231B7C39F92CC738512BA54103519E4405D68B5BD703E9788CA8ECF31",
    ];

    private static readonly string[] ExpectedIntermediateHashes =
    [
        // Russian Trusted Sub CA, 15.07.2024 — 19.07.2029.
        "2155785036C900DBB5F1BB2A1569C80C55595BD6BF94867A29BBDDBC7D88A3F2",
    ];

    private readonly X509Certificate2Collection _roots = [];
    private readonly X509Certificate2Collection _intermediates = [];
    private readonly MoexRevocationPolicy _revocationPolicy;
    private bool _disposed;

    /// <summary>
    /// Загружает и проверяет оба комплекта до того, как новый APIM-конвейер сможет
    /// отправить запрос. При частичной ошибке освобождает уже загруженные сертификаты.
    /// </summary>
    internal MoexCertificateTrust(
        string certificatesDirectory,
        MoexRevocationPolicy revocationPolicy)
    {
        _revocationPolicy = revocationPolicy;

        try
        {
            LoadCertificateSet(certificatesDirectory, "Roots", ExpectedRootHashes, _roots);
            LoadCertificateSet(
                certificatesDirectory,
                "Intermediates",
                ExpectedIntermediateHashes,
                _intermediates);
        }
        catch
        {
            DisposeCertificates(_roots);
            DisposeCertificates(_intermediates);
            throw;
        }
    }

    /// <summary>
    /// Создаёт отдельную изменяемую цепочку для конкретного SocketsHttpHandler;
    /// корни и промежуточные сертификаты остаются во владении этого singleton.
    /// </summary>
    internal X509ChainPolicy CreateChainPolicy()
    {
        ObjectDisposedException.ThrowIf(_disposed, this);

        X509ChainPolicy policy = new()
        {
            TrustMode = X509ChainTrustMode.CustomRootTrust,
        };
        policy.CustomTrustStore.AddRange(_roots);
        policy.ExtraStore.AddRange(_intermediates);
        ApplyRevocationPolicy(policy, _revocationPolicy);
        return policy;
    }

    public void Dispose()
    {
        if (_disposed)
            return;

        _disposed = true;
        DisposeCertificates(_roots);
        DisposeCertificates(_intermediates);
    }

    /// <summary>
    /// Сверяет набор как множество: повторный файл, неизвестный сертификат или
    /// отсутствующий ожидаемый сертификат останавливает загрузку APIM-доверия.
    /// </summary>
    private static void LoadCertificateSet(
        string certificatesDirectory,
        string subdirectory,
        string[] expectedHashes,
        X509Certificate2Collection certificates)
    {
        string directory = Path.Combine(certificatesDirectory, subdirectory);
        if (!Directory.Exists(directory))
        {
            throw new InvalidOperationException(
                $"Каталог сертификатов не найден: {directory}. " +
                "Проверьте запись Content в файле проекта ProjectTraiding.Moex.");
        }

        HashSet<string> actualHashes = new(StringComparer.OrdinalIgnoreCase);
        foreach (string file in Directory.GetFiles(directory, "*.cer"))
        {
            byte[] bytes = File.ReadAllBytes(file);
            X509Certificate2 certificate = bytes.AsSpan().StartsWith("-----BEGIN"u8)
                ? X509Certificate2.CreateFromPem(File.ReadAllText(file))
                : X509CertificateLoader.LoadCertificate(bytes);

            try
            {
                string hash = Convert.ToHexString(
                    certificate.GetCertHash(HashAlgorithmName.SHA256));
                if (!actualHashes.Add(hash))
                {
                    throw new InvalidOperationException(
                        $"Дубликат сертификата в каталоге {directory}: " +
                        $"{Path.GetFileName(file)}, отпечаток {hash}.");
                }

                certificates.Add(certificate);
            }
            catch
            {
                certificate.Dispose();
                throw;
            }
        }

        HashSet<string> expected = new(expectedHashes, StringComparer.OrdinalIgnoreCase);
        if (!actualHashes.SetEquals(expected))
        {
            string missing = string.Join(", ", expected.Except(actualHashes));
            string extra = string.Join(", ", actualHashes.Except(expected));
            throw new InvalidOperationException(
                $"Состав сертификатов в каталоге {directory} не совпадает с ожидаемым. " +
                $"Отсутствуют: [{missing}]. Не ожидались: [{extra}].");
        }
    }

    /// <summary>Применяет выбранный владельцем настройки режим проверки отзыва.</summary>
    private static void ApplyRevocationPolicy(
        X509ChainPolicy policy,
        MoexRevocationPolicy mode)
    {
        switch (mode)
        {
            case MoexRevocationPolicy.Off:
                policy.RevocationMode = X509RevocationMode.NoCheck;
                policy.VerificationFlags = X509VerificationFlags.NoFlag;
                break;

            case MoexRevocationPolicy.SoftFail:
                policy.RevocationMode = X509RevocationMode.Online;
                policy.VerificationFlags = X509VerificationFlags.IgnoreEndRevocationUnknown
                    | X509VerificationFlags.IgnoreCertificateAuthorityRevocationUnknown;
                break;

            case MoexRevocationPolicy.Strict:
                policy.RevocationMode = X509RevocationMode.Online;
                policy.VerificationFlags = X509VerificationFlags.NoFlag;
                break;

            default:
                throw new InvalidOperationException(
                    $"Неизвестный режим проверки отзыва: {mode}.");
        }
    }

    private static void DisposeCertificates(X509Certificate2Collection certificates)
    {
        foreach (X509Certificate2 certificate in certificates)
            certificate.Dispose();

        certificates.Clear();
    }
}
