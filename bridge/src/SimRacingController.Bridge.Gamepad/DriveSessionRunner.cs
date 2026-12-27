using System.Diagnostics;
using System.Net;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text;
using SimRacingController.Bridge.Core.Control;
using SimRacingController.Bridge.Core.Drive;
using SimRacingController.Bridge.Core.Telemetry;

namespace SimRacingController.Bridge.Gamepad;

/// <summary>
/// Shared live bridge engine used by the CLI and Windows desktop companion.
/// </summary>
public static class DriveSessionRunner
{
    public const int TelemetryListenPort = 20127;
    public const int ControlListenPort = 20128;
    public const int PhoneTelemetryPort = 20129;
    public const int PhoneMapCapturePort = 20130;
    public const int PhoneGameStatePort = 20132;

    internal static readonly TimeSpan GamePollInterval = TimeSpan.FromMilliseconds(1000);
    internal static readonly TimeSpan GameStateHeartbeatInterval = TimeSpan.FromMilliseconds(500);

    /// <summary>
    /// If control traffic stops for at least this duration (e.g., phone app
    /// closed and relaunched with reset sequence/DHCP IP), the next valid
    /// session frame can re-bind source IP and reset sequence tracking.
    /// </summary>
    internal static readonly TimeSpan RePairSilenceThreshold = TimeSpan.FromSeconds(2);

    private static int _testPatternRequested;
    private static int _paused;

    public static bool IsPaused => Volatile.Read(ref _paused) == 1;

    /// <summary>
    /// Temporarily pauses virtual controller forwarding and neutralizes outputs
    /// while keeping the LAN listener and Forza telemetry active.
    /// </summary>
    public static void SetPaused(bool paused) =>
        Interlocked.Exchange(ref _paused, paused ? 1 : 0);

    /// <summary>
    /// Queues a 600ms steering sweep on the virtual gamepad so the
    /// desktop "Test Rumble" button visibly exercises the output while
    /// a session is running (watch it in joy.cpl).
    /// </summary>
    public static void RequestTestPattern() =>
        Interlocked.Exchange(ref _testPatternRequested, 1);

    /// <summary>
    /// Binds the FH6 telemetry UDP socket with dual-stack IPv4/IPv6 when
    /// available so packets targeted at 127.0.0.1, ::1, or LAN IPv4/IPv6
    /// all arrive on the same listener.
    /// </summary>
    internal static UdpClient CreateTelemetrySocket(int port)
    {
        try
        {
            var socket = new UdpClient(AddressFamily.InterNetworkV6);
            socket.Client.DualMode = true;
            socket.Client.Bind(new IPEndPoint(IPAddress.IPv6Any, port));
            return socket;
        }
        catch (SocketException)
        {
            return new UdpClient(new IPEndPoint(IPAddress.Any, port));
        }
    }

    /// <summary>
    /// FH6 Data Out runs on this same PC, but users commonly point it at the
    /// PC's LAN IP instead of 127.0.0.1 (or IPv6/loopback). Accept telemetry
    /// from loopback or any local interface address; reject everything else.
    /// </summary>
    internal static bool IsLocalTelemetrySource(
        IPAddress address,
        IReadOnlySet<IPAddress> localAddresses)
    {
        var normalized = address.IsIPv4MappedToIPv6 ? address.MapToIPv4() : address;
        return IPAddress.IsLoopback(normalized) ||
               localAddresses.Contains(normalized) ||
               localAddresses.Contains(address);
    }

    public static Task RunAsync(
        IPAddress phoneIp,
        uint sessionId,
        CancellationToken cancellationToken,
        Action<string>? report = null) =>
        RunAsync(
            phoneIp,
            sessionId,
            cancellationToken,
            report,
            onStatus: null,
            captureMapPacket: null,
            onLeftThumbPressed: null,
            detectGame: null);

    public static async Task RunAsync(
        IPAddress phoneIp,
        uint sessionId,
        CancellationToken cancellationToken,
        Action<string>? report,
        Action<DriveSessionSnapshot>? onStatus,
        Func<uint, uint, byte[]?>? captureMapPacket = null,
        Action? onLeftThumbPressed = null,
        Func<DetectedGame?>? detectGame = null)
    {
        ArgumentNullException.ThrowIfNull(phoneIp);

        using var gamepad = new VigemVirtualGamepad();
        // The control socket is intentionally still bound to any interface in
        // this slice; RunCoreAsync's configured-phone source filter is the
        // control. Binding it to the selected laptop LAN IP is future work.
        using var controlSocket = new UdpClient(ControlListenPort);
        using var telemetrySocket = CreateTelemetrySocket(TelemetryListenPort);
        using var phoneSocket = new UdpClient();
        var phoneTelemetryEndpoint = new IPEndPoint(phoneIp, PhoneTelemetryPort);
        var phoneMapEndpoint = new IPEndPoint(phoneIp, PhoneMapCapturePort);
        var phoneGameStateEndpoint = new IPEndPoint(phoneIp, PhoneGameStatePort);
        var detect = detectGame ?? RunningGameDetector.DetectRunning;
        DetectedGame? activeGame = null;
        var activeGameLock = new object();
        string? ActiveGameId()
        {
            lock (activeGameLock)
            {
                return activeGame?.Id;
            }
        }

        UdpClient? discoverySocket = null;
        try
        {
            discoverySocket = new UdpClient(
                new IPEndPoint(IPAddress.Any, DiscoveryResponder.DiscoveryPort));
        }
        catch (SocketException ex)
        {
            // Another bridge instance already owns discovery; pairing by
            // QR/manual IP still works.
            report?.Invoke(
                $"LAN discovery disabled (UDP {DiscoveryResponder.DiscoveryPort} busy: {ex.SocketErrorCode}); QR & Manual IP still work.");
        }

        using var discoveryCts =
            CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        var discoveryTask = discoverySocket is null
            ? Task.CompletedTask
            : DiscoveryResponder.RunAsync(
                discoverySocket,
                sessionId,
                Environment.MachineName,
                discoveryCts.Token,
                ActiveGameId);
        if (discoverySocket is not null)
        {
            report?.Invoke(
                $"LAN discovery: UDP {DiscoveryResponder.DiscoveryPort} (phone LAN Scan tab).");
        }

        try
        {
            await RunCoreAsync(
                gamepad,
                controlSocket,
                telemetrySocket,
                phoneSocket,
                phoneTelemetryEndpoint,
                phoneMapEndpoint,
                sessionId,
                cancellationToken,
                report,
                onStatus,
                captureMapPacket,
                onLeftThumbPressed,
                phoneGameStateEndpoint,
                detect,
                game =>
                {
                    lock (activeGameLock)
                    {
                        activeGame = game;
                    }
                }).ConfigureAwait(false);
        }
        finally
        {
            discoveryCts.Cancel();
            discoverySocket?.Dispose();
            try
            {
                await discoveryTask.ConfigureAwait(false);
            }
            catch (OperationCanceledException)
            {
                // Expected on shutdown.
            }
        }
    }

    internal static async Task RunCoreAsync(
        IVirtualGamepad gamepad,
        UdpClient controlSocket,
        UdpClient telemetrySocket,
        UdpClient phoneSocket,
        IPEndPoint phoneTelemetryEndpoint,
        IPEndPoint phoneMapEndpoint,
        uint sessionId,
        CancellationToken cancellationToken,
        Action<string>? report = null,
        Action<DriveSessionSnapshot>? onStatus = null,
        Func<uint, uint, byte[]?>? captureMapPacket = null,
        Action? onLeftThumbPressed = null,
        IPEndPoint? phoneGameStateEndpoint = null,
        Func<DetectedGame?>? detectGame = null,
        Action<DetectedGame?>? onActiveGameChanged = null)
    {
        phoneGameStateEndpoint ??=
            new IPEndPoint(phoneTelemetryEndpoint.Address, PhoneGameStatePort);
        var detect = detectGame ?? (() => null);
        Task<DetectedGame?>? gameDetectTask = null;
        DetectedGame? activeGame = null;
        var hasDetectedGame = false;
        var gameStateDirty = false;
        var nextGamePoll = TimeSpan.Zero;
        var nextGameStateBroadcast = TimeSpan.Zero;
        var nextGameStateWarning = TimeSpan.Zero;
        var input = new DriveInputProcessor(sessionId, TimeSpan.FromMilliseconds(250));
        var freshness = new Fh6TelemetryFreshnessEvaluator(TimeSpan.FromSeconds(1));
        var localAddresses = new HashSet<IPAddress> { IPAddress.Loopback, IPAddress.IPv6Loopback };
        foreach (var adapter in NetworkInterface.GetAllNetworkInterfaces())
        {
            foreach (var unicast in adapter.GetIPProperties().UnicastAddresses)
            {
                if (unicast.Address.AddressFamily is AddressFamily.InterNetwork or AddressFamily.InterNetworkV6)
                {
                    localAddresses.Add(unicast.Address);
                }
            }
        }
        Fh6Telemetry? latestTelemetry = null;
        long lastControlTimestamp = 0;
        long lastTelemetryTimestamp = 0;
        var startTimestamp = Stopwatch.GetTimestamp();
        var controlsNeutral = true;
        var nextBroadcast = TimeSpan.Zero;
        var nextParseWarning = TimeSpan.Zero;
        var nextMapBroadcast = TimeSpan.Zero;
        var nextStatusPublish = TimeSpan.Zero;
        var nextSendWarning = TimeSpan.Zero;
        var nextCaptureWarning = TimeSpan.Zero;

        ulong acceptedPackets = 0;
        ulong ignoredPackets = 0;
        ulong telemetryPacketsReceived = 0;
        ulong telemetryPacketsRejected = 0;
        string? lastTelemetryDiagnostic = null;
        var rateWindowStart = TimeSpan.Zero;
        var controlWindowPackets = 0;
        var telemetryWindowPackets = 0;
        double controlRate = 0;
        double telemetryRate = 0;
        var firstTelemetryReported = false;
        var noTelemetryWarned = false;
        var testPatternEnd = TimeSpan.Zero;
        ulong mapFramesSent = 0;
        uint mapSequence = 0;
        double lastSteering = 0;
        double lastThrottle = 0;
        double lastBrake = 0;
        uint lastButtons = 0;
        uint previousSubmittedButtons = 0;
        SetPaused(false);

        Report("Virtual Xbox 360 controller ready.");
        Report($"Control input: UDP {GetPort(controlSocket, ControlListenPort)}, session {sessionId}.");
        Report($"FH6 Data Out: UDP {GetPort(telemetrySocket, TelemetryListenPort)}. Phone dashboard: {phoneTelemetryEndpoint}.");
        if (captureMapPacket is not null)
        {
            Report($"Mini-map capture stream: UDP {phoneMapEndpoint.Port} at 4 Hz.");
        }
        Report("WARNING: sessionId filters packets but is not authentication. Use a private trusted LAN only.");
        Report("Ctrl+C or Stop ends the session; controls will be neutralized.");
        Report("Game rumble feedback will be forwarded to the phone (respecting its haptics toggle).");

        var rumbleLock = new object();
        byte rumbleLarge = 0;
        byte rumbleSmall = 0;
        var rumbleDirty = false;
        byte lastSentLarge = 0;
        byte lastSentSmall = 0;
        var hasSentRumble = false;
        var lastRumbleSentAt = TimeSpan.Zero;
        void OnGamepadFeedback(byte large, byte small)
        {
            lock (rumbleLock)
            {
                if (large == rumbleLarge && small == rumbleSmall)
                {
                    return;
                }

                rumbleLarge = large;
                rumbleSmall = small;
                rumbleDirty = true;
            }
        }

        gamepad.FeedbackReceived += OnGamepadFeedback;

        var controlReceive = controlSocket.ReceiveAsync(cancellationToken).AsTask();
        var telemetryReceive = telemetrySocket.ReceiveAsync(cancellationToken).AsTask();
        var tickDelay = Task.Delay(50, cancellationToken);
        Task<byte[]?>? mapCaptureTask = null;
        // QR pairing: the first valid-session control packet teaches us the
        // phone's real source IP (used for telemetry return traffic); after
        // that, only that source is accepted for this session.
        IPAddress? pairedPhoneAddress = null;

        try
        {
        while (true)
        {
            cancellationToken.ThrowIfCancellationRequested();
            var tickElapsed = false;
            var completed = await Task.WhenAny(controlReceive, telemetryReceive, tickDelay).ConfigureAwait(false);
            cancellationToken.ThrowIfCancellationRequested();

            if (completed == controlReceive)
            {
                var result = await controlReceive.ConfigureAwait(false);
                var sourceAddress = result.RemoteEndPoint.Address;
                var streamWasSilent =
                    lastControlTimestamp > 0 &&
                    Stopwatch.GetElapsedTime(lastControlTimestamp) >= RePairSilenceThreshold;

                var accepted = false;
                if (ControlFrameV1Codec.TryDecode(result.Buffer, out var frame, out _) &&
                    frame!.SessionId == sessionId)
                {
                    var sourceAllowed =
                        pairedPhoneAddress is null ||
                        sourceAddress.Equals(pairedPhoneAddress) ||
                        streamWasSilent;

                    if (sourceAllowed)
                    {
                        if (streamWasSilent && !sourceAddress.Equals(pairedPhoneAddress))
                        {
                            pairedPhoneAddress = null;
                            input = new DriveInputProcessor(sessionId, TimeSpan.FromMilliseconds(250));
                        }

                        accepted = input.TryAccept(frame);
                        if (!accepted && streamWasSilent)
                        {
                            // Phone restarted its session clock after >=2s of silence,
                            // so allow its fresh sequence stream to resume immediately.
                            input = new DriveInputProcessor(sessionId, TimeSpan.FromMilliseconds(250));
                            accepted = input.TryAccept(frame);
                        }
                    }
                }

                if (accepted && frame is not null)
                {
                    var previousPhone = pairedPhoneAddress;
                    if (previousPhone is null || !sourceAddress.Equals(previousPhone))
                    {
                        pairedPhoneAddress = sourceAddress;
                        phoneTelemetryEndpoint =
                            new IPEndPoint(sourceAddress, phoneTelemetryEndpoint.Port);
                        phoneMapEndpoint =
                            new IPEndPoint(sourceAddress, phoneMapEndpoint.Port);
                        phoneGameStateEndpoint =
                            new IPEndPoint(sourceAddress, phoneGameStateEndpoint.Port);
                        Report(
                            previousPhone is null
                                ? $"Paired phone {sourceAddress} (telemetry will be sent here)."
                                : $"Re-paired phone {sourceAddress} (telemetry will be sent here).");
                    }

                    if (!IsPaused)
                    {
                        var submitNow = Stopwatch.GetElapsedTime(startTimestamp);
                        var submitFrame = ApplyTestPatternIfActive(frame, submitNow, ref testPatternEnd);

                        gamepad.Submit(submitFrame);
                        acceptedPackets++;
                        controlWindowPackets++;
                        var leftThumbPressedNow =
                            (submitFrame.Buttons & (uint)ControlButtons.LeftThumb) != 0 &&
                            (previousSubmittedButtons & (uint)ControlButtons.LeftThumb) == 0;
                        previousSubmittedButtons = submitFrame.Buttons;
                        if (leftThumbPressedNow && onLeftThumbPressed is not null)
                        {
                            try
                            {
                                onLeftThumbPressed();
                            }
                            catch
                            {
                                // Optional keystroke helper must never disrupt control packets.
                            }
                        }

                        lastSteering = submitFrame.Steering;
                        lastThrottle = submitFrame.Throttle;
                        lastBrake = submitFrame.Brake;
                        lastButtons = submitFrame.Buttons;
                        controlsNeutral = IsNeutral(submitFrame);
                    }
                    else if (!controlsNeutral)
                    {
                        gamepad.Neutralize();
                        controlsNeutral = true;
                        previousSubmittedButtons = 0;
                        lastSteering = 0;
                        lastThrottle = 0;
                        lastBrake = 0;
                        lastButtons = 0;
                    }
                    lastControlTimestamp = Stopwatch.GetTimestamp();
                }
                else
                {
                    ignoredPackets++;
                }

                controlReceive = controlSocket.ReceiveAsync(cancellationToken).AsTask();
            }
            else if (completed == telemetryReceive)
            {
                var result = await telemetryReceive.ConfigureAwait(false);
                if (IsLocalTelemetrySource(result.RemoteEndPoint.Address, localAddresses))
                {
                    if (Fh6TelemetryParser.TryParse(result.Buffer, out var telemetry, out var parseError))
                    {
                        latestTelemetry = telemetry;
                        lastTelemetryTimestamp = Stopwatch.GetTimestamp();
                        telemetryPacketsReceived++;
                        telemetryWindowPackets++;
                        lastTelemetryDiagnostic = null;
                        if (!firstTelemetryReported)
                        {
                            firstTelemetryReported = true;
                            Report("FH6 Data Out packets receiving — phone dashboard telemetry path is open.");
                        }
                    }
                    else
                    {
                        telemetryPacketsRejected++;
                        lastTelemetryDiagnostic = $"{result.Buffer.Length}B rejected ({parseError})";
                        var elapsedNow = Stopwatch.GetElapsedTime(startTimestamp);
                        if (elapsedNow >= nextParseWarning)
                        {
                            nextParseWarning = elapsedNow + TimeSpan.FromSeconds(5);
                            Report($"FH6 packet from {result.RemoteEndPoint} rejected ({result.Buffer.Length} B): {parseError}");
                        }
                    }
                }
                else
                {
                    telemetryPacketsRejected++;
                    lastTelemetryDiagnostic = $"Ignored UDP 20127 packet from {result.RemoteEndPoint.Address}";
                    var elapsedNow = Stopwatch.GetElapsedTime(startTimestamp);
                    if (elapsedNow >= nextParseWarning)
                    {
                        nextParseWarning = elapsedNow + TimeSpan.FromSeconds(5);
                        Report($"Ignored non-local UDP 20127 telemetry packet from {result.RemoteEndPoint} ({result.Buffer.Length} B).");
                    }
                }

                telemetryReceive = telemetrySocket.ReceiveAsync(cancellationToken).AsTask();
            }
            else if (completed == tickDelay)
            {
                tickDelay = Task.Delay(50, cancellationToken);
                tickElapsed = true;
            }

            var tickNow = Stopwatch.GetElapsedTime(startTimestamp);
            if (Interlocked.Exchange(ref _testPatternRequested, 0) == 1)
            {
                testPatternEnd = tickNow + TimeSpan.FromMilliseconds(600);
            }

            if (IsPaused)
            {
                if (!controlsNeutral)
                {
                    gamepad.Neutralize();
                    controlsNeutral = true;
                    lastSteering = 0;
                    lastThrottle = 0;
                    lastBrake = 0;
                    lastButtons = 0;
                }
            }
            else if (tickNow < testPatternEnd && lastControlTimestamp == 0)
            {
                var patternFrame = ApplyTestPatternIfActive(
                    new ControlFrame(0, sessionId, 0, 0, 0, 0, 0),
                    tickNow,
                    ref testPatternEnd);
                gamepad.Submit(patternFrame);
                lastSteering = patternFrame.Steering;
                lastThrottle = patternFrame.Throttle;
                lastBrake = patternFrame.Brake;
                lastButtons = patternFrame.Buttons;
                controlsNeutral = false;
            }
            else
            {
                var controlAge = lastControlTimestamp == 0
                    ? TimeSpan.Zero
                    : Stopwatch.GetElapsedTime(lastControlTimestamp);
                if (IsNeutral(input.Evaluate(controlAge)) && !controlsNeutral)
                {
                    gamepad.Neutralize();
                    controlsNeutral = true;
                    lastSteering = 0;
                    lastThrottle = 0;
                    lastBrake = 0;
                    lastButtons = 0;
                }
            }

            var now = Stopwatch.GetElapsedTime(startTimestamp);
            var telemetryAge = latestTelemetry is null
                ? TimeSpan.Zero
                : Stopwatch.GetElapsedTime(lastTelemetryTimestamp);
            var state = freshness.Evaluate(latestTelemetry, telemetryAge);

            if (now >= nextGamePoll && gameDetectTask is null)
            {
                nextGamePoll = now + GamePollInterval;
                gameDetectTask = Task.Run(() =>
                {
                    try
                    {
                        return detect();
                    }
                    catch
                    {
                        return null;
                    }
                });
            }

            if (gameDetectTask is { IsCompleted: true })
            {
                var detected = await gameDetectTask.ConfigureAwait(false);
                gameDetectTask = null;
                var changed =
                    !string.Equals(activeGame?.Id, detected?.Id, StringComparison.Ordinal) ||
                    !string.Equals(activeGame?.DisplayName, detected?.DisplayName, StringComparison.Ordinal);
                if (!hasDetectedGame || changed)
                {
                    var previous = activeGame;
                    hasDetectedGame = true;
                    activeGame = detected;
                    gameStateDirty = true;
                    if (detected is not null)
                    {
                        Report($"Game detected: {detected.DisplayName} running — phone HUD follows automatically.");
                    }
                    else if (previous is not null)
                    {
                        Report($"Game monitor: no supported game running ({previous.DisplayName} closed).");
                    }

                    try
                    {
                        onActiveGameChanged?.Invoke(detected);
                    }
                    catch
                    {
                        // Optional observer must never disrupt the session loop.
                    }
                }
            }

            if (hasDetectedGame && (gameStateDirty || now >= nextGameStateBroadcast))
            {
                gameStateDirty = false;
                nextGameStateBroadcast = now + GameStateHeartbeatInterval;
                var gameStateBytes = Encoding.UTF8.GetBytes(
                    GameStateJson.Serialize(sessionId, activeGame));
                try
                {
                    await phoneSocket.SendAsync(
                        gameStateBytes,
                        phoneGameStateEndpoint,
                        cancellationToken).ConfigureAwait(false);
                }
                catch (SocketException ex) when (!cancellationToken.IsCancellationRequested)
                {
                    if (now >= nextGameStateWarning)
                    {
                        Report($"Game-state send failed ({ex.SocketErrorCode}); controller remains active.");
                        nextGameStateWarning = now + TimeSpan.FromSeconds(5);
                    }
                }
            }

            if (now >= nextBroadcast)
            {
                if (telemetryPacketsReceived == 0 && !noTelemetryWarned &&
                    now >= TimeSpan.FromSeconds(10))
                {
                    noTelemetryWarned = true;
                    Report("No FH6 Data Out packets yet. In game: Settings > HUD and Gameplay > Data Out ON, IP <this PC's LAN IP> or 127.0.0.1, port 20127, save & drive un-paused.");
                }

                var bytes = Encoding.UTF8.GetBytes(
                    TelemetryStatusJson.Serialize(latestTelemetry, state));
                try
                {
                    await phoneSocket.SendAsync(bytes, phoneTelemetryEndpoint, cancellationToken).ConfigureAwait(false);
                }
                catch (SocketException ex) when (!cancellationToken.IsCancellationRequested)
                {
                    if (now >= nextSendWarning)
                    {
                        Report($"Dashboard telemetry send failed ({ex.SocketErrorCode}); controller remains active.");
                        nextSendWarning = now + TimeSpan.FromSeconds(5);
                    }
                }

                nextBroadcast = now + TimeSpan.FromMilliseconds(50);
            }

            {
                byte effectiveLarge;
                byte effectiveSmall;
                bool shouldSendRumble;
                lock (rumbleLock)
                {
                    effectiveLarge = rumbleLarge;
                    effectiveSmall = rumbleSmall;
                    shouldSendRumble = rumbleDirty;
                }

                if (now < testPatternEnd)
                {
                    // Desktop Test Rumble sweeps the pad; buzz the phone too
                    // so the feedback path can be verified without a game.
                    var phase = Math.Clamp(
                        1 - (testPatternEnd - now).TotalMilliseconds / 600.0, 0, 1);
                    effectiveLarge = (byte)Math.Round(
                        255 * Math.Abs(Math.Sin(Math.PI * phase)));
                    effectiveSmall = (byte)(effectiveLarge / 2);
                    shouldSendRumble = true;
                }

                var heartbeatDue = (effectiveLarge > 0 || effectiveSmall > 0) &&
                    now - lastRumbleSentAt >= TimeSpan.FromMilliseconds(250);
                if ((shouldSendRumble || heartbeatDue) &&
                    (!hasSentRumble || heartbeatDue ||
                     effectiveLarge != lastSentLarge || effectiveSmall != lastSentSmall))
                {
                    lastSentLarge = effectiveLarge;
                    lastSentSmall = effectiveSmall;
                    lastRumbleSentAt = now;
                    hasSentRumble = true;
                    lock (rumbleLock)
                    {
                        rumbleDirty = false;
                    }

                    var rumbleBytes = Encoding.UTF8.GetBytes(FormattableString.Invariant(
                        $$"""{"type":"rumble","large":{{effectiveLarge}},"small":{{effectiveSmall}}}"""));
                    try
                    {
                        await phoneSocket.SendAsync(rumbleBytes, phoneTelemetryEndpoint, cancellationToken).ConfigureAwait(false);
                    }
                    catch (SocketException) when (!cancellationToken.IsCancellationRequested)
                    {
                        // Rumble forwarding is best-effort.
                    }
                }
            }

            if (tickElapsed)
            {
                if (mapCaptureTask is { IsCompleted: true })
                {
                    try
                    {
                        var packet = await mapCaptureTask.ConfigureAwait(false);
                        if (packet is { Length: > 0 })
                        {
                            await phoneSocket.SendAsync(packet, phoneMapEndpoint, cancellationToken).ConfigureAwait(false);
                            mapFramesSent++;
                        }
                    }
                    catch (OperationCanceledException) when (cancellationToken.IsCancellationRequested)
                    {
                        throw;
                    }
                    catch (Exception ex)
                    {
                        if (now >= nextCaptureWarning)
                        {
                            Report($"Mini-map capture skipped ({ex.Message}); controller remains active.");
                            nextCaptureWarning = now + TimeSpan.FromSeconds(5);
                        }
                    }
                    finally
                    {
                        mapCaptureTask = null;
                    }
                }

                if (captureMapPacket is not null && mapCaptureTask is null && now >= nextMapBroadcast)
                {
                    var capture = captureMapPacket;
                    nextMapBroadcast = now + TimeSpan.FromMilliseconds(250);
                    var captureSequence = ++mapSequence;
                    mapCaptureTask = Task.Run(() => capture(sessionId, captureSequence));
                }
            }

            if (onStatus is not null && now >= nextStatusPublish)
            {
                var rateElapsed = (now - rateWindowStart).TotalSeconds;
                if (rateElapsed >= 1.0)
                {
                    controlRate = controlWindowPackets / rateElapsed;
                    telemetryRate = telemetryWindowPackets / rateElapsed;
                    controlWindowPackets = 0;
                    telemetryWindowPackets = 0;
                    rateWindowStart = now;
                }

                var controlAgeSeconds = lastControlTimestamp == 0
                    ? (double?)null
                    : Stopwatch.GetElapsedTime(lastControlTimestamp).TotalSeconds;
                var telemetryAgeSeconds = latestTelemetry is null
                    ? (double?)null
                    : Stopwatch.GetElapsedTime(lastTelemetryTimestamp).TotalSeconds;
                var effectiveControlRate = controlAgeSeconds is > 1.5
                    ? 0
                    : controlRate > 0 ? controlRate : controlWindowPackets;
                var effectiveTelemetryRate = telemetryAgeSeconds is null or > 1.5
                    ? 0
                    : telemetryRate > 0 ? telemetryRate : telemetryWindowPackets;

                var live = state == Fh6TelemetryFreshness.Live && latestTelemetry is not null;
                onStatus(new DriveSessionSnapshot(
                    ControlPacketsAccepted: acceptedPackets,
                    ControlPacketsIgnored: ignoredPackets,
                    Steering: lastSteering,
                    Throttle: lastThrottle,
                    Brake: lastBrake,
                    Buttons: lastButtons,
                    ControlsNeutral: controlsNeutral,
                    TelemetryState: state,
                    Rpm: live ? latestTelemetry!.CurrentEngineRpm : null,
                    Gear: live ? Fh6GearFormatter.Format(latestTelemetry!.Gear) : null,
                    SpeedKph: live ? latestTelemetry!.SpeedMetersPerSecond * 3.6f : null,
                    MapFramesSent: mapFramesSent,
                    PairedPhoneAddress: pairedPhoneAddress?.ToString(),
                    ControlAgeSeconds: controlAgeSeconds,
                    TelemetryAgeSeconds: telemetryAgeSeconds,
                    TelemetryPacketsReceived: telemetryPacketsReceived,
                    TelemetryPacketsRejected: telemetryPacketsRejected,
                    TelemetryDiagnostic: telemetryPacketsReceived > 0 ? null : lastTelemetryDiagnostic,
                    ControlPacketsPerSecond: effectiveControlRate,
                    TelemetryPacketsPerSecond: effectiveTelemetryRate,
                    ActiveGameId: activeGame?.Id,
                    ActiveGameName: activeGame?.DisplayName));
                nextStatusPublish = now + TimeSpan.FromMilliseconds(100);
            }
        }
        }
        finally
        {
            gamepad.FeedbackReceived -= OnGamepadFeedback;
            SetPaused(false);
        }

        void Report(string message) => report?.Invoke(message);
    }

    private static int GetPort(UdpClient socket, int fallback) =>
        socket.Client.LocalEndPoint is IPEndPoint endpoint ? endpoint.Port : fallback;

    private static bool IsNeutral(ControlFrame frame) =>
        frame.Steering == 0 && frame.Throttle == 0 && frame.Brake == 0 && frame.Buttons == 0;

    private static ControlFrame ApplyTestPatternIfActive(
        ControlFrame baseFrame,
        TimeSpan now,
        ref TimeSpan testPatternEnd)
    {
        if (Interlocked.Exchange(ref _testPatternRequested, 0) == 1)
        {
            testPatternEnd = now + TimeSpan.FromMilliseconds(600);
        }

        if (now >= testPatternEnd)
        {
            return baseFrame;
        }

        var phase = (int)(now.TotalMilliseconds / 150) % 2 == 0 ? 0.6 : -0.6;
        return new ControlFrame(
            baseFrame.Sequence,
            baseFrame.SessionId,
            baseFrame.TimestampMs,
            steering: phase,
            throttle: baseFrame.Throttle,
            brake: baseFrame.Brake,
            buttons: baseFrame.Buttons);
    }
}
