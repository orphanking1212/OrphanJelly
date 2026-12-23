using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net.Http;
using System.Runtime.InteropServices.WindowsRuntime;
using System.Text;
using System.Threading.Tasks;
using Microsoft.Web.WebView2.Core;
using Windows.ApplicationModel;
using Windows.Storage;
using Windows.Storage.Streams;
using Windows.System.Display;
using Windows.System.Profile;
using Windows.UI.Core;
using Windows.UI.ViewManagement;
using Windows.UI.Xaml;
using Windows.UI.Xaml.Controls;

namespace OrphanJelly
{
    /// The whole app is the full OrphanJelly from inside this package. This page shows it,
    /// and does for it what a web page is not allowed to: talk to any Seerr address.
    public sealed partial class MainPage : Page
    {
        // http, not https: most home servers have no certificate, and a secure page may not talk to them.
        const string Origin = "http://orphanjelly.app";
        static readonly Dictionary<string, string> Types = new Dictionary<string, string>
        {
            [".html"] = "text/html; charset=utf-8", [".js"] = "text/javascript; charset=utf-8", [".mjs"] = "text/javascript; charset=utf-8",
            [".json"] = "application/json", [".wasm"] = "application/wasm", [".css"] = "text/css", [".png"] = "image/png", [".jpg"] = "image/jpeg",
            [".svg"] = "image/svg+xml", [".ttf"] = "font/ttf", [".otf"] = "font/otf", [".woff2"] = "font/woff2", [".frag"] = "application/json",
        };
        readonly HttpClient net = new HttpClient(new HttpClientHandler { UseCookies = false, AllowAutoRedirect = false }) { Timeout = TimeSpan.FromSeconds(30) };
        readonly DisplayRequest awake = new DisplayRequest();
        readonly string root = Path.Combine(Package.Current.InstalledLocation.Path, "web");
        bool keptAwake;

        public MainPage()
        {
            InitializeComponent();
            ApplicationView.GetForCurrentView().SetDesiredBoundsMode(ApplicationViewBoundsMode.UseCoreWindow);
            SystemNavigationManager.GetForCurrentView().BackRequested += (s, e) =>
            {
                // Without this, B closes the app. The page itself knows what to go back to.
                e.Handled = true;
                _ = Web.CoreWebView2?.ExecuteScriptAsync("history.back()");
            };
            Loaded += async (s, e) => { try { await Start(); } catch (Exception x) { Show(x); } };
        }

        void Show(Exception x)
        {
            Trouble.Text = "OrphanJelly could not start.\n\n" + x.Message;
            Trouble.Visibility = Visibility.Visible;
            Log("trouble " + x);
        }

        async Task Start()
        {
            await Web.EnsureCoreWebView2Async();
            var core = Web.CoreWebView2; var settings = core.Settings;
            settings.AreDefaultContextMenusEnabled = false; settings.IsStatusBarEnabled = false; settings.IsZoomControlEnabled = false;
            settings.AreBrowserAcceleratorKeysEnabled = false; settings.IsSwipeNavigationEnabled = false;
            var xbox = AnalyticsInfo.VersionInfo.DeviceFamily == "Windows.Xbox";
            settings.UserAgent += (xbox && !settings.UserAgent.Contains("Xbox") ? " Xbox" : "") + " OrphanJellyApp";
            core.AddWebResourceRequestedFilter(Origin + "/*", CoreWebView2WebResourceContext.All);
            core.WebResourceRequested += Serve;
            core.WebMessageReceived += (s, e) => { var m = e.TryGetWebMessageAsString(); if (m == "play" || m == "stop") Awake(m == "play"); else Log(m); };
            core.ProcessFailed += (s, e) => Log("process failed " + e.ProcessFailedKind);
            core.NavigationCompleted += (s, e) => { Log("opened " + e.IsSuccess); Web.Focus(FocusState.Programmatic); };
            // Links to other sites have nowhere to go on a TV.
            core.NewWindowRequested += (s, e) => e.Handled = true;
            await core.AddScriptToExecuteOnDocumentCreatedAsync(@"
window.ojShell = true;
(() => {
  const say = m => window.chrome.webview.postMessage(m), playing = new Set();
  const listen = root => { for (const n of ['playing', 'pause', 'ended', 'emptied', 'error']) root.addEventListener(n, e => {
    if (!(e.target instanceof HTMLVideoElement)) return;
    n === 'playing' ? playing.add(e.target) : playing.delete(e.target); say(playing.size ? 'play' : 'stop');
  }, true); };
  listen(document);
  // A closed player may never say that it stopped.
  setInterval(() => { if (!playing.size) return; for (const v of playing) if (!v.isConnected || v.paused) playing.delete(v); if (!playing.size) say('stop'); }, 5000);
  // The player sits inside a shadow root, which keeps its events to itself.
  const attach = Element.prototype.attachShadow;
  Element.prototype.attachShadow = function (o) { const r = attach.call(this, o); listen(r); return r; };
  window.addEventListener('error', e => say('page error ' + e.message));
})();");
            // Only the automatic test puts this file here.
            var given = Path.Combine(ApplicationData.Current.LocalFolder.Path, "test-sign-in.json");
            if (File.Exists(given))
            {
                await core.AddScriptToExecuteOnDocumentCreatedAsync(@"(() => { const g = " + File.ReadAllText(given) + @", set = (k, v) => localStorage.setItem('flutter.' + k, JSON.stringify(v));
if (localStorage.getItem('flutter.orphanjelly_session')) return;
set('device_id', 'xboxci'); set('onboarding_complete_v1', true);
set('orphanjelly_session', JSON.stringify({ profile: { id: 'test', name: 'Test', localUrl: g.server, remoteUrl: '' }, token: g.token, userId: g.userId, userName: 'tvtest' })); })();");
            }
            Web.Source = new Uri(Origin + "/app/index.html");
        }

        void Awake(bool on)
        {
            if (on == keptAwake) return;
            keptAwake = on;
            if (on) awake.RequestActive(); else awake.RequestRelease();
        }

        async void Serve(CoreWebView2 core, CoreWebView2WebResourceRequestedEventArgs e)
        {
            var wait = e.GetDeferral();
            try
            {
                var path = Uri.UnescapeDataString(new Uri(e.Request.Uri).AbsolutePath);
                e.Response = path.StartsWith("/net/") ? await Net(core, e.Request) : await Page(core, path);
            }
            catch (Exception x)
            {
                Log("request " + e.Request.Uri + " " + x.Message);
                e.Response = Answer(core, null, 502, "Bad Gateway", "Content-Type: text/plain");
            }
            finally { wait.Complete(); }
        }

        static CoreWebView2WebResourceResponse Answer(CoreWebView2 core, IRandomAccessStream body, int code, string reason, string headers) =>
            core.Environment.CreateWebResourceResponse(body, code, reason, headers);

        async Task<CoreWebView2WebResourceResponse> Page(CoreWebView2 core, string path)
        {
            if (path == "/helper.json") return Answer(core, await Bytes(Encoding.UTF8.GetBytes("{}")), 200, "OK", "Content-Type: application/json");
            var file = Path.GetFullPath(Path.Combine(root, path.TrimStart('/').Replace('/', '\\')));
            if (!file.StartsWith(root + "\\", StringComparison.OrdinalIgnoreCase) || !File.Exists(file)) return Answer(core, null, 404, "Not Found", "");
            var body = await (await StorageFile.GetFileFromPathAsync(file)).OpenReadAsync();
            Types.TryGetValue(Path.GetExtension(file).ToLowerInvariant(), out var type);
            return Answer(core, body, 200, "OK", "Content-Type: " + (type ?? "application/octet-stream") + "\r\nCache-Control: no-cache");
        }

        static async Task<IRandomAccessStream> Bytes(byte[] data)
        {
            var s = new InMemoryRandomAccessStream();
            if (data.Length > 0) await s.WriteAsync(data.AsBuffer());
            s.Seek(0);
            return s;
        }

        /// /net/http/192.168.1.10:5055/api/... : the same request, sent by the app instead of by the page.
        async Task<CoreWebView2WebResourceResponse> Net(CoreWebView2 core, CoreWebView2WebResourceRequest q)
        {
            var asked = new Uri(q.Uri); var parts = asked.PathAndQuery.Substring(5).Split(new[] { '/' }, 2);
            if (parts.Length < 2 || (parts[0] != "http" && parts[0] != "https")) return Answer(core, null, 400, "Bad Request", "");
            using (var send = new HttpRequestMessage(new HttpMethod(q.Method), parts[0] + "://" + parts[1]))
            {
                if (q.Content != null)
                    using (var m = new MemoryStream()) { await q.Content.AsStreamForRead().CopyToAsync(m); send.Content = new ByteArrayContent(m.ToArray()); }
                foreach (var h in q.Headers)
                {
                    var n = h.Key.ToLowerInvariant();
                    if (n == "x-oj-cookie") send.Headers.TryAddWithoutValidation("Cookie", h.Value);
                    else if (n == "content-type") send.Content?.Headers.TryAddWithoutValidation("Content-Type", h.Value);
                    else if (n == "accept" || n == "x-api-key" || n == "authorization") send.Headers.TryAddWithoutValidation(h.Key, h.Value);
                }
                using (var got = await net.SendAsync(send))
                {
                    var head = new StringBuilder("Cache-Control: no-store");
                    if (got.Content.Headers.ContentType != null) head.Append("\r\nContent-Type: " + got.Content.Headers.ContentType);
                    // Pages may not read Set-Cookie.
                    if (got.Headers.TryGetValues("Set-Cookie", out var cookies)) head.Append("\r\nX-OJ-Set-Cookie: " + cookies.First());
                    return Answer(core, await Bytes(await got.Content.ReadAsByteArrayAsync()), (int)got.StatusCode, got.ReasonPhrase ?? "", head.ToString());
                }
            }
        }

        /// The last start's log, for when something goes wrong: LocalState\orphanjelly.log in the Xbox Device Portal. Holds no addresses of films.
        static readonly object Gate = new object();
        static readonly StringBuilder Lines = new StringBuilder();
        static void Log(string line)
        {
            lock (Gate)
            {
                if (Lines.Length > 200000) return;
                Lines.AppendLine(DateTime.Now.ToString("HH:mm:ss ") + line);
                try { File.WriteAllText(Path.Combine(ApplicationData.Current.LocalFolder.Path, "orphanjelly.log"), Lines.ToString()); } catch { }
            }
        }
    }
}
