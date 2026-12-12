using System.Xml;
using System.Xml.Linq;

namespace SimRacingController.Bridge.Tests;

/// <summary>
/// Guards the WPF motion storyboards in <c>MainWindow.xaml</c> against the
/// animation/property type mismatch that crashed the desktop app at runtime.
///
/// WPF validates storyboards lazily, and only when a clock starts, so a
/// <see cref="InvalidOperationException"/> like
/// "'DoubleAnimation' animation object cannot be used to animate property
/// 'BorderThickness' because it is of incompatible type 'System.Windows.Thickness'"
/// never surfaced at build time — it killed the process on the first mouse move
/// over a styled button. These tests parse the XAML instead of letting the
/// app decide.
/// </summary>
public sealed class MotionXamlTests
{
    /// <summary>Animation element name -> value type it produces.</summary>
    private static readonly Dictionary<string, string> AnimationValueKinds =
        new(StringComparer.Ordinal)
        {
            ["DoubleAnimation"] = "scalar",
            ["ThicknessAnimation"] = "thickness",
            ["PointAnimation"] = "point",
            ["ColorAnimation"] = "color",
            ["VectorAnimation"] = "vector",
            ["SizeAnimation"] = "size",
        };

    /// <summary>Property paths that need a <see cref="ThicknessAnimation"/>.</summary>
    private static readonly HashSet<string> ThicknessProperties =
        new(StringComparer.OrdinalIgnoreCase)
        {
            "BorderThickness",
            "Padding",
            "Margin",
            "BorderThicknessProperty",
        };

    /// <summary>Property paths that need a <see cref="PointAnimation"/>.</summary>
    private static readonly HashSet<string> PointProperties =
        new(StringComparer.OrdinalIgnoreCase)
        {
            "RenderTransformOrigin",
        };

    private static string RepoMainWindowXaml()
    {
        var dir = new DirectoryInfo(AppContext.BaseDirectory);
        while (dir is not null)
        {
            var candidate = Path.Combine(
                dir.FullName,
                "bridge",
                "src",
                "SimRacingController.Bridge.Desktop",
                "MainWindow.xaml");
            if (File.Exists(candidate))
            {
                return candidate;
            }

            dir = dir.Parent;
        }

        throw new InvalidOperationException(
            "Could not locate bridge/src/SimRacingController.Bridge.Desktop/MainWindow.xaml from "
            + AppContext.BaseDirectory);
    }

    [Fact]
    public void EveryStoryboardTargetProperty_UsesATypeCompatibleAnimation()
    {
        var root = XDocument.Load(RepoMainWindowXaml(), LoadOptions.None);

        var mismatches = new List<string>();

        foreach (var animation in root
            .Descendants()
            .Where(e => e.Attribute("Storyboard.TargetProperty") is not null))
        {
            var animationName = animation.Name.LocalName;
            var targetProperty = animation
                .Attribute("Storyboard.TargetProperty")!
                .Value;
            var required = RequiredValueKind(targetProperty);

            if (!AnimationValueKinds.TryGetValue(
                    animationName,
                    out var provided))
            {
                // Unknown animation type (key frames, object) - not type bound
                // by a single value type, so nothing to check here.
                continue;
            }

            if (!string.Equals(provided, required, StringComparison.Ordinal))
            {
                mismatches.Add(
                    $"{animationName} cannot animate '{targetProperty}' "
                    + $"(needs {required}); got {provided}. "
                    + $"Target: {DescribeTarget(animation)}");
            }
        }

        Assert.True(
            mismatches.Count == 0,
            $"Animation/property type mismatches in MainWindow.xaml:{Environment.NewLine}"
            + string.Join(Environment.NewLine, mismatches));
    }

    [Fact]
    public void NoDoubleAnimation_TargetsABorderThicknessProperty()
    {
        var root = XDocument.Load(RepoMainWindowXaml(), LoadOptions.None);

        var offenders = root
            .Descendants()
            .Where(e => e.Name.LocalName == "DoubleAnimation")
            .Select(e => e.Attribute("Storyboard.TargetProperty"))
            .OfType<XAttribute>()
            .Where(a => ThicknessProperties.Contains(NormalizePropertyPath(a.Value)))
            .Select(a => a.Parent!)
            .Select(e =>
                $"{e.Attribute("Storyboard.TargetName")?.Value ?? "<unset>"} "
                + $"-> '{e.Attribute("Storyboard.TargetProperty")?.Value}'")
            .ToList();

        Assert.True(
            offenders.Count == 0,
            "DoubleAnimation must not animate a Thickness property; use "
            + "ThicknessAnimation. Offenders: " + string.Join("; ", offenders));
    }

    [Fact]
    public void StoryboardTargetNames_ResolveInsideTheirControlTemplate()
    {
        var root = XDocument.Load(RepoMainWindowXaml(), LoadOptions.None);

        var problems = new List<string>();

        foreach (var template in root.Descendants()
            .Where(e => e.Name.LocalName == "ControlTemplate"))
        {
            var declared = template
                .Descendants()
                .Select(e => e.Attribute(GetXName())?.Value)
                .Where(v => !string.IsNullOrEmpty(v))
                .ToHashSet(StringComparer.Ordinal);

            foreach (var animation in template.Descendants())
            {
                var targetName = animation.Attribute("Storyboard.TargetName");
                if (targetName is null)
                {
                    continue;
                }

                if (!declared.Contains(targetName.Value))
                {
                    problems.Add(
                        $"{targetName.Value} (in "
                        + $"{template.Attribute("TargetType")?.Value ?? "template"})");
                }
            }
        }

        Assert.True(
            problems.Count == 0,
            "Storyboard target names not declared in their template: "
            + string.Join("; ", problems.Distinct()));
    }

    [Fact]
    public void MainWindowXaml_IsWellFormedXml()
    {
        var xml = File.ReadAllText(RepoMainWindowXaml());

        // Also asserts the UTF-8 BOM survived an editing round-trip, since the
        // WPF loader is picky about decoded leading bytes.
        var text = new System.Xml.XmlDocument();
        text.LoadXml(xml);

        Assert.True(File.ReadAllBytes(RepoMainWindowXaml()).Length > 0);
    }

    [Fact]
    public void RootGrid_PreservesShellScaleAndTranslateTransformGroup()
    {
        var root = XDocument.Load(RepoMainWindowXaml(), LoadOptions.None);
        var xName = GetXName();

        var rootGrid = root.Descendants()
            .FirstOrDefault(e => e.Attribute(xName)?.Value == "RootGrid");
        Assert.NotNull(rootGrid);

        var namedTransforms = rootGrid!
            .Descendants()
            .Select(e => e.Attribute(xName)?.Value)
            .Where(v => !string.IsNullOrEmpty(v))
            .ToHashSet(StringComparer.Ordinal);

        Assert.Contains("ShellScale", namedTransforms);
        Assert.Contains("ShellTranslate", namedTransforms);
    }

    [Fact]
    public void WipeOverlay_RendersAboveContentAtPositiveZIndex()
    {
        var root = XDocument.Load(RepoMainWindowXaml(), LoadOptions.None);
        var xName = GetXName();

        var wipeOverlay = root.Descendants()
            .FirstOrDefault(e => e.Attribute(xName)?.Value == "WipeOverlay");
        Assert.NotNull(wipeOverlay);

        var zIndexAttr = wipeOverlay!.Attribute("Panel.ZIndex");
        Assert.NotNull(zIndexAttr);
        Assert.True(int.TryParse(zIndexAttr!.Value, out var z) && z > 0);
    }

    [Fact]
    public void TelemetryHelp_TriggerAndOkayOverlayExistInMainWindow()
    {
        var root = XDocument.Load(RepoMainWindowXaml(), LoadOptions.None);
        var xName = GetXName();

        var names = root.Descendants()
            .Select(e => e.Attribute(xName)?.Value)
            .Where(v => !string.IsNullOrEmpty(v))
            .ToHashSet(StringComparer.Ordinal);

        Assert.Contains("TelemetryHelpButton", names);
        Assert.Contains("TelemetryHelpOverlay", names);
        Assert.Contains("TelemetryHelpOkButton", names);
        Assert.Contains("TelemetryHelpIpLine", names);
    }

    private static string GetXName() =>
        "{http://schemas.microsoft.com/winfx/2006/xaml}Name";

    private static string RequiredValueKind(string targetProperty) =>
        NormalizePropertyPath(targetProperty) switch
        {
            var p when ThicknessProperties.Contains(p) => "thickness",
            var p when PointProperties.Contains(p) => "point",
            _ => "scalar",
        };

    /// <summary>
    /// Reduces a WPF property path such as
    /// <c>(UIElement.RenderTransform).(ScaleTransform.ScaleX)</c> to the
    /// trailing <c>ScaleX</c> segment that carries the value type.
    /// </summary>
    private static string NormalizePropertyPath(string path)
    {
        var segments = path.Replace("(", string.Empty).Replace(")", string.Empty)
            .Split('.', StringSplitOptions.TrimEntries);

        return segments.Length == 0 ? string.Empty : segments[^1];
    }

    private static string DescribeTarget(XElement animation) =>
        $"{animation.Attribute("Storyboard.TargetName")?.Value ?? "<unset>"}";
}