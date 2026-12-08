using System.Globalization;

namespace SimRacingController.Bridge.Core.Telemetry;

public static class Fh6GearFormatter
{
    /// <summary>
    /// FH6 gear byte encoding (verified against FH6 telemetry readers):
    /// 0 = reverse, 11 = neutral, 1..10 = forward gears 1..10 shown directly.
    /// </summary>
    public static string Format(byte rawGear)
    {
        return rawGear switch
        {
            0 => "R",
            11 => "N",
            _ => rawGear.ToString(CultureInfo.InvariantCulture),
        };
    }
}
