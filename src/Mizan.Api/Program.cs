using System.Threading.RateLimiting;
using Mizan.Api.Endpoints;
using System.Security.Claims;
using System.Text;
using Microsoft.AspNetCore.Authentication.JwtBearer;
using Microsoft.AspNetCore.HttpOverrides;
using Microsoft.AspNetCore.RateLimiting;
using Microsoft.EntityFrameworkCore;
using Microsoft.IdentityModel.Tokens;
using Mizan.Api.Middleware;
using Mizan.Application.Interfaces;
using Mizan.Application.Services;
using Mizan.Domain.Entities;
using Mizan.Infrastructure.Persistence;
using Mizan.Infrastructure.Services;

var builder = WebApplication.CreateBuilder(args);
builder.Services.AddSingleton<AuthTickets>();
// EF update exceptions can contain duplicate key values (including email addresses).
builder.Logging.AddFilter("Microsoft.EntityFrameworkCore.Update", LogLevel.Critical);

// Dynamic Port binding for Cloud Run (8080) and Render (10000)
var portStr = Environment.GetEnvironmentVariable("PORT") ?? "8080";
if (!int.TryParse(portStr, out var port))
{
    port = 8080;
}
builder.WebHost.ConfigureKestrel(options =>
{
    if (builder.Environment.IsEnvironment("Testing")) options.ListenLocalhost(port);
    else options.ListenAnyIP(port);
});
builder.WebHost.UseUrls($"http://0.0.0.0:{port}");

// Forwarded Headers for Cloud Run SSL termination
builder.Services.Configure<ForwardedHeadersOptions>(options =>
{
    options.ForwardedHeaders = ForwardedHeaders.XForwardedFor | ForwardedHeaders.XForwardedProto;
    // Only trust proxy hops explicitly configured by the operator.
    if (System.Net.IPAddress.TryParse(builder.Configuration["Proxy:TrustedAddress"], out var proxy))
        options.KnownProxies.Add(proxy);
});

builder.Services.AddOpenApi();
builder.Services.AddHttpClient();

// Register Application Engines
builder.Services.AddSingleton<IBalanceEngine, BalanceEngine>();
builder.Services.AddSingleton<IBudgetEngine, BudgetEngine>();
builder.Services.AddSingleton<IFinancialHealthEngine, FinancialHealthEngine>();
builder.Services.AddSingleton<IFinancialForecastEngine, FinancialForecastEngine>();
builder.Services.AddSingleton<ILoanCalculationEngine, LoanCalculationEngine>();
builder.Services.AddSingleton<IFinancialSchedulingEngine, FinancialSchedulingEngine>();
builder.Services.AddSingleton<IPurchaseFeasibilityEngine, PurchaseFeasibilityEngine>();
builder.Services.AddSingleton<IFinancialPlanEngine, FinancialPlanEngine>();

// Register AI Infrastructure Services
builder.Services.AddScoped<IFinancialContextService, FinancialContextService>();
builder.Services.AddScoped<ICommitmentScheduleService, CommitmentScheduleService>();

var aiProvider = builder.Configuration["AI:Provider"] ?? "Local";
if (aiProvider.Equals("Gemini", StringComparison.OrdinalIgnoreCase))
{
    builder.Services.AddHttpClient<IAIProvider, GeminiProvider>();
}
else if (aiProvider.Equals("OpenAI", StringComparison.OrdinalIgnoreCase))
{
    builder.Services.AddHttpClient<IAIProvider, OpenAIProvider>();
}
else
{
    builder.Services.AddSingleton<IAIProvider, LocalIntelligentTemplateProvider>();
}

builder.Services.AddScoped<IAIChatService, AIChatService>();

// Register Firebase Notification Service
builder.Services.AddHttpClient<IFirebaseNotificationService, FirebaseNotificationService>();

// Register Infrastructure Services
builder.Services.AddSingleton<IPasswordHasher, PasswordHasher>();
builder.Services.AddSingleton<IJwtTokenService, JwtTokenService>();

// Database Context with Connection Resiliency and Dual Provider Support (PostgreSQL / Supabase or SQL Server)
var connectionString = builder.Environment.IsEnvironment("Testing") ? null : builder.Configuration.GetConnectionString("DefaultConnection");
if (!builder.Environment.IsEnvironment("Testing") && string.IsNullOrWhiteSpace(connectionString))
    throw new InvalidOperationException("Configure ConnectionStrings__DefaultConnection for relational storage.");
if (!string.IsNullOrWhiteSpace(connectionString))
{
    var isPostgres = connectionString.Contains("Host=", StringComparison.OrdinalIgnoreCase) ||
                     connectionString.Contains("Port=", StringComparison.OrdinalIgnoreCase) ||
                     connectionString.Contains("Username=", StringComparison.OrdinalIgnoreCase) ||
                     connectionString.Contains("sslmode=", StringComparison.OrdinalIgnoreCase) ||
                     connectionString.Contains("supabase.com", StringComparison.OrdinalIgnoreCase) ||
                     connectionString.StartsWith("postgres://", StringComparison.OrdinalIgnoreCase) ||
                     connectionString.StartsWith("postgresql://", StringComparison.OrdinalIgnoreCase) ||
                     string.Equals(builder.Configuration["Database:Provider"], "PostgreSQL", StringComparison.OrdinalIgnoreCase) ||
                     string.Equals(builder.Configuration["Database:Provider"], "Postgres", StringComparison.OrdinalIgnoreCase);

    if (isPostgres)
    {
        builder.Services.AddDbContext<MizanDbContext>(options =>
            options.UseNpgsql(connectionString, npgsqlOptions =>
            {
                npgsqlOptions.EnableRetryOnFailure(
                    maxRetryCount: 5,
                    maxRetryDelay: TimeSpan.FromSeconds(30),
                    errorCodesToAdd: null);
                npgsqlOptions.CommandTimeout(30);
                npgsqlOptions.MigrationsAssembly("Mizan.Infrastructure");
            }));
    }
    else
    {
        builder.Services.AddDbContext<MizanDbContext>(options =>
            options.UseSqlServer(connectionString, sqlOptions =>
            {
                sqlOptions.EnableRetryOnFailure(
                    maxRetryCount: 5,
                    maxRetryDelay: TimeSpan.FromSeconds(30),
                    errorNumbersToAdd: null);
                sqlOptions.CommandTimeout(30);
                sqlOptions.MigrationsAssembly("Mizan.Infrastructure");
            }));
    }
}
else
{
    builder.Services.AddDbContext<MizanDbContext>(options =>
        options.UseInMemoryDatabase("MizanDb"));
}

// Authentication & JWT
var jwtKey = builder.Configuration["Jwt:Key"];
if (string.IsNullOrWhiteSpace(jwtKey) || jwtKey.Length < 32 || jwtKey.Contains("DevelopmentPhaseOnly") || jwtKey.StartsWith("MizanSecret"))
{
    if (builder.Environment.IsProduction()) throw new InvalidOperationException("Set Jwt__Key to a private random key of at least 32 bytes.");
    builder.Configuration["Jwt:Key"] = jwtKey = Convert.ToBase64String(System.Security.Cryptography.RandomNumberGenerator.GetBytes(48));
}
builder.Services.AddAuthentication(JwtBearerDefaults.AuthenticationScheme)
    .AddJwtBearer(options =>
    {
        options.Events = new JwtBearerEvents {
            OnTokenValidated = async ctx => {
                var db = ctx.HttpContext.RequestServices.GetRequiredService<MizanDbContext>();
                if (!Guid.TryParse(ctx.Principal?.FindFirst(ClaimTypes.NameIdentifier)?.Value, out var id)
                    || !Guid.TryParse(ctx.Principal?.FindFirst("session_id")?.Value, out var sid)
                    || !await db.DeviceSessions.AnyAsync(s => s.Id == sid && s.UserId == id && s.ExpiresAt > DateTime.UtcNow)
                    || await db.Users.FindAsync(id) is not User user
                    || ctx.Principal?.FindFirst("version")?.Value != JwtTokenService.Version(user, jwtKey))
                    ctx.Fail("Session expired");
            }
        };
        options.TokenValidationParameters = new TokenValidationParameters
        {
            ValidateIssuerSigningKey = true,
            IssuerSigningKey = new SymmetricSecurityKey(Encoding.UTF8.GetBytes(jwtKey)),
            ValidateIssuer = true, ValidIssuer = builder.Configuration["Jwt:Issuer"] ?? "MizanApi",
            ValidateAudience = true, ValidAudience = builder.Configuration["Jwt:Audience"] ?? "MizanMobile",
            ClockSkew = TimeSpan.Zero
        };
    });

builder.Services.AddAuthorization();

// Rate Limiting for sensitive endpoints
builder.Services.AddRateLimiter(options =>
{
    options.RejectionStatusCode = StatusCodes.Status429TooManyRequests;
    static string Client(HttpContext context) =>
        context.Connection.RemoteIpAddress?.MapToIPv6().ToString() ?? context.Connection.Id;
    options.AddPolicy("auth-policy", context =>
        RateLimitPartition.GetFixedWindowLimiter(Client(context), _ => new FixedWindowRateLimiterOptions
        { Window = TimeSpan.FromMinutes(1), PermitLimit = 20, QueueLimit = 0 }));
    options.AddPolicy("ai-policy", context =>
        RateLimitPartition.GetFixedWindowLimiter(context.User.FindFirst(ClaimTypes.NameIdentifier)?.Value ?? Client(context),
            _ => new FixedWindowRateLimiterOptions
            { Window = TimeSpan.FromMinutes(1), PermitLimit = 30, QueueLimit = 0 }));
});

builder.Services.AddCors(options =>
{
    options.AddPolicy("ClientOrigins", policy =>
    {
        var origins = builder.Configuration.GetSection("Cors:Origins").Get<string[]>() ?? [];
        policy.WithOrigins(origins)
              .AllowAnyHeader()
              .AllowAnyMethod();
    });
});

var app = builder.Build();

// On-demand migration execution (prevents Cloud Run multi-instance race conditions)
var isMigrationRun = args.Contains("--migrate") ||
    string.Equals(Environment.GetEnvironmentVariable("RUN_MIGRATIONS"), "true", StringComparison.OrdinalIgnoreCase);

if (isMigrationRun)
{
    using var migrationScope = app.Services.CreateScope();
    var db = migrationScope.ServiceProvider.GetRequiredService<MizanDbContext>();
    app.Logger.LogInformation("Applying EF Core migrations on-demand...");
    if (!db.Database.IsSqlServer()) throw new InvalidOperationException("The migration set targets SQL Server only.");
    db.Database.Migrate();
    app.Logger.LogInformation("Database migrations completed successfully.");
    return;
}

// Safe category seeding and schema verification in background (non-blocking for fast health checks)
_ = Task.Run(async () =>
{
    try
    {
        using var scope = app.Services.CreateScope();
        var db = scope.ServiceProvider.GetRequiredService<MizanDbContext>();
        if (db.Database.IsInMemory())
            await db.Database.EnsureCreatedAsync();

        try
        {
            if (!await db.Categories.AnyAsync())
            {
                db.Categories.AddRange(
                    new Category { Key = "food", NameEn = "Food & Drinks", NameAr = "مطاعم ومشروبات", Icon = "restaurant", ColorHex = "#F59E0B" },
                    new Category { Key = "groceries", NameEn = "Groceries", NameAr = "بقالة", Icon = "local_grocery_store", ColorHex = "#10B981" },
                    new Category { Key = "transport", NameEn = "Transportation", NameAr = "مواصلات", Icon = "directions_car", ColorHex = "#6366F1" },
                    new Category { Key = "shopping", NameEn = "Shopping", NameAr = "تسوق", Icon = "shopping_bag", ColorHex = "#EC4899" },
                    new Category { Key = "entertainment", NameEn = "Entertainment", NameAr = "ترفيه", Icon = "movie", ColorHex = "#8B5CF6" },
                    new Category { Key = "bills", NameEn = "Bills", NameAr = "فواتير", Icon = "bolt", ColorHex = "#EAB308" },
                    new Category { Key = "subscriptions", NameEn = "Subscriptions", NameAr = "اشتراكات", Icon = "subscriptions", ColorHex = "#06B6D4" },
                    new Category { Key = "health", NameEn = "Health", NameAr = "صحة", Icon = "medical_services", ColorHex = "#EF4444" },
                    new Category { Key = "travel", NameEn = "Travel", NameAr = "سفر", Icon = "flight", ColorHex = "#3B82F6" },
                    new Category { Key = "education", NameEn = "Education", NameAr = "تعليم", Icon = "school", ColorHex = "#14B8A6" },
                    new Category { Key = "housing", NameEn = "Housing", NameAr = "سكن", Icon = "home", ColorHex = "#64748B" },
                    new Category { Key = "other", NameEn = "Other", NameAr = "أخرى", Icon = "more_horiz", ColorHex = "#6B7280" }
                );
                await db.SaveChangesAsync();
                app.Logger.LogInformation("Categories seeded successfully.");
            }
        }
        catch (Exception ex)
        {
            app.Logger.LogWarning(ex, "Initial category seeding check completed.");
        }
    }
    catch (Exception ex)
    {
        app.Logger.LogWarning(ex, "Background database initialization note: {Message}", ex.Message);
    }
});

// Global Exception Handler (sanitizes 500 errors, zero secrets/SQL leaks)
app.UseGlobalExceptionHandler();
app.Use(async (context, next) =>
{
    try { await next(context); }
    catch (DbUpdateConcurrencyException) when (!context.Response.HasStarted)
    {
        context.Response.StatusCode = StatusCodes.Status409Conflict;
    }
});

// Cloud Run Forwarded Headers
app.UseForwardedHeaders();

if (app.Environment.IsDevelopment())
{
    app.MapOpenApi();
}

app.UseCors("ClientOrigins");
app.UseAuthentication();
app.UseRateLimiter();
app.UseAuthorization();

app.MapSystemEndpoints();
app.MapIdentityEndpoints();
app.MapWalletsEndpoints();
app.MapTransactionsEndpoints();
app.MapBudgetEndpoints();
app.MapCommitmentEndpoints();
app.MapDashboardEndpoints();
app.MapInsightsEndpoints();
app.MapSettingsEndpoints();
app.MapAdvisorEndpoints();
app.MapAnalyticsEndpoints();
app.MapNotificationEndpoints();
app.MapJobEndpoints();

app.Run();
