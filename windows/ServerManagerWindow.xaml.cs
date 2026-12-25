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
        UpdateView();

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

    private async void DeleteSelected_Click(object sender, RoutedEventArgs e)
    {
        if (ProfilesList.SelectedItem is not ServerProfile selected)
        {
            MessageBox.Show("Сначала выберите сервер, который нужно удалить.", "Sulfat",
                MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        var answer = MessageBox.Show(
            $"Удалить сохранённый сервер «{selected.Name}»?\\n\\nОн также будет исключён из следующих обновлений подписки.",
            "Удаление сервера", MessageBoxButton.YesNo, MessageBoxImage.Warning);
        if (answer != MessageBoxResult.Yes) return;

        await RemoveProfilesAsync([selected]);
    }

    private async void ClearAll_Click(object sender, RoutedEventArgs e)
    {
        var profiles = _services.Data.Profiles.ToList();
        if (profiles.Count == 0) return;

        var answer = MessageBox.Show(
            $"Удалить все сохранённые серверы ({profiles.Count})?\\n\\nПодписки останутся, но эти серверы не будут восстановлены при следующем обновлении.",
            "Очистка списка серверов", MessageBoxButton.YesNo, MessageBoxImage.Warning);
        if (answer != MessageBoxResult.Yes) return;

        await RemoveProfilesAsync(profiles);
    }

    private async Task RemoveProfilesAsync(IReadOnlyCollection<ServerProfile> profiles)
    {
        var ids = profiles.Select(x => x.Id).ToHashSet(StringComparer.Ordinal);
        var uris = profiles.Select(x => x.ConnectionUri)
            .Where(x => !string.IsNullOrWhiteSpace(x))
            .Distinct(StringComparer.Ordinal)
            .ToList();
        var removesSelected = !string.IsNullOrWhiteSpace(_services.Data.SelectedProfileId) &&
            ids.Contains(_services.Data.SelectedProfileId);

        var oldSelectedId = _services.Data.SelectedProfileId;
        var oldExcluded = _services.Data.ExcludedProfileUris.ToList();
        var oldProfiles = _services.Data.Profiles.ToList();

        try
        {
            if (removesSelected && _services.VpnController is not null &&
                (_services.VpnController.IsConnected || _services.VpnController.RequiresServiceCleanup))
            {
                await _services.DisconnectAsync();
            }

            _services.Data.Profiles.RemoveAll(x => ids.Contains(x.Id));
            foreach (var uri in uris)
            {
                if (!_services.Data.ExcludedProfileUris.Contains(uri, StringComparer.Ordinal))
                    _services.Data.ExcludedProfileUris.Add(uri);
            }

            if (removesSelected)
                _services.Data.SelectedProfileId = null;

            _services.Save();
            UpdateView();
        }
        catch (Exception ex)
        {
            _services.Data.Profiles.Clear();
            _services.Data.Profiles.AddRange(oldProfiles);
            _services.Data.SelectedProfileId = oldSelectedId;
            _services.Data.ExcludedProfileUris = oldExcluded;
            UpdateView();
            MessageBox.Show("Не удалось сохранить удаление. Список восстановлен.\\n\\n" + ex.Message,
                "Ошибка удаления", MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    private void UpdateView()
    {
        var count = _services.Data.Profiles.Count;
        CountText.Text = $"Сохранено серверов: {count}";
        EmptyState.Visibility = count == 0 ? Visibility.Visible : Visibility.Collapsed;
        ProfilesList.Items.Refresh();
    }

    private void Close_Click(object sender, RoutedEventArgs e) => Close();
}