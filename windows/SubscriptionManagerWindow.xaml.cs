using System.Collections.ObjectModel;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using Sulfat.Windows.Core;

namespace Sulfat.Windows;

public partial class SubscriptionManagerWindow : Window
{
    private readonly AppServices _services = App.Services;
    private readonly ObservableCollection<SubscriptionSource> _subscriptions;

    public SubscriptionManagerWindow()
    {
        InitializeComponent();
        _subscriptions = new ObservableCollection<SubscriptionSource>(_services.Data.Subscriptions);
        SubscriptionsList.ItemsSource = _subscriptions;
        UpdateView();
    }

    private void Add_Click(object sender, RoutedEventArgs e)
    {
        var editor = new SubscriptionEditorWindow { Owner = this };
        if (editor.ShowDialog() != true)
            return;

        var url = editor.SubscriptionUrl.Trim();
        if (!Uri.TryCreate(url, UriKind.Absolute, out var parsed) ||
            (parsed.Scheme != Uri.UriSchemeHttps && parsed.Scheme != Uri.UriSchemeHttp))
        {
            MessageBox.Show("Укажите корректную ссылку, начинающуюся с http:// или https://.",
                "Некорректная ссылка", MessageBoxButton.OK, MessageBoxImage.Warning);
            return;
        }

        if (_subscriptions.Any(x => string.Equals(x.Url, url, StringComparison.OrdinalIgnoreCase)))
        {
            MessageBox.Show("Такая ссылка уже добавлена.", "Sulfat",
                MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        var name = string.IsNullOrWhiteSpace(editor.SubscriptionName)
            ? parsed.Host
            : editor.SubscriptionName.Trim();

        var source = new SubscriptionSource { Name = name, Url = url };
        _subscriptions.Add(source);
        _services.Data.Subscriptions.Add(source);

        try
        {
            _services.Save();
            UpdateView();
        }
        catch (Exception ex)
        {
            _subscriptions.Remove(source);
            _services.Data.Subscriptions.Remove(source);
            MessageBox.Show("Не удалось сохранить подписку. Проверьте доступ к папке данных.\n\n" + ex.Message,
                "Ошибка сохранения", MessageBoxButton.OK, MessageBoxImage.Error);
        }
    }

    private async void RefreshAll_Click(object sender, RoutedEventArgs e)
    {
        if (_subscriptions.Count == 0)
        {
            MessageBox.Show("Сначала добавьте хотя бы одну ссылку на подписку.", "Sulfat",
                MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        RefreshAllButton.IsEnabled = false;
        RefreshAllButton.Content = "Загрузка…";
        var originalProfiles = _services.Data.Profiles.ToList();
        var originalStates = _subscriptions.ToDictionary(
            x => x, x => (x.LastUpdatedAt, x.ProfileCount));
        var succeeded = 0;
        var errors = new List<string>();

        try
        {
            foreach (var source in _subscriptions)
            {
                try
                {
                    await _services.SubscriptionImporter.RefreshAsync(source, _services.Data);
                    succeeded++;
                }
                catch (Exception ex)
                {
                    errors.Add($"• {source.Name}: {ex.Message}");
                }
            }

            if (succeeded > 0)
            {
                try
                {
                    _services.Save();
                }
                catch (Exception ex)
                {
                    _services.Data.Profiles.Clear();
                    _services.Data.Profiles.AddRange(originalProfiles);
                    foreach (var item in originalStates)
                    {
                        item.Key.LastUpdatedAt = item.Value.LastUpdatedAt;
                        item.Key.ProfileCount = item.Value.ProfileCount;
                    }

                    MessageBox.Show("Не удалось сохранить загруженные профили. Предыдущие данные восстановлены.\n\n" + ex.Message,
                        "Ошибка сохранения", MessageBoxButton.OK, MessageBoxImage.Error);
                    return;
                }
            }

            SubscriptionsList.Items.Refresh();
            UpdateView();

            var summary = $"Успешно обновлено источников: {succeeded} из {_subscriptions.Count}.";
            if (succeeded > 0)
                summary += $"\nЗагружено профилей: {_services.Data.Profiles.Count}.";
            if (errors.Count > 0)
                summary += "\n\nОшибки:\n" + string.Join("\n", errors);

            MessageBox.Show(summary, errors.Count == 0 ? "Подписки обновлены" : "Обновление завершено с ошибками",
                MessageBoxButton.OK, errors.Count == 0 ? MessageBoxImage.Information : MessageBoxImage.Warning);
        }
        finally
        {
            RefreshAllButton.IsEnabled = true;
            RefreshAllButton.Content = "Обновить все";
        }
    }

    private async void Delete_Click(object sender, RoutedEventArgs e)
    {
        if (SubscriptionsList.SelectedItem is not SubscriptionSource selected)
        {
            MessageBox.Show("Сначала выберите подписку.", "Sulfat",
                MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        var profilesToRemove = _services.Data.Profiles
            .Where(x => string.Equals(x.SubscriptionId, selected.Id, StringComparison.Ordinal))
            .ToList();
        var selectedProfileWillBeRemoved = profilesToRemove.Any(
            x => string.Equals(x.Id, _services.Data.SelectedProfileId, StringComparison.Ordinal));

        var answer = MessageBox.Show(
            $"Удалить подписку «{selected.Name}» вместе со всеми её серверами ({profilesToRemove.Count})?\n\n" +
            "Выбранный сервер будет сброшен. Если он сейчас используется, VPN будет отключён. " +
            "Удалённые серверы не должны появляться снова после перезапуска.",
            "Удаление подписки и серверов", MessageBoxButton.YesNo, MessageBoxImage.Warning);
        if (answer != MessageBoxResult.Yes)
            return;

        var index = _subscriptions.IndexOf(selected);
        var previousSelectedProfileId = _services.Data.SelectedProfileId;
        var removedProfiles = profilesToRemove.ToList();

        try
        {
            if (selectedProfileWillBeRemoved && _services.VpnController is not null &&
                (_services.VpnController.IsConnected || _services.VpnController.RequiresServiceCleanup))
            {
                await _services.DisconnectAsync();
            }

            _services.Data.Profiles.RemoveAll(
                x => string.Equals(x.SubscriptionId, selected.Id, StringComparison.Ordinal));
            if (selectedProfileWillBeRemoved)
                _services.Data.SelectedProfileId = null;

            _subscriptions.Remove(selected);
            _services.Data.Subscriptions.Remove(selected);
            _services.Save();
            UpdateView();
        }
        catch (Exception ex)
        {
            // Restore memory if saving fails. A stopped tunnel remains stopped; never
            // silently reconnect a profile the user explicitly asked to delete.
            _services.Data.Profiles.RemoveAll(x => removedProfiles.Any(
                removed => string.Equals(removed.Id, x.Id, StringComparison.Ordinal)));
            _services.Data.Profiles.AddRange(removedProfiles);
            _services.Data.SelectedProfileId = previousSelectedProfileId;
            if (!_services.Data.Subscriptions.Any(x => x.Id == selected.Id))
                _services.Data.Subscriptions.Add(selected);
            if (!_subscriptions.Any(x => x.Id == selected.Id))
                _subscriptions.Insert(Math.Clamp(index, 0, _subscriptions.Count), selected);

            MessageBox.Show("Не удалось завершить удаление. Данные восстановлены.\n\n" + ex.Message,
                "Ошибка удаления", MessageBoxButton.OK, MessageBoxImage.Error);
            UpdateView();
        }
    }

    private void UpdateView()
    {
        var count = _subscriptions.Count;
        CountText.Text = count switch
        {
            1 => "1 источник",
            >= 2 and <= 4 => $"{count} источника",
            _ => $"{count} источников"
        };
        EmptyState.Visibility = count == 0 ? Visibility.Visible : Visibility.Collapsed;
    }

    private void Close_Click(object sender, RoutedEventArgs e) => Close();
}

internal sealed class SubscriptionEditorWindow : Window
{
    private readonly TextBox _nameBox;
    private readonly TextBox _urlBox;

    public string SubscriptionName => _nameBox.Text;
    public string SubscriptionUrl => _urlBox.Text;

    public SubscriptionEditorWindow()
    {
        Title = "Добавить подписку";
        Width = 540;
        Height = 390;
        MinWidth = 480;
        MinHeight = 340;
        MaxHeight = SystemParameters.WorkArea.Height * 0.9;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        ResizeMode = ResizeMode.CanResizeWithGrip;
        Background = (Brush)new BrushConverter().ConvertFromString("#0B0E14")!;
        Foreground = (Brush)new BrushConverter().ConvertFromString("#F4F2FF")!;
        FontFamily = new FontFamily("Segoe UI");

        var root = new Grid { Margin = new Thickness(26) };
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });
        root.RowDefinitions.Add(new RowDefinition { Height = new GridLength(1, GridUnitType.Star) });
        root.RowDefinitions.Add(new RowDefinition { Height = GridLength.Auto });

        var heading = new StackPanel { Margin = new Thickness(0, 0, 0, 14) };
        heading.Children.Add(new TextBlock
        {
            Text = "Новый источник",
            FontSize = 22,
            FontWeight = FontWeights.SemiBold,
            Margin = new Thickness(0, 0, 0, 7)
        });
        heading.Children.Add(new TextBlock
        {
            Text = "Добавьте название и URL подписки.",
            Foreground = (Brush)new BrushConverter().ConvertFromString("#9298AA")!
        });
        root.Children.Add(heading);

        var fields = new StackPanel();
        fields.Children.Add(new TextBlock { Text = "Название", Margin = new Thickness(0, 0, 0, 6) });
        _nameBox = new TextBox
        {
            Height = 36,
            Padding = new Thickness(9, 7, 9, 7),
            Background = (Brush)new BrushConverter().ConvertFromString("#1B2030")!,
            Foreground = Brushes.White,
            BorderBrush = (Brush)new BrushConverter().ConvertFromString("#34394D")!
        };
        fields.Children.Add(_nameBox);

        fields.Children.Add(new TextBlock { Text = "Ссылка (URL)", Margin = new Thickness(0, 15, 0, 6) });
        _urlBox = new TextBox
        {
            Height = 36,
            Padding = new Thickness(9, 7, 9, 7),
            Background = (Brush)new BrushConverter().ConvertFromString("#1B2030")!,
            Foreground = Brushes.White,
            BorderBrush = (Brush)new BrushConverter().ConvertFromString("#34394D")!
        };
        fields.Children.Add(_urlBox);

        var formScroll = new ScrollViewer
        {
            VerticalScrollBarVisibility = ScrollBarVisibility.Auto,
            HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled,
            Content = fields
        };
        Grid.SetRow(formScroll, 1);
        root.Children.Add(formScroll);

        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            HorizontalAlignment = HorizontalAlignment.Right,
            Margin = new Thickness(0, 16, 0, 0)
        };
        var cancel = new Button { Content = "Отмена", MinWidth = 95, Margin = new Thickness(0, 0, 8, 0) };
        cancel.Click += (_, _) => { DialogResult = false; };
        var add = new Button
        {
            Content = "Добавить",
            MinWidth = 110,
            Background = (Brush)new BrushConverter().ConvertFromString("#B5A0FF")!,
            Foreground = (Brush)new BrushConverter().ConvertFromString("#171326")!,
            FontWeight = FontWeights.SemiBold,
            IsDefault = true
        };
        add.Click += (_, _) =>
        {
            if (string.IsNullOrWhiteSpace(_urlBox.Text))
            {
                MessageBox.Show(this, "Введите URL подписки.", "Sulfat",
                    MessageBoxButton.OK, MessageBoxImage.Warning);
                _urlBox.Focus();
                return;
            }
            DialogResult = true;
        };
        buttons.Children.Add(cancel);
        buttons.Children.Add(add);
        Grid.SetRow(buttons, 2);
        root.Children.Add(buttons);

        Content = root;
        Loaded += (_, _) => _nameBox.Focus();
    }
}
