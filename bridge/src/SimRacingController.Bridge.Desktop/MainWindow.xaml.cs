using System.Diagnostics;
using System.IO;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Runtime.InteropServices;
using System.Text.Json;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Microsoft.Win32;
using Nefarius.ViGEm.Client.Exceptions;
using QRCoder;
using SimRacingController.Bridge.Core.Drive;
using SimRacingController.Bridge.Core.Telemetry;
using SimRacingController.Bridge.Gamepad;

namespace SimRacingController.Bridge.Desktop;

public partial class MainWindow : Window
{
    private const string ViGEmBusReleaseUrl = "https://github.com/nefarius/ViGEmBus/releases/tag/v1.22.0";
    private const int DwmwaUseImmersiveDarkMode = 20;
    private const int DwmwaCaptionColor = 35;
    private const int RevLedCount = 12;

    private static readonly Duration FastEaseDuration = TimeSpan.FromMilliseconds(160);
    private static readonly Duration DrawerDuration = TimeSpan.FromMilliseconds(220);

    private static readonly Color LedUnlitColor = Color.FromRgb(0x24, 0x20, 0x22);
    private static readonly Color ThrottleGreenColor = Color.FromRgb(0x1C, 0xE8, 0x8A);
    private static readonly Color CautionAmberColor = Color.FromRgb(0xFF, 0xB8, 0x00);
    private static readonly Color BrakeRedColor = Color.FromRgb(0xFF, 0x3B, 0x4E);

    private CancellationTokenSource? sessionCancellation;
    private Task? sessionTask;
    private List<string> laptopAddresses = [];
    private int selectedIpIndex;
    private bool logExpanded;
    private bool captureDrawerOpen;
    private bool closingAfterStop;
    private bool useUniversalProfile;
    private bool wasPaired;
    private string? lastGear;
    private string lastDisplayedTitle = string.Empty;
    private DispatcherTimer? copyResetTimer;
    private DispatcherTimer? qrRefreshTimer;
    private DispatcherTimer? bootSweepTimer;
    private int bootSweepStep;
    private Storyboard? qrPulseStoryboard;
    private Storyboard? statusPulseStoryboard;
    private readonly List<Border> revLeds = [];

    public MainWindow()
    {
        InitializeComponent();
        BuildRevLedBar();
        Loaded += MainWindow_Loaded;
        Closing += MainWindow_Closing;
    }

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        TryApplyDarkWindowChrome();
    }

    private void BuildRevLedBar()
    {
        RevLedPanel.Children.Clear();
        revLeds.Clear();
        for (var i = 0; i < RevLedCount; i++)
        {
            var cell = new Border
            {
                Background = new SolidColorBrush(LedUnlitColor),
                CornerRadius = new CornerRadius(5),
                Margin = new Thickness(i == 0 ? 0 : 1.5, 0, i == RevLedCount - 1 ? 0 : 1.5, 0),
            };
            revLeds.Add(cell);
            RevLedPanel.Children.Add(cell);
        }
    }

    private void MainWindow_Loaded(object sender, RoutedEventArgs e)
    {
        laptopAddresses = NetworkInterface.GetAllNetworkInterfaces()
            .Where(adapter => adapter.OperationalStatus == OperationalStatus.Up)
            .SelectMany(adapter => adapter.GetIPProperties().UnicastAddresses)
            .Select(unicast => unicast.Address)
            .Where(address => address.AddressFamily == AddressFamily.InterNetwork)
            .Select(address => address.ToString())
            .Where(address => !address.StartsWith("169.254.", StringComparison.Ordinal))
            .Append("127.0.0.1")
            .Distinct()
            .OrderBy(address => address == "127.0.0.1" ? 1 : 0)
            .ThenBy(address => address, StringComparer.Ordinal)
            .ToList();

        selectedIpIndex = 0;
        UpdateLaptopIpPill();
        CycleIpButton.Visibility = laptopAddresses.Count > 1 ? Visibility.Visible : Visibility.Collapsed;

        var saved = DesktopBridgeSettings.LoadOrDefault();
        PhoneIpBox.Text = saved.PhoneIp;
        SessionBox.Text = saved.SessionId;
        CaptureEnabledBox.IsChecked = saved.CaptureEnabled;
        MapLeftBox.Text = saved.MapLeft.ToString();
        MapTopBox.Text = saved.MapTop.ToString();
        MapWidthBox.Text = saved.MapWidth.ToString();
        MapHeightBox.Text = saved.MapHeight.ToString();
        LightsSampleBox.IsChecked = saved.LightsSampleEnabled;
        LightsXBox.Text = saved.LightsPixelX.ToString();
        LightsYBox.Text = saved.LightsPixelY.ToString();
        RefreshPairQrThumb();
        RenderDeviceTitle("Awaiting Phone", isConnected: false, animate: true);
        StartQrPulse();

        if (!IsViGEmBusInstalled())
        {
            HeaderSubText.Text = "WIN · VIGEMBUS MISSING";
            VirtualOutputDetail.Text = "ViGEmBus missing";
            VirtualOutputDot.Fill = (Brush)FindResource("Amber");
            ShowValidation(
                "ViGEmBus driver not detected — install once so Windows sees a virtual Xbox 360 gamepad.",
                offerViGEmBusLink: true,
                warning: true);
            Log("ViGEmBus driver missing. Install it from GET VIGEMBUS or the Windows Setup installer.");
        }
        else
        {
            HeaderSubText.Text = "WIN · VIGEMBUS V1.22";
            VirtualOutputDetail.Text = "Xbox 360 #1 Ready";
            VirtualOutputDot.Fill = (Brush)FindResource("Route");
            Log("Ready · Match Session PIN & start.");
        }

        ApplyProfileSelection();
        ScheduleSnapshot("desktop-bridge-stopped.png", 680);
    }

    private void MinimizeWindow_Click(object sender, RoutedEventArgs e) =>
        WindowState = WindowState.Minimized;

    private void MaximizeWindow_Click(object sender, RoutedEventArgs e) =>
        WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;

    private void CloseWindow_Click(object sender, RoutedEventArgs e) =>
        Close();

    private void RenderDeviceTitle(string title, bool isConnected, bool animate)
    {
        if (string.Equals(title, lastDisplayedTitle, StringComparison.Ordinal) && DeviceNamePanel.Children.Count > 0)
        {
            var sameBrush = (Brush)FindResource(isConnected ? "Ink" : "Ink");
            foreach (var child in DeviceNamePanel.Children.OfType<TextBlock>())
            {
                child.Foreground = sameBrush;
            }
            return;
        }

        lastDisplayedTitle = title;
        DeviceNameText.Text = title;
        DeviceNamePanel.Children.Clear();

        var ink = (Brush)FindResource("Ink");
        var index = 0;
        foreach (var ch in title)
        {
            var translate = new TranslateTransform(0, animate ? 14 : 0);
            var scale = new ScaleTransform(animate ? 0.85 : 1.0, animate ? 0.85 : 1.0);
            var group = new TransformGroup();
            group.Children.Add(scale);
            group.Children.Add(translate);

            var letter = new TextBlock
            {
                Text = ch == ' ' ? "\u00A0" : ch.ToString(),
                FontSize = 34,
                FontWeight = FontWeights.Bold,
                Foreground = ink,
                RenderTransformOrigin = new Point(0.5, 0.5),
                RenderTransform = group,
                Opacity = animate ? 0 : 1,
            };
            DeviceNamePanel.Children.Add(letter);

            if (animate)
            {
                var delay = TimeSpan.FromMilliseconds(index * 18);
                var duration = TimeSpan.FromMilliseconds(240);
                var ease = new CubicEase { EasingMode = EasingMode.EaseOut };

                var opacityAnim = new DoubleAnimation(0, 1, duration)
                {
                    BeginTime = delay,
                    EasingFunction = ease,
                };
                var yAnim = new DoubleAnimation(14, 0, duration)
                {
                    BeginTime = delay,
                    EasingFunction = ease,
                };
                var scaleAnim = new DoubleAnimation(0.85, 1.0, duration)
                {
                    BeginTime = delay,
                    EasingFunction = ease,
                };

                letter.BeginAnimation(OpacityProperty, opacityAnim);
                translate.BeginAnimation(TranslateTransform.YProperty, yAnim);
                scale.BeginAnimation(ScaleTransform.ScaleXProperty, scaleAnim);
                scale.BeginAnimation(ScaleTransform.ScaleYProperty, scaleAnim);
            }

            index++;
        }
    }

    private void StartQrPulse()
    {
        qrPulseStoryboard?.Stop(this);
        QrPulseRing.Opacity = 0.65;
        QrPulseScale.ScaleX = 0.94;
        QrPulseScale.ScaleY = 0.94;

        var duration = TimeSpan.FromSeconds(2.0);
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };

        var sx = new DoubleAnimation(0.94, 1.12, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };
        var sy = new DoubleAnimation(0.94, 1.12, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };
        var op = new DoubleAnimation(0.65, 0.0, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };

        Storyboard.SetTarget(sx, QrPulseRing);
        Storyboard.SetTargetProperty(sx, new PropertyPath("(UIElement.RenderTransform).(ScaleTransform.ScaleX)"));
        Storyboard.SetTarget(sy, QrPulseRing);
        Storyboard.SetTargetProperty(sy, new PropertyPath("(UIElement.RenderTransform).(ScaleTransform.ScaleY)"));
        Storyboard.SetTarget(op, QrPulseRing);
        Storyboard.SetTargetProperty(op, new PropertyPath(OpacityProperty));

        qrPulseStoryboard = new Storyboard();
        qrPulseStoryboard.Children.Add(sx);
        qrPulseStoryboard.Children.Add(sy);
        qrPulseStoryboard.Children.Add(op);
        qrPulseStoryboard.Begin(this, isControllable: true);
    }

    private void StopQrPulse()
    {
        qrPulseStoryboard?.Stop(this);
        QrPulseRing.Opacity = 0;
    }

    private void StartStatusPulse()
    {
        statusPulseStoryboard?.Stop(this);
        var duration = TimeSpan.FromSeconds(1.8);
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };

        var sx = new DoubleAnimation(0.8, 1.85, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };
        var sy = new DoubleAnimation(0.8, 1.85, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };
        var op = new DoubleAnimation(0.7, 0.0, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };

        Storyboard.SetTarget(sx, StatusPulseRing);
        Storyboard.SetTargetProperty(sx, new PropertyPath("(UIElement.RenderTransform).(ScaleTransform.ScaleX)"));
        Storyboard.SetTarget(sy, StatusPulseRing);
        Storyboard.SetTargetProperty(sy, new PropertyPath("(UIElement.RenderTransform).(ScaleTransform.ScaleY)"));
        Storyboard.SetTarget(op, StatusPulseRing);
        Storyboard.SetTargetProperty(op, new PropertyPath(OpacityProperty));

        statusPulseStoryboard = new Storyboard();
        statusPulseStoryboard.Children.Add(sx);
        statusPulseStoryboard.Children.Add(sy);
        statusPulseStoryboard.Children.Add(op);
        statusPulseStoryboard.Begin(this, isControllable: true);
    }

    private void StopStatusPulse()
    {
        statusPulseStoryboard?.Stop(this);
        StatusPulseRing.Opacity = 0;
    }

    private void PlaySuccessPop()
    {
        var ease = new BackEase { Amplitude = 0.5, EasingMode = EasingMode.EaseOut };
        var sx = new DoubleAnimation(0.92, 1.0, TimeSpan.FromMilliseconds(260)) { EasingFunction = ease };
        var sy = new DoubleAnimation(0.92, 1.0, TimeSpan.FromMilliseconds(260)) { EasingFunction = ease };
        StartStopScale.BeginAnimation(ScaleTransform.ScaleXProperty, sx);
        StartStopScale.BeginAnimation(ScaleTransform.ScaleYProperty, sy);
    }

    private void PlayRumbleShake()
    {
        var shakeX = new DoubleAnimationUsingKeyFrames();
        shakeX.KeyFrames.Add(new LinearDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.Zero)));
        shakeX.KeyFrames.Add(new LinearDoubleKeyFrame(-4, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(60))));
        shakeX.KeyFrames.Add(new LinearDoubleKeyFrame(4, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(125))));
        shakeX.KeyFrames.Add(new LinearDoubleKeyFrame(-3, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(190))));
        shakeX.KeyFrames.Add(new LinearDoubleKeyFrame(3, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(255))));
        shakeX.KeyFrames.Add(new LinearDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(320))));

        var shakeDeg = new DoubleAnimationUsingKeyFrames();
        shakeDeg.KeyFrames.Add(new LinearDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.Zero)));
        shakeDeg.KeyFrames.Add(new LinearDoubleKeyFrame(-0.8, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(60))));
        shakeDeg.KeyFrames.Add(new LinearDoubleKeyFrame(0.8, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(125))));
        shakeDeg.KeyFrames.Add(new LinearDoubleKeyFrame(-0.5, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(190))));
        shakeDeg.KeyFrames.Add(new LinearDoubleKeyFrame(0.5, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(255))));
        shakeDeg.KeyFrames.Add(new LinearDoubleKeyFrame(0, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(320))));

        RumbleTranslate.BeginAnimation(TranslateTransform.XProperty, shakeX);
        RumbleRotate.BeginAnimation(RotateTransform.AngleProperty, shakeDeg);
    }

    private static bool IsViGEmBusInstalled()
    {
        try
        {
            using var key = Registry.LocalMachine.OpenSubKey(@"SYSTEM\CurrentControlSet\Services\ViGEmBus");
            return key is not null;
        }
        catch
        {
            return false;
        }
    }

    private void OpenViGEmBus_Click(object sender, RoutedEventArgs e)
    {
        try
        {
            Process.Start(new ProcessStartInfo(ViGEmBusReleaseUrl) { UseShellExecute = true });
            Log($"Opened official ViGEmBus download page ({ViGEmBusReleaseUrl}).");
        }
        catch (Exception ex)
        {
            ShowValidation($"Open {ViGEmBusReleaseUrl} in your browser ({ex.Message}).", offerViGEmBusLink: false);
        }
    }

    private void UpdateLaptopIpPill()
    {
        var ip = laptopAddresses.Count > 0 ? laptopAddresses[selectedIpIndex] : "127.0.0.1";
        LaptopIpText.Text = $"IP {ip}";
        HostEndpointText.Text = $"{ip}:20128";
    }

    private void CycleIp_Click(object sender, RoutedEventArgs e)
    {
        if (laptopAddresses.Count <= 1) return;
        selectedIpIndex = (selectedIpIndex + 1) % laptopAddresses.Count;
        UpdateLaptopIpPill();
        RefreshPairQrThumb();
        Log($"Selected laptop IPv4 {laptopAddresses[selectedIpIndex]}.");
        if (PairOverlay.Visibility == Visibility.Visible)
        {
            RefreshPairQr();
        }
    }

    private void CopyIp_Click(object sender, RoutedEventArgs e)
    {
        var address = laptopAddresses.Count > 0 ? laptopAddresses[selectedIpIndex] : "127.0.0.1";
        try
        {
            Clipboard.SetText(address);
            CopyHintText.Text = " · COPIED";
            CopyHintText.Foreground = (Brush)FindResource("Route");
            copyResetTimer?.Stop();
            copyResetTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.5) };
            copyResetTimer.Tick += (_, _) =>
            {
                copyResetTimer?.Stop();
                CopyHintText.Text = " · COPY";
                CopyHintText.Foreground = (Brush)FindResource("Muted");
            };
            copyResetTimer.Start();
            Log($"Copied laptop IPv4 {address}.");
        }
        catch (ExternalException ex)
        {
            Log($"Clipboard unavailable ({ex.Message}); laptop IPv4 is {address}.");
        }
    }

    private void TogglePair_Click(object sender, RoutedEventArgs e)
    {
        if (PairOverlay.Visibility == Visibility.Visible)
        {
            PairOverlay.Visibility = Visibility.Collapsed;
            return;
        }

        RefreshPairQr();
        if (PairQrImage.Source is not null)
        {
            PairOverlay.Visibility = Visibility.Visible;
        }
    }

    private void ClosePair_Click(object sender, RoutedEventArgs e) =>
        PairOverlay.Visibility = Visibility.Collapsed;

    private void PairBackdrop_MouseDown(object sender, MouseButtonEventArgs e) =>
        PairOverlay.Visibility = Visibility.Collapsed;

    private BitmapImage? BuildPairQrImage(out string host, out uint session)
    {
        host = laptopAddresses.Count > 0 ? laptopAddresses[selectedIpIndex] : "127.0.0.1";
        if (!uint.TryParse(SessionBox.Text.Trim(), out session) || session == 0)
        {
            return null;
        }

        var payload = JsonSerializer.Serialize(new { app = "ApexLink", v = 1, host, session });
        var generator = new QRCodeGenerator();
        var data = generator.CreateQrCode(payload, QRCodeGenerator.ECCLevel.M);
        var png = new PngByteQRCode(data).GetGraphic(20);

        using var stream = new MemoryStream(png);
        var image = new BitmapImage();
        image.BeginInit();
        image.CacheOption = BitmapCacheOption.OnLoad;
        image.StreamSource = stream;
        image.EndInit();
        image.Freeze();
        return image;
    }

    private void RefreshPairQr()
    {
        var image = BuildPairQrImage(out var host, out var session);
        if (image is null)
        {
            ShowValidation("Enter a valid Session ID to generate a pairing QR code.");
            PairOverlay.Visibility = Visibility.Collapsed;
            return;
        }

        PairQrImage.Source = image;
        PairQrThumb.Source = image;
        PairInfoText.Text = $"Host {host} · Session {session}";
        Log($"Pairing QR refreshed for {host} (session {session}).");
    }

    private void RefreshPairQrThumb()
    {
        var image = BuildPairQrImage(out _, out _);
        if (image is not null)
        {
            PairQrThumb.Source = image;
        }

        var pin = SessionBox.Text.Trim();
        QrPinBadge.Text = string.IsNullOrWhiteSpace(pin) ? "PIN: —" : $"PIN: {pin}";
    }

    private void ProfileFh6_Click(object sender, RoutedEventArgs e)
    {
        useUniversalProfile = false;
        ApplyProfileSelection();
        Log("Active profile: Forza Horizon 6 (UDP 20127 telemetry + Xbox 360 #1).");
    }

    private void ProfileUniversal_Click(object sender, RoutedEventArgs e)
    {
        useUniversalProfile = true;
        ApplyProfileSelection();
        Log("Active profile: Universal PC & Browser (standard Xbox 360 XInput).");
    }

    private void ApplyProfileSelection()
    {
        var elevated = (Brush)FindResource("Elevated");
        var hairline = (Brush)FindResource("Hairline");
        var crimson = (Brush)FindResource("CriticalBright");
        var route = (Brush)FindResource("Route");
        var muted = (Brush)FindResource("Muted");
        var ink = (Brush)FindResource("Ink");

        ProfileFh6Button.Background = useUniversalProfile ? Brushes.Transparent : elevated;
        ProfileFh6Button.BorderBrush = useUniversalProfile ? hairline : crimson;
        ProfileFh6Button.Foreground = useUniversalProfile ? muted : ink;
        ProfileFh6Mark.Text = useUniversalProfile ? "○" : "●";
        ProfileFh6Mark.Foreground = useUniversalProfile ? muted : crimson;

        ProfileUniversalButton.Background = useUniversalProfile ? elevated : Brushes.Transparent;
        ProfileUniversalButton.BorderBrush = useUniversalProfile ? route : hairline;
        ProfileUniversalButton.Foreground = useUniversalProfile ? ink : muted;
        ProfileUniversalMark.Text = useUniversalProfile ? "●" : "○";
        ProfileUniversalMark.Foreground = useUniversalProfile ? route : muted;

        Fh6GuideText.Text = useUniversalProfile
            ? "XInput ready for Assetto Corsa, LibreCorsa & PC games"
            : "FH6 Data Out: 127.0.0.1 : 20127";
    }

    private void Calibrate_Click(object sender, RoutedEventArgs e) =>
        SetCaptureDrawer(true);

    private void TestRumble_Click(object sender, RoutedEventArgs e)
    {
        PlayRumbleShake();
        DriveSessionRunner.RequestTestPattern();
        Log("Requested gamepad test pattern (steering sweep) — watch joy.cpl.");
    }

    private void PairThumb_MouseDown(object sender, MouseButtonEventArgs e)
    {
        RefreshPairQr();
        if (PairQrImage.Source is not null)
        {
            PairOverlay.Visibility = Visibility.Visible;
        }
    }

    private void SessionBox_TextChanged(object sender, TextChangedEventArgs e)
    {
        qrRefreshTimer?.Stop();
        qrRefreshTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(500) };
        qrRefreshTimer.Tick += (_, _) =>
        {
            qrRefreshTimer?.Stop();
            RefreshPairQrThumb();
        };
        qrRefreshTimer.Start();
    }

    private void ToggleCaptureDrawer_Click(object sender, RoutedEventArgs e) =>
        SetCaptureDrawer(!captureDrawerOpen);

    private void CloseCaptureDrawer_Click(object sender, RoutedEventArgs e) =>
        SetCaptureDrawer(false);

    private void CaptureBackdrop_MouseDown(object sender, MouseButtonEventArgs e) =>
        SetCaptureDrawer(false);

    private void SetCaptureDrawer(bool open)
    {
        captureDrawerOpen = open;
        var ease = new CubicEase { EasingMode = open ? EasingMode.EaseOut : EasingMode.EaseIn };

        if (open)
        {
            CaptureOverlay.Visibility = Visibility.Visible;
        }

        var slide = new DoubleAnimation(open ? 0 : 340, DrawerDuration) { EasingFunction = ease };
        var fade = new DoubleAnimation(open ? 1 : 0, DrawerDuration) { EasingFunction = ease };
        if (!open)
        {
            slide.Completed += (_, _) =>
            {
                if (!captureDrawerOpen)
                {
                    CaptureOverlay.Visibility = Visibility.Collapsed;
                }
            };
        }

        CaptureDrawerTranslate.BeginAnimation(TranslateTransform.XProperty, slide);
        CaptureBackdrop.BeginAnimation(OpacityProperty, fade);
        if (open)
        {
            ScheduleSnapshot("desktop-bridge-capture.png", 260);
        }
    }

    private void ToggleLogDrawer_Click(object sender, RoutedEventArgs e)
    {
        logExpanded = !logExpanded;
        LogToggleButton.Content = logExpanded ? "LOG ▴" : "LOG ▾";
        var anim = new DoubleAnimation(logExpanded ? 132 : 0, DrawerDuration)
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
        };
        LogPanel.BeginAnimation(HeightProperty, anim);
    }

    private void TestCapture_Click(object sender, RoutedEventArgs e)
    {
        if (!TryReadCaptureSettings(forceEnabled: true, out var captureSettings, out var error))
        {
            ShowValidation(error);
            return;
        }

        ClearValidation();
        try
        {
            var preview = ScreenRegionCapturer.CapturePreview(captureSettings!);
            var lightsLabel = preview.LightsOn switch
            {
                true => "lights ON",
                false => "lights OFF",
                null => "lights n/a",
            };
            Log($"Capture test OK: {preview.Width}x{preview.Height} JPEG ({preview.JpegBytes.Length} B), {lightsLabel}.");
        }
        catch (Exception ex)
        {
            ShowValidation($"Capture test failed: {ex.Message}");
            Log($"Capture test failed: {ex.Message}");
        }
    }

    private void PauseResume_Click(object sender, RoutedEventArgs e)
    {
        if (sessionTask is not { IsCompleted: false }) return;
        var nextPaused = !DriveSessionRunner.IsPaused;
        DriveSessionRunner.SetPaused(nextPaused);
        UpdatePauseButtonVisual(nextPaused);
        Log(nextPaused
            ? "Bridge stream paused; virtual controller outputs neutralized."
            : "Bridge stream resumed.");
    }

    private void UpdatePauseButtonVisual(bool paused)
    {
        PauseResumeButton.Content = paused ? "Resume" : "Pause";
        PauseResumeButton.Background = (Brush)FindResource(paused ? "AmberContainer" : "Elevated");
        PauseResumeButton.BorderBrush = (Brush)FindResource(paused ? "Amber" : "Hairline");
        PauseResumeButton.Foreground = (Brush)FindResource(paused ? "Amber" : "Ink");

        if (paused)
        {
            StatusText.Text = "Paused";
            StatusText.Foreground = (Brush)FindResource("Amber");
            StatusDot.Fill = (Brush)FindResource("Amber");
            HeroEyebrowText.Text = "STREAM PAUSED";
            HeroEyebrowText.Foreground = (Brush)FindResource("Amber");
            HeroEyebrowDot.Fill = (Brush)FindResource("Amber");
            DriverStateBadge.Text = "PAUSED";
            DriverStateBadge.Foreground = (Brush)FindResource("Amber");
        }
    }

    private void StartStop_Click(object sender, RoutedEventArgs e)
    {
        if (sessionTask is { IsCompleted: false })
        {
            StopBootSweep();
            StartStopButton.IsEnabled = false;
            sessionCancellation?.Cancel();
            StatusText.Text = "STOPPING";
            Log("Stopping; neutralizing controller input.");
            return;
        }

        if (!DriveConnectionSettings.TryCreate(
                PhoneIpBox.Text,
                SessionBox.Text,
                out var settings,
                out var error))
        {
            ShowValidation(error);
            return;
        }

        if (!TryReadCaptureSettings(forceEnabled: false, out var captureSettings, out var captureError))
        {
            ShowValidation(captureError);
            return;
        }

        SaveCurrentSettings(captureSettings!);
        ClearValidation();
        LogBox.Clear();
        wasPaired = false;
        sessionCancellation = new CancellationTokenSource();
        SetRunning(true);
        StartBootSweep();
        Log($"Starting bridge for phone {settings!.PhoneIp} on session {settings.SessionId}.");

        Func<uint, uint, byte[]?>? captureCallback = captureSettings!.Enabled
            ? (sid, seq) => ScreenRegionCapturer.CapturePacket(captureSettings, sid, seq)
            : null;

        var cancellation = sessionCancellation;
        sessionTask = Task.Run(() => DriveSessionRunner.RunAsync(
            settings.PhoneIp,
            settings.SessionId,
            cancellation.Token,
            Log,
            UpdateLiveSnapshot,
            captureCallback));
        _ = ObserveSessionAsync(sessionTask, cancellation);
    }

    private void StartBootSweep()
    {
        StopBootSweep();
        bootSweepStep = 0;
        bootSweepTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(15) };
        bootSweepTimer.Tick += (_, _) =>
        {
            bootSweepStep += 2;
            if (bootSweepStep <= RevLedCount)
            {
                SetRevLedRatio(bootSweepStep / (double)RevLedCount);
            }
            else if (bootSweepStep <= RevLedCount + 8)
            {
                var down = (RevLedCount + 8 - bootSweepStep) / 8.0;
                SetRevLedRatio(down);
            }
            else
            {
                SetRevLedRatio(0);
                StopBootSweep();
            }
        };
        bootSweepTimer.Start();
    }

    private void StopBootSweep()
    {
        bootSweepTimer?.Stop();
        bootSweepTimer = null;
    }

    private void ShowValidation(string? message, bool offerViGEmBusLink = false, bool warning = false)
    {
        var hasMessage = !string.IsNullOrWhiteSpace(message);
        ValidationText.Text = message ?? string.Empty;
        ValidationText.Foreground = (Brush)FindResource(warning ? "Amber" : "CriticalBright");
        ValidationText.Visibility = hasMessage ? Visibility.Visible : Visibility.Collapsed;
        GetViGEmBusButton.Visibility = hasMessage && offerViGEmBusLink ? Visibility.Visible : Visibility.Collapsed;
        ValidationPanel.Visibility = hasMessage ? Visibility.Visible : Visibility.Collapsed;
    }

    private void ClearValidation() => ShowValidation(null);

    private bool TryReadCaptureSettings(
        bool forceEnabled,
        out HudCaptureSettings? settings,
        out string? error)
    {
        return HudCaptureSettings.TryCreate(
            forceEnabled || (CaptureEnabledBox.IsChecked ?? false),
            MapLeftBox.Text,
            MapTopBox.Text,
            MapWidthBox.Text,
            MapHeightBox.Text,
            LightsSampleBox.IsChecked ?? false,
            LightsXBox.Text,
            LightsYBox.Text,
            out settings,
            out error);
    }

    private void SaveCurrentSettings(HudCaptureSettings capture)
    {
        DesktopBridgeSettings.TrySave(new DesktopBridgeSettings(
            PhoneIp: PhoneIpBox.Text.Trim(),
            SessionId: SessionBox.Text.Trim(),
            CaptureEnabled: CaptureEnabledBox.IsChecked ?? false,
            MapLeft: capture.MapLeft,
            MapTop: capture.MapTop,
            MapWidth: capture.MapWidth,
            MapHeight: capture.MapHeight,
            LightsSampleEnabled: capture.LightsSampleEnabled,
            LightsPixelX: capture.LightsPixelX,
            LightsPixelY: capture.LightsPixelY));
    }

    private void UpdateLiveSnapshot(DriveSessionSnapshot snapshot)
    {
        if (!Dispatcher.CheckAccess())
        {
            Dispatcher.BeginInvoke(() => UpdateLiveSnapshot(snapshot));
            return;
        }

        var paused = DriveSessionRunner.IsPaused;
        DriverStateBadge.Text = paused ? "PAUSED" : snapshot.ControlsNeutral ? "NEUTRAL" : "ACTIVE";
        DriverStateBadge.Foreground = (Brush)FindResource(paused ? "Amber" : snapshot.ControlsNeutral ? "Route" : "Amber");

        SteerPctText.Text = $"{snapshot.Steering * 100:+0;-0;0}%";
        var halfTrack = Math.Max(0, (SteerIndicator.Parent as FrameworkElement)?.ActualWidth / 2 - 12 ?? 80);
        AnimateTranslate(SteerTranslate, snapshot.Steering * halfTrack);

        ThrottlePctText.Text = $"{snapshot.Throttle * 100:0}%";
        BrakePctText.Text = $"{snapshot.Brake * 100:0}%";
        AnimateWidth(ThrottleFill, ThrottleTrack.ActualWidth * Math.Clamp(snapshot.Throttle, 0, 1));
        AnimateWidth(BrakeFill, BrakeTrack.ActualWidth * Math.Clamp(snapshot.Brake, 0, 1));

        PacketStatsText.Text = $"{snapshot.ControlPacketsAccepted} pkts · {snapshot.MapFramesSent} maps";

        var paired = !string.IsNullOrWhiteSpace(snapshot.PairedPhoneAddress);
        if (paired)
        {
            RenderDeviceTitle($"Phone · {snapshot.PairedPhoneAddress}", isConnected: true, animate: !wasPaired);
            if (!wasPaired)
            {
                wasPaired = true;
                PlaySuccessPop();
                StopQrPulse();
            }

            DeviceDetailText.Text = $"Session {SessionBox.Text.Trim()} · {FormatAge(snapshot.ControlAgeSeconds)} · {snapshot.ControlPacketsAccepted:N0} pkts";
            if (!paused)
            {
                StatusText.Text = $"Connected · {FormatAge(snapshot.ControlAgeSeconds)}";
                StatusText.Foreground = (Brush)FindResource("Route");
                StatusDot.Fill = (Brush)FindResource("Route");
                HeroEyebrowText.Text = "DEVICE LINKED";
                HeroEyebrowText.Foreground = (Brush)FindResource("Route");
                HeroEyebrowDot.Fill = (Brush)FindResource("Route");
            }
        }
        else
        {
            RenderDeviceTitle("Listening for Phone…", isConnected: false, animate: false);
            DeviceDetailText.Text = "Point the ApexLink phone scanner at the QR card to pair.";
            if (!paused)
            {
                StatusText.Text = "Listening";
                StatusText.Foreground = (Brush)FindResource("Route");
                StatusDot.Fill = (Brush)FindResource("Route");
                HeroEyebrowText.Text = "HANDSHAKING";
                HeroEyebrowText.Foreground = (Brush)FindResource("Amber");
                HeroEyebrowDot.Fill = (Brush)FindResource("Amber");
            }
        }

        GameNameText.Text = snapshot.TelemetryState switch
        {
            Fh6TelemetryFreshness.Live => "Forza UDP 20127 · LIVE",
            Fh6TelemetryFreshness.NotRacingOrPaused => "Forza UDP 20127 · PAUSED",
            Fh6TelemetryFreshness.Stale => "Forza UDP 20127 · STALE",
            _ => "Forza UDP 20127",
        };
        GameDot.Fill = (Brush)FindResource(
            snapshot.TelemetryState == Fh6TelemetryFreshness.Live
                ? "Route"
                : snapshot.TelemetryPacketsReceived > 0 ? "Amber" : "Muted");
        GameDetailText.Text = snapshot.TelemetryPacketsReceived > 0
            ? $" · {snapshot.TelemetryPacketsReceived:N0} pkts"
            : " · Waiting";

        var steerHalfWidth = Math.Max(0, SteerTrack.ActualWidth / 2 - 2);
        SteerFill.HorizontalAlignment = snapshot.Steering >= 0
            ? HorizontalAlignment.Right
            : HorizontalAlignment.Left;
        AnimateWidth(SteerFill, steerHalfWidth * Math.Abs(snapshot.Steering));

        SetMappedActive(MapHandbrake, (snapshot.Buttons & 0x1000) != 0, "Ink");
        SetMappedActive(MapShiftDown, (snapshot.Buttons & 0x4000) != 0, "Ink");
        SetMappedActive(MapShiftUp, (snapshot.Buttons & 0x2000) != 0, "Ink");
        SetMappedActive(MapRewind, (snapshot.Buttons & 0x8000) != 0, "Amber", "AmberContainer");

        var live = snapshot.TelemetryState == Fh6TelemetryFreshness.Live;
        TelemetryStateText.Text = snapshot.TelemetryState switch
        {
            Fh6TelemetryFreshness.Live => "LIVE",
            Fh6TelemetryFreshness.NotRacingOrPaused => "PAUSED",
            Fh6TelemetryFreshness.Stale => "STALE",
            _ => "WAITING",
        };
        TelemetryStateText.Foreground = (Brush)FindResource(live ? "Route" : "Amber");

        if (live && snapshot.Rpm is { } rpm)
        {
            StopBootSweep();
            var ratio = Math.Clamp(rpm / 8000.0, 0, 1);
            SetRevLedRatio(ratio);

            RpmText.Text = $"{rpm:N0} RPM";
            RpmText.Foreground = (Brush)FindResource("Ink");
            var gear = snapshot.Gear;
            if (gear != lastGear && gear is not null)
            {
                lastGear = gear;
                AnimateGearPop();
            }
            GearText.Text = gear ?? "—";
            GearText.FontSize = gear is null ? 24 : 52;
            GearText.LineHeight = gear is null ? 24 : 52;
            GearText.FontWeight = gear is null ? FontWeights.SemiBold : FontWeights.ExtraBold;
            GearText.Foreground = (Brush)FindResource(gear is null ? "Muted" : "CriticalBright");
            GearUnderline.Background = (Brush)FindResource(gear is null ? "Hairline" : ratio >= 0.8 ? "CriticalBright" : "Route");

            SpeedText.Text = snapshot.SpeedKph is { } kph ? $"{kph:0}" : "—";
            SpeedText.FontSize = snapshot.SpeedKph is null ? 20 : 30;
            SpeedText.FontWeight = snapshot.SpeedKph is null ? FontWeights.SemiBold : FontWeights.Bold;
            SpeedText.Foreground = (Brush)FindResource(snapshot.SpeedKph is null ? "Muted" : "Ink");
        }
        else if (bootSweepTimer is null)
        {
            SetRevLedRatio(0);
            RpmText.Text = "— RPM";
            RpmText.Foreground = (Brush)FindResource("Muted");
            lastGear = null;
            GearText.Text = "—";
            GearText.FontSize = 24;
            GearText.LineHeight = 24;
            GearText.FontWeight = FontWeights.SemiBold;
            GearText.Foreground = (Brush)FindResource("Muted");
            GearUnderline.Background = (Brush)FindResource("Hairline");
            SpeedText.Text = "—";
            SpeedText.FontSize = 20;
            SpeedText.FontWeight = FontWeights.SemiBold;
            SpeedText.Foreground = (Brush)FindResource("Muted");
        }
    }

    private void SetRevLedRatio(double ratio)
    {
        var clamped = Math.Clamp(ratio, 0, 1);
        var exactLit = clamped * RevLedCount;
        for (var i = 0; i < revLeds.Count; i++)
        {
            var litColor = i >= 8
                ? BrakeRedColor
                : i >= 5
                    ? CautionAmberColor
                    : ThrottleGreenColor;
            var factor = Math.Clamp(exactLit - i, 0, 1);
            var target = LerpColor(LedUnlitColor, litColor, factor);
            if (revLeds[i].Background is SolidColorBrush brush)
            {
                brush.Color = target;
            }
        }
    }

    private void SetMappedActive(
        Border card,
        bool active,
        string activeBorderKey,
        string activeBackgroundKey = "Elevated")
    {
        card.Background = (Brush)FindResource(active ? activeBackgroundKey : "Asphalt");
        card.BorderBrush = (Brush)FindResource(active ? activeBorderKey : "Hairline");
    }

    private static string FormatAge(double? ageSeconds) =>
        ageSeconds is null
            ? "—"
            : ageSeconds.Value < 1
                ? $"{ageSeconds.Value * 1000:0} ms ago"
                : $"{ageSeconds.Value:0.0} s ago";

    private static Color LerpColor(Color from, Color to, double t)
    {
        var r = (byte)Math.Round(from.R + (to.R - from.R) * t);
        var g = (byte)Math.Round(from.G + (to.G - from.G) * t);
        var b = (byte)Math.Round(from.B + (to.B - from.B) * t);
        return Color.FromRgb(r, g, b);
    }

    private void AnimateGearPop()
    {
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        var sx = new DoubleAnimation(1.14, 1.0, TimeSpan.FromMilliseconds(160)) { EasingFunction = ease };
        var sy = new DoubleAnimation(1.14, 1.0, TimeSpan.FromMilliseconds(160)) { EasingFunction = ease };
        GearScale.BeginAnimation(ScaleTransform.ScaleXProperty, sx);
        GearScale.BeginAnimation(ScaleTransform.ScaleYProperty, sy);
    }

    private static void AnimateWidth(FrameworkElement element, double targetWidth)
    {
        var anim = new DoubleAnimation(Math.Max(0, targetWidth), TimeSpan.FromMilliseconds(70))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
        };
        element.BeginAnimation(WidthProperty, anim);
    }

    private static void AnimateTranslate(TranslateTransform transform, double targetX)
    {
        var anim = new DoubleAnimation(targetX, TimeSpan.FromMilliseconds(55))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
        };
        transform.BeginAnimation(TranslateTransform.XProperty, anim);
    }

    private static void AnimateBrushColor(Border target, string resourceKey)
    {
        var destination = ((SolidColorBrush)target.FindResource(resourceKey)).Color;
        var current = target.Background is SolidColorBrush solid
            ? solid.Color
            : Color.FromRgb(0x0C, 0x0B, 0x0C);
        var brush = new SolidColorBrush(current);
        target.Background = brush;
        brush.BeginAnimation(
            SolidColorBrush.ColorProperty,
            new ColorAnimation(destination, FastEaseDuration)
            {
                EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
            });
    }

    private async Task ObserveSessionAsync(Task task, CancellationTokenSource cancellation)
    {
        try
        {
            await task;
        }
        catch (OperationCanceledException) when (cancellation.IsCancellationRequested)
        {
            Log("Drive session stopped; controls neutralized.");
        }
        catch (Exception exception)
        {
            var missingDriver = exception is VigemBusNotFoundException or DllNotFoundException;
            var message = missingDriver
                ? "ViGEmBus driver is missing or needs a reboot. Click GET VIGEMBUS to install."
                : $"Bridge error: {exception.Message}";
            await Dispatcher.InvokeAsync(() =>
            {
                ShowValidation(message, offerViGEmBusLink: missingDriver);
            });
            Log($"Bridge failed: {exception.GetType().Name}: {exception.Message}");
        }
        finally
        {
            await Dispatcher.InvokeAsync(() =>
            {
                SetRunning(false);
                if (closingAfterStop) Close();
            });

            if (ReferenceEquals(sessionCancellation, cancellation))
            {
                sessionCancellation = null;
            }

            cancellation.Dispose();
        }
    }

    private void SetRunning(bool running)
    {
        StartStopButton.IsEnabled = true;
        StartStopButton.Content = running ? "Stop Bridge" : "Start Bridge";
        var targetBg = ((SolidColorBrush)FindResource(running ? "Elevated" : "CriticalBright")).Color;
        var currentBg = StartStopButton.Background is SolidColorBrush s ? s.Color : targetBg;
        var animatedButtonBrush = new SolidColorBrush(currentBg);
        StartStopButton.Background = animatedButtonBrush;
        animatedButtonBrush.BeginAnimation(
            SolidColorBrush.ColorProperty,
            new ColorAnimation(targetBg, FastEaseDuration));

        StartStopButton.Foreground = (Brush)FindResource(running ? "CriticalBright" : "Ink");
        StartStopButton.BorderBrush = running
            ? (Brush)FindResource("CriticalBright")
            : Brushes.Transparent;

        PauseResumeButton.Visibility = running ? Visibility.Visible : Visibility.Collapsed;
        UpdatePauseButtonVisual(false);

        StatusText.Text = running ? "Listening" : "STOPPED";
        StatusText.Foreground = (Brush)FindResource(running ? "Route" : "Amber");
        StatusDot.Fill = (Brush)FindResource(running ? "Route" : "Amber");
        AnimateBrushColor(StatusBadge, running ? "RouteDeep" : "Raised");
        StatusBadge.BorderBrush = (Brush)FindResource(running ? "Route" : "Hairline");

        if (running)
        {
            StartStatusPulse();
            StartQrPulse();
            RenderDeviceTitle("Listening for Phone…", isConnected: false, animate: true);
            HeroEyebrowText.Text = "HANDSHAKING";
            HeroEyebrowText.Foreground = (Brush)FindResource("Amber");
            HeroEyebrowDot.Fill = (Brush)FindResource("Amber");
            PlaySuccessPop();
        }
        else
        {
            StopStatusPulse();
            StartQrPulse();
            RenderDeviceTitle("Awaiting Phone", isConnected: false, animate: true);
            HeroEyebrowText.Text = "AWAITING PHONE";
            HeroEyebrowText.Foreground = (Brush)FindResource("Amber");
            HeroEyebrowDot.Fill = (Brush)FindResource("Amber");
        }

        DriverStateBadge.Text = running ? "READY" : "OFFLINE";
        DriverStateBadge.Foreground = (Brush)FindResource(running ? "Route" : "Muted");
        DeviceDetailText.Text = running
            ? "Scan the QR card with ApexLink mobile to link instantly."
            : "Virtual Xbox 360 #1 ready for Forza Horizon 6, PC & browser games.";

        GameNameText.Text = "Forza UDP 20127";
        GameDot.Fill = (Brush)FindResource(running ? "Amber" : "Muted");
        GameDetailText.Text = running ? " · Listening" : " · Waiting";

        PhoneIpBox.IsEnabled = !running;
        SessionBox.IsEnabled = !running;
        CaptureEnabledBox.IsEnabled = !running;
        MapLeftBox.IsEnabled = !running;
        MapTopBox.IsEnabled = !running;
        MapWidthBox.IsEnabled = !running;
        MapHeightBox.IsEnabled = !running;
        LightsSampleBox.IsEnabled = !running;
        LightsXBox.IsEnabled = !running;
        LightsYBox.IsEnabled = !running;

        if (!running)
        {
            StopBootSweep();
            wasPaired = false;
            SetRevLedRatio(0);
            lastGear = null;
            SteerPctText.Text = "0%";
            ThrottlePctText.Text = "0%";
            BrakePctText.Text = "0%";
            AnimateTranslate(SteerTranslate, 0);
            AnimateWidth(ThrottleFill, 0);
            AnimateWidth(BrakeFill, 0);
            TelemetryStateText.Text = "WAITING";
            TelemetryStateText.Foreground = (Brush)FindResource("Amber");
            RpmText.Text = "— RPM";
            RpmText.Foreground = (Brush)FindResource("Muted");
            GearText.Text = "—";
            GearText.FontSize = 24;
            GearText.LineHeight = 24;
            GearText.FontWeight = FontWeights.SemiBold;
            GearText.Foreground = (Brush)FindResource("Muted");
            GearUnderline.Background = (Brush)FindResource("Hairline");
            SpeedText.Text = "—";
            SpeedText.FontSize = 20;
            SpeedText.FontWeight = FontWeights.SemiBold;
            SpeedText.Foreground = (Brush)FindResource("Muted");
        }
    }

    private void MainWindow_Closing(object? sender, System.ComponentModel.CancelEventArgs e)
    {
        StopBootSweep();
        StopQrPulse();
        StopStatusPulse();
        if (TryReadCaptureSettings(forceEnabled: false, out var captureSettings, out _))
        {
            SaveCurrentSettings(captureSettings!);
        }

        if (sessionTask is { IsCompleted: false })
        {
            e.Cancel = true;
            if (closingAfterStop) return;
            closingAfterStop = true;
            StatusText.Text = "STOPPING";
            StartStopButton.IsEnabled = false;
            sessionCancellation?.Cancel();
            Log("Closing after controller input is neutralized.");
        }
    }

    private void Log(string message)
    {
        if (!Dispatcher.CheckAccess())
        {
            Dispatcher.BeginInvoke(() => Log(message));
            return;
        }

        LatestLogText.Text = message;
        if (LogBox.Text.Length > 0) LogBox.AppendText(Environment.NewLine);
        LogBox.AppendText($"[{DateTime.Now:HH:mm:ss}] {message}");
        LogBox.ScrollToEnd();
        if (message.Contains("Ctrl+C or Stop ends the session", StringComparison.Ordinal))
        {
            ScheduleSnapshot("desktop-bridge-running.png", 420);
        }
    }

    private void ScheduleSnapshot(string fileName, int delayMs)
    {
        if (string.IsNullOrWhiteSpace(Environment.GetEnvironmentVariable("SRC_BRIDGE_SNAPSHOT_DIR")))
        {
            return;
        }

        var timer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(delayMs) };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            TrySaveDiagnosticSnapshot(fileName);
        };
        timer.Start();
    }

    private void TrySaveDiagnosticSnapshot(string fileName)
    {
        var dir = Environment.GetEnvironmentVariable("SRC_BRIDGE_SNAPSHOT_DIR");
        if (string.IsNullOrWhiteSpace(dir) || Content is not FrameworkElement root)
        {
            return;
        }

        try
        {
            root.UpdateLayout();
            var width = Math.Max(1, (int)Math.Ceiling(root.ActualWidth));
            var height = Math.Max(1, (int)Math.Ceiling(root.ActualHeight));
            var dpi = VisualTreeHelper.GetDpi(root);
            var rtb = new RenderTargetBitmap(
                (int)Math.Ceiling(width * dpi.DpiScaleX),
                (int)Math.Ceiling(height * dpi.DpiScaleY),
                dpi.PixelsPerInchX,
                dpi.PixelsPerInchY,
                PixelFormats.Pbgra32);
            var dv = new DrawingVisual();
            using (var dc = dv.RenderOpen())
            {
                dc.DrawRectangle(Background, null, new Rect(0, 0, width, height));
            }
            rtb.Render(dv);
            rtb.Render(root);
            var encoder = new PngBitmapEncoder();
            encoder.Frames.Add(BitmapFrame.Create(rtb));
            Directory.CreateDirectory(dir);
            using var stream = File.Create(Path.Combine(dir, fileName));
            encoder.Save(stream);
        }
        catch
        {
            // Diagnostic snapshot helper must never interrupt normal window operation.
        }
    }

    private void TryApplyDarkWindowChrome()
    {
        try
        {
            var hwnd = new WindowInteropHelper(this).Handle;
            if (hwnd == IntPtr.Zero) return;
            var dark = 1;
            _ = DwmSetWindowAttribute(hwnd, DwmwaUseImmersiveDarkMode, ref dark, sizeof(int));
            var captionColor = 0x00000000;
            _ = DwmSetWindowAttribute(hwnd, DwmwaCaptionColor, ref captionColor, sizeof(int));
        }
        catch
        {
            // Older Windows builds ignore DWM dark caption attributes.
        }
    }

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(
        IntPtr hwnd,
        int attr,
        ref int attrValue,
        int attrSize);
}
