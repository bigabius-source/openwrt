using System.Windows;
using Sulfat.Windows.Core;

namespace Sulfat.Windows;

public partial class MainWindow : Window
{
    public MainWindow()
    {
        InitializeComponent();
        RefreshProfileSummary();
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
        MessageBox.Show("Подключение станет доступно после реализации Windows Core Service.", "Sulfat", MessageBoxButton.OK, MessageBoxImage.Information);

    private void Refresh_Click(object sender, RoutedEventArgs e) => Subscriptions_Click(sender, e);
}