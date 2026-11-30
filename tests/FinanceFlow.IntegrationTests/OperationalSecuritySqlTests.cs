using System.Net;
using System.Net.Http.Json;
using System.Text.Json;
using System.Data.Common;
using FinanceFlow.Infrastructure.Persistence;
using Microsoft.AspNetCore.TestHost;
using Microsoft.EntityFrameworkCore;
using Microsoft.EntityFrameworkCore.Diagnostics;
using Microsoft.Extensions.DependencyInjection;
using Microsoft.Extensions.Logging;
using Xunit;

namespace FinanceFlow.IntegrationTests;

[Collection("identity-sql")]
public sealed class OperationalSecuritySqlTests(IdentitySqlFixture fixture)
{
    [Fact]
    public async Task Failed_commit_does_not_log_the_raw_exception_and_preserves_rollback()
    {
        using var logs = new OperationalSecurityTests.CapturedLogs();
        var original = new InvalidOperationException("transaction-private-marker-8a");
        var fault = new CommitFailure(original);
        using var root = new SqlApiFactory(fixture);
        using var factory = root.WithWebHostBuilder(builder => builder.ConfigureTestServices(services =>
        {
            services.AddSingleton<ILoggerProvider>(logs);
            services.AddDbContext<FinanceFlowDbContext>((_, options) => options.AddInterceptors(fault));
        }));
        await using var scope = factory.Services.CreateAsyncScope();
        var db = scope.ServiceProvider.GetRequiredService<FinanceFlowDbContext>();
        await using var transaction = await db.Database.BeginTransactionAsync(TestContext.Current.CancellationToken);
        Assert.Same(original, await Assert.ThrowsAsync<InvalidOperationException>(() => transaction.CommitAsync(TestContext.Current.CancellationToken)));
        Assert.True(fault.Reached);
        Assert.DoesNotContain("transaction-private-marker-8a", string.Join('\n', logs.Entries));
        await transaction.RollbackAsync(TestContext.Current.CancellationToken);
        Assert.Null(db.Database.CurrentTransaction);
        // A real restricted SQL read still succeeds after the failed commit and explicit rollback.
        Assert.Equal(1, await db.Database.SqlQuery<int>($"SELECT 1 AS [Value]").SingleAsync(TestContext.Current.CancellationToken));
    }

    [Fact]
    public async Task Tokens_profiles_and_revocation_responses_are_not_stored()
    {
        using var factory = new SqlApiFactory(fixture);
        using var client = factory.CreateClient();
        var email = $"cache-{Guid.NewGuid():N}@example.invalid";
        var password = IdentitySqlFixture.RandomPassword();
        using var register = await client.PostAsJsonAsync("/api/v1/auth/register",
            new { displayName = "Synthetic cache test", email, password }, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.Created, register.StatusCode);
        Assert.True(register.Headers.CacheControl?.NoStore);
        using var login = await client.PostAsJsonAsync("/api/v1/auth/login", new { email, password }, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, login.StatusCode);
        Assert.True(login.Headers.CacheControl?.NoStore);
        using var json = JsonDocument.Parse(await login.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        client.DefaultRequestHeaders.Authorization = new("Bearer", json.RootElement.GetProperty("accessToken").GetString());
        using var profile = await client.GetAsync("/api/v1/users/me", TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.OK, profile.StatusCode);
        Assert.True(profile.Headers.CacheControl?.NoStore);
        using var user = JsonDocument.Parse(await profile.Content.ReadAsStringAsync(TestContext.Current.CancellationToken));
        Assert.Equal(email, user.RootElement.GetProperty("email").GetString());
        using var logout = await client.PostAsync("/api/v1/auth/logout", null, TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.NoContent, logout.StatusCode);
        Assert.True(logout.Headers.CacheControl?.NoStore);
        using var revoked = await client.GetAsync("/api/v1/users/me", TestContext.Current.CancellationToken);
        Assert.Equal(HttpStatusCode.Unauthorized, revoked.StatusCode);
        Assert.True(revoked.Headers.CacheControl?.NoStore);
        Assert.Equal("Bearer", revoked.Headers.WwwAuthenticate.Single().Scheme);
    }

    private sealed class CommitFailure(Exception failure) : DbTransactionInterceptor
    {
        public bool Reached { get; private set; }

        public override ValueTask<InterceptionResult> TransactionCommittingAsync(DbTransaction transaction,
            TransactionEventData eventData, InterceptionResult result, CancellationToken cancellationToken = default)
        {
            Reached = true;
            throw failure;
        }
    }
}
