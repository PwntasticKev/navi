using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using Navi.Core;

namespace Navi.App;

public sealed record Recording(string Path, TimeSpan Duration, (byte[] Pixels, int Width, int Height) Thumbnail, PixelRect Area);

public sealed partial class ScreenRecorder
{
    public const int FramesPerSecond = 30;

    private readonly Thread thread;
    private readonly PixelRect area;
    private readonly string path;
    private readonly TaskCompletionSource<Recording> done = new(TaskCreationOptions.RunContinuationsAsynchronously);
    private readonly TaskCompletionSource go = new(TaskCreationOptions.RunContinuationsAsynchronously);
    private volatile bool stopping;
    private volatile bool cancelled;
    private long startedAt;

    private ScreenRecorder(PixelRect area, string path)
    {
        this.area = area;
        this.path = path;
        thread = new Thread(Run) { IsBackground = true, Name = "Navi recorder", Priority = ThreadPriority.AboveNormal };
    }

    public PixelRect Area => area;

    public TimeSpan Elapsed => startedAt == 0 ? TimeSpan.Zero : Stopwatch.GetElapsedTime(startedAt);

    public static ScreenRecorder Prepare(PixelRect area, string path)
    {
        var even = new PixelRect(area.X, area.Y, Math.Max(2, area.Width & ~1), Math.Max(2, area.Height & ~1));
        var recorder = new ScreenRecorder(even, path);
        recorder.thread.Start();
        return recorder;
    }

    public static ScreenRecorder Start(PixelRect area, string path)
    {
        var recorder = Prepare(area, path);
        recorder.Go();
        return recorder;
    }

    public bool Recording => go.Task.IsCompleted;

    public void Go() => go.TrySetResult();

    public Task<Recording> Stop()
    {
        stopping = true;
        go.TrySetResult();
        return done.Task;
    }

    public void Cancel()
    {
        cancelled = true;
        stopping = true;
        go.TrySetResult();
    }

    private static void TryDelete(string file)
    {
        try
        {
            File.Delete(file);
        }
        catch (Exception error) when (error is IOException or UnauthorizedAccessException)
        {
            ErrorLog.Write($"Could not delete {file}: {error.Message}");
        }
    }

    private static void DrawCursor(Frame frame, PixelRect area)
    {
        var info = new CursorInfo { Size = Marshal.SizeOf<CursorInfo>() };
        if (!GetCursorInfo(ref info) || (info.Flags & 1) == 0 || info.Cursor == IntPtr.Zero) return;
        if (!GetIconInfo(info.Cursor, out var icon)) return;
        try
        {
            var x = info.X - icon.HotspotX - area.X;
            var y = info.Y - icon.HotspotY - area.Y;
            if (x < -64 || y < -64 || x > area.Width || y > area.Height) return;
            DrawIconEx(frame.Dc, x, y, info.Cursor, 0, 0, 0, IntPtr.Zero, 3);
            Native.GdiFlush();
        }
        finally
        {
            if (icon.Mask != IntPtr.Zero) Native.DeleteObject(icon.Mask);
            if (icon.Color != IntPtr.Zero) Native.DeleteObject(icon.Color);
        }
    }

    private void Run()
    {
        _ = TimeBeginPeriod(1);
        MediaWriter? writer = null;
        Frame? frame = null;
        try
        {
            frame = Frame.Blank(area.Width, area.Height);
            var made = Timing.Now;
            writer = MediaWriter.Create(path, area.Width, area.Height, FramesPerSecond);
            Timing.Log("record → encoder ready", made);
            go.Task.Wait();
            if (cancelled)
            {
                writer.Dispose();
                writer = null;
                TryDelete(path);
                done.TrySetCanceled();
                return;
            }
            var frameTicks = MediaWriter.TicksPerSecond / FramesPerSecond;
            var interval = Stopwatch.Frequency / FramesPerSecond;
            startedAt = Stopwatch.GetTimestamp();
            long index = 0;
            while (!stopping)
            {
                var due = startedAt + (index * interval);
                var wait = due - Stopwatch.GetTimestamp();
                if (wait > 0) Thread.Sleep(TimeSpan.FromSeconds((double)wait / Stopwatch.Frequency));
                frame.Fill(area);
                DrawCursor(frame, area);
                writer.Write(frame, index * frameTicks);
                var now = (Stopwatch.GetTimestamp() - startedAt) / interval;
                index = Math.Max(index + 1, now);
            }
            var duration = TimeSpan.FromTicks(index * frameTicks);
            writer.Finish();
            var thumbnail = frame.Thumbnail(new PixelRect(0, 0, area.Width, area.Height), 660, 420);
            done.TrySetResult(new Recording(path, duration, thumbnail, area));
        }
#pragma warning disable CA1031
        catch (Exception error)
#pragma warning restore CA1031
        {
            ErrorLog.Write(error);
            done.TrySetException(error);
        }
        finally
        {
            writer?.Dispose();
            frame?.Dispose();
            _ = TimeEndPeriod(1);
        }
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct CursorInfo
    {
        public int Size;
        public int Flags;
        public IntPtr Cursor;
        public int X;
        public int Y;
    }

    [StructLayout(LayoutKind.Sequential)]
    private struct IconInfo
    {
        public int IsIcon;
        public int HotspotX;
        public int HotspotY;
        public IntPtr Mask;
        public IntPtr Color;
    }

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool GetCursorInfo(ref CursorInfo info);

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool GetIconInfo(IntPtr icon, out IconInfo info);

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static partial bool DrawIconEx(IntPtr dc, int x, int y, IntPtr icon, int width, int height, uint step, IntPtr brush, uint flags);

    [LibraryImport("winmm.dll", EntryPoint = "timeBeginPeriod")]
    private static partial uint TimeBeginPeriod(uint period);

    [LibraryImport("winmm.dll", EntryPoint = "timeEndPeriod")]
    private static partial uint TimeEndPeriod(uint period);
}
