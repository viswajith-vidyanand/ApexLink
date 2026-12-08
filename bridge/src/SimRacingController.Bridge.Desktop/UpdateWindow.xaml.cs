using System.Diagnostics;
using System.Windows;
using SimRacingController.Bridge.Core.Drive;

namespace SimRacingController.Bridge.Desktop;

public partial class UpdateWindow : Window
{
    private readonly UpdateManifest info;

    public UpdateWindow(UpdateManifest info)
    {
        this.info = info;
        InitializeComponent();
        VersionText.Text = info.Version.Length > 0
            ? $"ApexLink v{info.Version} is ready"
            : "A newer ApexLink build is ready";
    }

    private void Download_Click(object sender, RoutedEventArgs e)
    {
        var url = info.WindowsSetupUrl.Length > 0 ? info.WindowsSetupUrl : info.ReleaseUrl;
        if (url.Length > 0)
        {
            try
            {
                Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
            }
            catch
            {
                // Opening the browser is best-effort; the user can grab the
                // same release from the GitHub Releases page manually.
            }
        }

        Close();
    }

    private void Later_Click(object sender, RoutedEventArgs e) => Close();
}
