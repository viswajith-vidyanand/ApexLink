using System.Globalization;

namespace SimRacingController.Bridge.Core.Telemetry;

public static class Fh6GearFormatter
{
    /// <summary>
    /// Forza gear byte: 0 = reverse, 1 = neutral. Forward gears appear in
    /// two encodings across titles — sequential (2..10 = gears 1..9) and
    /// the classic 11-based form (11..20 = gears 1..10) — so decode both.
    /// </summary>
    public static string Format(byte rawGear)
    {
        return rawGear switch
        {
            0 => "R",
            1 => "N",
            >= 11 => (rawGear - 10).ToString(CultureInfo.InvariantCulture),
            _ => (rawGear - 1).ToString(CultureInfo.InvariantCulture),
        };
    }
}
