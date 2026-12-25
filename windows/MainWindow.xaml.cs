using System.Windows;
namespace Sulfat.Windows;
public partial class MainWindow : Window
{
    public MainWindow() => InitializeComponent();
    private void Connect_Click(object sender, RoutedEventArgs e) =>
        MessageBox.Show("Подключение станет доступно после реализации Windows Core Service.", "Sulfat", MessageBoxButton.OK, MessageBoxImage.Information);
    private void AddSubscription_Click(object sender, RoutedEventArgs e) =>
        MessageBox.Show("Менеджер подписок будет добавлен на следующем этапе.", "Sulfat", MessageBoxButton.OK, MessageBoxImage.Information);
    private void Refresh_Click(object sender, RoutedEventArgs e) =>
        MessageBox.Show("Пока нет добавленных подписок для обновления.", "Sulfat", MessageBoxButton.OK, MessageBoxImage.Information);
}
