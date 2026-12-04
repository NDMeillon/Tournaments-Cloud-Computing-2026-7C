using System.Diagnostics;
using Microsoft.AspNetCore.Routing;

namespace TournamentServices.Api.Metrics;

/// <summary>Records one sample per request, grouped by route template.</summary>
public sealed class HttpMetricsMiddleware(RequestDelegate next)
{
    public async Task InvokeAsync(HttpContext context, HttpMetrics metrics)
    {
        metrics.RequestStarted();
        var started = Stopwatch.GetTimestamp();

        try
        {
            await next(context);
        }
        finally
        {
            var elapsed = Stopwatch.GetElapsedTime(started).TotalSeconds;
            var route = (context.GetEndpoint() as RouteEndpoint)?.RoutePattern.RawText
                        ?? context.Request.Path.Value
                        ?? "/";
            route = route.Length > 1 ? route.TrimEnd('/') : route;
            metrics.RequestFinished(
                context.Request.Method, route, context.Response.StatusCode, elapsed);
        }
    }
}
