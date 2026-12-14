using Navi.Core;

namespace Navi.Core.Tests;

public sealed class NaviMenuModelTests
{
    private static List<string> Titles(MenuState state) =>
        NaviMenuModel.Build(state).Select(e => e.IsSeparator ? "-" : e.Title).ToList();

    private static MenuEntry Find(IEnumerable<MenuEntry> entries, MenuCommand command) =>
        entries.SelectMany(e => e.Submenu is { } sub ? sub.Prepend(e).Concat(sub.SelectMany(s => s.Submenu ?? [])) : [e])
            .First(e => e.Command == command);

    [Fact]
    public void MatchesTheMacMenuOrder()
    {
        Assert.Equal(
            ["All-in-One", "Capture", "Record Screen…", "-", "Open History", "-", "Settings…", "Quit Navi"],
            Titles(new MenuState(ShortcutStyle.Windows, IsRecording: false, HasPins: false)));
    }

    [Fact]
    public void CaptureSubmenuHoldsEveryCaptureAndTheTimer()
    {
        var capture = NaviMenuModel.Build(new MenuState(ShortcutStyle.Windows, false, false)).Single(e => e.Command == MenuCommand.Capture);
        Assert.Equal(
            ["Area", "Window", "Fullscreen", "Scrolling", "Text", "-", "Self-Timer"],
            capture.Submenu!.Select(e => e.IsSeparator ? "-" : e.Title));
    }

    [Fact]
    public void CardAndPinItemsShowOnlyWhenSomethingIsOpen()
    {
        Assert.DoesNotContain("Close All Cards", Titles(new MenuState(ShortcutStyle.Windows, false, HasPins: false, HasCards: false)));
        var titles = Titles(new MenuState(ShortcutStyle.Windows, false, HasPins: true, HasCards: true));
        Assert.Equal(titles.IndexOf("Open History") + 1, titles.IndexOf("Close All Cards"));
        Assert.Equal(titles.IndexOf("Close All Cards") + 1, titles.IndexOf("Unlock Pinned Shots"));
        Assert.Equal(titles.IndexOf("Unlock Pinned Shots") + 1, titles.IndexOf("Close Pinned Shots"));
    }

    [Fact]
    public void RecordingSwapsInStop()
    {
        var titles = Titles(new MenuState(ShortcutStyle.Windows, IsRecording: true, HasPins: false));
        Assert.Contains("Stop Recording", titles);
        Assert.DoesNotContain("Record Screen…", titles);
    }

    [Fact]
    public void CheckForUpdatesLivesInSettingsNotTheMenu()
    {
        Assert.DoesNotContain("Check for Updates…", Titles(new MenuState(ShortcutStyle.Windows, false, false)));
    }

    [Fact]
    public void ShortcutsFollowTheChosenStyle()
    {
        var windows = NaviMenuModel.Build(new MenuState(ShortcutStyle.Windows, false, false));
        var mac = NaviMenuModel.Build(new MenuState(ShortcutStyle.MacStyle, false, false));
        Assert.Equal("Win+Shift+S", Find(windows, MenuCommand.CaptureArea).Shortcut);
        Assert.Equal("Ctrl+Shift+4", Find(mac, MenuCommand.CaptureArea).Shortcut);
        Assert.Equal("Win+V", Find(mac, MenuCommand.OpenHistory).Shortcut);
    }

    [Fact]
    public void SelfTimerOffersThreeFiveAndTenSeconds()
    {
        var timer = Find(NaviMenuModel.Build(new MenuState(ShortcutStyle.Windows, false, false)), MenuCommand.SelfTimer);
        Assert.Equal(["3 Seconds", "5 Seconds", "10 Seconds"], timer.Submenu!.Select(e => e.Title));
    }
}
