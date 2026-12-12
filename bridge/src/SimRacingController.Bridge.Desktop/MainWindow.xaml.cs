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
using System.Windows.Media.Effects;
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
    private const long MaxSessionLogBytes = 512 * 1024;

    private static readonly Duration FastEaseDuration = TimeSpan.FromMilliseconds(300);
    private static readonly Duration ProfileEaseDuration = TimeSpan.FromMilliseconds(200);
    private static readonly Duration DrawerEnterDuration = TimeSpan.FromMilliseconds(200);
    private static readonly Duration DrawerExitDuration = TimeSpan.FromMilliseconds(140);

    private CancellationTokenSource? sessionCancellation;
    private Task? sessionTask;
    private List<string> laptopAddresses = [];
    private int selectedIpIndex;
    private bool captureDrawerOpen;
    private bool closingAfterStop;
    private volatile bool useUniversalProfile;
    private string? detectedGameName;
    private DriveSessionSnapshot? lastLiveSnapshot;
    private bool wasPaired;
    private string lastDisplayedTitle = string.Empty;
    private DispatcherTimer? copyResetTimer;
    private DispatcherTimer? qrRefreshTimer;
    private DispatcherTimer? calibrateFlashTimer;
    private DispatcherTimer? gameMonitorTimer;
    private Storyboard? qrPulseStoryboard;
    private Storyboard? statusPulseStoryboard;
    private Storyboard? statusDotPulseStoryboard;
    private Storyboard? spinnerStoryboard;
    private bool closeFadePlayed;

    public MainWindow()
    {
        InitializeComponent();
        Loaded += MainWindow_Loaded;
        Closing += MainWindow_Closing;
        KeyDown += MainWindow_KeyDown;
        calibrateFlashTimer = new DispatcherTimer { Interval = TimeSpan.FromSeconds(1) };
        calibrateFlashTimer.Tick += (_, _) =>
        {
            CalibrateButtonLabel.Text = "CALIBRATE";
            calibrateFlashTimer.Stop();
        };
    }

    private void MainWindow_KeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key != Key.Escape)
        {
            return;
        }

        if (TelemetryHelpOverlay.Visibility == Visibility.Visible)
        {
            HideTelemetryHelpOverlay();
        }
        else if (captureDrawerOpen)
        {
            SetCaptureDrawer(false);
        }
        else if (PairOverlay.Visibility == Visibility.Visible)
        {
            HidePairOverlay();
        }
    }

    protected override void OnSourceInitialized(EventArgs e)
    {
        base.OnSourceInitialized(e);
        TryApplyDarkWindowChrome();
    }

    private void MainWindow_Loaded(object sender, RoutedEventArgs e)
    {
        RefreshLaptopAddresses();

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

        var vigemInstalled = IsViGEmBusInstalled();
        if (!vigemInstalled)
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
            Log("Ready. Starting listener so phone QR & LAN Scan connect immediately.");
        }

        ApplyProfileSelection();
        UpdateGamePill(null);
        StartGameMonitorTimer();
        TrySaveDiagnosticSnapshot("desktop-bridge-stopped.png");
        _ = CheckForUpdatesAsync();

        // Automatically open UDP 20128 + 20131 on launch when ready so QR Scan
        // and LAN Scan on the phone find this PC immediately without an extra click.
        if (vigemInstalled &&
            DriveConnectionSettings.TryCreate(PhoneIpBox.Text, SessionBox.Text, out _, out _))
        {
            StartSession();
        }

        // Screen enter animation: fade + slide + scale + wipe (matches JS spec: 420ms enter, 440ms wipe)
        PlayScreenEnterAnimation();
    }

    private void RefreshLaptopAddresses()
    {
        var previousSelection = laptopAddresses.Count > 0 && selectedIpIndex < laptopAddresses.Count
            ? laptopAddresses[selectedIpIndex]
            : null;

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

        if (!string.IsNullOrEmpty(previousSelection))
        {
            var idx = laptopAddresses.IndexOf(previousSelection);
            selectedIpIndex = idx >= 0 ? idx : 0;
        }
        else
        {
            selectedIpIndex = 0;
        }

        UpdateLaptopIpPill();
        CycleIpButton.Visibility = laptopAddresses.Count > 1 ? Visibility.Visible : Visibility.Collapsed;
    }

    private void PlayScreenEnterAnimation()
    {
        var enterDuration = TimeSpan.FromMilliseconds(420);
        var wipeDuration = TimeSpan.FromMilliseconds(440);
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };

        // RootGrid: slide from right (28px) + scale 0.985->1 + fade 0->1 while preserving ShellScale
        var slideAnim = new DoubleAnimation(28, 0, enterDuration) { EasingFunction = ease };
        var scaleXAnim = new DoubleAnimation(0.985, 1, enterDuration) { EasingFunction = ease };
        var scaleYAnim = new DoubleAnimation(0.985, 1, enterDuration) { EasingFunction = ease };
        var fadeAnim = new DoubleAnimation(0, 1, enterDuration) { EasingFunction = ease };

        // Wipe overlay: scaleX from right (1->0) above content, then hide cleanly
        var wipeScaleAnim = new DoubleAnimation(1, 0, wipeDuration) { EasingFunction = ease };
        wipeScaleAnim.Completed += (_, _) => WipeOverlay.Opacity = 0;

        ShellTranslate.BeginAnimation(TranslateTransform.XProperty, slideAnim);
        ShellScale.BeginAnimation(ScaleTransform.ScaleXProperty, scaleXAnim);
        ShellScale.BeginAnimation(ScaleTransform.ScaleYProperty, scaleYAnim);
        RootGrid.BeginAnimation(OpacityProperty, fadeAnim);

        WipeOverlay.RenderTransformOrigin = new Point(1, 0.5);
        WipeScale.ScaleX = 1;
        WipeOverlay.Opacity = 1;
        WipeScale.BeginAnimation(ScaleTransform.ScaleXProperty, wipeScaleAnim);
    }

    private async Task CheckForUpdatesAsync()
    {
        try
        {
            await Task.Delay(3000);
            var info = await UpdateChecker.FetchAsync(CancellationToken.None);
            if (info is null)
            {
                Log("Update check: no update information available.");
                return;
            }

            if (!UpdateManifest.IsNewer(
                    info,
                    UpdateChecker.CurrentBuild,
                    UpdateChecker.CurrentVersion))
            {
                Log($"Update check: ApexLink is up to date (v{UpdateChecker.CurrentVersion}).");
                return;
            }

            await Dispatcher.InvokeAsync(() =>
            {
                Log($"Update available: v{info.Version} (build {info.Build}).");
                new UpdateWindow(info) { Owner = this }.ShowDialog();
            });
        }
        catch (Exception ex)
        {
            Log($"Update check failed: {ex.Message}");
        }
    }

    private void MinimizeWindow_Click(object sender, RoutedEventArgs e) =>
        WindowState = WindowState.Minimized;

    private void MaximizeWindow_Click(object sender, RoutedEventArgs e)
    {
        var maximized = WindowState != WindowState.Maximized;
        WindowState = maximized ? WindowState.Maximized : WindowState.Normal;
        ContentGrid.MaxWidth = maximized ? double.NaN : 980;
        ContentGrid.HorizontalAlignment = maximized ? HorizontalAlignment.Stretch : HorizontalAlignment.Center;
    }

    private void CloseWindow_Click(object sender, RoutedEventArgs e)
    {
        // Mock shell close: fade + scale to 0.97, then really close. While a
        // session is running, Close() defers through MainWindow_Closing
        // (stop-then-close), so fade only on the plain idle path.
        if (closeFadePlayed || sessionTask is { IsCompleted: false })
        {
            Close();
            return;
        }

        closeFadePlayed = true;
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        var duration = TimeSpan.FromMilliseconds(200);
        var fade = new DoubleAnimation(1, 0, duration) { EasingFunction = ease };
        fade.Completed += (_, _) => Close();
        RootGrid.BeginAnimation(OpacityProperty, fade);
        var sx = new DoubleAnimation(1, 0.97, duration) { EasingFunction = ease };
        var sy = new DoubleAnimation(1, 0.97, duration) { EasingFunction = ease };
        ShellScale.BeginAnimation(ScaleTransform.ScaleXProperty, sx);
        ShellScale.BeginAnimation(ScaleTransform.ScaleYProperty, sy);
    }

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
            group.Children.Add(translate);
            group.Children.Add(scale);

            var letter = new TextBlock
            {
                Text = ch == ' ' ? "\u00A0" : ch.ToString(),
                FontSize = 28,
                FontWeight = FontWeights.Bold,
                Foreground = ink,
                RenderTransformOrigin = new Point(0.5, 0.5),
                RenderTransform = group,
                Opacity = animate ? 0 : 1,
            };
            DeviceNamePanel.Children.Add(letter);

            if (animate)
            {
                var delay = TimeSpan.FromMilliseconds(index * 45);
                var duration = TimeSpan.FromMilliseconds(360);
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
                var scaleXAnim = new DoubleAnimation(0.85, 1.0, duration)
                {
                    BeginTime = delay,
                    EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
                };
                var scaleYAnim = new DoubleAnimation(0.85, 1.0, duration)
                {
                    BeginTime = delay,
                    EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
                };

                letter.BeginAnimation(OpacityProperty, opacityAnim);
                translate.BeginAnimation(TranslateTransform.YProperty, yAnim);
                scale.BeginAnimation(ScaleTransform.ScaleXProperty, scaleXAnim);
                scale.BeginAnimation(ScaleTransform.ScaleYProperty, scaleYAnim);

                var blur = new BlurEffect { Radius = 4 };
                letter.Effect = blur;
                var blurAnim = new DoubleAnimation(4, 0, duration)
                {
                    BeginTime = delay,
                    EasingFunction = ease,
                };
                blurAnim.Completed += (_, _) => letter.Effect = null;
                blur.BeginAnimation(BlurEffect.RadiusProperty, blurAnim);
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

        // Mock pulseRing: expand + fade over the first 70% of 2s, then hold
        // invisible for the remaining 30% before restarting.
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        var expandEnd = KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(1400));
        var cycleEnd = KeyTime.FromTimeSpan(TimeSpan.FromSeconds(2));

        DoubleAnimationUsingKeyFrames Keyframed(params (double Value, KeyTime Time)[] keys)
        {
            var anim = new DoubleAnimationUsingKeyFrames { RepeatBehavior = RepeatBehavior.Forever };
            foreach (var (value, time) in keys)
            {
                anim.KeyFrames.Add(CubicKey(value, time, ease));
            }

            return anim;
        }

        var sx = Keyframed((0.95, KeyTime.FromTimeSpan(TimeSpan.Zero)), (1.12, expandEnd), (1.12, cycleEnd));
        var sy = Keyframed((0.95, KeyTime.FromTimeSpan(TimeSpan.Zero)), (1.12, expandEnd), (1.12, cycleEnd));
        var op = Keyframed((0.6, KeyTime.FromTimeSpan(TimeSpan.Zero)), (0.0, expandEnd), (0.0, cycleEnd));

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
        QrPulseScale.ScaleX = 0.95;
        QrPulseScale.ScaleY = 0.95;
    }

    private void StartStatusPulse()
    {
        // Mock connecting state: dot "ping" — ring scales 1 -> 2 while
        // fading out over 1s, looping.
        statusPulseStoryboard?.Stop(this);
        StatusPulseRing.Stroke = (Brush)FindResource("Amber");
        StatusPulseRing.Opacity = 0.9;
        StatusPulseScale.ScaleX = 1;
        StatusPulseScale.ScaleY = 1;

        var duration = TimeSpan.FromSeconds(1);
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };

        var sx = new DoubleAnimation(1, 2, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };
        var sy = new DoubleAnimation(1, 2, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };
        var op = new DoubleAnimation(0.9, 0.0, duration) { RepeatBehavior = RepeatBehavior.Forever, EasingFunction = ease };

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
        StatusPulseScale.ScaleX = 1;
        StatusPulseScale.ScaleY = 1;
    }

    private void StartDotPulse()
    {
        // Mock connected state: dot "pulse" — opacity breathes 1 <-> 0.5
        // over 2s with an ease-in-out curve.
        statusDotPulseStoryboard?.Stop(this);
        var ease = new CubicEase { EasingMode = EasingMode.EaseInOut };
        var anim = new DoubleAnimationUsingKeyFrames { RepeatBehavior = RepeatBehavior.Forever };
        anim.KeyFrames.Add(CubicKey(1, KeyTime.FromTimeSpan(TimeSpan.Zero), ease));
        anim.KeyFrames.Add(CubicKey(0.5, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(1)), ease));
        anim.KeyFrames.Add(CubicKey(1, KeyTime.FromTimeSpan(TimeSpan.FromSeconds(2)), ease));

        Storyboard.SetTarget(anim, StatusDot);
        Storyboard.SetTargetProperty(anim, new PropertyPath(OpacityProperty));

        statusDotPulseStoryboard = new Storyboard();
        statusDotPulseStoryboard.Children.Add(anim);
        statusDotPulseStoryboard.Begin(this, isControllable: true);
    }

    private void StopDotPulse()
    {
        statusDotPulseStoryboard?.Stop(this);
        StatusDot.Opacity = 1;
    }

    private static EasingDoubleKeyFrame CubicKey(double value, KeyTime time, IEasingFunction easing) =>
        new(value, time) { EasingFunction = easing };

    private void StartSpinner()
    {
        spinnerStoryboard?.Stop(this);
        var spin = new DoubleAnimation(0, 360, TimeSpan.FromMilliseconds(700))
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
        // Mock successPop: scale 0.88 -> 1.06 at 55% -> 1 over 380ms.
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        DoubleAnimationUsingKeyFrames PopKeys()
        {
            var anim = new DoubleAnimationUsingKeyFrames();
            anim.KeyFrames.Add(CubicKey(0.88, KeyTime.FromTimeSpan(TimeSpan.Zero), ease));
            anim.KeyFrames.Add(CubicKey(1.06, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(209)), ease));
            anim.KeyFrames.Add(CubicKey(1.0, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(380)), ease));
            return anim;
        }

        StartStopScale.BeginAnimation(ScaleTransform.ScaleXProperty, PopKeys());
        StartStopScale.BeginAnimation(ScaleTransform.ScaleYProperty, PopKeys());
    }

    private void PlayRumbleShake()
    {
        // Mock rumbleShake on the TEST RUMBLE button itself: 320ms ease-in-out,
        // translateX 0/-4/+4/-3/+3/0 and rotate -1deg/+1deg at 20%/40% only.
        var ease = new CubicEase { EasingMode = EasingMode.EaseInOut };

        var shakeX = new DoubleAnimationUsingKeyFrames();
        shakeX.KeyFrames.Add(CubicKey(0, KeyTime.FromTimeSpan(TimeSpan.Zero), ease));
        shakeX.KeyFrames.Add(CubicKey(-4, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(64)), ease));
        shakeX.KeyFrames.Add(CubicKey(4, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(128)), ease));
        shakeX.KeyFrames.Add(CubicKey(-3, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(192)), ease));
        shakeX.KeyFrames.Add(CubicKey(3, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(256)), ease));
        shakeX.KeyFrames.Add(CubicKey(0, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(320)), ease));

        var shakeDeg = new DoubleAnimationUsingKeyFrames();
        shakeDeg.KeyFrames.Add(CubicKey(0, KeyTime.FromTimeSpan(TimeSpan.Zero), ease));
        shakeDeg.KeyFrames.Add(CubicKey(-1, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(64)), ease));
        shakeDeg.KeyFrames.Add(CubicKey(1, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(128)), ease));
        shakeDeg.KeyFrames.Add(CubicKey(0, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(192)), ease));
        shakeDeg.KeyFrames.Add(CubicKey(0, KeyTime.FromTimeSpan(TimeSpan.FromMilliseconds(320)), ease));

        RumbleButtonTranslate.BeginAnimation(TranslateTransform.XProperty, shakeX);
        RumbleButtonRotate.BeginAnimation(RotateTransform.AngleProperty, shakeDeg);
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
        HeroRateText.Text = $"{ip} · 60 Hz";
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
        HidePairOverlay();

    private void PairBackdrop_MouseDown(object sender, MouseButtonEventArgs e) =>
        HidePairOverlay();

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
        Log("Active profile: Forza Horizon 6 (UDP 20127 telemetry + Xbox 360 #1; headlights auto, LS = Horn).");
    }

    private void ProfileUniversal_Click(object sender, RoutedEventArgs e)
    {
        useUniversalProfile = true;
        ApplyProfileSelection();
        Log("Active profile: PC & Browser (standard Xbox 360 XInput + L key on Lights button).");
    }

    private void ApplyProfileSelection()
    {
        var elevated = ((SolidColorBrush)FindResource("Elevated")).Color;
        var raised = ((SolidColorBrush)FindResource("Raised")).Color;
        var crimson = ((SolidColorBrush)FindResource("CriticalBright")).Color;
        var route = ((SolidColorBrush)FindResource("Route")).Color;
        var muted = ((SolidColorBrush)FindResource("Muted")).Color;
        var ink = ((SolidColorBrush)FindResource("Ink")).Color;
        var subtleBorder = Color.FromArgb(0x80, 0x2B, 0x26, 0x28);

        ProfileFh6Button.Background = AnimatedSolidTo(ProfileFh6Button.Background, useUniversalProfile ? raised : elevated, ProfileEaseDuration);
        ProfileFh6Button.BorderBrush = AnimatedSolidTo(ProfileFh6Button.BorderBrush, useUniversalProfile ? subtleBorder : crimson, ProfileEaseDuration);
        ProfileFh6Button.Foreground = AnimatedSolidTo(ProfileFh6Button.Foreground, useUniversalProfile ? muted : ink, ProfileEaseDuration);
        ProfileFh6Mark.Text = useUniversalProfile ? "○" : "✓";
        ProfileFh6Mark.Foreground = AnimatedSolidTo(ProfileFh6Mark.Foreground, useUniversalProfile ? muted : crimson, ProfileEaseDuration);

        ProfileUniversalButton.Background = AnimatedSolidTo(ProfileUniversalButton.Background, useUniversalProfile ? elevated : raised, ProfileEaseDuration);
        ProfileUniversalButton.BorderBrush = AnimatedSolidTo(ProfileUniversalButton.BorderBrush, useUniversalProfile ? route : subtleBorder, ProfileEaseDuration);
        ProfileUniversalButton.Foreground = AnimatedSolidTo(ProfileUniversalButton.Foreground, useUniversalProfile ? ink : muted, ProfileEaseDuration);
        ProfileUniversalMark.Text = useUniversalProfile ? "✓" : "○";
        ProfileUniversalMark.Foreground = AnimatedSolidTo(ProfileUniversalMark.Foreground, useUniversalProfile ? route : muted, ProfileEaseDuration);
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
            ShowPairOverlay();
        }
    }

    private void ShowPairOverlay() => FadeOverlay(PairOverlay, show: true);

    private void HidePairOverlay() => FadeOverlay(PairOverlay, show: false);

    private void OpenTelemetryHelp_Click(object sender, RoutedEventArgs e) =>
        ShowTelemetryHelpOverlay();

    private void CloseTelemetryHelp_Click(object sender, RoutedEventArgs e) =>
        HideTelemetryHelpOverlay();

    private void TelemetryHelpBackdrop_MouseDown(object sender, MouseButtonEventArgs e) =>
        HideTelemetryHelpOverlay();

    private void ShowTelemetryHelpOverlay()
    {
        var lanIp = laptopAddresses.Count > 0 ? laptopAddresses[selectedIpIndex] : "127.0.0.1";
        TelemetryHelpIpLine.Text = lanIp == "127.0.0.1"
            ? "3. Set Data Out IP Address to 127.0.0.1 (or your PC's LAN IPv4)"
            : $"3. Set Data Out IP Address to {lanIp} (recommended) or 127.0.0.1";
        FadeOverlay(TelemetryHelpOverlay, show: true);
    }

    private void HideTelemetryHelpOverlay() => FadeOverlay(TelemetryHelpOverlay, show: false);

    private static void FadeOverlay(UIElement overlay, bool show)
    {
        if (show)
        {
            overlay.Visibility = Visibility.Visible;
            var fade = new DoubleAnimation(0, 1, TimeSpan.FromMilliseconds(200))
            {
                EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
            };
            overlay.BeginAnimation(OpacityProperty, fade);
            return;
        }

        var fadeOut = new DoubleAnimation(1, 0, TimeSpan.FromMilliseconds(150))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
        };
        fadeOut.Completed += (_, _) => overlay.Visibility = Visibility.Collapsed;
        overlay.BeginAnimation(OpacityProperty, fadeOut);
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

    private void ToggleCaptureDrawer_Click(object sender, RoutedEventArgs e)
    {
        var opening = !captureDrawerOpen;
        SetCaptureDrawer(opening);
        if (opening)
        {
            CalibrateButtonLabel.Text = "CENTERED";
            calibrateFlashTimer?.Stop();
            calibrateFlashTimer?.Start();
        }
    }

    private void CloseCaptureDrawer_Click(object sender, RoutedEventArgs e) =>
        SetCaptureDrawer(false);

    private void CaptureBackdrop_MouseDown(object sender, MouseButtonEventArgs e) =>
        SetCaptureDrawer(false);

    private void SetCaptureDrawer(bool open)
    {
        captureDrawerOpen = open;
        var ease = new CubicEase { EasingMode = open ? EasingMode.EaseOut : EasingMode.EaseIn };
        var duration = open ? DrawerEnterDuration : DrawerExitDuration;

        if (open)
        {
            CaptureOverlay.Visibility = Visibility.Visible;
        }

        var slide = new DoubleAnimation(open ? 0 : 380, duration) { EasingFunction = ease };
        var fade = new DoubleAnimation(open ? 1 : 0, duration) { EasingFunction = ease };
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
        // Mock: pause button keeps its resting colours in both states; only
        // the icon/label swap (the status pill carries the paused state).
        PauseResumeLabel.Text = paused ? "RESUME" : "PAUSE";
        PauseIconPath.Data = Geometry.Parse(paused ? "M 2,1 L 9,5 L 2,9 Z" : "M 2,1 L 2,9 M 7,1 L 7,9");

        if (paused)
        {
            StopStatusPulse();
            StopDotPulse();
            StopQrPulse();
            StatusText.Text = "PAUSED";
            StatusText.Foreground = AnimatedSolid(StatusText.Foreground, "AmberSoftInk", FastEaseDuration);
            StatusDot.Fill = AnimatedSolid(StatusDot.Fill, "Amber", FastEaseDuration);
            AnimateBrushColor(StatusBadge, "AmberContainer", "Amber");
            HeroEyebrowText.Text = "STREAM PAUSED";
            HeroEyebrowText.Foreground = (Brush)FindResource("Amber");
            DeviceDetailText.Text = "Input forwarding is paused. Click Resume to continue driving.";
        }
        else if (sessionTask is { IsCompleted: false })
        {
            if (wasPaired)
            {
                StopStatusPulse();
                StartDotPulse();
                StartQrPulse();
                PlaySuccessPop();
            }
            else
            {
                StopDotPulse();
                StopQrPulse();
                StartStatusPulse();
            }

            StatusText.Text = wasPaired ? "Connected" : "Listening";
            StatusText.Foreground = AnimatedSolid(StatusText.Foreground, "RouteSoftInk", FastEaseDuration);
            StatusDot.Fill = AnimatedSolid(StatusDot.Fill, "Route", FastEaseDuration);
            AnimateBrushColor(StatusBadge, "RouteDeep", "Route");
            HeroEyebrowText.Text = wasPaired ? "DEVICE LINKED" : "HANDSHAKING";
            HeroEyebrowText.Foreground = (Brush)FindResource(wasPaired ? "Route" : "Amber");
            DeviceDetailText.Text = wasPaired
                ? "Streaming steering and pedal axes directly to Virtual Xbox 360 #1."
                : "Listening on UDP 20128 · Scan QR or open LAN Scan on your phone to connect.";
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
        RefreshLaptopAddresses();
        RefreshPairQrThumb();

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
            captureCallback,
            OnBridgeLeftThumbPressed));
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

        lastLiveSnapshot = snapshot;
        var paused = DriveSessionRunner.IsPaused;
        LiveStatsSummary.Text =
            $"Steer {snapshot.Steering * 100:+0;-0;0}% · Brake {snapshot.Brake * 100:0}% · Throttle {snapshot.Throttle * 100:0}% · {snapshot.ControlPacketsAccepted} pkts";

        var paired = !string.IsNullOrWhiteSpace(snapshot.PairedPhoneAddress);
        if (paired)
        {
            RenderDeviceTitle($"Phone · {snapshot.PairedPhoneAddress}", animate: !wasPaired);
            HeroRateText.Text = $"{snapshot.PairedPhoneAddress} · {Math.Round(snapshot.ControlPacketsPerSecond)} Hz";

            if (!wasPaired)
            {
                wasPaired = true;
                StopSpinner();
                ConnGlyphPath.Visibility = Visibility.Visible;
                ConnLinkPath.Visibility = Visibility.Collapsed;
                StartStopLabel.Text = "CONNECTED";
                AnimateBrushColorButton(StartStopButton, "Route");
                StartStopButton.Foreground = AnimatedSolid(StartStopButton.Foreground, "OnRoute", FastEaseDuration);
                PlaySuccessPop();
                AnimateBrushColor(StatusBadge, "RouteDeep", "Route");
                StatusDot.Fill = AnimatedSolid(StatusDot.Fill, "Route", FastEaseDuration);
                StatusText.Foreground = AnimatedSolid(StatusText.Foreground, "RouteSoftInk", FastEaseDuration);
                StopStatusPulse();
                StartDotPulse();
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
            if (wasPaired)
            {
                wasPaired = false;
                StopDotPulse();
                StopQrPulse();
                StartStatusPulse();
            }

            RenderDeviceTitle("Waiting for device...", animate: false);
            if (!paused)
            {
                StatusText.Text = "Listening";
                HeroEyebrowText.Text = "HANDSHAKING";
                HeroEyebrowText.Foreground = (Brush)FindResource("Amber");
                DeviceDetailText.Text = "Listening on UDP 20128 · Scan QR or open LAN Scan on your phone to connect.";
            }
        }

        UpdateGamePill(snapshot);
    }

    private void UpdateGamePill(DriveSessionSnapshot? snapshot)
    {
        var gameLabel = detectedGameName;
        if (snapshot is not null && snapshot.TelemetryPacketsReceived == 0 && snapshot.TelemetryPacketsRejected > 0)
        {
            GameNameText.Text = gameLabel is not null ? $"{gameLabel} · CHECK PKT" : "Forza UDP 20127 · CHECK PKT";
            GameDot.Fill = (Brush)FindResource("Amber");
            GameDetailText.Text = string.IsNullOrWhiteSpace(snapshot.TelemetryDiagnostic)
                ? $"{snapshot.TelemetryPacketsRejected:N0} rejected"
                : $"{snapshot.TelemetryPacketsRejected:N0} rejected · {snapshot.TelemetryDiagnostic}";
        }
        else if (snapshot is not null && snapshot.TelemetryPacketsReceived > 0)
        {
            var titlePrefix = gameLabel ?? "FH6";
            GameNameText.Text = snapshot.TelemetryState switch
            {
                Fh6TelemetryFreshness.Live => $"{titlePrefix} · LIVE",
                Fh6TelemetryFreshness.NotRacingOrPaused => $"{titlePrefix} · PAUSED",
                Fh6TelemetryFreshness.Stale => $"{titlePrefix} · STALE",
                _ => titlePrefix,
            };
            GameDot.Fill = (Brush)FindResource(
                snapshot.TelemetryState == Fh6TelemetryFreshness.Live ? "Route" : "Amber");
            var rate = snapshot.TelemetryState == Fh6TelemetryFreshness.Stale
                ? 0
                : Math.Round(snapshot.TelemetryPacketsPerSecond);
            GameDetailText.Text = $"{rate:0} pkts/s · {snapshot.TelemetryPacketsReceived:N0} pkts";
        }
        else if (!string.IsNullOrWhiteSpace(gameLabel))
        {
            GameNameText.Text = $"{gameLabel} · Detected";
            GameDot.Fill = (Brush)FindResource("Amber");
            GameDetailText.Text = "0 pkts/s · Waiting for UDP 20127";
        }
        else
        {
            GameNameText.Text = "Forza UDP 20127";
            GameDot.Fill = (Brush)FindResource("Muted");
            GameDetailText.Text = "0 pkts/s · Launch game";
        }

        TelemetryHelpButton.Visibility =
            snapshot is null || snapshot.TelemetryState is Fh6TelemetryFreshness.Unavailable or Fh6TelemetryFreshness.Stale
                ? Visibility.Visible
                : Visibility.Collapsed;
    }

    private void StartGameMonitorTimer()
    {
        _ = PollDetectedGameAsync();
        gameMonitorTimer = new DispatcherTimer { Interval = TimeSpan.FromMilliseconds(1500) };
        gameMonitorTimer.Tick += (_, _) => _ = PollDetectedGameAsync();
        gameMonitorTimer.Start();
    }

    private async Task PollDetectedGameAsync()
    {
        try
        {
            var detected = await Task.Run(DetectRunningForzaGame);
            if (!Dispatcher.CheckAccess())
            {
                await Dispatcher.InvokeAsync(() => ApplyDetectedGame(detected));
            }
            else
            {
                ApplyDetectedGame(detected);
            }
        }
        catch
        {
            // Process enumeration is diagnostic only and must never fail UI updates.
        }
    }

    private void ApplyDetectedGame(string? detected)
    {
        if (string.Equals(detectedGameName, detected, StringComparison.Ordinal))
        {
            return;
        }

        detectedGameName = detected;
        if (detected is not null)
        {
            Log($"Game detected: {detected} running — ready on UDP 20127 for Data Out telemetry.");
        }
        else
        {
            Log("Game monitor: Forza Horizon process closed.");
        }

        UpdateGamePill(sessionTask is { IsCompleted: false } ? lastLiveSnapshot : null);
    }

    private static string? DetectRunningForzaGame()
    {
        string? detected = null;
        foreach (var process in Process.GetProcesses())
        {
            try
            {
                var name = process.ProcessName;
                if (name.Contains("forzahorizon6", StringComparison.OrdinalIgnoreCase))
                {
                    detected = "Forza Horizon 6";
                    break;
                }
                if (name.Contains("forzahorizon5", StringComparison.OrdinalIgnoreCase))
                {
                    detected = "Forza Horizon 5";
                    break;
                }
                if (name.Contains("forzahorizon4", StringComparison.OrdinalIgnoreCase))
                {
                    detected = "Forza Horizon 4";
                    break;
                }
                if (name.Contains("forzamotorsport", StringComparison.OrdinalIgnoreCase) ||
                    name.StartsWith("forza_gaming", StringComparison.OrdinalIgnoreCase))
                {
                    detected = "Forza Motorsport";
                    break;
                }
            }
            catch
            {
                // Ignore restricted processes.
            }
            finally
            {
                process.Dispose();
            }
        }

        return detected;
    }

    private void OnBridgeLeftThumbPressed()
    {
        if (!useUniversalProfile)
        {
            return;
        }

        SendKeyboardKeyTap(0x4C); // Virtual-Key 'L' (headlights toggle in PC/browser sims)
    }

    private static void SendKeyboardKeyTap(ushort virtualKey)
    {
        var inputs = new INPUT[]
        {
            new()
            {
                type = 1,
                U = new InputUnion { ki = new KEYBDINPUT { wVk = virtualKey, dwFlags = 0 } },
            },
            new()
            {
                type = 1,
                U = new InputUnion { ki = new KEYBDINPUT { wVk = virtualKey, dwFlags = 2 } },
            },
        };
        _ = SendInput((uint)inputs.Length, inputs, Marshal.SizeOf<INPUT>());
    }

    private static string FormatAge(double? ageSeconds) =>
        ageSeconds is null
            ? "—"
            : ageSeconds.Value < 1
                ? $"{ageSeconds.Value * 1000:0} ms"
                : $"{ageSeconds.Value:0.0} s";

    private SolidColorBrush AnimatedSolid(Brush? current, string resourceKey, Duration duration)
    {
        var destination = ((SolidColorBrush)FindResource(resourceKey)).Color;
        return AnimatedSolidTo(current, destination, duration);
    }

    private static SolidColorBrush AnimatedSolidTo(Brush? current, Color destination, Duration duration)
    {
        var start = current is SolidColorBrush solid ? solid.Color : destination;
        if (start == destination && current is SolidColorBrush)
        {
            return (SolidColorBrush)current;
        }

        var brush = new SolidColorBrush(start);
        brush.BeginAnimation(
            SolidColorBrush.ColorProperty,
            new ColorAnimation(destination, duration)
            {
                EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
            });
        return brush;
    }

    private void AnimateBrushColor(Border target, string backgroundKey, string borderKey)
    {
        target.Background = AnimatedSolid(target.Background, backgroundKey, FastEaseDuration);
        target.BorderBrush = AnimatedSolid(target.BorderBrush, borderKey, FastEaseDuration);
    }

    private void AnimateBrushColorButton(Button target, string resourceKey)
    {
        target.Background = AnimatedSolid(target.Background, resourceKey, FastEaseDuration);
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
        StopButton.Foreground = (Brush)FindResource(running ? "Ink" : "Muted");
        UpdatePauseButtonVisual(false);

        if (running)
        {
            AnimateBrushColorButton(StartStopButton, "Highest");
            StartStopButton.Foreground = AnimatedSolid(StartStopButton.Foreground, "Ink", FastEaseDuration);
            StartStopLabel.Text = "LINKING";
            ConnGlyphPath.Visibility = Visibility.Collapsed;
            ConnLinkPath.Visibility = Visibility.Visible;
            StartSpinner();

            StatusText.Text = "Listening";
            StatusText.Foreground = AnimatedSolid(StatusText.Foreground, "AmberSoftInk", FastEaseDuration);
            StatusDot.Fill = AnimatedSolid(StatusDot.Fill, "Amber", FastEaseDuration);
            AnimateBrushColor(StatusBadge, "AmberContainer", "Amber");
            StopDotPulse();
            StopQrPulse();
            StartStatusPulse();

            RenderDeviceTitle("Waiting for device...", animate: false);
            HeroEyebrowText.Text = "HANDSHAKING";
            HeroEyebrowText.Foreground = (Brush)FindResource("Amber");
            DeviceDetailText.Text = "Listening on UDP 20128 · Scan QR or open LAN Scan on your phone to connect.";
        }
        else
        {
            wasPaired = false;
            StopSpinner();
            StopStatusPulse();
            StopDotPulse();
            StopQrPulse();

            AnimateBrushColorButton(StartStopButton, "CriticalBright");
            StartStopButton.Foreground = AnimatedSolid(StartStopButton.Foreground, "OnPrimary", FastEaseDuration);
            StartStopLabel.Text = "CONNECT";
            ConnGlyphPath.Visibility = Visibility.Collapsed;
            ConnLinkPath.Visibility = Visibility.Visible;

            StatusText.Text = "STOPPED";
            StatusText.Foreground = AnimatedSolid(StatusText.Foreground, "Muted", FastEaseDuration);
            StatusDot.Fill = AnimatedSolid(StatusDot.Fill, "Muted", FastEaseDuration);
            AnimateBrushColor(StatusBadge, "Elevated", "Hairline");

            RenderDeviceTitle("No Device Linked", animate: false);
            HeroEyebrowText.Text = "AWAITING PHONE";
            HeroEyebrowText.Foreground = (Brush)FindResource("Muted");
            DeviceDetailText.Text = "Scan the QR code on the right or click Connect to pair your phone.";
            lastLiveSnapshot = null;
            LiveStatsSummary.Text = "Steer 0% · Brake 0% · Throttle 0% · 0 pkts";
            UpdateGamePill(null);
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
        gameMonitorTimer?.Stop();
        StopSpinner();
        StopQrPulse();
        StopStatusPulse();
        StopDotPulse();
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

        var now = DateTime.Now;
        if (LogBox.Text.Length > 0) LogBox.AppendText(Environment.NewLine);
        LogBox.AppendText($"[{now:HH:mm:ss}] {message}");
        LogBox.ScrollToEnd();
        TryAppendPersistentLog($"[{now:yyyy-MM-dd HH:mm:ss}] {message}");
        if (message.Contains("Ctrl+C or Stop ends the session", StringComparison.Ordinal))
        {
            ScheduleSnapshot("desktop-bridge-running.png", 420);
        }
    }

    private static void TryAppendPersistentLog(string line)
    {
        try
        {
            var settingsDir = Path.GetDirectoryName(DesktopBridgeSettings.GetDefaultFilePath());
            if (string.IsNullOrWhiteSpace(settingsDir))
            {
                return;
            }

            Directory.CreateDirectory(settingsDir);
            var logPath = Path.Combine(settingsDir, "bridge-session.log");
            if (File.Exists(logPath) && new FileInfo(logPath).Length > MaxSessionLogBytes)
            {
                var previousPath = Path.Combine(settingsDir, "bridge-session.prev.log");
                File.Move(logPath, previousPath, overwrite: true);
            }

            File.AppendAllText(logPath, line + Environment.NewLine);
        }
        catch
        {
            // Persistent log output must never interrupt UI or bridge execution.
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

    [DllImport("user32.dll", SetLastError = true)]
    private static extern uint SendInput(uint nInputs, INPUT[] pInputs, int cbSize);

    [StructLayout(LayoutKind.Sequential)]
    private struct INPUT
    {
        public uint type;
        public InputUnion U;
    }

    [StructLayout(LayoutKind.Explicit)]
    private struct InputUnion
    {
        [FieldOffset(0)]
        public KEYBDINPUT ki;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct KEYBDINPUT
    {
        public ushort wVk;
        public ushort wScan;
        public uint dwFlags;
        public uint time;
        public nint dwExtraInfo;
    }
}
