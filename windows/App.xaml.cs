using System.IO;
using System.Windows;
using Sulfat.Windows.Core;

namespace Sulfat.Windows;

public partial class App : Application
{
    public static AppServices Services { get; private set; } = null!;

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        var dataDirectory = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "Sulfat");
        var store = new AppDataStore(Path.Combine(dataDirectory, "data.json"));

        AppData data;
        try
        {
            data = store.Load();
        }
        catch (Exception ex)
        {
            MessageBox.Show(
                "Не удалось прочитать локальные данные Sulfat. Исходный файл сохранён без изменений.\n\n" + ex.Message,
                "Sulfat — ошибка хранилища",
                MessageBoxButton.OK,
                MessageBoxImage.Warning);
            data = new AppData();
        }

        Services = new AppServices(store, data);
        DesktopShortcut.EnsureCreated();
        new MainWindow().Show();
    }

    protected override async void OnExit(ExitEventArgs e)
    {
        try
        {
            if (Services is not null)
                await Services.DisposeAsync();
        }
        catch
        {
            // Core shutdown is best-effort; do not block the Windows app from exiting.
        }

        base.OnExit(e);
    }
}
