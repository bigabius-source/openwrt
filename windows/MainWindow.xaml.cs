using System.Windows;
using System.Windows.Media;
using Sulfat.Windows.Core;

namespace Sulfat.Windows;

public partial class MainWindow : Window
{
    private bool _coreReady;

    public MainWindow()
    {
        InitializeComponent();
        ConnectButton.IsEnabled = false;
        RefreshProfileSummary();
    }

    private async void Window_Loaded(object sender, RoutedEventArgs e)
    {
        CoreComponentStatus.Text = "Запуск…";
        CoreComponentStatus.Foreground = Brushes.Goldenrod;
        try
        {
            await App.Services.InitializeCoreAsync();
            _coreReady = true;
            App.Services.VpnController!.OutboundInfoUpdated += (name, delay, upload, download) =>
                Dispatcher.Invoke(() =>
                {
                    ActiveDelayText.Text = delay > 0 ? $"{delay} мс" : "Нет измерения";
                    if (name == "Hiddify Core")
                    {
                        TrafficTotalText.Text = $"↓ {FormatSpeed(download)}  ↑ {FormatSpeed(upload)}";
                        TrafficDetailText.Text = "Текущая скорость через административную службу Hiddify.";
                    }
                    else if (name.StartsWith("Нет данных от Clash API:", StringComparison.Ordinal))
                    {
                        TrafficTotalText.Text = "—";
                        TrafficDetailText.Text = name;
                    }
                    else
                    {
                        TrafficTotalText.Text = FormatBytes(Math.Max(0, upload) + Math.Max(0, download));
                        TrafficDetailText.Text = $"Через Core: ↓ {FormatBytes(Math.Max(0, download))}  ↑ {FormatBytes(Math.Max(0, upload))}";
                        if (!string.IsNullOrWhiteSpace(name))
                            ActiveProfileDescription.Text = $"Выход Core: {name}";
                    }
                });
            App.Services.VpnController!.ConnectionLost += message =>
                Dispatcher.Invoke(() =>
                {
                    RefreshConnectionStatus(message);
                    ConnectButton.Content = App.Services.VpnController?.RequiresServiceCleanup == true
                        ? "Отключить" : "Подключить";
                    ConnectButton.IsEnabled = _coreReady &&
                        (App.Services.Data.Profiles.Any(x => x.Id == App.Services.Data.SelectedProfileId) ||
                         (App.Services.Data.Profiles.Count == 0 && App.Services.Data.Psiphon.AutomaticFallbackEnabled) ||
                         App.Services.VpnController?.RequiresServiceCleanup == true);
                    CoreComponentStatus.Text = "VPN остановлен";
                    CoreComponentStatus.Foreground = Brushes.IndianRed;
                    CoreDetailStatus.Text = message;
                    MessageBox.Show(message, "Sulfat — соединение потеряно", MessageBoxButton.OK, MessageBoxImage.Warning);
                });
            CoreComponentStatus.Text = "Hiddify Core 6.2.1 готов";
            CoreComponentStatus.Foreground = Brushes.LightGreen;
            CoreDetailStatus.Text = "Локальный gRPC API доступен.";

            var selected = App.Services.Data.Profiles.FirstOrDefault(
                x => x.Id == App.Services.Data.SelectedProfileId);
            if (selected is not null)
            {
                var parsed = await App.Services.CoreHost!.ParseAsync(selected.ConnectionUri);
                if ((int)parsed.ResponseCode == 0)
                    CoreDetailStatus.Text = "Core API доступен; выбранный профиль принят парсером.";
                else
                    CoreDetailStatus.Text = "Core API доступен, но профиль не принят: " + parsed.Message;
            }
        }
        catch (Exception ex)
        {
            HiddifyCoreHost.TraceFailure(ex);
            CoreComponentStatus.Text = "Ошибка запуска Core";
            CoreComponentStatus.Foreground = Brushes.IndianRed;
            CoreDetailStatus.Text = ex.Message + Environment.NewLine +
                "Диагностика: " + HiddifyCoreHost.DiagnosticsFilePath;
        }

        RefreshProfileSummary();
        RefreshConnectionStatus();
    }

    private void Servers_Click(object sender, RoutedEventArgs e)
    {
        var window = new ServerManagerWindow { Owner = this };
        window.ShowDialog();
        RefreshProfileSummary();
    }

    private void RefreshProfileSummary()
    {
        RefreshConnectionStatus();
        var selected = App.Services.Data.Profiles.FirstOrDefault(
            x => x.Id == App.Services.Data.SelectedProfileId);
        if (selected is null)
        {
            ActiveProfileName.Text = App.Services.Data.Profiles.Count == 0 && App.Services.Data.Psiphon.AutomaticFallbackEnabled
                ? "Psiphon — резервный выход"
                : "Профиль не выбран";
            ActiveProfileDescription.Text = App.Services.Data.Profiles.Count == 0 && App.Services.Data.Psiphon.AutomaticFallbackEnabled
                ? "Подписок пока нет. При подключении будет использован встроенный Psiphon из Hiddify Core 6.2.1 (TCP)."
                : "После импорта выберите сервер в разделе «Серверы».";
            ActiveServerText.Text = "—";
            ConnectButton.IsEnabled = _coreReady &&
                (App.Services.VpnController?.IsConnected == true ||
                 App.Services.VpnController?.RequiresServiceCleanup == true ||
                 (App.Services.Data.Profiles.Count == 0 && App.Services.Data.Psiphon.AutomaticFallbackEnabled));
            return;
        }

        ActiveProfileName.Text = selected.Name;
        ActiveProfileDescription.Text = $"Протокол: {selected.Protocol.ToUpperInvariant()}";
        ActiveServerText.Text = $"{selected.ServerAddress}:{selected.ServerPort?.ToString() ?? "—"}";
        ConnectButton.IsEnabled = _coreReady;
    }

    private void Subscriptions_Click(object sender, RoutedEventArgs e)
    {
        var window = new SubscriptionManagerWindow { Owner = this };
        window.ShowDialog();
    }

    private void AddSubscription_Click(object sender, RoutedEventArgs e) => Subscriptions_Click(sender, e);

    private async void Connect_Click(object sender, RoutedEventArgs e)
    {
        ConnectButton.IsEnabled = false;
        try
        {
            if (App.Services.VpnController?.IsConnected == true ||
                App.Services.VpnController?.RequiresServiceCleanup == true)
            {
                await App.Services.DisconnectAsync();
                ConnectButton.Content = "Подключить";
                CoreDetailStatus.Text = "VPN отключён.";
                CoreComponentStatus.Text = "Hiddify Core 6.2.1 готов";
                CoreComponentStatus.Foreground = Brushes.LightGreen;
                RefreshConnectionStatus("VPN отключён. Интернет-трафик возвращён в обычный режим.");
            }
            else
            {
                ConnectButton.Content = "Подключение…";
                CoreComponentStatus.Text = "Запуск VPN…";
                CoreComponentStatus.Foreground = Brushes.Goldenrod;
                CoreDetailStatus.Text = "Hiddify Core проверяет профиль и подготавливает TUN. При необходимости Windows покажет запрос UAC.";
                await App.Services.ConnectAsync();
                ConnectButton.Content = "Отключить";
                CoreComponentStatus.Text = "VPN запущен";
                CoreComponentStatus.Foreground = Brushes.LightGreen;
                CoreDetailStatus.Text = "Hiddify Core подтвердил запуск VPN-службы.";
                RefreshConnectionStatus("VPN работает через Hiddify Core 6.2.1.");
                if (App.Services.VpnController?.UsesAdminService == true)
                {
                    ActiveDelayText.Text = "Ожидание API";
                    TrafficTotalText.Text = "Подключение…";
                    TrafficDetailText.Text = "Ожидание потока трафика Hiddify Core.";
                }
            }
        }
        catch (Exception ex)
        {
            HiddifyVpnController.TraceFailure("MainWindow Connect_Click", ex);
            ConnectButton.Content =
                App.Services.VpnController?.IsConnected == true ||
                App.Services.VpnController?.RequiresServiceCleanup == true
                    ? "Отключить" : "Подключить";
            CoreComponentStatus.Text = "VPN не запущен";
            CoreComponentStatus.Foreground = Brushes.IndianRed;
            CoreDetailStatus.Text = ex.Message;
            RefreshConnectionStatus(ex.Message);
            MessageBox.Show(ex.Message, "Sulfat — ошибка подключения", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
        finally
        {
            ConnectButton.IsEnabled = _coreReady &&
                (App.Services.Data.Profiles.Any(x => x.Id == App.Services.Data.SelectedProfileId) ||
                 (App.Services.Data.Profiles.Count == 0 && App.Services.Data.Psiphon.AutomaticFallbackEnabled) ||
                 App.Services.VpnController?.IsConnected == true ||
                 App.Services.VpnController?.RequiresServiceCleanup == true);
        }
    }

    private void RefreshConnectionStatus(string? detail = null)
    {
        var controller = App.Services.VpnController;
        var connected = controller?.IsConnected == true;
        var cleanupRequired = controller?.RequiresServiceCleanup == true;

        if (connected)
        {
            SidebarConnectionDot.Fill = Brushes.LightGreen;
            ConnectionStateDot.Fill = Brushes.LightGreen;
            SidebarConnectionStatus.Text = "Подключено";
            SidebarConnectionDetail.Text = "VPN активен";
            ConnectionStateLabel.Text = "ЗАЩИЩЁННОЕ ПОДКЛЮЧЕНИЕ АКТИВНО";
            ConnectionHeadline.Text = "Sulfat подключён";
            ConnectionDescription.Text = detail ?? "Трафик направляется через Hiddify Core 6.2.1.";
            TunComponentStatus.Text = "Активен";
            TunComponentStatus.Foreground = Brushes.LightGreen;
        }
        else if (cleanupRequired)
        {
            SidebarConnectionDot.Fill = Brushes.Goldenrod;
            ConnectionStateDot.Fill = Brushes.Goldenrod;
            SidebarConnectionStatus.Text = "Требуется отключение";
            SidebarConnectionDetail.Text = "Служба ещё доступна для очистки";
            ConnectionStateLabel.Text = "ТРЕБУЕТСЯ ПРОВЕРКА СЛУЖБЫ";
            ConnectionHeadline.Text = "VPN не подтверждён";
            ConnectionDescription.Text = detail ?? "Нажмите «Отключить», чтобы остановить службу Hiddify.";
            TunComponentStatus.Text = "Проверить";
            TunComponentStatus.Foreground = Brushes.Goldenrod;
        }
        else
        {
            SidebarConnectionDot.Fill = Brushes.Goldenrod;
            ConnectionStateDot.Fill = Brushes.Goldenrod;
            SidebarConnectionStatus.Text = "Не подключено";
            SidebarConnectionDetail.Text = "VPN ещё не запущен";
            ConnectionStateLabel.Text = "ПОДКЛЮЧЕНИЕ НЕ АКТИВНО";
            ConnectionHeadline.Text = "Готовы подключиться?";
            ConnectionDescription.Text = detail ?? "Добавьте подписку и выберите сервер, чтобы начать работу.";
            TunComponentStatus.Text = "Не активен";
            TunComponentStatus.Foreground = Brushes.Gray;
        }
    }

    private static string FormatSpeed(long bytesPerSecond)
    {
        if (bytesPerSecond < 0) return "—";
        return $"{FormatBytes(bytesPerSecond)}/с";
    }

    private static string FormatBytes(long bytes)
    {
        if (bytes < 0) return "—";
        string[] units = { "B", "KB", "MB", "GB", "TB" };
        double value = bytes;
        var unit = 0;
        while (value >= 1024 && unit < units.Length - 1)
        {
            value /= 1024;
            unit++;
        }
        return $"{value:0.##} {units[unit]}";
    }

    private void Refresh_Click(object sender, RoutedEventArgs e) => Subscriptions_Click(sender, e);
}
