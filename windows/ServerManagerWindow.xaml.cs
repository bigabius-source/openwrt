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

    private void Select_Click(object sender, RoutedEventArgs e)
    {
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
            MessageBox.Show($"Активный профиль: {selected.Name}\n\nЭто только выбор профиля. Запуск VPN-туннеля ещё не реализован.",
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