using System.Collections.Concurrent;
using System.Globalization;
using System.Text;

namespace TournamentServices.Api.Metrics;

/// <summary>
/// Minimal Prometheus text exposition for HTTP traffic. It has no external
/// dependencies so it works with the API as-is and can be scraped at /metrics.
/// </summary>
public sealed class HttpMetrics
{
    private readonly ConcurrentDictionary<MetricKey, long> _counts = new();
    private readonly ConcurrentDictionary<MetricKey, double> _durations = new();
    private long _inFlight;

    public void RequestStarted() => Interlocked.Increment(ref _inFlight);

    public void RequestFinished(string method, string route, int status, double seconds)
    {
        Interlocked.Decrement(ref _inFlight);

        var key = new MetricKey(method, route, status);
        _counts.AddOrUpdate(key, 1, (_, current) => current + 1);
        _durations.AddOrUpdate(key, seconds, (_, current) => current + seconds);
    }

    public string Render()
    {
        var builder = new StringBuilder();

        builder.AppendLine("# HELP http_requests_total Total number of HTTP requests handled.");
        builder.AppendLine("# TYPE http_requests_total counter");
        foreach (var entry in _counts)
            builder.AppendLine(
                $"http_requests_total{{method=\"{Escape(entry.Key.Method)}\",route=\"{Escape(entry.Key.Route)}\",status=\"{entry.Key.Status}\"}} {entry.Value}");

        builder.AppendLine("# HELP http_request_duration_seconds_sum Total time spent handling HTTP requests.");
        builder.AppendLine("# TYPE http_request_duration_seconds_sum counter");
        foreach (var entry in _durations)
            builder.AppendLine(
                $"http_request_duration_seconds_sum{{method=\"{Escape(entry.Key.Method)}\",route=\"{Escape(entry.Key.Route)}\",status=\"{entry.Key.Status}\"}} {entry.Value.ToString("0.######", CultureInfo.InvariantCulture)}");

        builder.AppendLine("# HELP http_request_duration_seconds_count Number of timed HTTP requests.");
        builder.AppendLine("# TYPE http_request_duration_seconds_count counter");
        foreach (var entry in _counts)
            builder.AppendLine(
                $"http_request_duration_seconds_count{{method=\"{Escape(entry.Key.Method)}\",route=\"{Escape(entry.Key.Route)}\",status=\"{entry.Key.Status}\"}} {entry.Value}");

        builder.AppendLine("# HELP http_requests_in_flight Current number of in-flight HTTP requests.");
        builder.AppendLine("# TYPE http_requests_in_flight gauge");
        builder.AppendLine($"http_requests_in_flight {Interlocked.Read(ref _inFlight)}");

        return builder.ToString();
    }

    private static string Escape(string value) =>
        value.Replace("\\", "\\\\").Replace("\"", "\\\"");

    private readonly record struct MetricKey(string Method, string Route, int Status);
}
