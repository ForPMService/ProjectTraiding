using System.Globalization;
using Microsoft.Extensions.Options;
using ProjectTraiding.Moex.Options;

namespace ProjectTraiding.Moex.HttpNew.Options;

public static class MoexOptionsRegistration
{
    public static IServiceCollection AddMoexHttpNewOptions(
        this IServiceCollection services,
        IConfiguration configuration)
    {
        IConfigurationSection endpoints = configuration.GetSection("Moex:Http:Endpoints");
        IConfigurationSection limits = configuration.GetSection("Moex:Http:Limits");
        IConfigurationSection http = configuration.GetSection("Moex:Http");
        IConfigurationSection loading = configuration.GetSection("Moex:Loading");
        IConfigurationSection history = configuration.GetSection("Moex:History");
        IConfigurationSection realtime = configuration.GetSection("Moex:Realtime");
        IConfigurationSection httpDefaults = configuration.GetSection("Moex:Http:Defaults");
        IConfigurationSection seriesDefaults = configuration.GetSection("Moex:Realtime:Defaults");
        IConfigurationSection series = configuration.GetSection("Moex:Realtime:Series");

        services.AddOptions<MoexHttpEndpointsOptions>()
            .Configure(options =>
            {
                CheckHttpKeys(http);
                CheckEndpointKeys(endpoints);
                try
                {
                    endpoints.Bind(options, binder => binder.ErrorOnUnknownConfiguration = true);
                }
                catch (InvalidOperationException)
                {
                    throw new InvalidOperationException("Moex:Http:Endpoints contains an invalid or unknown setting.");
                }
                options.AlgKey = configuration["Moex:AlgKey"] ?? string.Empty;
            })
            .Validate(options => endpoints["IssBaseUrl"] is not null, "Moex:Http:Endpoints:IssBaseUrl is required.")
            .Validate(options => endpoints["ApimBaseUrl"] is not null, "Moex:Http:Endpoints:ApimBaseUrl is required.")
            .Validate(options => endpoints["CertificatesDirectory"] is not null, "Moex:Http:Endpoints:CertificatesDirectory is required.")
            .Validate(options => endpoints["CertificateRevocationPolicy"] is not null, "Moex:Http:Endpoints:CertificateRevocationPolicy is required.")
            .Validate(options => endpoints["AlgKey"] is null, "Moex:Http:Endpoints:AlgKey is not allowed; use Moex:AlgKey.")
            .Validate(options => IsHttps(options.IssBaseUrl), "Moex:Http:Endpoints:IssBaseUrl must be an absolute HTTPS URL.")
            .Validate(options => IsHttps(options.ApimBaseUrl), "Moex:Http:Endpoints:ApimBaseUrl must be an absolute HTTPS URL.")
            .Validate(options => !string.IsNullOrWhiteSpace(options.CertificatesDirectory), "Moex:Http:Endpoints:CertificatesDirectory must not be empty.")
            .Validate(options => Enum.IsDefined(options.CertificateRevocationPolicy), "Moex:Http:Endpoints:CertificateRevocationPolicy must be a defined value.")
            .ValidateOnStart();

        services.AddOptions<MoexHttpLimitsOptions>()
            .Configure(options =>
            {
                CheckLimitKeys(limits);
                try
                {
                    limits.Bind(options, binder => binder.ErrorOnUnknownConfiguration = true);
                }
                catch (InvalidOperationException)
                {
                    throw new InvalidOperationException("Moex:Http:Limits contains an invalid or unknown setting.");
                }
            })
            .Validate(options => limits["MaxRequestsPerSecond"] is not null, "Moex:Http:Limits:MaxRequestsPerSecond is required.")
            .Validate(options => limits["RateLimitQueueLimit"] is not null, "Moex:Http:Limits:RateLimitQueueLimit is required.")
            .Validate(options => options.MaxRequestsPerSecond is >= 1 and <= 10, "Moex:Http:Limits:MaxRequestsPerSecond must be between 1 and 10.")
            .Validate(options => options.RateLimitQueueLimit > 0, "Moex:Http:Limits:RateLimitQueueLimit must be positive.")
            .ValidateOnStart();

        services.AddOptions<MoexLoadingOptions>()
            .Configure(options =>
            {
                CheckLoadingKeys(loading);
                try
                {
                    loading.Bind(options, binder => binder.ErrorOnUnknownConfiguration = true);
                }
                catch (InvalidOperationException)
                {
                    throw new InvalidOperationException("Moex:Loading contains an invalid or unknown setting.");
                }
            })
            .Validate(options => loading["MaxPagesPerLoad"] is not null, "Moex:Loading:MaxPagesPerLoad is required.")
            .Validate(options => loading["TaskQueuePollInterval"] is not null, "Moex:Loading:TaskQueuePollInterval is required.")
            .Validate(options => options.MaxPagesPerLoad > 0, "Moex:Loading:MaxPagesPerLoad must be positive.")
            .Validate(options => options.TaskQueuePollInterval > TimeSpan.Zero, "Moex:Loading:TaskQueuePollInterval must be positive.")
            .ValidateOnStart();

        services.AddOptions<MoexHistoryOptions>()
            .Configure(options =>
            {
                CheckHistoryKeys(history);
                try
                {
                    history.Bind(options, binder => binder.ErrorOnUnknownConfiguration = true);
                }
                catch (InvalidOperationException)
                {
                    throw new InvalidOperationException("Moex:History contains an invalid or unknown setting.");
                }
            })
            .Validate(options => history["LoadWorkerConcurrency"] is not null, "Moex:History:LoadWorkerConcurrency is required.")
            .Validate(options => options.LoadWorkerConcurrency > 0, "Moex:History:LoadWorkerConcurrency must be positive.")
            .Validate<IOptionsMonitor<MoexHttpProfileOptions>>(
                (options, profiles) => options.LoadWorkerConcurrency <= profiles.Get("History").MaxConnectionsPerServer,
                "Moex:History:LoadWorkerConcurrency must not exceed Moex:Http:History:MaxConnectionsPerServer.")
            .ValidateOnStart();

        string[] seriesNames = ["trades", "orderbook", "candles", "tradestats", "obstats", "orderstats", "futoi", "mega_alerts", "hi2"];

        services.AddOptions<MoexRealtimeOptions>()
            .Configure(options =>
            {
                CheckRealtimeKeys(realtime, series, seriesNames);
                string? enabled = realtime["Enabled"];
                if (enabled is not null)
                {
                    if (!bool.TryParse(enabled, out bool parsed))
                        throw new InvalidOperationException("Moex:Realtime:Enabled must be a boolean.");
                    options.Enabled = parsed;
                }
            })
            .Validate(options => realtime["Enabled"] is not null, "Moex:Realtime:Enabled is required.")
            .ValidateOnStart();

        string[] profiles = ["History", "Realtime", "Catalog"];
        foreach (string profile in profiles)
        {
            IConfigurationSection profileSection = configuration.GetSection($"Moex:Http:{profile}");
            services.AddOptions<MoexHttpProfileOptions>(profile)
                .Configure(options =>
                {
                    CheckProfileKeys(httpDefaults, profile);
                    CheckProfileKeys(profileSection, profile);
                    try
                    {
                        httpDefaults.Bind(options, binder => binder.ErrorOnUnknownConfiguration = true);
                        profileSection.Bind(options, binder => binder.ErrorOnUnknownConfiguration = true);
                    }
                    catch (InvalidOperationException)
                    {
                        throw new InvalidOperationException($"Moex:Http:{profile} or Moex:Http:Defaults contains an invalid or unknown setting.");
                    }
                })
                .Validate(options => httpDefaults["MaxConnectionsPerServer"] is not null, $"Moex:Http:Defaults:MaxConnectionsPerServer is required for {profile}.")
                .Validate(options => httpDefaults["RateLimitAcquireTimeout"] is not null, $"Moex:Http:Defaults:RateLimitAcquireTimeout is required for {profile}.")
                .Validate(options => httpDefaults["AttemptTimeout"] is not null, $"Moex:Http:Defaults:AttemptTimeout is required for {profile}.")
                .Validate(options => httpDefaults["TotalRequestTimeout"] is not null, $"Moex:Http:Defaults:TotalRequestTimeout is required for {profile}.")
                .Validate(options => httpDefaults["BodyReadTimeout"] is not null, $"Moex:Http:Defaults:BodyReadTimeout is required for {profile}.")
                .Validate(options => httpDefaults["MaxRetryAttempts"] is not null, $"Moex:Http:Defaults:MaxRetryAttempts is required for {profile}.")
                .Validate(options => httpDefaults["RetryAfterMaxDelay"] is not null, $"Moex:Http:Defaults:RetryAfterMaxDelay is required for {profile}.")
                .Validate(options => options.MaxConnectionsPerServer > 0, $"Moex:Http:{profile}:MaxConnectionsPerServer must be positive.")
                .Validate(options => options.RateLimitAcquireTimeout > TimeSpan.Zero, $"Moex:Http:{profile}:RateLimitAcquireTimeout must be positive.")
                .Validate(options => options.AttemptTimeout > TimeSpan.Zero, $"Moex:Http:{profile}:AttemptTimeout must be positive.")
                .Validate(options => options.TotalRequestTimeout > TimeSpan.Zero, $"Moex:Http:{profile}:TotalRequestTimeout must be positive.")
                .Validate(options => options.BodyReadTimeout > TimeSpan.Zero, $"Moex:Http:{profile}:BodyReadTimeout must be positive.")
                .Validate(options => options.MaxRetryAttempts > 0, $"Moex:Http:{profile}:MaxRetryAttempts must be positive.")
                .Validate(options => options.RetryAfterMaxDelay > TimeSpan.Zero, $"Moex:Http:{profile}:RetryAfterMaxDelay must be positive.")
                .Validate(options => options.RateLimitAcquireTimeout <= options.AttemptTimeout,
                    $"Moex:Http:{profile}:RateLimitAcquireTimeout must not exceed AttemptTimeout.")
                .Validate(options => options.AttemptTimeout <= options.TotalRequestTimeout,
                    $"Moex:Http:{profile}:AttemptTimeout must not exceed TotalRequestTimeout.")
                .ValidateOnStart();
        }

        foreach (string seriesName in seriesNames)
        {
            IConfigurationSection seriesSection = series.GetSection(seriesName);
            services.AddOptions<MoexRealtimeSeriesOptions>(seriesName)
                .Configure(options =>
                {
                    CheckSeriesKeys(seriesDefaults, seriesName);
                    CheckSeriesKeys(seriesSection, seriesName);
                    try
                    {
                        seriesDefaults.Bind(options, binder => binder.ErrorOnUnknownConfiguration = true);
                        seriesSection.Bind(options, binder => binder.ErrorOnUnknownConfiguration = true);
                    }
                    catch (InvalidOperationException)
                    {
                        throw new InvalidOperationException($"Moex:Realtime:Series:{seriesName} or Moex:Realtime:Defaults contains an invalid or unknown setting.");
                    }
                })
                .Validate(options => seriesSection.Exists(), $"Moex:Realtime:Series:{seriesName} is required.")
                .Validate(options => seriesDefaults["PublicationDelay"] is not null, $"Moex:Realtime:Defaults:PublicationDelay is required for {seriesName}.")
                .Validate(options => seriesDefaults["RequestDelay"] is not null, $"Moex:Realtime:Defaults:RequestDelay is required for {seriesName}.")
                .Validate(options => seriesDefaults["InstrumentFetchTimeout"] is not null, $"Moex:Realtime:Defaults:InstrumentFetchTimeout is required for {seriesName}.")
                .Validate(options => seriesDefaults["DataRetryCount"] is not null, $"Moex:Realtime:Defaults:DataRetryCount is required for {seriesName}.")
                .Validate(options => seriesDefaults["DataRetryInterval"] is not null, $"Moex:Realtime:Defaults:DataRetryInterval is required for {seriesName}.")
                .Validate(options => options.UpdateInterval.HasValue != options.PublicationTimeMsk.HasValue,
                    $"Moex:Realtime:Series:{seriesName}: exactly one of UpdateInterval and PublicationTimeMsk is required.")
                .Validate(options => !options.UpdateInterval.HasValue || options.UpdateInterval.Value > TimeSpan.Zero,
                    $"Moex:Realtime:Series:{seriesName}:UpdateInterval must be positive.")
                .Validate(options => options.PublicationDelay >= TimeSpan.Zero,
                    $"Moex:Realtime:Series:{seriesName}:PublicationDelay must not be negative.")
                .Validate(options => options.RequestDelay >= TimeSpan.Zero,
                    $"Moex:Realtime:Series:{seriesName}:RequestDelay must not be negative.")
                .Validate(options => options.InstrumentFetchTimeout > TimeSpan.Zero,
                    $"Moex:Realtime:Series:{seriesName}:InstrumentFetchTimeout must be positive.")
                .Validate(options => options.DataRetryCount >= 0,
                    $"Moex:Realtime:Series:{seriesName}:DataRetryCount must not be negative.")
                .Validate(options => options.DataRetryInterval >= TimeSpan.Zero
                    && (options.DataRetryCount == 0 || options.DataRetryInterval > TimeSpan.Zero),
                    $"Moex:Realtime:Series:{seriesName}:DataRetryInterval must be nonnegative and positive when DataRetryCount is positive.")
                .ValidateOnStart();
        }

        return services;
    }

    private static bool IsHttps(string value)
    {
        return Uri.TryCreate(value, UriKind.Absolute, out Uri? uri) && uri.Scheme == Uri.UriSchemeHttps;
    }

    private static void CheckEndpointKeys(IConfigurationSection section)
    {
        foreach (IConfigurationSection child in section.GetChildren())
        {
            CheckLeaf(child, "Endpoints");
            switch (child.Key.ToUpperInvariant())
            {
                case "ISSBASEURL":
                case "APIMBASEURL":
                case "CERTIFICATESDIRECTORY":
                    break;
                case "CERTIFICATEREVOCATIONPOLICY":
                    if (child.Value is string value && !Enum.TryParse<MoexRevocationPolicy>(value, true, out _))
                        throw new InvalidOperationException($"{child.Path} must be a revocation policy.");
                    break;
                default:
                    throw new InvalidOperationException($"{child.Path} is not an allowed setting.");
            }
        }
    }

    private static void CheckHttpKeys(IConfigurationSection section)
    {
        foreach (IConfigurationSection child in section.GetChildren())
        {
            if (!child.Key.Equals("Endpoints", StringComparison.OrdinalIgnoreCase)
                && !child.Key.Equals("Limits", StringComparison.OrdinalIgnoreCase)
                && !child.Key.Equals("Defaults", StringComparison.OrdinalIgnoreCase)
                && !child.Key.Equals("History", StringComparison.OrdinalIgnoreCase)
                && !child.Key.Equals("Realtime", StringComparison.OrdinalIgnoreCase)
                && !child.Key.Equals("Catalog", StringComparison.OrdinalIgnoreCase))
                throw new InvalidOperationException($"{child.Path} is not an allowed HTTP settings section.");
        }
    }

    private static void CheckLimitKeys(IConfigurationSection section)
    {
        foreach (IConfigurationSection child in section.GetChildren())
        {
            CheckLeaf(child, "Limits");
            switch (child.Key.ToUpperInvariant())
            {
                case "MAXREQUESTSPERSECOND":
                case "RATELIMITQUEUELIMIT":
                    CheckInteger(child, "Limits");
                    break;
                default:
                    throw new InvalidOperationException($"{child.Path} is not an allowed setting.");
            }
        }
    }

    private static void CheckLoadingKeys(IConfigurationSection section)
    {
        foreach (IConfigurationSection child in section.GetChildren())
        {
            CheckLeaf(child, "Loading");
            switch (child.Key.ToUpperInvariant())
            {
                case "MAXPAGESPERLOAD":
                    CheckInteger(child, "Loading");
                    break;
                case "TASKQUEUEPOLLINTERVAL":
                    CheckDuration(child, "Loading");
                    break;
                default:
                    throw new InvalidOperationException($"{child.Path} is not an allowed setting.");
            }
        }
    }

    private static void CheckHistoryKeys(IConfigurationSection section)
    {
        foreach (IConfigurationSection child in section.GetChildren())
        {
            CheckLeaf(child, "History");
            if (!child.Key.Equals("LoadWorkerConcurrency", StringComparison.OrdinalIgnoreCase))
                throw new InvalidOperationException($"{child.Path} is not an allowed setting.");
            CheckInteger(child, "History");
        }
    }

    private static void CheckProfileKeys(IConfigurationSection section, string profile)
    {
        foreach (IConfigurationSection child in section.GetChildren())
        {
            CheckLeaf(child, profile);
            switch (child.Key.ToUpperInvariant())
            {
                case "MAXCONNECTIONSPERSERVER":
                case "MAXRETRYATTEMPTS":
                    CheckInteger(child, profile);
                    break;
                case "RATELIMITACQUIRETIMEOUT":
                case "ATTEMPTTIMEOUT":
                case "TOTALREQUESTTIMEOUT":
                case "BODYREADTIMEOUT":
                case "RETRYAFTERMAXDELAY":
                    CheckDuration(child, profile);
                    break;
                default:
                    throw new InvalidOperationException($"{child.Path} is not an allowed setting for profile {profile}.");
            }
        }
    }

    private static void CheckSeriesKeys(IConfigurationSection section, string seriesName)
    {
        foreach (IConfigurationSection child in section.GetChildren())
        {
            CheckLeaf(child, seriesName);
            switch (child.Key.ToUpperInvariant())
            {
                case "UPDATEINTERVAL":
                case "PUBLICATIONDELAY":
                case "REQUESTDELAY":
                case "INSTRUMENTFETCHTIMEOUT":
                case "DATARETRYINTERVAL":
                    CheckDuration(child, seriesName);
                    break;
                case "DATARETRYCOUNT":
                    CheckInteger(child, seriesName);
                    break;
                case "PUBLICATIONTIMEMSK":
                    if (child.Value is string value && !TimeOnly.TryParse(value, CultureInfo.InvariantCulture, DateTimeStyles.None, out _))
                        throw new InvalidOperationException($"{child.Path} must be a time of day for series {seriesName}.");
                    break;
                default:
                    throw new InvalidOperationException($"{child.Path} is not an allowed setting for series {seriesName}.");
            }
        }
    }

    private static void CheckRealtimeKeys(IConfigurationSection realtime, IConfigurationSection series, string[] seriesNames)
    {
        foreach (IConfigurationSection child in realtime.GetChildren())
        {
            if (child.Key.Equals("Enabled", StringComparison.OrdinalIgnoreCase))
                CheckLeaf(child, "Realtime");
            else if (!child.Key.Equals("Defaults", StringComparison.OrdinalIgnoreCase)
                && !child.Key.Equals("Series", StringComparison.OrdinalIgnoreCase))
                throw new InvalidOperationException($"{child.Path} is not an allowed setting.");
        }

        foreach (IConfigurationSection child in series.GetChildren())
        {
            bool known = false;
            foreach (string seriesName in seriesNames)
            {
                if (child.Key.Equals(seriesName, StringComparison.OrdinalIgnoreCase))
                {
                    known = true;
                    break;
                }
            }
            if (!known)
                throw new InvalidOperationException($"{child.Path} is not an allowed series.");
        }
    }

    private static void CheckLeaf(IConfigurationSection section, string context)
    {
        foreach (IConfigurationSection child in section.GetChildren())
            throw new InvalidOperationException($"{child.Path} is not an allowed setting for {context}.");
    }

    private static void CheckInteger(IConfigurationSection section, string context)
    {
        if (section.Value is string value && !int.TryParse(value, NumberStyles.Integer, CultureInfo.InvariantCulture, out _))
            throw new InvalidOperationException($"{section.Path} must be an integer for {context}.");
    }

    private static void CheckDuration(IConfigurationSection section, string context)
    {
        if (section.Value is string value && !TimeSpan.TryParse(value, CultureInfo.InvariantCulture, out _))
            throw new InvalidOperationException($"{section.Path} must be a duration for {context}.");
    }
}
