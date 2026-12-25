using System.IO;
using System.Text;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace Sulfat.Windows.Core;

public sealed class AppDataStore
{
    private static readonly JsonSerializerOptions JsonOptions = new()
    {
        WriteIndented = true,
        PropertyNamingPolicy = JsonNamingPolicy.CamelCase,
        Converters = { new JsonStringEnumConverter() }
    };

    private readonly string _filePath;

    public AppDataStore(string filePath)
    {
        _filePath = filePath;
    }

    public AppData Load()
    {
        if (!File.Exists(_filePath))
            return new AppData();

        var json = File.ReadAllText(_filePath, Encoding.UTF8);
        var data = JsonSerializer.Deserialize<AppData>(json, JsonOptions);

        return data ?? throw new InvalidDataException("Файл данных Sulfat пуст или имеет неверный формат.");
    }

    public void Save(AppData data)
    {
        ArgumentNullException.ThrowIfNull(data);

        var directory = Path.GetDirectoryName(_filePath)
            ?? throw new InvalidOperationException("Не удалось определить каталог данных Sulfat.");
        Directory.CreateDirectory(directory);

        var temporaryPath = _filePath + "." + Guid.NewGuid().ToString("N") + ".tmp";
        try
        {
            var json = JsonSerializer.Serialize(data, JsonOptions);
            var bytes = new UTF8Encoding(encoderShouldEmitUTF8Identifier: false).GetBytes(json);

            using (var stream = new FileStream(
                temporaryPath, FileMode.CreateNew, FileAccess.Write, FileShare.None,
                bufferSize: 4096, options: FileOptions.WriteThrough))
            {
                stream.Write(bytes, 0, bytes.Length);
                stream.Flush(flushToDisk: true);
            }

            File.Move(temporaryPath, _filePath, overwrite: true);
        }
        finally
        {
            if (File.Exists(temporaryPath))
                File.Delete(temporaryPath);
        }
    }
}
