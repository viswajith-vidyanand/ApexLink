using SimRacingController.Bridge.Core.Drive;

namespace SimRacingController.Bridge.Tests;

public sealed class DriveConnectionSettingsTests
{
    [Fact]
    public void CreatesValidIPv4Settings()
    {
        var result = DriveConnectionSettings.TryCreate("127.0.0.1", "42", out var settings, out var error);

        Assert.True(result);
        Assert.NotNull(settings);
        Assert.Equal(42u, settings!.SessionId);
        Assert.Equal("127.0.0.1", settings.PhoneIp.ToString());
        Assert.Null(error);
    }

    [Theory]
    [InlineData("not an ip", "42")]
    [InlineData("::1", "42")]
    [InlineData("127.0.0.1", "0")]
    [InlineData("127.0.0.1", "4294967296")]
    [InlineData("127.0.0.1", "abc")]
    public void RejectsInvalidSettings(string host, string session)
    {
        var result = DriveConnectionSettings.TryCreate(host, session, out var settings, out var error);

        Assert.False(result);
        Assert.Null(settings);
        Assert.False(string.IsNullOrWhiteSpace(error));
    }
}
