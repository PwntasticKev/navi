using System.Windows;
using Navi.Core;
using Forms = System.Windows.Forms;

namespace Navi.App;

public sealed class NaviApp : IDisposable
{
    private static readonly HashSet<MenuCommand> Built = [MenuCommand.Settings, MenuCommand.Quit];

    private readonly Application application;
    private readonly SettingsStore settings;
    private readonly Inbox inbox;
    private readonly Updater updater;
    private TrayIcon? tray;
    private HotKeys? hotKeys;
    private NaviPopup? open;
    private SettingsWindow? settingsWindow;

    public NaviApp(Application application)
    {
        this.application = application ?? throw new ArgumentNullException(nameof(application));
        var directory = NaviPaths.DataDirectory(Program.IsDev);
        settings = new SettingsStore(directory);
        inbox = new Inbox(directory);
        updater = new Updater(application.Shutdown);
    }

    public void Start()
    {
        tray = new TrayIcon(NaviPaths.AppName(Program.IsDev));
        tray.Clicked += (_, at) => Toggle(() => ShowMenu(at));
        hotKeys = new HotKeys();
        hotKeys.Pressed += (_, action) => OnHotKey(action);
        RegisterHotKeys();
        StartupRegistration.Apply(settings.Current.StartWithWindows);
        settings.Changed += OnSettingsChanged;
        updater.Start();
    }

    public void Dispose()
    {
        settings.Changed -= OnSettingsChanged;
        updater.Dispose();
        open?.Close();
        settingsWindow?.Close();
        hotKeys?.Dispose();
        tray?.Dispose();
    }

    private void OnSettingsChanged(object? sender, NaviSettings next)
    {
        StartupRegistration.Apply(next.StartWithWindows);
        RegisterHotKeys();
    }

    private void RegisterHotKeys()
    {
        if (hotKeys is null) return;
        hotKeys.UnregisterAll();
        var style = settings.Current.ShortcutStyle;
        hotKeys.Register(NaviAction.MenuAtMouse, KeyMap.Get(style, NaviAction.MenuAtMouse));
    }

    private void OnHotKey(NaviAction action)
    {
        if (action == NaviAction.MenuAtMouse) Toggle(() => ShowMenu(Forms.Cursor.Position));
    }

    private void Toggle(Action show)
    {
        if (open is { IsVisible: true })
        {
            open.CloseAll();
            return;
        }
        show();
    }

    private void ShowMenu(System.Drawing.Point at)
    {
        var state = new MenuState(settings.Current.ShortcutStyle, IsRecording: false, HasPins: false);
        var menu = new MenuPanel(NaviMenuModel.Build(state), Built.Contains, Run);
        Present(menu, at);
    }

    private void ShowSettings(SettingsPage? page = null)
    {
        if (settingsWindow is null)
        {
            var window = new SettingsWindow(settings, inbox, updater.CheckNow);
            window.Closed += (_, _) => { if (settingsWindow == window) settingsWindow = null; };
            settingsWindow = window;
        }
        settingsWindow.Open(page);
    }

    private void Present(NaviPopup popup, System.Drawing.Point at)
    {
        open?.CloseAll();
        open = popup;
        popup.Closed += (_, _) => { if (open == popup) open = null; };
        popup.ShowAt(at, PopupAnchor.AboveLeft);
    }

    private void Run(MenuCommand command)
    {
        switch (command)
        {
            case MenuCommand.Settings:
                application.Dispatcher.BeginInvoke(() => ShowSettings());
                break;
            case MenuCommand.Quit:
                application.Shutdown();
                break;
            default:
                ErrorLog.Write($"{command} is not built yet on Windows");
                break;
        }
    }
}
