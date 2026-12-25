using System.Net;
using System.Net.Security;
using System.Net.Http;
using System.IO;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using Grpc.Net.Client;
using Hcommon;
using Hcore;

namespace Sulfat.Windows.Core;

/// <summary>
/// Boots the pinned Hiddify Core native frontend and opens its authenticated local gRPC API.
/// This class deliberately does not start a VPN or modify Windows networking yet.
/// </summary>
public sealed class HiddifyCoreHost : IAsyncDisposable
{
    private const int GrpcNormalMode = 1;
    private static readonly TimeSpan RpcTimeout = TimeSpan.FromSeconds(15);

    private IntPtr _nativeLibrary;
    private X509Certificate2? _clientCertificate;
    private GrpcChannel? _channel;
    private SocketsHttpHandler? _httpHandler;
    private bool _initialized;
    private static readonly string DiagnosticPath = Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
        "Sulfat", "core-startup.log");

    private static void Trace(string message)
    {
        try
        {
            Directory.CreateDirectory(Path.GetDirectoryName(DiagnosticPath)!);
            File.AppendAllText(DiagnosticPath,
                $"[{DateTimeOffset.Now:O}] {message}{Environment.NewLine}");
        }
        catch { /* diagnostics must never prevent Core startup */ }
    }

    public static string DiagnosticsFilePath => DiagnosticPath;

    public static void TraceFailure(Exception exception)
    {
        Trace("STARTUP FAILURE: " + exception);
    }

    public Hcore.Core.CoreClient Client { get; private set; } = null!;
    public int Port { get; private set; }

    [DllImport("hiddify-core.dll", EntryPoint = "setup", CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr NativeSetup(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string baseDir,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string workingDir,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string tempDir,
        int mode,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string listen,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string secret,
        long statusPort,
        byte debug);

    [DllImport("hiddify-core.dll", EntryPoint = "freeString", CallingConvention = CallingConvention.Cdecl)]
    private static extern void NativeFreeString(IntPtr value);

    [DllImport("hiddify-core.dll", EntryPoint = "GetServerPublicKey", CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr NativeGetServerPublicKey();

    [DllImport("hiddify-core.dll", EntryPoint = "AddGrpcClientPublicKey", CallingConvention = CallingConvention.Cdecl)]
    private static extern IntPtr NativeAddGrpcClientPublicKey(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string clientCertificatePem);

    public async Task InitializeAsync(CancellationToken cancellationToken = default)
    {
        if (_initialized) return;
        Trace("InitializeAsync: begin");

        var runtimePath = Path.Combine(AppContext.BaseDirectory, "hiddify-core.dll");
        if (!File.Exists(runtimePath))
            throw new FileNotFoundException("Не найден Hiddify Core 6.2.1 (hiddify-core.dll).", runtimePath);

        Trace($"DLL: loading {runtimePath}");
        _nativeLibrary = NativeLibrary.Load(runtimePath);
        Trace("DLL: loaded successfully");

        var root = Path.Combine(
            Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData),
            "Sulfat", "core");
        var baseDir = Path.Combine(root, "base");
        var workingDir = Path.Combine(root, "work");
        var tempDir = Path.Combine(root, "temp");
        var grpcDir = Path.Combine(root, "grpc");

        Directory.CreateDirectory(baseDir);
        Directory.CreateDirectory(workingDir);
        Directory.CreateDirectory(tempDir);
        Directory.CreateDirectory(grpcDir);

        Trace($"Directories ready. base={baseDir}; work={workingDir}; temp={tempDir}");
        Port = await PickLoopbackPortAsync(17078, cancellationToken);
        Trace($"gRPC loopback port selected: {Port}");
        var secret = Convert.ToBase64String(RandomNumberGenerator.GetBytes(48));

        Trace("Calling native setup (gRPC normal mTLS mode)");
        var setupError = await Task.Run(() =>
        {
            var ptr = NativeSetup(
                baseDir, workingDir, tempDir, GrpcNormalMode,
                $"127.0.0.1:{Port}", secret, 0, 0);
            return TakeNativeString(ptr);
        }, cancellationToken);

        if (!string.IsNullOrWhiteSpace(setupError))
        {
            Trace("Native setup returned error: " + setupError);
            throw new InvalidOperationException("Не удалось запустить Hiddify Core: " + setupError);
        }
        Trace("Native setup returned success");

        Trace("Reading Core gRPC server certificate");
        var serverCertificatePem = TakeNativeString(NativeGetServerPublicKey());
        if (!serverCertificatePem.Contains("-----BEGIN CERTIFICATE-----", StringComparison.Ordinal))
            throw new InvalidOperationException("Hiddify Core не предоставил сертификат локального gRPC API.");

        Trace("Core server certificate received");
        _clientCertificate = CreateClientCertificate();
        Trace("Client certificate created");
        var clientCertificatePem = _clientCertificate.ExportCertificatePem();
        var trustError = TakeNativeString(NativeAddGrpcClientPublicKey(clientCertificatePem));
        if (!string.IsNullOrWhiteSpace(trustError))
        {
            Trace("Core rejected client certificate: " + trustError);
            throw new InvalidOperationException("Hiddify Core отклонил клиентский сертификат: " + trustError);
        }
        Trace("Client certificate trusted by Core");

        var pinnedServerCertificate = X509Certificate2.CreateFromPem(serverCertificatePem);
        _httpHandler = new SocketsHttpHandler
        {
            SslOptions = new SslClientAuthenticationOptions
            {
                ClientCertificates = new X509CertificateCollection { _clientCertificate },
                RemoteCertificateValidationCallback = (_, certificate, _, _) =>
                {
                    if (certificate is null) return false;
                    using var presented = new X509Certificate2(certificate);
                    return CryptographicOperations.FixedTimeEquals(
                        presented.RawData, pinnedServerCertificate.RawData);
                }
            }
        };

        _channel = GrpcChannel.ForAddress(
            $"https://127.0.0.1:{Port}",
            new GrpcChannelOptions { HttpHandler = _httpHandler });

        Trace("gRPC channel created; requesting Core version");
        Client = new Hcore.Core.CoreClient(_channel);
        var version = await Client.GetCoreVersionAsync(
            new Empty(),
            deadline: DateTime.UtcNow.Add(RpcTimeout),
            cancellationToken: cancellationToken);

        Trace("Core version RPC succeeded: " + version.Version);
        // Hiddify Core reports semantic versions with a leading "v" (v6.2.1).
        // Normalize the optional prefix before enforcing the pinned engine version.
        var normalizedVersion = version.Version.Trim().TrimStart('v', 'V');
        if (!normalizedVersion.Equals("6.2.1", StringComparison.Ordinal))
            throw new InvalidOperationException(
                $"Ожидалось Hiddify Core 6.2.1, получено: {version.Version}.");

        _initialized = true;
        Trace("InitializeAsync: READY");
    }

    public async Task<ParseResponse> ParseAsync(
        string content,
        CancellationToken cancellationToken = default)
    {
        EnsureInitialized();
        return await Client.ParseAsync(
            new ParseRequest { Content = content },
            deadline: DateTime.UtcNow.Add(RpcTimeout),
            cancellationToken: cancellationToken);
    }

    private void EnsureInitialized()
    {
        if (!_initialized)
            throw new InvalidOperationException("Hiddify Core ещё не инициализирован.");
    }

    private static string TakeNativeString(IntPtr value)
    {
        if (value == IntPtr.Zero) return string.Empty;
        try { return Marshal.PtrToStringUTF8(value) ?? string.Empty; }
        finally { NativeFreeString(value); }
    }

    private static X509Certificate2 CreateClientCertificate()
    {
        using var rsa = RSA.Create(2048);
        var request = new CertificateRequest(
            "CN=Sulfat Windows Client",
            rsa,
            HashAlgorithmName.SHA256,
            RSASignaturePadding.Pkcs1);
        // Hiddify Core adds this self-signed client certificate to its TLS ClientCAs
        // pool. Match Core's own GenerateCertificatePair() profile: it must be a CA
        // trust anchor and permit certificate signing, otherwise Go's mTLS verifier
        // can reject it during the client-certificate handshake.
        request.CertificateExtensions.Add(
            new X509BasicConstraintsExtension(true, true, 0, true));
        request.CertificateExtensions.Add(
            new X509KeyUsageExtension(
                X509KeyUsageFlags.DigitalSignature |
                X509KeyUsageFlags.KeyEncipherment |
                X509KeyUsageFlags.KeyCertSign, true));
        var eku = new OidCollection
        {
            new("1.3.6.1.5.5.7.3.1"), // Server Authentication
            new("1.3.6.1.5.5.7.3.2")  // Client Authentication
        };
        request.CertificateExtensions.Add(new X509EnhancedKeyUsageExtension(eku, false));
        // CreateSelfSigned() returns a certificate backed by an ephemeral key.
        // Windows Schannel/.NET gRPC cannot always acquire client credentials from
        // that key ("platform does not support ephemeral keys"). Export the freshly
        // generated identity to PKCS#12 and re-import it into the current user's
        // persistent key store before handing it to SslStream.
        using var generated = request.CreateSelfSigned(
            DateTimeOffset.UtcNow.AddMinutes(-5),
            DateTimeOffset.UtcNow.AddYears(10));
        var pfx = generated.Export(X509ContentType.Pkcs12);
        try
        {
            var persisted = new X509Certificate2(
                pfx,
                (string?)null,
                X509KeyStorageFlags.UserKeySet |
                X509KeyStorageFlags.PersistKeySet |
                X509KeyStorageFlags.Exportable);
            if (!persisted.HasPrivateKey)
            {
                persisted.Dispose();
                throw new CryptographicException(
                    "Windows не сохранила закрытый ключ клиентского TLS-сертификата.");
            }
            Trace("Client certificate imported with persistent user key; private key available");
            return persisted;
        }
        finally
        {
            CryptographicOperations.ZeroMemory(pfx);
        }
    }

    private static async Task<int> PickLoopbackPortAsync(
        int preferredPort,
        CancellationToken cancellationToken)
    {
        if (await IsPortFreeAsync(preferredPort, cancellationToken))
            return preferredPort;

        var listener = new TcpListener(IPAddress.Loopback, 0);
        listener.Start();
        var port = ((IPEndPoint)listener.LocalEndpoint).Port;
        listener.Stop();
        return port;
    }

    private static Task<bool> IsPortFreeAsync(int port, CancellationToken cancellationToken)
    {
        cancellationToken.ThrowIfCancellationRequested();
        try
        {
            var listener = new TcpListener(IPAddress.Loopback, port);
            listener.Start();
            listener.Stop();
            return Task.FromResult(true);
        }
        catch (SocketException)
        {
            return Task.FromResult(false);
        }
    }

    public async ValueTask DisposeAsync()
    {
        if (_channel is not null)
        {
            try
            {
                if (_initialized)
                {
                    await Client.StopAsync(
                        new Empty(),
                        deadline: DateTime.UtcNow.AddSeconds(5));
                }
            }
            catch { /* shutdown is best-effort; do not hide app exit */ }

            try
            {
                if (_initialized)
                {
                    await Client.CloseAsync(
                        new CloseRequest { Mode = SetupMode.GrpcNormal },
                        deadline: DateTime.UtcNow.AddSeconds(5));
                }
            }
            catch { /* the process is exiting; the listener may already be gone */ }
            _channel.Dispose();
        }

        _httpHandler?.Dispose();
        _clientCertificate?.Dispose();

        // Go's c-shared runtime is not designed to be unloaded from a live process.
        // Keep the native module mapped until Windows tears down the Sulfat process.
        GC.KeepAlive(_nativeLibrary);

        _initialized = false;
    }
}
