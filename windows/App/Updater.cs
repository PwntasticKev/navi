using System.Windows;
using System.Windows.Threading;
using Velopack;
using Velopack.Sources;

namespace Navi.App;

public sealed class Updater : IDisposable
{
    public const string RepoUrl = "https://github.com/donovanhiland/navi";
    private static readonly TimeSpan FirstCheck = TimeSpan.FromMinutes(1);
    private static readonly TimeSpan CheckInterval = TimeSpan.FromDays(1);

    private readonly UpdateManager manager;
    private readonly Action quit;
    private readonly DispatcherTimer timer = new() { Interval = FirstCheck };
    private bool busy;

    public Updater(Action quit)
    {
        this.quit = quit ?? throw new ArgumentNullException(nameof(quit));
        manager = new UpdateManager(new GithubSource(RepoUrl, null, prerelease: false));
        timer.Tick += OnTick;
    }

    public void Start()
    {
        if (!Program.IsDev && manager.IsInstalled) timer.Start();
    }

    public void Dispose()
    {
        timer.Stop();
        timer.Tick -= OnTick;
    }

    public async void CheckNow()
    {
        if (Program.IsDev || !manager.IsInstalled)
        {
            Shell.Open($"{RepoUrl}/releases");
            return;
        }
        await CheckAsync(userAsked: true);
    }

    private async void OnTick(object? sender, EventArgs e)
    {
        timer.Interval = CheckInterval;
        await CheckAsync(userAsked: false);
    }

    private async Task CheckAsync(bool userAsked)
    {
        if (busy) return;
        busy = true;
        try
        {
            var update = await manager.CheckForUpdatesAsync();
            if (update is null)
            {
                if (userAsked) MessageBox.Show($"Navi {manager.CurrentVersion} is the newest version.", "Navi");
                return;
            }
            await manager.DownloadUpdatesAsync(update);
            var answer = MessageBox.Show(
                $"Navi {update.TargetFullRelease.Version} is ready. Restart Navi to install it?",
                "Navi", MessageBoxButton.YesNo);
            if (answer != MessageBoxResult.Yes) return;
            manager.WaitExitThenApplyUpdates(update);
            quit();
        }
#pragma warning disable CA1031
        catch (Exception error)
#pragma warning restore CA1031
        {
            ErrorLog.Write(error);
            if (userAsked) MessageBox.Show("Navi could not check for updates. Check your internet connection and try again.", "Navi");
        }
        finally
        {
            busy = false;
        }
    }
}
