using System.IO;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using SimRacingController.Bridge.Core.Drive;

namespace SimRacingController.Bridge.Desktop;

internal static class ScreenRegionCapturer
{
    private const int Srccopy = 0x00CC0020;
    private const int Captureblt = 0x40000000;
    private const int MaxEncodedSidePx = 160;
    private const int JpegQuality = 55;

    public static byte[]? CapturePacket(HudCaptureSettings settings, uint sessionId, uint sequence)
    {
        var result = CapturePreview(settings);
        return MapCapturePacketV1.Encode(sessionId, sequence, result.JpegBytes, result.LightsOn);
    }

    public static (byte[] JpegBytes, bool? LightsOn, int Width, int Height) CapturePreview(
        HudCaptureSettings settings)
    {
        var screenLeft = (int)Math.Round(SystemParameters.VirtualScreenLeft);
        var screenTop = (int)Math.Round(SystemParameters.VirtualScreenTop);
        var screenWidth = Math.Max(1, (int)Math.Round(SystemParameters.VirtualScreenWidth));
        var screenHeight = Math.Max(1, (int)Math.Round(SystemParameters.VirtualScreenHeight));

        var maxLeft = screenLeft + Math.Max(0, screenWidth - settings.MapWidth);
        var maxTop = screenTop + Math.Max(0, screenHeight - settings.MapHeight);
        var captureX = Math.Clamp(settings.MapLeft, screenLeft, maxLeft);
        var captureY = Math.Clamp(settings.MapTop, screenTop, maxTop);
        var captureWidth = Math.Min(settings.MapWidth, screenWidth);
        var captureHeight = Math.Min(settings.MapHeight, screenHeight);

        var desktopDc = NativeMethods.GetDC(IntPtr.Zero);
        if (desktopDc == IntPtr.Zero)
        {
            throw new InvalidOperationException("Unable to acquire desktop device context.");
        }

        var memoryDc = IntPtr.Zero;
        var bitmap = IntPtr.Zero;
        var previous = IntPtr.Zero;
        try
        {
            memoryDc = NativeMethods.CreateCompatibleDC(desktopDc);
            if (memoryDc == IntPtr.Zero)
            {
                throw new InvalidOperationException("Unable to create compatible GDI context.");
            }

            bitmap = NativeMethods.CreateCompatibleBitmap(desktopDc, captureWidth, captureHeight);
            if (bitmap == IntPtr.Zero)
            {
                throw new InvalidOperationException("Unable to create capture bitmap.");
            }

            previous = NativeMethods.SelectObject(memoryDc, bitmap);
            if (!NativeMethods.BitBlt(
                    memoryDc,
                    0,
                    0,
                    captureWidth,
                    captureHeight,
                    desktopDc,
                    captureX,
                    captureY,
                    Srccopy | Captureblt))
            {
                throw new InvalidOperationException("Screen region BitBlt failed.");
            }

            var source = Imaging.CreateBitmapSourceFromHBitmap(
                bitmap,
                IntPtr.Zero,
                Int32Rect.Empty,
                BitmapSizeOptions.FromEmptyOptions());

            var maxSide = Math.Max(captureWidth, captureHeight);
            if (maxSide > MaxEncodedSidePx)
            {
                var scale = MaxEncodedSidePx / (double)maxSide;
                source = new TransformedBitmap(source, new ScaleTransform(scale, scale));
            }

            if (source.CanFreeze)
            {
                source.Freeze();
            }

            var encoder = new JpegBitmapEncoder { QualityLevel = JpegQuality };
            encoder.Frames.Add(BitmapFrame.Create(source));
            using var stream = new MemoryStream();
            encoder.Save(stream);
            var jpegBytes = stream.ToArray();
            if (jpegBytes.Length > MapCapturePacketV1.MaxPayloadBytes)
            {
                throw new InvalidOperationException(
                    $"Encoded mini-map JPEG ({jpegBytes.Length} B) exceeded {MapCapturePacketV1.MaxPayloadBytes} B.");
            }

            bool? lightsOn = null;
            if (settings.LightsSampleEnabled)
            {
                var px = Math.Clamp(settings.LightsPixelX, screenLeft, screenLeft + screenWidth - 1);
                var py = Math.Clamp(settings.LightsPixelY, screenTop, screenTop + screenHeight - 1);
                var colorRef = NativeMethods.GetPixel(desktopDc, px, py);
                if (colorRef != uint.MaxValue)
                {
                    var red = (byte)(colorRef & 0xFF);
                    var green = (byte)((colorRef >> 8) & 0xFF);
                    var blue = (byte)((colorRef >> 16) & 0xFF);
                    lightsOn = HudIndicatorDetector.IsLit(red, green, blue);
                }
            }

            return (jpegBytes, lightsOn, source.PixelWidth, source.PixelHeight);
        }
        finally
        {
            if (previous != IntPtr.Zero && memoryDc != IntPtr.Zero)
            {
                NativeMethods.SelectObject(memoryDc, previous);
            }

            if (bitmap != IntPtr.Zero)
            {
                NativeMethods.DeleteObject(bitmap);
            }

            if (memoryDc != IntPtr.Zero)
            {
                NativeMethods.DeleteDC(memoryDc);
            }

            NativeMethods.ReleaseDC(IntPtr.Zero, desktopDc);
        }
    }

    private static class NativeMethods
    {
        [DllImport("user32.dll")]
        public static extern IntPtr GetDC(IntPtr hWnd);

        [DllImport("user32.dll")]
        public static extern int ReleaseDC(IntPtr hWnd, IntPtr hDc);

        [DllImport("gdi32.dll")]
        public static extern IntPtr CreateCompatibleDC(IntPtr hdc);

        [DllImport("gdi32.dll")]
        public static extern bool DeleteDC(IntPtr hdc);

        [DllImport("gdi32.dll")]
        public static extern IntPtr CreateCompatibleBitmap(IntPtr hdc, int cx, int cy);

        [DllImport("gdi32.dll")]
        public static extern IntPtr SelectObject(IntPtr hdc, IntPtr h);

        [DllImport("gdi32.dll")]
        public static extern bool DeleteObject(IntPtr ho);

        [DllImport("gdi32.dll")]
        public static extern bool BitBlt(
            IntPtr hdc,
            int x,
            int y,
            int cx,
            int cy,
            IntPtr hdcSrc,
            int x1,
            int y1,
            int rop);

        [DllImport("gdi32.dll")]
        public static extern uint GetPixel(IntPtr hdc, int x, int y);
    }
}
