namespace Sulfat.Windows.Core;

public sealed class AppServices : IAsyncDisposable
{
    private HiddifyCoreHost? _coreHost;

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

    public async Task InitializeCoreAsync(CancellationToken cancellationToken = default)
    {
        if (_coreHost is not null) return;

        var host = new HiddifyCoreHost();
        try
        {
            await host.InitializeAsync(cancellationToken);
            _coreHost = host;
        }
        catch
        {
            await host.DisposeAsync();
            throw;
        }
    }

    public void Save() => DataStore.Save(Data);

    public async ValueTask DisposeAsync()
    {
        if (_coreHost is null) return;
        await _coreHost.DisposeAsync();
        _coreHost = null;
    }
}
