using System.IO;
using System.Net.Http;
using System.Text;
using System.Text.Json;

namespace Sulfat.Windows.Core;

public sealed class SubscriptionImporter
{
    private const int MaxResponseBytes = 5 * 1024 * 1024;
    private static readonly HttpClient Http = new()
    {
        Timeout = TimeSpan.FromSeconds(30)
    };

    private static readonly HashSet<string> SupportedSchemes = new(StringComparer.OrdinalIgnoreCase)
    {
        "vless", "vmess", "trojan", "ss", "hysteria2", "hy2", "tuic", "socks", "socks5"
    };

    public async Task<SubscriptionRefreshResult> RefreshAsync(
        SubscriptionSource source,
        AppData data,
        CancellationToken cancellationToken = default)
    {
        using var request = new HttpRequestMessage(HttpMethod.Get, source.Url);
        request.Headers.UserAgent.ParseAdd("Sulfat-Windows/0.1");

        HttpResponseMessage response;
        try
        {
            response = await Http.SendAsync(
                request, HttpCompletionOption.ResponseHeadersRead, cancellationToken);
        }
        catch (HttpRequestException ex) when (ex.InnerException is not null)
        {
            throw new HttpRequestException(
                "Не удалось установить защищённое HTTPS-соединение с сервером подписки. " +
                "Проверьте дату и время Windows, доверие к сертификату сайта и доступность адреса. " +
                "Подробности: " + DescribeExceptionChain(ex),
                ex,
                ex.StatusCode);
        }

        using var responseToDispose = response;
        response.EnsureSuccessStatusCode();

        if (response.Content.Headers.ContentLength is > MaxResponseBytes)
            throw new InvalidDataException("Ответ подписки превышает допустимый размер 5 МБ.");

        await using var input = await response.Content.ReadAsStreamAsync(cancellationToken);
        using var buffer = new MemoryStream();
        var chunk = new byte[32 * 1024];
        int read;
        while ((read = await input.ReadAsync(chunk, cancellationToken)) > 0)
        {
            if (buffer.Length + read > MaxResponseBytes)
                throw new InvalidDataException("Ответ подписки превышает допустимый размер 5 МБ.");
            await buffer.WriteAsync(chunk.AsMemory(0, read), cancellationToken);
        }

        var raw = Encoding.UTF8.GetString(buffer.ToArray()).TrimStart('\uFEFF', '\u200B', '\r', '\n', ' ', '\t');
        var decoded = DecodeSubscription(raw);
        var parsed = ParseProfiles(decoded, source.Id);

        if (parsed.Count == 0)
            throw new InvalidDataException("В ответе не найдено поддерживаемых профилей (VLESS, VMess, Trojan, Shadowsocks, Hysteria2 или TUIC).");

        var excluded = new HashSet<string>(data.ExcludedProfileUris, StringComparer.Ordinal);
        var available = parsed.Where(x => !excluded.Contains(x.ConnectionUri)).ToList();

        data.Profiles.RemoveAll(x => string.Equals(x.SubscriptionId, source.Id, StringComparison.Ordinal));
        data.Profiles.AddRange(available);
        source.ProfileCount = available.Count;
        source.LastUpdatedAt = DateTimeOffset.Now;

        return new SubscriptionRefreshResult(available.Count, decoded.Length);
    }

    private static string DescribeExceptionChain(Exception exception)
    {
        var parts = new List<string>();
        for (var current = exception; current is not null; current = current.InnerException!)
        {
            if (!string.IsNullOrWhiteSpace(current.Message))
                parts.Add(current.GetType().Name + ": " + current.Message);
            if (current.InnerException is null) break;
        }
        return string.Join(" → ", parts);
    }

    private static string DecodeSubscription(string value)
    {
        if (ContainsSupportedLink(value))
            return value;

        var compact = new string(value.Where(c => !char.IsWhiteSpace(c)).ToArray())
            .Replace('-', '+').Replace('_', '/');
        compact = compact.PadRight(compact.Length + ((4 - compact.Length % 4) % 4), '=');

        try
        {
            var bytes = Convert.FromBase64String(compact);
            var decoded = new UTF8Encoding(false, true).GetString(bytes).TrimStart('\uFEFF', '\u200B');
            if (ContainsSupportedLink(decoded))
                return decoded;
        }
        catch (FormatException) { }
        catch (DecoderFallbackException) { }

        return value;
    }

    private static bool ContainsSupportedLink(string value) =>
        SupportedSchemes.Any(scheme => value.Contains(scheme + "://", StringComparison.OrdinalIgnoreCase));

    private static List<ServerProfile> ParseProfiles(string content, string subscriptionId)
    {
        var profiles = new List<ServerProfile>();
        foreach (var rawLine in content.Split(new[] { '\r', '\n' }, StringSplitOptions.RemoveEmptyEntries))
        {
            var line = rawLine.Trim();
            if (line.Length == 0 || line.StartsWith('#') || line.StartsWith("//", StringComparison.Ordinal))
                continue;

            if (line.StartsWith("vmess://", StringComparison.OrdinalIgnoreCase))
            {
                var vmess = ParseVmess(line, subscriptionId);
                if (vmess is not null) profiles.Add(vmess);
                continue;
            }

            if (!Uri.TryCreate(line, UriKind.Absolute, out var uri) || !SupportedSchemes.Contains(uri.Scheme))
                continue;

            var host = uri.Host;
            var port = uri.IsDefaultPort ? (int?)null : uri.Port;
            if (string.IsNullOrWhiteSpace(host))
                continue;

            var name = string.IsNullOrWhiteSpace(uri.Fragment)
                ? $"{host}{(port is null ? "" : ":" + port)}"
                : Uri.UnescapeDataString(uri.Fragment.TrimStart('#'));

            profiles.Add(new ServerProfile
            {
                Name = name,
                Protocol = uri.Scheme.Equals("hy2", StringComparison.OrdinalIgnoreCase) ? "hysteria2" : uri.Scheme.ToLowerInvariant(),
                ServerAddress = host,
                ServerPort = port,
                SubscriptionId = subscriptionId,
                ConnectionUri = line
            });
        }

        return profiles
            .GroupBy(x => x.ConnectionUri, StringComparer.Ordinal)
            .Select(x => x.First())
            .ToList();
    }

    private static ServerProfile? ParseVmess(string link, string subscriptionId)
    {
        var payload = link["vmess://".Length..].Trim();
        try
        {
            var normalized = payload.Replace('-', '+').Replace('_', '/');
            normalized = normalized.PadRight(normalized.Length + ((4 - normalized.Length % 4) % 4), '=');
            using var document = JsonDocument.Parse(Convert.FromBase64String(normalized));
            var root = document.RootElement;

            var host = ReadString(root, "add");
            if (string.IsNullOrWhiteSpace(host))
                return null;

            var portText = ReadString(root, "port");
            int? port = int.TryParse(portText, out var parsedPort) ? parsedPort : null;
            var name = ReadString(root, "ps");
            if (string.IsNullOrWhiteSpace(name)) name = host;

            return new ServerProfile
            {
                Name = name,
                Protocol = "vmess",
                ServerAddress = host,
                ServerPort = port,
                SubscriptionId = subscriptionId,
                ConnectionUri = link
            };
        }
        catch (Exception ex) when (ex is FormatException or JsonException or InvalidOperationException)
        {
            return null;
        }
    }

    private static string ReadString(JsonElement element, string property)
    {
        if (!element.TryGetProperty(property, out var value)) return "";
        return value.ValueKind switch
        {
            JsonValueKind.String => value.GetString() ?? "",
            JsonValueKind.Number => value.ToString(),
            _ => ""
        };
    }
}

public sealed record SubscriptionRefreshResult(int ProfileCount, int ContentLength);
