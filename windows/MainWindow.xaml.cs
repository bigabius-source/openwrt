using System.Windows;
using Hcommon;
using Sulfat.Windows.Core;

namespace Sulfat.Windows;

public partial class MainWindow : Window
{
    public MainWindow()
    {
        InitializeComponent();
        RefreshProfileSummary();
    }

    private async void Window_Loaded(object sender, RoutedEventArgs e)
    {
        CoreComponentStatus.Text = "Запуск…";
        CoreComponentStatus.Foreground = System.Windows.Media.Brushes.Goldenrod;
        try
        {
            await App.Services.InitializeCoreAsync();
            CoreComponentStatus.Text = "Hiddify Core 6.2.1 готов";
            CoreComponentStatus.Foreground = System.Windows.Media.Brushes.LightGreen;
            CoreDetailStatus.Text = "Локальный gRPC API доступен; VPN пока не запущен.";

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
            CoreComponentStatus.Text = "Ошибка запуска Core";
            CoreComponentStatus.Foreground = System.Windows.Media.Brushes.IndianRed;
            CoreDetailStatus.Text = ex.Message;
        }
    }

    private void Servers_Click(object sender, RoutedEventArgs e)
    {
        var window = new ServerManagerWindow { Owner = this };
        window.ShowDialog();
        RefreshProfileSummary();
    }

    private void RefreshProfileSummary()
    {
        var selected = App.Services.Data.Profiles.FirstOrDefault(
            x => x.Id == App.Services.Data.SelectedProfileId);
        if (selected is null)
        {
            ActiveProfileName.Text = "Профиль не выбран";
            ActiveProfileDescription.Text = "После импорта выберите сервер в разделе «Серверы».";
            ActiveServerText.Text = "—";
            return;
        }

        ActiveProfileName.Text = selected.Name;
        ActiveProfileDescription.Text = $"Протокол: {selected.Protocol.ToUpperInvariant()}";
        ActiveServerText.Text = $"{selected.ServerAddress}:{selected.ServerPort?.ToString() ?? "—"}";
    }

    private void Subscriptions_Click(object sender, RoutedEventArgs e)
    {
        var window = new SubscriptionManagerWindow { Owner = this };
        window.ShowDialog();
    }

    private void AddSubscription_Click(object sender, RoutedEventArgs e) => Subscriptions_Click(sender, e);

    private void Connect_Click(object sender, RoutedEventArgs e) =>
        MessageBox.Show("Core 6.2.1 загружен, но запуск VPN и настройка TUN ещё не реализованы. Подключение пока отключено.", "Sulfat", MessageBoxButton.OK, MessageBoxImage.Information);

    private void Refresh_Click(object sender, RoutedEventArgs e) => Subscriptions_Click(sender, e);
}
