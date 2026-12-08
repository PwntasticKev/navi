
using System.IO;
using System.Windows;
using Navi.Core;
using Forms = System.Windows.Forms;

namespace Navi.App;

public sealed class NaviApp : IDisposable
{
    private static readonly HashSet<MenuCommand> Built =
        [MenuCommand.CaptureArea, MenuCommand.CaptureFullscreen, MenuCommand.CloseAllCards, MenuCommand.OpenHistory, MenuCommand.Settings, MenuCommand.Quit];

    private static readonly HashSet<NaviAction> BuiltKeys =
        [NaviAction.CaptureArea, NaviAction.CaptureFullscreen, NaviAction.OpenHistory, NaviAction.MenuAtMouse];

    private static readonly TimeSpan MenuFade = TimeSpan.FromMilliseconds(150);

    private readonly Application application;
    private readonly SettingsStore settings;
    private readonly Inbox inbox;
    private readonly Updater updater;
    private TrayIcon? tray;
    private HotKeys? hotKeys;
    private KeyboardHook? keyboardHook;
    private NaviPopup? open;
    private SettingsWindow? settingsWindow;
    private AreaOverlay? overlay;
    private (Frame Frozen, Frame Dim, PixelRect Screen)? area;
    private CornerCards? cards;
    private ClipboardWatcher? clipboard;
    private IntPtr areaReturnTo;
    private HistoryPicker? picker;
    private readonly System.Runtime.CompilerServices.ConditionalWeakTable<CornerCard, string> savedFiles = [];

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
        clipboard = new ClipboardWatcher(inbox);
        hotKeys = new HotKeys();
        hotKeys.Pressed += (_, action) => OnHotKey(action);
        keyboardHook = new KeyboardHook(application.Dispatcher);
        keyboardHook.Pressed += (_, action) => OnHotKey(action);
        overlay = new AreaOverlay();
        overlay.Selected += (_, rect) => OnAreaSelected(rect);
        overlay.Cancelled += (_, _) => OnAreaCancelled();
        cards = new CornerCards(new CardActions { Copy = CopyCard, Save = card => SaveCard(card, close: true), ShowInExplorer = ShowCardInExplorer });
        application.Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.ApplicationIdle, () => cards?.Warm());
        application.Dispatcher.BeginInvoke(System.Windows.Threading.DispatcherPriority.ApplicationIdle, () => HistoryPicker.Prefetch(inbox));
        ScreenGrabber.Warm();
        ThreadPool.QueueUserWorkItem(_ => WindowList.Prefetch(WindowList.TopToBottom(ScreenCapture.VirtualScreen)));
        Microsoft.Win32.SystemEvents.DisplaySettingsChanged += OnDisplaysChanged;
        RegisterHotKeys();
        StartupRegistration.Apply(settings.Current.StartWithWindows);
        settings.Changed += OnSettingsChanged;
        updater.Start();
    }

    public void Dispose()
    {
        settings.Changed -= OnSettingsChanged;
        Microsoft.Win32.SystemEvents.DisplaySettingsChanged -= OnDisplaysChanged;
        ScreenGrabber.Reset();
        updater.Dispose();
        open?.Close();
        settingsWindow?.Close();
        overlay?.Dispose();
        cards?.CloseAll();
        OnAreaCancelled();
        keyboardHook?.Dispose();
        picker?.Close();
        clipboard?.Dispose();
        hotKeys?.Dispose();
        tray?.Dispose();
    }

    private static void OnDisplaysChanged(object? sender, EventArgs e) => ScreenGrabber.Reset();

    private void OnSettingsChanged(object? sender, NaviSettings next)
    {
        StartupRegistration.Apply(next.StartWithWindows);
        RegisterHotKeys();
    }

    private void RegisterHotKeys()
    {
        if (hotKeys is null || keyboardHook is null) return;
        hotKeys.UnregisterAll();
        var plan = HotKeyPlan.For(settings.Current, BuiltKeys);
        foreach (var key in plan.Where(k => k.Route == KeyRoute.HotKey)) hotKeys.Register(key.Action, key.Shortcut);
        keyboardHook.Set(plan.Where(k => k.Route == KeyRoute.Hook).Select(k => (k.Action, k.Shortcut)));
    }

    private void OnHotKey(NaviAction action)
    {
        switch (action)
        {
            case NaviAction.MenuAtMouse:
                Toggle(() => ShowMenu(Forms.Cursor.Position));
                break;
            case NaviAction.CaptureArea:
                open?.CloseAll();
                CaptureArea();
                break;
            case NaviAction.CaptureFullscreen:
                open?.CloseAll();
                CaptureFullscreen();
                break;
            case NaviAction.OpenHistory:
                open?.CloseAll();
                ToggleHistory();
                break;
            default:
                break;
        }
    }

    private void CaptureArea()
    {
        if (overlay is null || overlay.Active) return;
        var started = PressedAt();
        areaReturnTo = Native.ForegroundWindow();
        var screen = ScreenCapture.VirtualScreen;
        var frozen = Frame.Grab(screen);
        Timing.Log("select → frozen", started);
        var dim = frozen.Dimmed(AreaOverlay.DimKeep);
        Timing.Log("select → dimmed", started);
        var windows = WindowList.TopToBottom(screen);
        WindowList.Prefetch(windows);
        Timing.Log("select → windows", started);
        area = (frozen, dim, screen);
        overlay.Begin(frozen, dim, screen, windows, started);
    }

    private void OnAreaSelected(PixelRect rect)
    {
        ReturnFocus();
        if (area is not { } current) return;
        var (frozen, dim, origin) = current;
        area = null;
        dim.Dispose();
        var onScreen = new PixelRect(rect.X + origin.X, rect.Y + origin.Y, rect.Width, rect.Height);
        _ = KeepAsync(frozen, rect, ScreenCapture.DisplayOf(onScreen), Timing.Now, "shot");
    }

    private void OnAreaCancelled()
    {
        ReturnFocus();
        if (area is not { } current) return;
        var (frozen, dim, _) = current;
        area = null;
        dim.Dispose();
        frozen.Dispose();
    }

    private void ReturnFocus()
    {
        var target = areaReturnTo;
        areaReturnTo = IntPtr.Zero;
        if (target != IntPtr.Zero) Native.BringToFront(target);
    }

    private void CaptureFullscreen()
    {
        if (overlay is null || overlay.Active) return;
        var started = PressedAt();
        var display = ScreenCapture.DisplayUnderMouse;
        var frame = Frame.Grab(display);
        Timing.Log("fullscreen → grabbed", started);
        _ = KeepAsync(frame, new PixelRect(0, 0, display.Width, display.Height), display, started, "fullscreen");
    }

    private static long PressedAt()
    {
        var at = KeyboardHook.LastPressedAt;
        var now = Timing.Now;
        return at != 0 && now - at < System.Diagnostics.Stopwatch.Frequency ? at : now;
    }

    private async Task KeepAsync(Frame frame, PixelRect rect, PixelRect display, long started, string label)
    {
        Task<byte[]>? encoding = null;
        try
        {
            var copy = settings.Current.CopyToClipboard;
            var thumbTask = Task.Run(() => frame.Thumbnail(rect, (int)(CornerCards.Width * 3), (int)(CornerCards.Height * 3)));
            var clipTask = Task.Run(() => copy ? ClipboardShot.Prepare(frame, rect) : null);
            await Task.WhenAll(thumbTask, clipTask).ConfigureAwait(true);
            var thumb = thumbTask.Result;
            var clip = clipTask.Result;
            encoding = Task.Run(() => frame.Png(rect));
            var thumbnail = System.Windows.Media.Imaging.BitmapSource.Create(thumb.Width, thumb.Height, 96, 96, System.Windows.Media.PixelFormats.Bgra32, null, thumb.Pixels, thumb.Width * 4);
            thumbnail.Freeze();
            var shot = new CardShot(encoding, thumbnail, DateTimeOffset.Now, display);
            cards?.Show(shot);
            Timing.Log($"{label} → card", started);
            if (clip is not null && hotKeys is not null)
            {
                clip.Set(hotKeys.Handle);
                Timing.Log($"{label} → clipboard", started);
            }
            var png = await encoding.ConfigureAwait(true);
            Timing.Log($"{label} → png", started);
            if (clip is not null && hotKeys is not null) ClipboardShot.AddPng(hotKeys.Handle, clip.Sequence, png);
            shot.InboxId = inbox.AddFile(png, "png", CaptureKind.Screenshot, deduplicate: false)?.Id;
            if (shot.InboxId is { } id) HistoryPicker.Remember(id, thumbnail);
            Timing.Log($"{label} → saved", started);
        }
#pragma warning disable CA1031
        catch (Exception error)
#pragma warning restore CA1031
        {
            ErrorLog.Write(error);
        }
        finally
        {
            if (encoding is null || encoding.IsCompleted) frame.Dispose();
            else _ = encoding.ContinueWith(_ => frame.Dispose(), TaskScheduler.Default);
        }
    }

    private void ToggleHistory()
    {
        if (picker is not null)
        {
            picker.Close();
            return;
        }
        var started = PressedAt();
        var target = Native.ForegroundWindow();
        var next = new HistoryPicker(inbox, Forms.Cursor.Position, target, item => PasteItem(item, target));
        next.Closed += (_, _) => { if (picker == next) picker = null; };
        next.ContentRendered += (_, _) => Timing.Log("history → shown", started);
        picker = next;
        next.Show();
    }

    private void PasteItem(CaptureItem item, IntPtr target)
    {
        if (clipboard is null) return;
        if (item.Text is not null)
        {
            ClipboardShot.SetText(clipboard.Handle, item.Text);
        }
        else
        {
            var data = inbox.FileData(item.Id);
            if (data is null) return;
            ClipboardShot.FromPng(data).Set(clipboard.Handle);
        }
        inbox.Touch(item.Id);
        if (target != IntPtr.Zero) Native.BringToFront(target);
        var timer = new System.Windows.Threading.DispatcherTimer { Interval = TimeSpan.FromMilliseconds(60) };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            Native.SendPaste();
        };
        timer.Start();
    }

    private void CopyCard(CornerCard card)
    {
        if (hotKeys is null) return;
        ClipboardShot.FromPng(card.Shot.Png.Result).Set(hotKeys.Handle);
        if (card.Shot.InboxId is { } id) inbox.Touch(id);
        card.ShowCopied();
        if (!System.Windows.Input.Keyboard.IsKeyDown(System.Windows.Input.Key.LeftAlt) && !System.Windows.Input.Keyboard.IsKeyDown(System.Windows.Input.Key.RightAlt)) cards?.Close(card);
    }

    private string? SaveCard(CornerCard card, bool close)
    {
        if (savedFiles.TryGetValue(card, out var saved) && File.Exists(saved))
        {
            if (close) cards?.Close(card);
            return saved;
        }
        var folder = CaptureFiles.SaveFolder(settings.Current.SaveFolder, ScreenCapture.ScreenshotsFolder(), Environment.GetFolderPath(Environment.SpecialFolder.MyPictures));
        try
        {
            Directory.CreateDirectory(folder);
            var path = CaptureFiles.UniquePath(folder, CaptureFiles.FileName(card.Shot.CreatedAt.ToLocalTime(), "png"), File.Exists);
            File.WriteAllBytes(path, card.Shot.Png.Result);
            savedFiles.AddOrUpdate(card, path);
            if (close) cards?.Close(card);
            return path;
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            ErrorLog.Write($"Could not save the shot: {error.Message}");
            System.Media.SystemSounds.Beep.Play();
            return null;
        }
    }

    private void ShowCardInExplorer(CornerCard card)
    {
        var path = SaveCard(card, close: false);
        if (path is null) return;
        System.Diagnostics.Process.Start(new System.Diagnostics.ProcessStartInfo("explorer.exe", $"/select,\"{path}\"") { UseShellExecute = false })?.Dispose();
    }

    private static void AfterMenuCloses(Action action)
    {
        var timer = new System.Windows.Threading.DispatcherTimer { Interval = MenuFade };
        timer.Tick += (_, _) =>
        {
            timer.Stop();
            action();
        };
        timer.Start();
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
            case MenuCommand.CaptureArea:
                AfterMenuCloses(CaptureArea);
                break;
            case MenuCommand.CaptureFullscreen:
                AfterMenuCloses(CaptureFullscreen);
                break;
            case MenuCommand.CloseAllCards:
                cards?.CloseAll();
                break;
            case MenuCommand.OpenHistory:
                AfterMenuCloses(ToggleHistory);
                break;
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
