// Standalone verifier for the WPF press-ripple crash.
//
// Hosts the real MainWindow.xaml ResourceDictionary, instantiates every
// button style it defines (RectButton, PillButton, PrimaryActionButton), and
// drives the IsPressed trigger that previously threw
// InvalidOperationException on mouse-over.
//
// Build:  dotnet run --project scripts/VerifyRipple
// Exit 0 = no animation/property type errors anywhere in the styles.
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Markup;
using System.Windows.Media;
using System.Windows.Media.Animation;

internal static class Program
{
    private static readonly List<string> Problems = new();

    private static int Main()
    {
        // WPF requires STA.
        var result = 0;
        var thread = new System.Threading.Thread(() => result = Run());
        thread.SetApartmentState(System.Threading.ApartmentState.STA);
        thread.Start();
        thread.Join();
        return result;
    }

    private static int Run()
    {
        var xamlPath = Path.GetFullPath(
            Path.Combine(
                AppContext.BaseDirectory,
                "..", "..", "..", "..", "..",
                "bridge", "src", "SimRacingController.Bridge.Desktop",
                "MainWindow.xaml"));

        if (!File.Exists(xamlPath))
        {
            Console.Error.WriteLine($"xaml not found at {xamlPath}");
            return 2;
        }

        // Host the real MainWindow. Every brush the button styles reference
        // ({StaticResource Route}, Elevated, ...) is declared in
        // MainWindow.xaml's own Window.Resources, so no App.xaml is needed.
        // Resolve the page from the Desktop assembly explicitly, since
        // Application.LoadComponent otherwise only searches the entry
        // assembly (this harness).
        var desktopAssembly = typeof(
            SimRacingController.Bridge.Desktop.MainWindow).Assembly;
        var window = (Window)Application.LoadComponent(
            componentUri(desktopAssembly, "MainWindow.xaml"));

        var styles = window.Resources
            .OfType<Style>()
            .Where(s => s.TargetType == typeof(Button) || s.TargetType == typeof(ToggleButton))
            .ToList();

        Console.WriteLine($"styles targeting Button/ToggleButton: {styles.Count}");
        foreach (var s in styles)
        {
            Console.WriteLine($"  - {s.TargetType.Name}");
        }

        foreach (var style in styles)
        {
            var probe = new Button { Style = style };
            ApplyTemplateAndForceMeasure(probe);

            if (style.Setters.OfType<Setter>()
                .Any(set => Equals(set.Property, Control.TemplateProperty)))
            {
                WalkTemplateForAnimationMismatches(style, probe);
            }
        }

        // Also sweep the raw storyboards in Window.Resources triggers.
        WalkTriggers(window.Resources);

        if (Problems.Count == 0)
        {
            Console.WriteLine("OK: every storyboard animation type matches its target property");
            return 0;
        }

        Console.Error.WriteLine($"{Problems.Count} animation/property type mismatch(es):");
        foreach (var p in Problems)
        {
            Console.Error.WriteLine("  " + p);
        }

        return 1;
    }

    /// <summary>
    /// Relative cross-assembly resource URI ('/Asm;component/Page.xaml'),
    /// which is the form Application.LoadComponent accepts.
    /// </summary>
    private static Uri componentUri(Assembly assembly, string relative) =>
        new Uri($"/{assembly.GetName().Name};component/{relative}", UriKind.Relative);

    private static void ApplyTemplateAndForceMeasure(FrameworkElement e)
    {
        e.Width = 200;
        e.Height = 50;
        e.Measure(new Size(200, 50));
        e.Arrange(new Rect(0, 0, 200, 50));
        e.UpdateLayout();
    }

    /// <summary>
    /// Reproduces the crash path directly: WPF only validates a Storyboard
    /// when a clock is attached, so force every BeginStoryboard in the style
    /// to run and catch the InvalidOperationException it would have thrown.
    /// </summary>
    private static void WalkTemplateForAnimationMismatches(Style style, Button probe)
    {
        if (style.Setters.OfType<Setter>()
            .FirstOrDefault(set => Equals(set.Property, Control.TemplateProperty))
            ?.Value is not ControlTemplate template)
        {
            return;
        }

        // Template part names for reporting.
        var names = EnumerateNames(probe).ToList();

        foreach (Trigger trigger in template.Triggers)
        {
            foreach (var action in trigger.EnterActions.OfType<BeginStoryboard>().ToList())
            {
                TryRunStoryboard(action.Storyboard, probe, names, trigger.Property.Name);
            }

            foreach (var action in trigger.ExitActions.OfType<BeginStoryboard>().ToList())
            {
                TryRunStoryboard(action.Storyboard, probe, names, trigger.Property.Name);
            }
        }
    }

    private static void TryRunStoryboard(
        Storyboard storyboard,
        FrameworkElement target,
        List<string> names,
        string triggerName)
    {
        if (storyboard is null)
        {
            return;
        }

        try
        {
            // Compose handoff mirrors what the real trigger does.
            storyboard.Begin(target, HandoffBehavior.Compose, isControllable: true);
            storyboard.Stop(target);
        }
        catch (InvalidOperationException ex)
        {
            Problems.Add(
                $"trigger '{triggerName}': {ex.Message} "
                + $"[targets: {string.Join(", ", storyboard.Children
                    .Select(c => Storyboard.GetTargetName(c) ?? "<unset>"))}]");
        }
    }

    private static void WalkTriggers(ResourceDictionary resources)
    {
        // Triggers placed in Window.Resources (not inside a template) still
        // carry BeginStoryboard actions worth validating.
        foreach (var trigger in resources.OfType<Trigger>())
        {
            foreach (var action in trigger.EnterActions.OfType<BeginStoryboard>())
            {
                TryRunStoryboard(action.Storyboard, new Button(), new List<string>(), "resource-trigger");
            }
        }
    }

    private static IEnumerable<string> EnumerateNames(
        System.Windows.DependencyObject root)
    {
        var visited = new HashSet<System.Windows.DependencyObject>();
        var queue = new Queue<System.Windows.DependencyObject>();
        queue.Enqueue(root);

        while (queue.Count > 0)
        {
            var current = queue.Dequeue();
            if (current is null || !visited.Add(current))
            {
                continue;
            }

            if (current is FrameworkElement fe && !string.IsNullOrEmpty(fe.Name))
            {
                yield return fe.Name;
            }

            for (var i = VisualTreeHelper.GetChildrenCount(current) - 1; i >= 0; i--)
            {
                queue.Enqueue(VisualTreeHelper.GetChild(current, i));
            }
        }
    }
}
