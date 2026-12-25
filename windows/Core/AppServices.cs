namespace Sulfat.Windows.Core;

public sealed class AppServices
{
    public AppServices(AppDataStore dataStore, AppData data)
    {
        DataStore = dataStore;
        Data = data;
    }

    public AppDataStore DataStore { get; }
    public AppData Data { get; }
    public SubscriptionImporter SubscriptionImporter { get; } = new();
    public SingBoxConfigBuilder SingBoxConfigBuilder { get; } = new();

    public void Save() => DataStore.Save(Data);
}
