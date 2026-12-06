using System.Globalization;

namespace SimRacingController.Bridge.Core.Telemetry;

public static class Fh6GearFormatter
{
    /// <summary>
    /// Applies the conventional Forza mapping. Physical-game verification for FH6 is still required.
    /// </summary>
    public static string Format(byte rawGear)
    {
        return rawGear switch
        {
            0 => "R",
            1 => "N",
            _ => (rawGear - 1).ToString(CultureInfo.InvariantCulture),
        };
    }
}
