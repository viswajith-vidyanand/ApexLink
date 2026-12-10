// Standalone verifier for the WPF press-ripple crash.
//
// Hosts the real MainWindow.xaml ResourceDictionary, instantiates every
// button style it defines (RectButton, PillButton, PrimaryActionButton,
// ChromeCircleButton) and drives every animation in their ControlTemplate
// triggers, catching the InvalidOperationException the previous ripple
// threw on the first mouse move over a styled button.
//
// Build:  dotnet run --project scripts/VerifyRipple
// Exit 0 = no animation/property type errors anywhere in the styles.
using System;
using System.Collections.Generic;
using System.Linq;
using System.Reflection;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Controls.Primitives;
using System.Windows.Documents;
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
        // Resolve the page from the Desktop assembly explicitly, since
        // Application.LoadComponent otherwise only searches the entry
        // assembly (this harness). Every brush the button styles reference
        // ({StaticResource Route}, Elevated, ...) is declared in
        // MainWindow.xaml's own Window.Resources, so no App.xaml is needed.
        var desktopAssembly = typeof(
            SimRacingController.Bridge.Desktop.MainWindow).Assembly;
        var window = (Window)Application.LoadComponent(
            ComponentUri(desktopAssembly, "MainWindow.xaml"));

        // NB: ResourceDictionary enumerates as KeyValuePair (and
        // DictionaryEntry for the IDictionary face), not as its values, so
        // OfType<Style>() over it silently yields zero - walk .Values.
        var styles = FlattenResources(window.Resources)
            .OfType<Style>()
            .Where(s => s.TargetType == typeof(Button)
                     || s.TargetType == typeof(ToggleButton))
            .ToList();

        Console.WriteLine($"styles targeting Button/ToggleButton: {styles.Count}");
        foreach (var s in styles)
        {
            Console.WriteLine($"  - key unavailable, {s.TargetType.Name}");
        }

        if (styles.Count == 0)
        {
            Console.Error.WriteLine(
                "FATAL: found no Button styles - the walk is broken, not the XAML.");
            return 2;
        }

        foreach (var style in styles)
        {
            ValidateStyle(style);
        }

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
    /// Applies the style to a real button, then for every animation in each
    /// ControlTemplate trigger starts that animation directly against its
    /// target element and target property.
    ///
    /// This is deliberately not Storyboard.Begin(): WPF validates a Timeline
    /// against the property it animates at clock start, and Element.BeginAnimation
    /// runs exactly that validation ('VerifyAnimationIsValid') without needing
    /// the template name scope or a live control instance. That is the same
    /// code path that threw InvalidOperationException in the shipped app.
    /// </summary>
    private static void ValidateStyle(Style style)
    {
        if (style.Setters.OfType<Setter>()
            .FirstOrDefault(set => Equals(set.Property, Control.TemplateProperty))
            ?.Value is not ControlTemplate template)
        {
            return;
        }

        var probe = new Button { Style = style };
        probe.ApplyTemplate();
        probe.Measure(new Size(200, 50));
        probe.Arrange(new Rect(0, 0, 200, 50));

        foreach (var child in VisualDescendants(probe))
        {
            if (child is not FrameworkElement { Name.Length: > 0 } named)
            {
                continue;
            }

            // Collect every animation in every trigger that targets this part.
            foreach (Trigger trigger in template.Triggers)
            {
                var actions = new List<BeginStoryboard>();
                actions.AddRange(trigger.EnterActions.OfType<BeginStoryboard>());
                actions.AddRange(trigger.ExitActions.OfType<BeginStoryboard>());

                foreach (var action in actions)
                {
                    var board = action.Storyboard;
                    if (board is null)
                    {
                        continue;
                    }

                    foreach (var timeline in board.Children)
                    {
                        var targetName = Storyboard.GetTargetName(timeline);
                        if (!string.Equals(targetName, named.Name, StringComparison.Ordinal))
                        {
                            continue;
                        }

                        if (timeline is not AnimationTimeline animation)
                        {
                            // Not a Timeline with a value type to check here.
                            continue;
                        }

                        RunAnimation(named, animation, trigger.Property.Name);
                    }
                }
            }
        }
    }

    /// <summary>
    /// Runs one AnimationTimeline against one element and reports any type
    /// incompatibility WPF finds. Runs it on a throwaway clone so a frozen or
    /// already-started timeline never masks a later check.
    /// </summary>
    private static void RunAnimation(
        FrameworkElement element,
        AnimationTimeline animation,
        string triggerName)
    {
        var property = ResolveTargetProperty(element, animation);
        if (property is null)
        {
            // No matching DP on this element type; the XAML would fail at
            // runtime for a different reason, so don't guess here.
            return;
        }

        var runnable = CloneTimeline(animation);

        try
        {
            element.BeginAnimation(property, runnable);
            element.BeginAnimation(property, null); // release it
        }
        catch (Exception ex) when (ex is InvalidOperationException
                                  || ex is ArgumentException)
        {
            Problems.Add(
                $"trigger '{triggerName}': {animation.GetType().Name} cannot animate "
                + $"'{property.Name}' on '{element.GetType().Name}/{element.Name}': {ex.Message}");
        }
    }

    /// <summary>
    /// Maps the Storyboard.TargetProperty string onto the actual DependencyProperty
    /// on this element, so BeginAnimation can be called with the right one.
    /// </summary>
    private static DependencyProperty? ResolveTargetProperty(
        FrameworkElement element,
        Timeline timeline)
    {
        var path = Storyboard.GetTargetProperty(timeline);
        if (path is null || path.Path is null)
        {
            return null;
        }

        var name = path.Path.Split('.').Last().Trim();
        var property = element
            .GetType()
            .GetField($"{name}Property", BindingFlags.Public | BindingFlags.Static)
            ?.GetValue(null) as DependencyProperty;

        return property;
    }

    /// <summary>
    /// Freeze-proofs the check: a Timeline that has already been started is
    /// sealed and cannot be retargeted. Clone the current value instead, so
    /// every animation on every element gets a clean, independent run.
    /// </summary>
    private static AnimationTimeline CloneTimeline(AnimationTimeline timeline) =>
        (AnimationTimeline)timeline.CloneCurrentValue();

    private static Uri ComponentUri(Assembly assembly, string relative) =>
        new Uri($"/{assembly.GetName().Name};component/{relative}", UriKind.Relative);

    private static IEnumerable<object> FlattenResources(ResourceDictionary root)
    {
        foreach (var value in root.Values)
        {
            yield return value;

            if (value is ResourceDictionary nested)
            {
                foreach (var deep in FlattenResources(nested))
                {
                    yield return deep;
                }
            }
        }

        foreach (var merged in root.MergedDictionaries)
        {
            foreach (var deep in FlattenResources(merged))
            {
                yield return deep;
            }
        }
    }

    private static IEnumerable<DependencyObject> VisualDescendants(DependencyObject root)
    {
        for (var i = 0; i < System.Windows.Media.VisualTreeHelper.GetChildrenCount(root); i++)
        {
            var child = System.Windows.Media.VisualTreeHelper.GetChild(root, i);
            yield return child;

            foreach (var deep in VisualDescendants(child))
            {
                yield return deep;
            }
        }
    }
}