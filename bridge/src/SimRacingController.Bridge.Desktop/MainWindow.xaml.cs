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

    private static readonly Duration FastEaseDuration = TimeSpan.FromMilliseconds(160);
    private static readonly Duration DrawerDuration = TimeSpan.FromMilliseconds(220);

    private CancellationTokenSource? sessionCancellation;
    private Task? sessionTask;
    private List<string> laptopAddresses = [];
    private int selectedIpIndex;
    private bool captureDrawerOpen;
    private bool closingAfterStop;
    private bool useUniversalProfile;
    private bool wasPaired;
    private string lastDisplayedTitle = string.Empty;
    private DispatcherTimer? copyResetTimer;
    private DispatcherTimer? qrRefreshTimer;
    private Storyboard? qrPulseStoryboard;
    private Storyboard? statusPulseStoryboard;
    private Storyboard? spinnerStoryboard;

    public MainWindow()
    {
        InitializeComponent();
        Loaded += MainWindow_Loaded;
        Closing += MainWindow_Closing;
    }

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        TryApplyDarkWindowChrome();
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
        RenderDeviceTitle("No Device Linked", animate: false);

        if (!IsViGEmBusInstalled())
        {
            HeaderSubText.Text = "WIN · VIGEMBUS MISSING";
            VirtualOutputDetail.Text = "MISSING";
            VirtualOutputDetail.Foreground = (Brush)FindResource("Amber");
            VirtualOutputDot.Fill = (Brush)FindResource("Amber");
            ShowValidation(
                "ViGEmBus driver not detected — install once so Windows sees a virtual Xbox 360 gamepad.",
                offerViGEmBusLink: true,
                warning: true);
            Log("ViGEmBus driver missing. Install it from Get ViGEmBus or the Windows Setup installer.");
        }
        else
        {
            HeaderSubText.Text = "WIN · VIGEMBUS V1.22";
            VirtualOutputDetail.Text = "READY";
            VirtualOutputDetail.Foreground = (Brush)FindResource("Route");
            VirtualOutputDot.Fill = (Brush)FindResource("Route");
            Log("Ready. Scan the QR card with ApexLink mobile or press Connect.");
        }

        ApplyProfileSelection();
        TrySaveDiagnosticSnapshot("desktop-bridge-stopped.png");
    }

    private void MinimizeWindow_Click(object sender, RoutedEventArgs e) =>
        WindowState = WindowState.Minimized;

    private void MaximizeWindow_Click(object sender, RoutedEventArgs e) =>
        WindowState = WindowState == WindowState.Maximized ? WindowState.Normal : WindowState.Maximized;

    private void CloseWindow_Click(object sender, RoutedEventArgs e) =>
        Close();

    private void OpenSettingsPin_MouseDown(object sender, MouseButtonEventArgs e) =>
        SetCaptureDrawer(true);

    private void RenderDeviceTitle(string title, bool animate)
    {
        if (string.Equals(title, lastDisplayedTitle, StringComparison.Ordinal) && DeviceNamePanel.Children.Count > 0)
        {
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
                FontSize = 30,
                FontWeight = FontWeights.Bold,
                Foreground = ink,
                RenderTransformOrigin = new Point(0.5, 0.5),
                RenderTransform = group,
                Opacity = animate ? 0 : 1,
            };
            DeviceNamePanel.Children.Add(letter);

            if (animate)
            {
                var delay = TimeSpan.FromMilliseconds(index * 28);
                var duration = TimeSpan.FromMilliseconds(280);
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
        QrPulseRing.Opacity = 0.6;
        QrPulseScale.ScaleX = 0.95;
        QrPulseScale.ScaleY = 0.95;

        var duration = TimeSpan.FromSeconds(2.0);
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };

        var sx = new DoubleAnimation(0.95, 1.12, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };
        var sy = new DoubleAnimation(0.95, 1.12, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };
        var op = new DoubleAnimation(0.6, 0.0, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };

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

    private void StartSpinner()
    {
        spinnerStoryboard?.Stop(this);
        var spin = new DoubleAnimation(0, 360, TimeSpan.FromMilliseconds(750))
        {
            RepeatBehavior = RepeatBehavior.Forever,
        };
        Storyboard.SetTarget(spin, ConnGlyphHost);
        Storyboard.SetTargetProperty(spin, new PropertyPath("(UIElement.RenderTransform).(RotateTransform.Angle)"));
        spinnerStoryboard = new Storyboard();
        spinnerStoryboard.Children.Add(spin);
        spinnerStoryboard.Begin(this, isControllable: true);
    }

    private void StopSpinner()
    {
        spinnerStoryboard?.Stop(this);
        ConnSpinnerRotate.Angle = 0;
    }

    private void PlaySuccessPop()
    {
        var ease = new BackEase { Amplitude = 0.45, EasingMode = EasingMode.EaseOut };
        var sx = new DoubleAnimation(0.88, 1.0, TimeSpan.FromMilliseconds(320)) { EasingFunction = ease };
        var sy = new DoubleAnimation(0.88, 1.0, TimeSpan.FromMilliseconds(320)) { EasingFunction = ease };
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
        LaptopIpText.Text = $"{ip}:20128";
        DrawerAdapterText.Text = $"Host: {ip}:20128";
        HeroRateText.Text = $"   {ip} · 60 Hz";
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
            CopyHintText.Text = "COPIED";
            copyResetTimer?.Stop();
            copyResetTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1.5) };
            copyResetTimer.Tick += (_, _) =>
            {
                copyResetTimer?.Stop();
                CopyHintText.Text = string.Empty;
            };
            copyResetTimer.Start();
            Log($"Copied laptop IPv4 {address}.");
        }
        catch (ExternalException ex)
        {
            Log($"Clipboard unavailable ({ex.Message}); laptop IPv4 is {address}.");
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
        Log("Active profile: PC & Browser (standard Xbox 360 XInput).");
    }

    private void ApplyProfileSelection()
    {
        var elevated = (Brush)FindResource("Elevated");
        var raised = (Brush)FindResource("Raised");
        var crimson = (Brush)FindResource("CriticalBright");
        var route = (Brush)FindResource("Route");
        var muted = (Brush)FindResource("Muted");
        var ink = (Brush)FindResource("Ink");
        var subtleBorder = new SolidColorBrush(Color.FromArgb(0x80, 0x2B, 0x26, 0x28));

        ProfileFh6Button.Background = useUniversalProfile ? raised : elevated;
        ProfileFh6Button.BorderBrush = useUniversalProfile ? subtleBorder : crimson;
        ProfileFh6Button.Foreground = useUniversalProfile ? muted : ink;
        ProfileFh6Mark.Text = useUniversalProfile ? "○" : "✓";
        ProfileFh6Mark.Foreground = useUniversalProfile ? muted : crimson;

        ProfileUniversalButton.Background = useUniversalProfile ? elevated : raised;
        ProfileUniversalButton.BorderBrush = useUniversalProfile ? route : subtleBorder;
        ProfileUniversalButton.Foreground = useUniversalProfile ? ink : muted;
        ProfileUniversalMark.Text = useUniversalProfile ? "✓" : "○";
        ProfileUniversalMark.Foreground = useUniversalProfile ? route : muted;
    }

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

        var slide = new DoubleAnimation(open ? 0 : 380, DrawerDuration) { EasingFunction = ease };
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
        PauseResumeLabel.Text = paused ? "RESUME" : "PAUSE";
        PauseIconPath.Data = Geometry.Parse(paused ? "M 2,1 L 9,5 L 2,9 Z" : "M 2,1 L 2,9 M 7,1 L 7,9");
        PauseResumeButton.Background = (Brush)FindResource(paused ? "AmberContainer" : "Elevated");
        PauseResumeButton.BorderBrush = (Brush)FindResource(paused ? "Amber" : "Hairline");
        PauseResumeButton.Foreground = (Brush)FindResource(paused ? "AmberSoftInk" : "Ink");

        if (paused)
        {
            StopStatusPulse();
            StopQrPulse();
            StatusText.Text = "PAUSED";
            StatusText.Foreground = (Brush)FindResource("AmberSoftInk");
            StatusDot.Fill = (Brush)FindResource("Amber");
            AnimateBrushColor(StatusBadge, "AmberContainer");
            StatusBadge.BorderBrush = (Brush)FindResource("Amber");
            HeroEyebrowText.Text = "STREAM PAUSED";
            HeroEyebrowText.Foreground = (Brush)FindResource("Amber");
            DeviceDetailText.Text = "Input forwarding is paused. Click Resume to continue driving.";
        }
        else if (sessionTask is { IsCompleted: false })
        {
            StartStatusPulse();
            StartQrPulse();
            StatusText.Text = wasPaired ? "Connected" : "Listening";
            StatusText.Foreground = (Brush)FindResource("RouteSoftInk");
            StatusDot.Fill = (Brush)FindResource("Route");
            AnimateBrushColor(StatusBadge, "RouteDeep");
            StatusBadge.BorderBrush = (Brush)FindResource("Route");
            HeroEyebrowText.Text = wasPaired ? "DEVICE LINKED" : "HANDSHAKING";
            HeroEyebrowText.Foreground = (Brush)FindResource(wasPaired ? "Route" : "Amber");
            DeviceDetailText.Text = wasPaired
                ? "Streaming steering and pedal axes directly to Virtual Xbox 360 #1."
                : "Verifying LAN endpoint and initializing ViGEmBus controller.";
        }
    }

    private void StartStop_Click(object sender, RoutedEventArgs e)
    {
        if (sessionTask is { IsCompleted: false })
        {
            // When running & paired cleanly, re-trigger letter-by-letter reveal just like code.html line 490
            if (wasPaired)
            {
                var current = lastDisplayedTitle;
                lastDisplayedTitle = string.Empty;
                RenderDeviceTitle(current, animate: true);
            }
            return;
        }

        StartSession();
    }

    private void Stop_Click(object sender, RoutedEventArgs e) =>
        RequestStop();

    private void RequestStop()
    {
        if (sessionTask is not { IsCompleted: false }) return;
        StartStopButton.IsEnabled = false;
        StopButton.IsEnabled = false;
        PauseResumeButton.IsEnabled = false;
        sessionCancellation?.Cancel();
        StatusText.Text = "STOPPING";
        Log("Stopping; neutralizing controller input.");
    }

    private void StartSession()
    {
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
        LiveStatsSummary.Text =
            $"Steer {snapshot.Steering * 100:+0;-0;0}% · Brake {snapshot.Brake * 100:0}% · Throttle {snapshot.Throttle * 100:0}% · {snapshot.ControlPacketsAccepted} pkts";

        var paired = !string.IsNullOrWhiteSpace(snapshot.PairedPhoneAddress);
        if (paired)
        {
            RenderDeviceTitle($"Phone · {snapshot.PairedPhoneAddress}", animate: !wasPaired);
            HeroRateText.Text = $"   {snapshot.PairedPhoneAddress} · 60 Hz";

            if (!wasPaired)
            {
                wasPaired = true;
                StopSpinner();
                ConnGlyphPath.Visibility = Visibility.Visible;
                ConnLinkPath.Visibility = Visibility.Collapsed;
                StartStopLabel.Text = "CONNECTED";
                AnimateBrushColorButton(StartStopButton, "Route");
                StartStopButton.Foreground = (Brush)FindResource("OnRoute");
                PlaySuccessPop();
                AnimateBrushColor(StatusBadge, "RouteDeep");
                StatusBadge.BorderBrush = (Brush)FindResource("Route");
                StatusDot.Fill = (Brush)FindResource("Route");
                StatusText.Foreground = (Brush)FindResource("RouteSoftInk");
                StartQrPulse();
            }

            if (!paused)
            {
                StatusText.Text = $"Connected · {FormatAge(snapshot.ControlAgeSeconds)}";
                HeroEyebrowText.Text = "DEVICE LINKED";
                HeroEyebrowText.Foreground = (Brush)FindResource("Route");
                DeviceDetailText.Text = "Streaming steering and pedal axes directly to Virtual Xbox 360 #1.";
            }
        }
        else
        {
            RenderDeviceTitle("Waiting for device...", animate: false);
            if (!paused)
            {
                StatusText.Text = "Listening";
                HeroEyebrowText.Text = "HANDSHAKING";
                HeroEyebrowText.Foreground = (Brush)FindResource("Amber");
                DeviceDetailText.Text = "Verifying LAN endpoint and initializing ViGEmBus controller.";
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
        GameDetailText.Text = $"{snapshot.TelemetryPacketsReceived:N0} pkts";
    }

    private static string FormatAge(double? ageSeconds) =>
        ageSeconds is null
            ? "—"
            : ageSeconds.Value < 1
                ? $"{ageSeconds.Value * 1000:0} ms"
                : $"{ageSeconds.Value:0.0} s";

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

    private static void AnimateBrushColorButton(Button target, string resourceKey)
    {
        var destination = ((SolidColorBrush)target.FindResource(resourceKey)).Color;
        var current = target.Background is SolidColorBrush solid
            ? solid.Color
            : Color.FromRgb(0x1A, 0x17, 0x18);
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
                ? "ViGEmBus driver is missing or needs a reboot. Click Get ViGEmBus to install."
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
        PauseResumeButton.IsEnabled = running;
        StopButton.IsEnabled = running;
        StopButton.Foreground = (Brush)FindResource(running ? "Muted" : "Muted");
        UpdatePauseButtonVisual(false);

        if (running)
        {
            AnimateBrushColorButton(StartStopButton, "Highest");
            StartStopButton.Foreground = (Brush)FindResource("Ink");
            StartStopLabel.Text = "LINKING";
            ConnGlyphPath.Visibility = Visibility.Collapsed;
            ConnLinkPath.Visibility = Visibility.Visible;
            StartSpinner();

            StatusText.Text = "Listening";
            StatusText.Foreground = (Brush)FindResource("AmberSoftInk");
            StatusDot.Fill = (Brush)FindResource("Amber");
            AnimateBrushColor(StatusBadge, "AmberContainer");
            StatusBadge.BorderBrush = (Brush)FindResource("Amber");
            StartStatusPulse();
            StartQrPulse();

            RenderDeviceTitle("Waiting for device...", animate: false);
            HeroEyebrowText.Text = "HANDSHAKING";
            HeroEyebrowText.Foreground = (Brush)FindResource("Amber");
            DeviceDetailText.Text = "Verifying LAN endpoint and initializing ViGEmBus controller.";
        }
        else
        {
            wasPaired = false;
            StopSpinner();
            StopStatusPulse();
            StopQrPulse();

            AnimateBrushColorButton(StartStopButton, "CriticalBright");
            StartStopButton.Foreground = (Brush)FindResource("OnPrimary");
            StartStopLabel.Text = "CONNECT";
            ConnGlyphPath.Visibility = Visibility.Collapsed;
            ConnLinkPath.Visibility = Visibility.Visible;

            StatusText.Text = "STOPPED";
            StatusText.Foreground = (Brush)FindResource("Muted");
            StatusDot.Fill = (Brush)FindResource("Muted");
            AnimateBrushColor(StatusBadge, "Elevated");
            StatusBadge.BorderBrush = (Brush)FindResource("Hairline");

            RenderDeviceTitle("No Device Linked", animate: false);
            HeroEyebrowText.Text = "AWAITING PHONE";
            HeroEyebrowText.Foreground = (Brush)FindResource("Muted");
            DeviceDetailText.Text = "Scan the QR code on the right or click Connect to pair your phone.";
            LiveStatsSummary.Text = "Steer 0% · Brake 0% · Throttle 0% · 0 pkts";
            UpdateLaptopIpPill();
        }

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
    }

    private void MainWindow_Closing(object? sender, System.ComponentModel.CancelEventArgs e)
    {
        StopSpinner();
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
            RequestStop();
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
