using System;
using Windows.ApplicationModel.Activation;
using Windows.UI.Xaml;
using Windows.UI.Xaml.Controls;

namespace OrphanJelly
{
    sealed partial class App : Application
    {
        public App()
        {
            // A controller button is not a click to the web engine, so films would refuse to start.
            Environment.SetEnvironmentVariable("WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS", "--autoplay-policy=no-user-gesture-required " +
                // Without this a page may not reach addresses in the home network, which is where Jellyfin is.
                "--disable-features=LocalNetworkAccessChecks,LocalNetworkAccessChecksWarn,BlockInsecurePrivateNetworkRequests");
            // Otherwise the screen flashes white while the page loads.
            Environment.SetEnvironmentVariable("WEBVIEW2_DEFAULT_BACKGROUND_COLOR", "FF0B0B10");
            InitializeComponent();
            // No mouse pointer: the controller moves through the app itself.
            RequiresPointerMode = ApplicationRequiresPointerMode.WhenRequested;
        }

        protected override void OnLaunched(LaunchActivatedEventArgs e)
        {
            if (!(Window.Current.Content is Frame frame)) Window.Current.Content = frame = new Frame();
            if (frame.Content == null) frame.Navigate(typeof(MainPage));
            Window.Current.Activate();
        }
    }
}
