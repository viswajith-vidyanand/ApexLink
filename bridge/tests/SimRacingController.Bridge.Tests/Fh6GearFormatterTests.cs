using SimRacingController.Bridge.Core.Telemetry;

namespace SimRacingController.Bridge.Tests;

public sealed class Fh6GearFormatterTests
{
    [Theory]
    [InlineData(0, "R")]
    [InlineData(11, "N")]
    [InlineData(1, "1")]
    [InlineData(2, "2")]
    [InlineData(10, "10")]
    [InlineData(255, "255")]
    public void Format_UsesConventionalForzaGearMapping(byte rawGear, string expected)
    {
        var formatted = Fh6GearFormatter.Format(rawGear);

        Assert.Equal(expected, formatted);
    }
}
