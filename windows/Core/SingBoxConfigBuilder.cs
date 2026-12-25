using System.IO;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Sulfat.Windows.Core;

/// <summary>
/// Converts a single imported connection URI into a sing-box outbound.
/// This deliberately does not create inbounds or system routing; those belong
/// to the later Windows tunnel lifecycle implementation.
/// </summary>
public sealed class SingBoxConfigBuilder
{
    public JsonObject BuildOutbound(ServerProfile profile)
    {
        ArgumentNullException.ThrowIfNull(profile);
        if (string.IsNullOrWhiteSpace(profile.ConnectionUri))
            throw new InvalidDataException("У профиля отсутствует исходная ссылка подключения.");

        if (profile.Protocol.Equals("vmess", StringComparison.OrdinalIgnoreCase))
            return BuildVmess(profile);

        if (!Uri.TryCreate(profile.ConnectionUri, UriKind.Absolute, out var uri))
            throw new InvalidDataException("Некорректная ссылка подключения.");

        var outbound = new JsonObject
        {
            ["tag"] = "proxy",
            ["server"] = uri.Host,
            ["server_port"] = uri.Port
        };

        switch (uri.Scheme.ToLowerInvariant())
        {
            case "vless":
                outbound["type"] = "vless";
                outbound["uuid"] = Decode(uri.UserInfo);
                outbound["packet_encoding"] = "xudp";
                AddVlessOptions(outbound, uri);
                break;
            case "trojan":
                outbound["type"] = "trojan";
                outbound["password"] = Decode(uri.UserInfo);
                AddTls(outbound, uri, forceTls: true);
                AddTransport(outbound, uri);
                break;
            case "ss":
                outbound["type"] = "shadowsocks";
                AddShadowsocksCredentials(outbound, uri);
                break;
            case "hysteria2":
            case "hy2":
                outbound["type"] = "hysteria2";
                outbound["password"] = Decode(uri.UserInfo);
                AddTls(outbound, uri, forceTls: true);
                var obfs = GetQuery(uri, "obfs");
                if (!string.IsNullOrWhiteSpace(obfs))
                    outbound["obfs"] = new JsonObject
                    {
                        ["type"] = obfs,
                        ["password"] = GetQuery(uri, "obfs-password")
                    };
                break;
            case "tuic":
                outbound["type"] = "tuic";
                var credentials = Decode(uri.UserInfo).Split(':', 2);
                if (credentials.Length != 2 || credentials.Any(string.IsNullOrWhiteSpace))
                    throw new InvalidDataException("Для TUIC нужны UUID и пароль в ссылке.");
                outbound["uuid"] = credentials[0];
                outbound["password"] = credentials[1];
                outbound["congestion_control"] = FirstNonEmpty(GetQuery(uri, "congestion_control"), "bbr");
                outbound["udp_relay_mode"] = FirstNonEmpty(GetQuery(uri, "udp_relay_mode"), "native");
                AddTls(outbound, uri, forceTls: true);
                break;
            default:
                throw new NotSupportedException($"Протокол {uri.Scheme} пока не поддерживается генератором sing-box.");
        }

        if (string.IsNullOrWhiteSpace(outbound["server"]?.GetValue<string>()))
            throw new InvalidDataException("В ссылке не указан адрес сервера.");
        if (outbound["server_port"]?.GetValue<int>() is < 1 or > 65535)
            throw new InvalidDataException("В ссылке указан недопустимый порт сервера.");

        return outbound;
    }

    public string BuildOutboundJson(ServerProfile profile) =>
        BuildOutbound(profile).ToJsonString(new JsonSerializerOptions { WriteIndented = true });


    /// <summary>
    /// Builds a complete sing-box client configuration for a Windows TUN session.
    /// The caller must validate it with the bundled Core before starting a tunnel.
    /// </summary>
    public JsonObject BuildConfig(ServerProfile profile, RoutingSettings? routing = null)
    {
        routing ??= new RoutingSettings();
        var proxy = BuildOutbound(profile);
        proxy["tag"] = "proxy";

        if (routing.Mode == RoutingMode.RuleBased)
            throw new NotSupportedException("Режим «По правилам» пока не реализован. Выберите «Весь трафик» или «Без VPN».");

        var outbounds = new JsonArray
        {
            proxy,
            new JsonObject { ["type"] = "direct", ["tag"] = "direct" },
            new JsonObject { ["type"] = "block", ["tag"] = "block" }
        };

        var routeRules = new JsonArray
        {
            new JsonObject
            {
                ["protocol"] = "dns",
                ["action"] = "hijack-dns"
            }
        };

        if (routing.BypassPrivateNetworks)
        {
            routeRules.Add(new JsonObject
            {
                ["ip_is_private"] = true,
                ["outbound"] = "direct"
            });
        }

        return new JsonObject
        {
            ["log"] = new JsonObject { ["level"] = "info", ["timestamp"] = true },
            ["dns"] = new JsonObject
            {
                ["servers"] = new JsonArray
                {
                    new JsonObject { ["type"] = "local", ["tag"] = "local" }
                },
                ["final"] = "local",
                ["strategy"] = "prefer_ipv4"
            },
            ["inbounds"] = new JsonArray
            {
                new JsonObject
                {
                    ["type"] = "tun",
                    ["tag"] = "tun-in",
                    ["interface_name"] = "Sulfat",
                    ["address"] = new JsonArray("172.19.0.1/30", "fdfe:dcba:9876::1/126"),
                    ["mtu"] = 9000,
                    ["auto_route"] = true,
                    ["strict_route"] = true,
                    ["stack"] = "mixed"
                }
            },
            ["outbounds"] = outbounds,
            ["route"] = new JsonObject
            {
                ["rules"] = routeRules,
                ["final"] = routing.Mode == RoutingMode.Direct ? "direct" : "proxy",
                ["auto_detect_interface"] = true,
                ["default_domain_resolver"] = "local"
            }
        };
    }

    public string BuildConfigJson(ServerProfile profile, RoutingSettings? routing = null) =>
        BuildConfig(profile, routing).ToJsonString(new JsonSerializerOptions { WriteIndented = true });


    private static JsonObject BuildVmess(ServerProfile profile)
    {
        var payload = profile.ConnectionUri["vmess://".Length..].Trim();
        var normalized = payload.Replace('-', '+').Replace('_', '/');
        normalized = normalized.PadRight(normalized.Length + ((4 - normalized.Length % 4) % 4), '=');

        JsonObject source;
        try
        {
            source = JsonNode.Parse(new UTF8Encoding(false, true).GetString(Convert.FromBase64String(normalized))) as JsonObject
                ?? throw new InvalidDataException("VMess JSON должен быть объектом.");
        }
        catch (Exception ex) when (ex is FormatException or JsonException or DecoderFallbackException)
        {
            throw new InvalidDataException("Не удалось декодировать VMess JSON.", ex);
        }

        var host = ReadString(source, "add");
        if (string.IsNullOrWhiteSpace(host))
            throw new InvalidDataException("В VMess JSON отсутствует адрес сервера.");
        if (!int.TryParse(ReadString(source, "port"), out var port) || port is < 1 or > 65535)
            throw new InvalidDataException("В VMess JSON указан недопустимый порт.");
        var uuid = ReadString(source, "id");
        if (string.IsNullOrWhiteSpace(uuid))
            throw new InvalidDataException("В VMess JSON отсутствует UUID.");

        var outbound = new JsonObject
        {
            ["type"] = "vmess",
            ["tag"] = "proxy",
            ["server"] = host,
            ["server_port"] = port,
            ["uuid"] = uuid,
            ["security"] = FirstNonEmpty(ReadString(source, "scy"), "auto"),
            ["alter_id"] = int.TryParse(ReadString(source, "aid"), out var aid) ? aid : 0
        };

        var tls = ReadString(source, "tls");
        if (tls.Equals("tls", StringComparison.OrdinalIgnoreCase))
        {
            var tlsObject = new JsonObject { ["enabled"] = true };
            var sni = FirstNonEmpty(ReadString(source, "sni"), ReadString(source, "host"));
            if (!string.IsNullOrWhiteSpace(sni)) tlsObject["server_name"] = sni;
            outbound["tls"] = tlsObject;
        }

        var network = ReadString(source, "net").ToLowerInvariant();
        if (network == "ws")
        {
            var transport = new JsonObject { ["type"] = "ws" };
            var path = ReadString(source, "path");
            if (!string.IsNullOrWhiteSpace(path)) transport["path"] = path;
            var wsHost = ReadString(source, "host");
            if (!string.IsNullOrWhiteSpace(wsHost))
                transport["headers"] = new JsonObject { ["Host"] = wsHost };
            outbound["transport"] = transport;
        }
        else if (network == "grpc")
        {
            outbound["transport"] = new JsonObject
            {
                ["type"] = "grpc",
                ["service_name"] = ReadString(source, "path")
            };
        }
        else if (network is not "" and not "tcp")
        {
            throw new NotSupportedException($"Транспорт VMess «{network}» пока не поддерживается.");
        }

        return outbound;
    }

    private static void AddVlessOptions(JsonObject outbound, Uri uri)
    {
        var uuid = Decode(uri.UserInfo);
        if (string.IsNullOrWhiteSpace(uuid))
            throw new InvalidDataException("В ссылке VLESS отсутствует UUID.");

        var encryption = GetQuery(uri, "encryption");
        if (!string.IsNullOrWhiteSpace(encryption) && !encryption.Equals("none", StringComparison.OrdinalIgnoreCase))
            throw new NotSupportedException("Для VLESS поддерживается только encryption=none.");

        var flow = GetQuery(uri, "flow");
        if (!string.IsNullOrWhiteSpace(flow)) outbound["flow"] = flow;
        AddTls(outbound, uri, forceTls: false);
        AddTransport(outbound, uri);
    }

    private static void AddTls(JsonObject outbound, Uri uri, bool forceTls)
    {
        var security = GetQuery(uri, "security");
        var hasTls = forceTls || security.Equals("tls", StringComparison.OrdinalIgnoreCase)
            || security.Equals("reality", StringComparison.OrdinalIgnoreCase);
        if (!hasTls) return;

        var tls = new JsonObject { ["enabled"] = true };
        var serverName = FirstNonEmpty(GetQuery(uri, "sni"), GetQuery(uri, "peer"), uri.Host);
        tls["server_name"] = serverName;

        var allowInsecure = GetQuery(uri, "allowInsecure");
        if (allowInsecure == "1" || allowInsecure.Equals("true", StringComparison.OrdinalIgnoreCase))
            tls["insecure"] = true;

        var fingerprint = GetQuery(uri, "fp");
        if (!string.IsNullOrWhiteSpace(fingerprint))
            tls["utls"] = new JsonObject { ["enabled"] = true, ["fingerprint"] = fingerprint };

        if (security.Equals("reality", StringComparison.OrdinalIgnoreCase))
        {
            var publicKey = FirstNonEmpty(GetQuery(uri, "pbk"), GetQuery(uri, "public-key"));
            if (string.IsNullOrWhiteSpace(publicKey))
                throw new InvalidDataException("Для Reality в ссылке отсутствует public key (pbk).");
            tls["reality"] = new JsonObject
            {
                ["enabled"] = true,
                ["public_key"] = publicKey,
                ["short_id"] = GetQuery(uri, "sid")
            };
        }

        outbound["tls"] = tls;
    }

    private static void AddTransport(JsonObject outbound, Uri uri)
    {
        var type = FirstNonEmpty(GetQuery(uri, "type"), "tcp").ToLowerInvariant();
        if (type == "tcp" || type == "raw") return;

        if (type == "ws")
        {
            var transport = new JsonObject { ["type"] = "ws" };
            var path = GetQuery(uri, "path");
            if (!string.IsNullOrWhiteSpace(path)) transport["path"] = path;
            var host = GetQuery(uri, "host");
            if (!string.IsNullOrWhiteSpace(host))
                transport["headers"] = new JsonObject { ["Host"] = host };
            outbound["transport"] = transport;
            return;
        }

        if (type == "grpc")
        {
            outbound["transport"] = new JsonObject
            {
                ["type"] = "grpc",
                ["service_name"] = FirstNonEmpty(GetQuery(uri, "serviceName"), GetQuery(uri, "service_name"), GetQuery(uri, "path"))
            };
            return;
        }

        if (type == "httpupgrade")
        {
            var transport = new JsonObject { ["type"] = "httpupgrade" };
            var path = GetQuery(uri, "path");
            if (!string.IsNullOrWhiteSpace(path)) transport["path"] = path;
            var host = GetQuery(uri, "host");
            if (!string.IsNullOrWhiteSpace(host)) transport["host"] = host;
            outbound["transport"] = transport;
            return;
        }

        throw new NotSupportedException($"Транспорт «{type}» пока не поддерживается.");
    }

    private static void AddShadowsocksCredentials(JsonObject outbound, Uri uri)
    {
        var userInfo = Decode(uri.UserInfo);
        var separator = userInfo.IndexOf(':');
        if (separator <= 0 || separator == userInfo.Length - 1)
        {
            var decoded = TryBase64( uri.OriginalString["ss://".Length..].Split('@')[0].Split('#')[0]);
            if (decoded is not null)
            {
                var at = decoded.LastIndexOf('@');
                if (at >= 0) userInfo = decoded[..at];
            }
            separator = userInfo.IndexOf(':');
        }

        if (separator <= 0 || separator == userInfo.Length - 1)
            throw new InvalidDataException("Не удалось прочитать метод и пароль Shadowsocks из ссылки.");

        outbound["method"] = userInfo[..separator];
        outbound["password"] = userInfo[(separator + 1)..];
    }

    private static string? TryBase64(string value)
    {
        try
        {
            var normalized = value.Replace('-', '+').Replace('_', '/');
            normalized = normalized.PadRight(normalized.Length + ((4 - normalized.Length % 4) % 4), '=');
            return Encoding.UTF8.GetString(Convert.FromBase64String(normalized));
        }
        catch (FormatException) { return null; }
    }

    private static string GetQuery(Uri uri, string name)
    {
        var query = uri.Query.TrimStart('?');
        foreach (var item in query.Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            var pair = item.Split('=', 2);
            if (Uri.UnescapeDataString(pair[0]).Equals(name, StringComparison.OrdinalIgnoreCase))
                return pair.Length == 2 ? Uri.UnescapeDataString(pair[1].Replace('+', ' ')) : "";
        }
        return "";
    }

    private static string Decode(string value) => Uri.UnescapeDataString(value);

    private static string ReadString(JsonObject source, string name) =>
        source[name]?.ToString() ?? "";

    private static string FirstNonEmpty(params string[] values) =>
        values.FirstOrDefault(x => !string.IsNullOrWhiteSpace(x)) ?? "";
}
