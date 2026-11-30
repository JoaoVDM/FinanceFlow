using System.Collections.Concurrent;
using System.Data.Common;
using System.Net;
using System.Net.Http.Json;
using FinanceFlow.Infrastructure.Persistence;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Hosting;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Configuration;
using Microsoft.Extensions.Logging;
using Xunit;

namespace FinanceFlow.IntegrationTests;

public sealed class OperationalSecurityTests
{
    [Theory]
    [InlineData("/api/v1/auth/login", true, 400)]
    [InlineData("/api/v1/auth/register", true, 400)]
    [InlineData("/api/v1/users/me", false, 401)]
    [InlineData("/api/v1/accounts", false, 401)]
    public async Task Api_errors_also_prevent_storage(string path, bool post, int status)
    {
        using var factory = new ApiFactory();
        using var client = factory.CreateClient();
        using var response = post
            ? await client.PostAsJsonAsync(path, new { }, TestContext.Current.CancellationToken)
            : await client.GetAsync(path, TestContext.Current.CancellationToken);

        Assert.Equal(status, (int)response.StatusCode);
        Assert.True(response.Headers.CacheControl?.NoStore);
        Assert.Equal("application/problem+json", response.Content.Headers.ContentType?.MediaType);
    }

    [Theory]
    [InlineData("Development")]
    [InlineData("Production")]
    public async Task Framework_logs_do_not_expose_query_headers_body_or_provider_exception(string environment)
    {
        using var logs = new CapturedLogs();
        var fault = new ConnectionFailure();
        using var root = new ApiFactory(environment);
        using var factory = root.WithWebHostBuilder(builder => builder.ConfigureTestServices(services =>
        {
            services.AddSingleton<ILoggerProvider>(logs);
            services.AddDbContext<FinanceFlowDbContext>((_, options) => options.AddInterceptors(fault));
        }));
        using var client = factory.CreateClient();
        client.DefaultRequestHeaders.TryAddWithoutValidation("Authorization", "Bearer header-private-marker-8a");
        using var response = await client.GetAsync(
            "/api/v1/__operations/query?description=query-private-marker-8a", TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.InternalServerError, response.StatusCode);
        Assert.True(response.Headers.CacheControl?.NoStore);
        Assert.True(fault.Reached);
        var body = await response.Content.ReadAsStringAsync(TestContext.Current.CancellationToken);
        Assert.DoesNotContain("provider-private-marker-8a", body);
        Assert.DoesNotContain("query-private-marker-8a", body);
        using var validation = await client.PostAsJsonAsync("/api/v1/__tests/validation",
            new { name = "body-private-marker-8a" }, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, validation.StatusCode);
        var output = string.Join('\n', logs.Entries);
        Assert.Contains("Request failed with InvalidOperationException. TraceId:", output);
        Assert.DoesNotContain("provider-private-marker-8a", output);
        Assert.DoesNotContain("query-private-marker-8a", output);
        Assert.DoesNotContain("header-private-marker-8a", output);
        Assert.DoesNotContain("body-private-marker-8a", output);
    }

    [Fact]
    public async Task Forged_proxy_headers_cannot_turn_http_credentials_into_https()
    {
        using var factory = new ApiFactory();
        using var client = factory.CreateClient();
        client.DefaultRequestHeaders.TryAddWithoutValidation("X-Forwarded-Proto", "https");
        client.DefaultRequestHeaders.TryAddWithoutValidation("X-Forwarded-For", "192.0.2.10");
        using var response = await client.PostAsJsonAsync("http://localhost/api/v1/auth/login", new { }, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.BadRequest, response.StatusCode);
        Assert.Null(response.Headers.Location);
        Assert.True(response.Headers.CacheControl?.NoStore);
    }

    [Fact]
    public async Task Forged_client_IP_does_not_reset_login_rate_limit()
    {
        using var factory = new ApiFactory();
        using var client = factory.CreateClient();
        for (var attempt = 0; attempt < 6; attempt++)
        {
            using var request = new HttpRequestMessage(HttpMethod.Post, "/api/v1/auth/login")
            {
                Content = JsonContent.Create(new { })
            };
            request.Headers.TryAddWithoutValidation("X-Forwarded-For", $"192.0.2.{attempt + 1}");
            using var response = await client.SendAsync(request, TestContext.Current.CancellationToken);
            Assert.Equal(attempt == 5 ? HttpStatusCode.TooManyRequests : HttpStatusCode.BadRequest, response.StatusCode);
            Assert.True(response.Headers.CacheControl?.NoStore);
            if (attempt == 5)
            {
                Assert.True(response.Headers.RetryAfter?.Delta > TimeSpan.Zero);
            }
        }
    }

    [Fact]
    public async Task Cross_origin_preflight_is_not_granted_access()
    {
        using var factory = new ApiFactory();
        using var client = factory.CreateClient();
        using var request = new HttpRequestMessage(HttpMethod.Options, "/api/v1/auth/login");
        request.Headers.Add("Origin", "https://untrusted.example.invalid");
        request.Headers.Add("Access-Control-Request-Method", "POST");
        using var response = await client.SendAsync(request, TestContext.Current.CancellationToken);
        Assert.False(response.Headers.Contains("Access-Control-Allow-Origin"));
        Assert.False(response.Headers.Contains("Access-Control-Allow-Credentials"));
    }

    [Theory]
    [InlineData("Development", false)]
    [InlineData("Production", true)]
    public async Task HSTS_is_environment_specific_for_a_non_loopback_host(string environment, bool expected)
    {
        using var root = new ApiFactory(environment);
        using var factory = root.WithWebHostBuilder(builder => builder.ConfigureAppConfiguration((_, configuration) =>
            configuration.AddInMemoryCollection(new Dictionary<string, string?> { ["AllowedHosts"] = "api.example.invalid" })));
        using var client = factory.CreateClient();
        using var response = await client.GetAsync("https://api.example.invalid/health/live", TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, response.StatusCode);
        Assert.Equal(expected, response.Headers.Contains("Strict-Transport-Security"));
        if (expected)
        {
            Assert.Contains("max-age=", response.Headers.GetValues("Strict-Transport-Security").Single());
        }
    }

    private sealed class ConnectionFailure : DbConnectionInterceptor
    {
        public bool Reached { get; private set; }

        public override ValueTask<InterceptionResult> ConnectionOpeningAsync(DbConnection connection,
            ConnectionEventData eventData, InterceptionResult result, CancellationToken cancellationToken = default)
        {
            Reached = true;
            // The real EF logging path is exercised, without a database or fabricated SqlException.
            throw new InvalidOperationException("provider-private-marker-8a");
        }
    }

    internal sealed class CapturedLogs : ILoggerProvider
    {
        public ConcurrentQueue<string> Entries { get; } = new();
        public ILogger CreateLogger(string categoryName) => new CapturedLogger(categoryName, Entries);
        public void Dispose() { }

        private sealed class CapturedLogger(string category, ConcurrentQueue<string> entries) : ILogger
        {
            public IDisposable? BeginScope<TState>(TState state) where TState : notnull => null;
            public bool IsEnabled(LogLevel logLevel) => true;
            public void Log<TState>(LogLevel logLevel, EventId eventId, TState state, Exception? exception,
                Func<TState, Exception?, string> formatter) => entries.Enqueue(category + ": " + formatter(state, exception) + exception);
        }
    }
}

// Test-host-only route, discovered by ApiFactory's existing application part.
[ApiController, AllowAnonymous, Route("api/v1/__operations")]
public sealed class OperationalProbeController(FinanceFlowDbContext db) : ControllerBase
{
    [HttpGet("query")]
    public async Task<IActionResult> Query(CancellationToken cancellationToken) =>
        Ok(await db.Users.AsNoTracking().Select(x => x.Id).FirstOrDefaultAsync(cancellationToken));
}
