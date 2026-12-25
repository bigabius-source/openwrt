using System.Windows;
using Sulfat.Windows.Core;

namespace Sulfat.Windows;

public partial class ServerManagerWindow : Window
{
    private readonly AppServices _services = App.Services;

    public ServerManagerWindow()
    {
        InitializeComponent();
        ProfilesList.ItemsSource = _services.Data.Profiles;
        CountText.Text = $"Импортировано профилей: {_services.Data.Profiles.Count}";
        EmptyState.Visibility = _services.Data.Profiles.Count == 0 ? Visibility.Visible : Visibility.Collapsed;

        if (!string.IsNullOrWhiteSpace(_services.Data.SelectedProfileId))
        {
            ProfilesList.SelectedItem = _services.Data.Profiles.FirstOrDefault(
                x => x.Id == _services.Data.SelectedProfileId);
        }
    }

    private async void Validate_Click(object sender, RoutedEventArgs e)
    {
        if (ProfilesList.SelectedItem is not ServerProfile selected)
        {
            MessageBox.Show("Сначала выберите сервер.", "Sulfat",
                MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        var button = sender as FrameworkElement;
        if (button is not null) button.IsEnabled = false;

        try
        {
            if (_services.CoreHost is null)
                throw new InvalidOperationException("Hiddify Core ещё не запущен. Дождитесь готовности Core на главном экране.");

            var parsed = await _services.CoreHost.ParseAsync(selected.ConnectionUri);
            if ((int)parsed.ResponseCode != 0 || string.IsNullOrWhiteSpace(parsed.Content))
                throw new InvalidOperationException(
                    string.IsNullOrWhiteSpace(parsed.Message) ? "Hiddify Core не принял профиль." : parsed.Message);

            MessageBox.Show(
                $"Профиль «{selected.Name}» успешно проверен парсером Hiddify Core 6.2.1.\n\nПротокол: {selected.Protocol.ToUpperInvariant()}\nСервер: {selected.ServerAddress}:{selected.ServerPort?.ToString() ?? "—"}\n\nЭто подтверждает, что Core разобрал профиль. Проверка не измеряет задержку и не запускает VPN.",
                "Проверка профиля", MessageBoxButton.OK, MessageBoxImage.Information);
        }
        catch (Exception ex)
        {
            MessageBox.Show("Hiddify Core не смог проверить профиль:\n\n" + ex.Message,
                "Sulfat", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
        finally
        {
            if (button is not null) button.IsEnabled = true;
        }
    }

    private void Select_Click(object sender, RoutedEventArgs e)
    {
        if (_services.VpnController?.IsConnected == true)
        {
            MessageBox.Show("Сначала отключите VPN. Выбор другого профиля применяется при следующем подключении.",
                "Sulfat", MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        if (ProfilesList.SelectedItem is not ServerProfile selected)
        {
            MessageBox.Show("Сначала выберите сервер.", "Sulfat",
                MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        var previous = _services.Data.SelectedProfileId;
        _services.Data.SelectedProfileId = selected.Id;
        try
        {
            _services.Save();
            MessageBox.Show($"Активный профиль: {selected.Name}\n\nПрофиль выбран для следующего подключения через Hiddify Core 6.2.1.",
                "Профиль выбран", MessageBoxButton.OK, MessageBoxImage.Information);
        }
        catch (Exception ex)
        {
            _services.Data.SelectedProfileId = previous;
            MessageBox.Show("Не удалось сохранить выбор профиля.\n\n" + ex.Message,
                "Ошибка сохранения", MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    private void Close_Click(object sender, RoutedEventArgs e) => Close();
}