using System.Diagnostics;
using System.IO;
using System.Net.Security;
using System.Net.Http;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Net.WebSockets;
using System.Text.Json;
using Grpc.Core;
using Grpc.Net.Client;
using Google.Protobuf;
using Hcommon;
using Hcore;
using Adminbgservice;

namespace Sulfat.Windows.Core;

/// <summary>
/// Owns the Windows VPN lifecycle through Hiddify Core 6.2.1.
/// The UI process stays unelevated; Hiddify's own admin background service owns TUN.
/// </summary>
public sealed class HiddifyVpnController : IAsyncDisposable
{
    private static readonly TimeSpan RpcTimeout = TimeSpan.FromSeconds(15);
    private readonly HiddifyCoreHost _host;
    private static readonly string DiagnosticPath = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "Sulfat", "connection.log");

    private static void Trace(string message)
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(DiagnosticPath)!);
            File.AppendAllText(DiagnosticPath,
                $"[{DateTimeOffset.Now:O}] {message}{Environment.NewLine}");
        }
        catch { /* diagnostics must never break connection handling */ }
    }

    public static void TraceFailure(string operation, Exception exception) =>
        Trace($"{operation} FAILURE: {exception}");
    private GrpcChannel? _serviceChannel;
    private HiddifyAdminBG.HiddifyAdminBGClient? _serviceClient;
    private Hcore.Core.CoreClient? _serviceCoreClient;
    private Metadata? _serviceHeaders;
    private bool _usingAdminService;
    private CancellationTokenSource? _monitorCancellation;
    private Task? _monitorTask;
    private Task? _outboundsTask;
    private Task? _systemInfoTask;
    private readonly string _clashSecret = Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));
    private string _psiphonRegion = "AUTO";

    public void SetPsiphonRegion(string? region)
    {
        var normalized = string.IsNullOrWhiteSpace(region) ? "AUTO" : region.Trim().ToUpperInvariant();
        if (normalized != "AUTO" && (normalized.Length != 2 || normalized.Any(ch => ch < 'A' || ch > 'Z')))
            throw new ArgumentException("Регион Psiphon должен быть AUTO или двухбуквенным кодом страны.", nameof(region));
        _psiphonRegion = normalized;
    }

    public event Action<string>? ConnectionLost;
    public event Action<string, int, long, long>? OutboundInfoUpdated;

    public HiddifyVpnController(HiddifyCoreHost host) => _host = host;

    public bool IsConnected { get; private set; }
    public bool RequiresServiceCleanup => _usingAdminService;
    public bool UsesAdminService => _usingAdminService;

    public async Task ConnectAsync(string profileContent, string profileName, CancellationToken cancellationToken = default)
    {
        if (IsConnected) return;
        if (string.IsNullOrWhiteSpace(profileContent))
            throw new InvalidOperationException("Профиль пуст.");

        var parsed = await _host.ParseAsync(profileContent, cancellationToken);
        await ConnectParsedAsync(parsed, profileName, cancellationToken);
    }

    public async Task ConnectPsiphonAsync(CancellationToken cancellationToken = default)
    {
        if (IsConnected) return;
        Trace($"Psiphon connect requested; region={_psiphonRegion}; adminServiceAvailable={_usingAdminService}; cleanupRequired={RequiresServiceCleanup}");

        // Hiddify Core 6.2.1 contains Psiphon as a native outbound. This is the same
        // standalone input used by Sulfat's OpenWrt build; no external Psiphon process.
        // Hiddify Core v6.2.1 models Psiphon as a sing-box outbound whose
        // PsiphonOutboundOptions live under the "options" object. The "hiddify"
        // config key selects the Psiphon server list embedded in this exact Core build.
        var psiphonOptions = new Dictionary<string, object>
        {
            ["config"] = "hiddify"
        };
        var region = _psiphonRegion;
        if (!string.IsNullOrWhiteSpace(region) && !region.Equals("AUTO", StringComparison.OrdinalIgnoreCase))
            psiphonOptions["egress_region"] = region.ToUpperInvariant();
        var outbound = new
        {
            type = "psiphon",
            tag = "Psiphon",
            options = psiphonOptions
        };
        var input = JsonSerializer.Serialize(new
        {
            outbounds = new[] { outbound },
            endpoints = Array.Empty<object>()
        });
        // This is sing-box JSON, not a subscription URI. Core.Parse is intentionally
        // for subscription/profile import; StartService's normal Hiddify builder reads
        // JSON outbounds and adds Sulfat's TUN, DNS and routing settings around them.
        Trace("Psiphon config prepared (configuration content intentionally omitted from log).");
        try
        {
            await ConnectConfigAsync(input, "Psiphon (резервный выход)", cancellationToken);
            Trace("Psiphon ConnectConfigAsync completed; tunnel marked connected.");
        }
        catch (Exception ex)
        {
            TraceFailure("Psiphon ConnectConfigAsync", ex);
            throw;
        }
    }

    private async Task ConnectParsedAsync(
        ParseResponse parsed,
        string profileName,
        CancellationToken cancellationToken)
    {
        if ((int)parsed.ResponseCode != 0 || string.IsNullOrWhiteSpace(parsed.Content))
            throw new InvalidOperationException("Hiddify Core не смог разобрать профиль: " + parsed.Message);

        await ConnectConfigAsync(parsed.Content, profileName, cancellationToken);
    }

    private async Task ConnectConfigAsync(
        string configContent,
        string profileName,
        CancellationToken cancellationToken)
    {
        if (string.IsNullOrWhiteSpace(configContent))
            throw new InvalidOperationException("Конфигурация подключения пуста.");

        Trace($"ConnectConfigAsync begin; name={profileName}; configLength={configContent.Length}; adminServicePreviouslyAttached={_usingAdminService}");
        var settings = BuildSettingsJson(enableTun: true, _clashSecret);
        var foregroundSettings = BuildSettingsJson(enableTun: false, _clashSecret);
        var settingsResponse = await _host.Client.ChangeHiddifySettingsAsync(
            new ChangeHiddifySettingsRequest { HiddifySettingsJson = foregroundSettings },
            deadline: DateTime.UtcNow.Add(RpcTimeout),
            cancellationToken: cancellationToken);
        EnsureCoreResponse(settingsResponse);
        Trace("Foreground Core settings accepted.");

        var decision = await _host.Client.NeedAdminBgServiceAsync(
            new NeedAdminBgServiceRequest
            {
                ServiceMode = "vpn",
                HiddifySettingsJson = settings,
                AdminPreference = (AdminPreference)0
            },
            deadline: DateTime.UtcNow.Add(RpcTimeout),
            cancellationToken: cancellationToken);

        Trace($"NeedAdminBgService decision={(int)decision.Decision}");
        switch ((int)decision.Decision)
        {
            case 1: // service already installed and connected
            case 2: // needs elevation / install
                await EnsureAdminServiceAsync(configContent, profileName, settings, cancellationToken);
                break;
            case 0: // already elevated; the foreground Core can own TUN
                var elevatedSettings = await _host.Client.ChangeHiddifySettingsAsync(
                    new ChangeHiddifySettingsRequest { HiddifySettingsJson = settings },
                    deadline: DateTime.UtcNow.Add(RpcTimeout),
                    cancellationToken: cancellationToken);
                EnsureCoreResponse(elevatedSettings);
                await StartForegroundAsync(configContent, profileName, cancellationToken);
                break;
            case 3:
                throw new InvalidOperationException(
                    "Hiddify Core сообщает, что этому профилю нужны права администратора. Для VPN требуется штатная служба Hiddify.");
            default:
                throw new InvalidOperationException("Неизвестное решение Hiddify Core по службе администратора.");
        }

        IsConnected = true;
        Trace($"Connection marked connected; adminService={_usingAdminService}; name={profileName}");
        StartConnectionMonitor(cancellationToken);
    }

    private void StartConnectionMonitor(CancellationToken cancellationToken)
    {
        _monitorCancellation?.Cancel();
        _monitorCancellation?.Dispose();
        _monitorCancellation = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        _monitorTask = _usingAdminService
            ? MonitorAdminServiceAsync(_monitorCancellation.Token)
            : MonitorForegroundCoreAsync(_monitorCancellation.Token);

        // Hiddify's desktop app attaches its background Core client to the authenticated
        // admin-service channel. Outbounds and system statistics must come from the Core
        // that actually owns the tunnel, not from the foreground parser Core.
        _outboundsTask = MonitorOutboundsAsync(_monitorCancellation.Token);
        _systemInfoTask = MonitorSystemInfoAsync(_monitorCancellation.Token);
    }

    private async Task MonitorSystemInfoAsync(CancellationToken cancellationToken)
    {
        var client = _usingAdminService ? _serviceCoreClient : _host.Client;
        if (client is null) return;

        try
        {
            using var call = client.GetSystemInfoStream(
                new Empty(),
                headers: _usingAdminService ? _serviceHeaders : null,
                cancellationToken: cancellationToken);

            while (await call.ResponseStream.MoveNext(cancellationToken))
            {
                var info = call.ResponseStream.Current;
                if (!info.TrafficAvailable) continue;

                var outbound = string.IsNullOrWhiteSpace(info.CurrentOutbound)
                    ? "Hiddify Core"
                    : info.CurrentOutbound;
                OutboundInfoUpdated?.Invoke(outbound, -1, info.Uplink, info.Downlink);
            }
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
        }
        catch (Exception ex)
        {
            if (!cancellationToken.IsCancellationRequested)
                OutboundInfoUpdated?.Invoke("Нет данных статистики Core: " + ex.Message, -1, 0, 0);
        }
    }

    private async Task MonitorOutboundsAsync(CancellationToken cancellationToken)
    {
        try
        {
            // Ask Core to measure the currently selected route before publishing its delay.
            var client = _usingAdminService ? _serviceCoreClient : _host.Client;
            if (client is null) return;
            var headers = _usingAdminService ? _serviceHeaders : null;

            await client.UrlTestActiveAsync(
                new Empty(),
                headers: headers,
                deadline: DateTime.UtcNow.AddSeconds(90),
                cancellationToken: cancellationToken);

            using var call = client.MainOutboundsInfo(
                new Empty(),
                headers: headers,
                cancellationToken: cancellationToken);

            while (await call.ResponseStream.MoveNext(cancellationToken))
            {
                var snapshot = call.ResponseStream.Current;
                OutboundInfo? selected = null;

                foreach (var group in snapshot.Items)
                {
                    foreach (var outbound in group.Items)
                    {
                        if (outbound.IsSelected)
                        {
                            selected = outbound;
                            break;
                        }
                    }
                    if (selected is not null) break;
                }

                if (selected is null && snapshot.ChainHop is not null)
                    selected = snapshot.ChainHop;

                if (selected is not null)
                {
                    OutboundInfoUpdated?.Invoke(
                        string.IsNullOrWhiteSpace(selected.TagDisplay)
                            ? selected.Tag : selected.TagDisplay,
                        selected.UrlTestDelay,
                        selected.Upload,
                        selected.Download);
                }
            }
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
        }
        catch (Exception ex)
        {
            if (!cancellationToken.IsCancellationRequested)
                OutboundInfoUpdated?.Invoke("Нет данных от Core: " + ex.Message, -1, 0, 0);
        }
    }

    private async Task MonitorAdminServiceAsync(CancellationToken cancellationToken)
    {
        var missed = 0;
        while (!cancellationToken.IsCancellationRequested && IsConnected)
        {
            try
            {
                await Task.Delay(TimeSpan.FromSeconds(3), cancellationToken);
                if (_serviceClient is null || _serviceHeaders is null) return;
                var status = await _serviceClient.StatusAsync(
                    new Empty(),
                    headers: _serviceHeaders,
                    deadline: DateTime.UtcNow.AddSeconds(5),
                    cancellationToken: cancellationToken);
                missed = 0;
                if (string.Equals(status.Message, "stopped", StringComparison.OrdinalIgnoreCase))
                {
                    ReportConnectionLost("Служба Hiddify остановила VPN.");
                    return;
                }
            }
            catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
            {
                return;
            }
            catch
            {
                missed++;
                if (missed >= 3)
                {
                    ReportConnectionLost("Служба Hiddify перестала отвечать. VPN-состояние больше не подтверждается.");
                    return;
                }
            }
        }
    }

    private async Task MonitorForegroundCoreAsync(CancellationToken cancellationToken)
    {
        try
        {
            using var call = _host.Client.CoreInfoListener(new Empty(), cancellationToken: cancellationToken);
            while (await call.ResponseStream.MoveNext(cancellationToken))
            {
                var state = (int)call.ResponseStream.Current.CoreState;
                if (state is 0 or 3)
                {
                    ReportConnectionLost("Hiddify Core остановил VPN.");
                    return;
                }
            }

            if (!cancellationToken.IsCancellationRequested)
                ReportConnectionLost("Поток состояния Hiddify Core завершился.");
        }
        catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
        {
        }
        catch (Exception ex)
        {
            if (!cancellationToken.IsCancellationRequested)
                ReportConnectionLost("Потеряна связь с Hiddify Core: " + ex.Message);
        }
    }

    private void ReportConnectionLost(string message)
    {
        if (!IsConnected) return;

        IsConnected = false;
        // Keep the service client so an explicit Disconnect can still try to stop a
        // service that is slow or temporarily unreachable. A subsequent Connect replaces it.
        // Notify the dashboard: without this callback the UI would continue to show
        // "Connected" after the Core or its admin service had stopped.
        ConnectionLost?.Invoke(message);
    }

    private async Task EnsureAdminServiceAsync(
        string configContent,
        string configName,
        string settingsJson,
        CancellationToken cancellationToken)
    {
        var cliPath = Path.Combine(AppContext.BaseDirectory, "HiddifyCore.exe");
        var adminPath = Path.Combine(AppContext.BaseDirectory, "HiddifyAdmin.exe");
        if (!File.Exists(cliPath) || !File.Exists(adminPath))
            throw new FileNotFoundException("В комплекте Sulfat отсутствуют HiddifyCore.exe или HiddifyAdmin.exe.");

        var request = new EnsureAdminBgServiceRequest
        {
            ConfigContent = configContent,
            ConfigName = configName,
            SettingsJson = settingsJson,
            DisableMemoryLimit = false,
            OwnerPid = Environment.ProcessId,
            CliPath = cliPath,
            OwnerUser = Environment.UserName,
            ProxyOnly = false
        };

        EnsureAdminBgServiceProgress? lastProgress = null;
        string? lastMessage = null;
        var servicePort = 0;
        using var call = _host.Client.EnsureAdminBgService(
            request,
            deadline: DateTime.UtcNow.AddMinutes(3),
            cancellationToken: cancellationToken);

        while (await call.ResponseStream.MoveNext(cancellationToken))
        {
            var item = call.ResponseStream.Current;
            Trace($"Admin service progress={(int)item.Progress}; port={item.ServicePort}; message={item.Message}");
            lastProgress = item.Progress;
            lastMessage = item.Message;
            if (item.ServicePort is > 0 and <= 65535)
                servicePort = (int)item.ServicePort;

            if ((int)item.Progress == 3)
                throw new UnauthorizedAccessException(
                    string.IsNullOrWhiteSpace(item.Message) ? "Пользователь отменил запрос UAC." : item.Message);
            if ((int)item.Progress == 4)
                throw new InvalidOperationException(
                    string.IsNullOrWhiteSpace(item.Message) ? "Не удалось запустить службу Hiddify." : item.Message);
        }

        if ((int?)lastProgress != 2)
            throw new InvalidOperationException(
                string.IsNullOrWhiteSpace(lastMessage) ? "Служба Hiddify не подтвердила запуск." : lastMessage);

        if (servicePort == 0)
            throw new InvalidOperationException("Служба Hiddify не сообщила порт управляющего API.");

        var dataDir = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.CommonApplicationData),
            "Hiddify", "AdminBgService");
        var secretPath = Path.Combine(dataDir, "control.secret");
        var certificatePath = Path.Combine(dataDir, "control.crt");

        if (!File.Exists(secretPath) || !File.Exists(certificatePath))
            throw new FileNotFoundException("Служба Hiddify запущена, но её управляющие credentials не найдены в ProgramData.");

        var secret = (await File.ReadAllTextAsync(secretPath, cancellationToken)).Trim();
        if (secret.Length < 32)
            throw new InvalidOperationException("Секрет управляющего API службы Hiddify повреждён.");

        var certificatePem = await File.ReadAllTextAsync(certificatePath, cancellationToken);
        var pinned = X509Certificate2.CreateFromPem(certificatePem);
        var handler = new SocketsHttpHandler
        {
            SslOptions = new SslClientAuthenticationOptions
            {
                RemoteCertificateValidationCallback = (_, certificate, _, _) =>
                {
                    if (certificate is null) return false;
                    using var presented = new X509Certificate2(certificate);
                    return CryptographicOperations.FixedTimeEquals(presented.RawData, pinned.RawData);
                }
            }
        };

        _serviceChannel?.Dispose();
        _serviceChannel = GrpcChannel.ForAddress(
            $"https://127.0.0.1:{servicePort}",
            new GrpcChannelOptions { HttpHandler = handler });
        _serviceHeaders = new Metadata { { "x-hiddify-secret", secret } };
        _serviceClient = new HiddifyAdminBG.HiddifyAdminBGClient(_serviceChannel);
        Trace($"Admin service authenticated channel established; port={servicePort}. Checking status.");
        _serviceCoreClient = new Hcore.Core.CoreClient(_serviceChannel);

        // Keep the stop handle as soon as the authenticated channel exists. If the
        // status probe fails, the UI must still be able to clean up the started service.
        _usingAdminService = true;

        var status = await _serviceClient.StatusAsync(
            new Empty(),
            headers: _serviceHeaders,
            deadline: DateTime.UtcNow.Add(RpcTimeout),
            cancellationToken: cancellationToken);
        Trace($"Admin service initial status={status.Message}");
        if (!string.Equals(status.Message, "started", StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException("Служба Hiddify ответила, но движок не запущен: " + status.Message);

        // EnsureAdminBgService can attach to an already-running Windows service. In that
        // case the service may keep the previous process' config snapshot even though the
        // new request contains a different profile (or Psiphon). Explicitly restart the
        // privileged Core with the exact config requested by this connection. This also
        // prevents a deleted subscription profile from surviving in the service process.
        Trace($"Restarting admin service with requested config name={configName}, length={configContent.Length}. Config content omitted.");
        var restart = await _serviceClient.RestartAsync(
            new AdminBgStartRequest
            {
                ConfigContent = configContent,
                ConfigName = configName,
                SettingsJson = settingsJson,
                DisableMemoryLimit = false,
                OwnerPid = Environment.ProcessId,
                ProxyOnly = false
            },
            headers: _serviceHeaders,
            deadline: DateTime.UtcNow.AddMinutes(2),
            cancellationToken: cancellationToken);

        Trace($"Admin service RestartAsync response: {restart.Message}");
        var restartedStatus = await _serviceClient.StatusAsync(
            new Empty(),
            headers: _serviceHeaders,
            deadline: DateTime.UtcNow.Add(RpcTimeout),
            cancellationToken: cancellationToken);
        Trace($"Admin service status after restart={restartedStatus.Message}");
        if (!string.Equals(restartedStatus.Message, "started", StringComparison.OrdinalIgnoreCase))
            throw new InvalidOperationException(
                "Служба Hiddify не подтвердила запуск новой конфигурации: " +
                (string.IsNullOrWhiteSpace(restartedStatus.Message) ? restart.Message : restartedStatus.Message));

    }

    private async Task StartForegroundAsync(
        string configContent,
        string configName,
        CancellationToken cancellationToken)
    {
        var response = await _host.Client.StartAsync(
            new StartRequest
            {
                ConfigContent = configContent,
                ConfigName = configName,
                DisableMemoryLimit = false
            },
            deadline: DateTime.UtcNow.Add(RpcTimeout),
            cancellationToken: cancellationToken);
        if ((int)response.MessageType != 0 && (int)response.MessageType != 6)
            throw new InvalidOperationException("Hiddify Core не принял запуск: " + response.Message);

        using var call = _host.Client.CoreInfoListener(
            new Empty(),
            deadline: DateTime.UtcNow.AddMinutes(2),
            cancellationToken: cancellationToken);
        using var timeout = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeout.CancelAfter(TimeSpan.FromMinutes(2));

        while (await call.ResponseStream.MoveNext(timeout.Token))
        {
            var state = (int)call.ResponseStream.Current.CoreState;
            if (state is 2 or 5) return; // STARTED or WAITING: engine is up
            if (state == 6)
                throw new InvalidOperationException("Ядро запущено, но все серверы недоступны.");
            if (state == 0)
                throw new InvalidOperationException("Hiddify Core остановился во время подключения.");
        }

        throw new InvalidOperationException("Hiddify Core не подтвердил запуск VPN.");
    }

    public async Task DisconnectAsync(CancellationToken cancellationToken = default)
    {
        _monitorCancellation?.Cancel();
        if (_monitorTask is not null)
        {
            try { await _monitorTask; } catch { }
            _monitorTask = null;
        }
        if (_outboundsTask is not null)
        {
            try { await _outboundsTask; } catch { }
            _outboundsTask = null;
        }
        if (_systemInfoTask is not null)
        {
            try { await _systemInfoTask; } catch { }
            _systemInfoTask = null;
        }

        if (_usingAdminService && _serviceClient is not null && _serviceHeaders is not null)
        {
            // Do not discard the authenticated stop handle unless Stop succeeds.
            // If the service is temporarily unreachable, the user must be able to retry.
            Trace("Disconnect: stopping admin service.");
            await _serviceClient.StopAsync(
                new Empty(),
                headers: _serviceHeaders,
                deadline: DateTime.UtcNow.AddSeconds(15),
                cancellationToken: cancellationToken);

            _serviceChannel?.Dispose();
            _serviceChannel = null;
            _serviceClient = null;
            _serviceCoreClient = null;
            _serviceHeaders = null;
            _usingAdminService = false;
        }
        else
        {
            var response = await _host.Client.StopAsync(
                new Empty(),
                deadline: DateTime.UtcNow.AddSeconds(15),
                cancellationToken: cancellationToken);
            if ((int)response.MessageType != 0 && (int)response.MessageType != 7)
                throw new InvalidOperationException("Не удалось остановить Hiddify Core: " + response.Message);
        }

        IsConnected = false;
        Trace("Disconnect completed; tunnel stopped.");
    }

    private static void EnsureCoreResponse(CoreInfoResponse response)
    {
        if ((int)response.MessageType is not (0 or 6))
            throw new InvalidOperationException("Hiddify Core: " + response.Message);
    }

    private static string BuildSettingsJson(bool enableTun, string webSecret)
    {
        // Defaults are taken from Hiddify Core v6.2.1 DefaultHiddifyOptions.
        // Sulfat currently exposes no DNS/routing editor; keep the engine defaults explicit.
        var settings = new
        {
            enable_full_config = false,
            log_level = "warn",
            log_file = "data/box.log",
            enable_clash_api = true,
            clash_api_port = 16756,
            web_secret = webSecret,
            region = "other",
            block_ads = false,
            use_xray_core_when_possible = false,
            rules = Array.Empty<object>(),
            dns_options = new
            {
                remote_dns_address = "1.1.1.1",
                remote_dns_domain_strategy = 0,
                direct_dns_address = "1.1.1.1",
                direct_dns_domain_strategy = 0,
                independent_dns_cache = false,
                enable_fake_dns = false,
                enable_dns_routing = false
            },
            inbound_options = new
            {
                enable_tun = enableTun,
                enable_tun_service = false,
                set_system_proxy = false,
                mixed_port = 12334,
                tproxy_port = 12335,
                redirect_port = 12336,
                direct_port = 12337,
                mtu = 9000,
                strict_route = true,
                tun_stack = "mixed"
            },
            url_test_options = new
            {
                connection_test_url = "http://cp.cloudflare.com/",
                url_test_interval = 600000
            },
            route_options = new
            {
                resolve_destination = false,
                ipv6_mode = 0,
                bypass_lan = true,
                allow_connection_from_lan = false
            },
            tls_tricks = new
            {
                enable_fragment = false,
                fragment_size = new { from = 10, to = 100 },
                fragment_sleep = new { from = 50, to = 200 },
                mixed_sni_case = false,
                enable_padding = false,
                padding_size = new { from = 1200, to = 1500 }
            }
        };

        return System.Text.Json.JsonSerializer.Serialize(settings);
    }

    public async ValueTask DisposeAsync()
    {
        try
        {
            if (IsConnected || _usingAdminService) await DisconnectAsync();
        }
        catch
        {
            // App shutdown must remain possible if the service has already disappeared.
        }
        _monitorCancellation?.Cancel();
        _monitorCancellation?.Dispose();
        _monitorCancellation = null;
        _serviceChannel?.Dispose();
    }
}
