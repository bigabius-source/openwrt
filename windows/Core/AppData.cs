using System.Text.Json.Serialization;

namespace Sulfat.Windows.Core;

public sealed class AppData
{
    public int SchemaVersion { get; set; } = 1;
    public List<SubscriptionSource> Subscriptions { get; set; } = [];
    public List<ServerProfile> Profiles { get; set; } = [];
    // Connection URIs explicitly removed by the user; subscription refreshes must not resurrect them.
    public List<string> ExcludedProfileUris { get; set; } = [];
    public string? SelectedProfileId { get; set; }
    public RoutingSettings Routing { get; set; } = new();
    public PsiphonSettings Psiphon { get; set; } = new();
}

public sealed class SubscriptionSource
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string Name { get; set; } = "";
    public string Url { get; set; } = "";
    public DateTimeOffset? LastUpdatedAt { get; set; }
    public int ProfileCount { get; set; }
}

public sealed class ServerProfile
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string Name { get; set; } = "";
    public string Protocol { get; set; } = "";
    public string ServerAddress { get; set; } = "";
    public int? ServerPort { get; set; }
    public string? SubscriptionId { get; set; }
    public string ConnectionUri { get; set; } = "";
}

public sealed class RoutingSettings
{
    [JsonConverter(typeof(JsonStringEnumConverter))]
    public RoutingMode Mode { get; set; } = RoutingMode.Global;

    public bool BypassPrivateNetworks { get; set; } = true;
}

public enum RoutingMode
{
    Global,
    RuleBased,
    Direct
}

public sealed class PsiphonSettings
{
    // Matches the OpenWrt edition: automatic fallback is enabled by default.
    public bool AutomaticFallbackEnabled { get; set; } = true;
    public string EgressRegion { get; set; } = "AUTO";
}
