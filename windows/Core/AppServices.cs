namespace Sulfat.Windows.Core;

public sealed class AppServices : IAsyncDisposable
{
    private HiddifyCoreHost? _coreHost;
    private HiddifyVpnController? _vpnController;

    public AppServices(AppDataStore dataStore, AppData data)
    {
        DataStore = dataStore;
        Data = data;
    }

    public AppDataStore DataStore { get; }
    public AppData Data { get; }
    public SubscriptionImporter SubscriptionImporter { get; } = new();
    public SingBoxConfigBuilder SingBoxConfigBuilder { get; } = new();
    public HiddifyCoreHost? CoreHost => _coreHost;
    public HiddifyVpnController? VpnController => _vpnController;

    public async Task InitializeCoreAsync(CancellationToken cancellationToken = default)
    {
        if (_coreHost is not null) return;

        var host = new HiddifyCoreHost();
        try
        {
            await host.InitializeAsync(cancellationToken);
            _coreHost = host;
            _vpnController = new HiddifyVpnController(host);
        }
        catch
        {
            await host.DisposeAsync();
            throw;
        }
    }

    public async Task ConnectAsync(CancellationToken cancellationToken = default)
    {
        if (_vpnController is null)
            throw new InvalidOperationException("Hiddify Core ещё не готов.");

        var profile = Data.Profiles.FirstOrDefault(x => x.Id == Data.SelectedProfileId);
        if (profile is null)
        {
            if (Data.Profiles.Count == 0 && Data.Psiphon.AutomaticFallbackEnabled)
            {
                _vpnController.SetPsiphonRegion(Data.Psiphon.EgressRegion);
                await _vpnController.ConnectPsiphonAsync(cancellationToken);
                return;
            }
            throw new InvalidOperationException("Сначала выберите сервер в разделе «Серверы».");
        }

        await _vpnController.ConnectAsync(profile.ConnectionUri, profile.Name, cancellationToken);
    }

    public async Task DisconnectAsync(CancellationToken cancellationToken = default)
    {
        if (_vpnController is not null)
            await _vpnController.DisconnectAsync(cancellationToken);
    }

    public void Save() => DataStore.Save(Data);

    public async ValueTask DisposeAsync()
    {
        if (_vpnController is not null)
        {
            await _vpnController.DisposeAsync();
            _vpnController = null;
        }
        if (_coreHost is not null)
        {
            await _coreHost.DisposeAsync();
            _coreHost = null;
        }
    }
}
