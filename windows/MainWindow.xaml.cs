using System.Windows;
using Sulfat.Windows.Core;

namespace Sulfat.Windows;

public partial class MainWindow : Window
{
    public MainWindow() => InitializeComponent();

    private void Subscriptions_Click(object sender, RoutedEventArgs e)
    {
        var window = new SubscriptionManagerWindow { Owner = this };
        window.ShowDialog();
    }

    private void AddSubscription_Click(object sender, RoutedEventArgs e) => Subscriptions_Click(sender, e);

    private void Connect_Click(object sender, RoutedEventArgs e) =>
        MessageBox.Show("Подключение станет доступно после реализации Windows Core Service.", "Sulfat", MessageBoxButton.OK, MessageBoxImage.Information);

    private void Refresh_Click(object sender, RoutedEventArgs e)
    {
        MessageBox.Show(
            "Источники подписок сохранены локально. Загрузка и разбор содержимого подписок будут добавлены вместе с сетевым модулем.",
            "Sulfat",
            MessageBoxButton.OK,
            MessageBoxImage.Information);
    }
}