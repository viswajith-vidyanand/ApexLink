using SimRacingController.Bridge.Core.Telemetry;

namespace SimRacingController.Bridge.Tests;

public sealed class Fh6GearFormatterTests
{
    [Theory]
    [InlineData(0, "R")]
    [InlineData(1, "N")]
    [InlineData(2, "1")]
    [InlineData(3, "2")]
    [InlineData(10, "9")]
    [InlineData(11, "1")]
    [InlineData(12, "2")]
    [InlineData(20, "10")]
    [InlineData(255, "245")]
    public void Format_UsesConventionalForzaGearMapping(byte rawGear, string expected)
    {
        var formatted = Fh6GearFormatter.Format(rawGear);

        Assert.Equal(expected, formatted);
    }
}
