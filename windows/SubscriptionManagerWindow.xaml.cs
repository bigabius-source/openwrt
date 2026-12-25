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

    private void Delete_Click(object sender, RoutedEventArgs e)
    {
        if (SubscriptionsList.SelectedItem is not SubscriptionSource selected)
        {
            MessageBox.Show("Сначала выберите подписку.", "Sulfat",
                MessageBoxButton.OK, MessageBoxImage.Information);
            return;
        }

        var answer = MessageBox.Show(
            $"Удалить источник «{selected.Name}»? Это действие удалит только сохранённую ссылку.",
            "Удаление подписки", MessageBoxButton.YesNo, MessageBoxImage.Question);
        if (answer != MessageBoxResult.Yes)
            return;

        var index = _subscriptions.IndexOf(selected);
        _subscriptions.Remove(selected);
        _services.Data.Subscriptions.Remove(selected);

        try
        {
            _services.Save();
            UpdateView();
        }
        catch (Exception ex)
        {
            _subscriptions.Insert(Math.Clamp(index, 0, _subscriptions.Count), selected);
            _services.Data.Subscriptions.Add(selected);
            MessageBox.Show("Не удалось сохранить удаление. Исходная запись восстановлена.\n\n" + ex.Message,
                "Ошибка сохранения", MessageBoxButton.OK, MessageBoxImage.Error);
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
        Height = 330;
        MinWidth = 480;
        WindowStartupLocation = WindowStartupLocation.CenterOwner;
        ResizeMode = ResizeMode.NoResize;
        Background = (Brush)new BrushConverter().ConvertFromString("#0B0E14")!;
        Foreground = (Brush)new BrushConverter().ConvertFromString("#F4F2FF")!;
        FontFamily = new FontFamily("Segoe UI");

        var root = new StackPanel { Margin = new Thickness(26) };
        root.Children.Add(new TextBlock
        {
            Text = "Новый источник",
            FontSize = 22,
            FontWeight = FontWeights.SemiBold,
            Margin = new Thickness(0, 0, 0, 7)
        });
        root.Children.Add(new TextBlock
        {
            Text = "Добавьте название и URL подписки.",
            Foreground = (Brush)new BrushConverter().ConvertFromString("#9298AA")!,
            Margin = new Thickness(0, 0, 0, 18)
        });

        root.Children.Add(new TextBlock { Text = "Название", Margin = new Thickness(0, 0, 0, 6) });
        _nameBox = new TextBox
        {
            Height = 36,
            Padding = new Thickness(9, 7, 9, 7),
            Background = (Brush)new BrushConverter().ConvertFromString("#1B2030")!,
            Foreground = Brushes.White,
            BorderBrush = (Brush)new BrushConverter().ConvertFromString("#34394D")!
        };
        root.Children.Add(_nameBox);

        root.Children.Add(new TextBlock { Text = "Ссылка (URL)", Margin = new Thickness(0, 15, 0, 6) });
        _urlBox = new TextBox
        {
            Height = 36,
            Padding = new Thickness(9, 7, 9, 7),
            Background = (Brush)new BrushConverter().ConvertFromString("#1B2030")!,
            Foreground = Brushes.White,
            BorderBrush = (Brush)new BrushConverter().ConvertFromString("#34394D")!
        };
        root.Children.Add(_urlBox);

        var buttons = new StackPanel
        {
            Orientation = Orientation.Horizontal,
            HorizontalAlignment = HorizontalAlignment.Right,
            Margin = new Thickness(0, 22, 0, 0)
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
        root.Children.Add(buttons);

        Content = root;
        Loaded += (_, _) => _nameBox.Focus();
    }
}