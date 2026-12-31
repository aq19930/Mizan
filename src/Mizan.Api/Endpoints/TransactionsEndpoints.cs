using System.Security.Claims;
using Microsoft.EntityFrameworkCore;
using Mizan.Application.Interfaces;
using Mizan.Contracts.Transactions;
using Mizan.Domain.Entities;
using Mizan.Domain.Enums;
using Mizan.Infrastructure.Persistence;

namespace Mizan.Api.Endpoints;

internal static class TransactionsEndpoints
{
    private static void SetTotals(Transaction t, IBalanceEngine engine)
    {
        t.Direction = engine.GetDirection(t.TransactionType);
        t.TotalDebit = t.Direction == TransactionDirection.Out ? t.Amount + t.Fee : 0m;
        t.TotalCredit = t.Direction == TransactionDirection.In ? t.Amount : 0m;
    }

    internal static void MapTransactionsEndpoints(this IEndpointRouteBuilder routes)
    {
        // -----------------------------------------------------------------------------
        // Transactions
        // -----------------------------------------------------------------------------
        routes.MapGet("/api/transactions", async (
            ClaimsPrincipal principal,
            MizanDbContext db,
            Guid? walletId,
            int? type,
            Guid? categoryId,
            int? month,
            int? year) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var query = db.Transactions
                .Include(t => t.Category)
                .Where(t => t.UserId == userId.Value);

            if (walletId.HasValue) query = query.Where(t => t.WalletId == walletId.Value);
            if (type.HasValue) query = query.Where(t => (int)t.TransactionType == type.Value);
            if (categoryId.HasValue) query = query.Where(t => t.CategoryId == categoryId.Value);
            if (month.HasValue && year.HasValue)
            {
                query = query.Where(t => t.TransactionDate.AddHours(3).Month == month.Value && t.TransactionDate.AddHours(3).Year == year.Value);
            }

            var list = await query
                .OrderByDescending(t => t.TransactionDate)
                .Select(t => new TransactionResponse(
                    t.Id,
                    t.WalletId,
                    (int)t.TransactionType,
                    t.Amount,
                    t.Currency,
                    t.Merchant,
                    t.NormalizedMerchant,
                    t.CategoryId,
                    t.Category != null ? t.Category.NameAr : null,
                    t.Category != null ? t.Category.NameEn : null,
                    t.Category != null ? t.Category.Icon : null,
                    t.Category != null ? t.Category.ColorHex : null,
                    t.TransactionDate,
                    (int)t.Source,
                    t.Confidence,
                    t.IsVerified,
                    t.Notes,
                    t.ReferenceNumber,
                    t.CreatedAt,
                    Fee: t.Fee, TotalDebit: t.TotalDebit, TotalCredit: t.TotalCredit,
                    Direction: t.Direction.ToString().ToUpperInvariant()
                ))
                .ToListAsync();

            return Results.Ok(list);
        }).RequireAuthorization();

        routes.MapPost("/api/transactions", async (
            CreateTransactionRequest req,
            ClaimsPrincipal principal,
            MizanDbContext db,
            IBalanceEngine balanceEngine) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var wallet = await db.Wallets
                .FirstOrDefaultAsync(w => w.Id == req.WalletId && w.UserId == userId.Value);

            if (wallet == null) return Results.BadRequest(new { error = "Wallet not found." });

            if (req.Amount <= 0 || string.IsNullOrWhiteSpace(req.Merchant) ||
                !Enum.IsDefined(typeof(TransactionType), req.TransactionType) ||
                req.TransactionType == (int)TransactionType.Unknown ||
                !string.Equals(req.Currency ?? "SAR", wallet.Currency, StringComparison.OrdinalIgnoreCase))
                return Results.BadRequest();

            var reference = string.IsNullOrWhiteSpace(req.ReferenceNumber) ? null : req.ReferenceNumber.Trim();
            if (reference?.Length > 256) return Results.BadRequest();
            if (req.TransactionDate.Kind == DateTimeKind.Local)
                req = req with { TransactionDate = req.TransactionDate.ToUniversalTime() };

            async Task<IResult?> ReplayAsync()
            {
                var receipt = await db.ManualReceipts.AsNoTracking()
                    .SingleOrDefaultAsync(r => r.UserId == userId.Value && r.Reference == reference);
                var candidates = db.Transactions.AsNoTracking().Where(t =>
                    t.UserId == userId.Value && t.Source == TransactionSource.Manual);
                // Recognize legacy drafts without rewriting their history.
                var matches = await (receipt == null
                    ? candidates.Where(t => t.ReferenceNumber == reference)
                    : candidates.Where(t => t.Id == receipt.TransactionId)).Take(2).ToListAsync();
                if (matches.Count == 0 && receipt == null) return null;
                if (matches.Count != 1) return Results.Conflict();
                var saved = matches[0];
                if (saved.Amount != req.Amount || saved.WalletId != req.WalletId ||
                    saved.Merchant != req.Merchant || saved.CategoryId != req.CategoryId ||
                    saved.Notes != req.Notes || saved.TransactionType != (TransactionType)req.TransactionType ||
                    saved.TransactionDate != req.TransactionDate ||
                    !string.Equals(saved.Currency, req.Currency ?? "SAR", StringComparison.OrdinalIgnoreCase))
                    return Results.Conflict();
                return await RespondAsync(saved);
            }

            if (reference != null && await ReplayAsync() is { } previous) return previous;

            if (req.CategoryId is Guid category && !await db.Categories.AnyAsync(c =>
                c.Id == category && (c.UserId == null || c.UserId == userId.Value)))
                return Results.BadRequest(new { error = "Invalid category." });

            var transaction = new Transaction
            {
                UserId = userId.Value,
                WalletId = wallet.Id,
                TransactionType = (TransactionType)req.TransactionType,
                Amount = req.Amount,
                Currency = req.Currency ?? "SAR",
                Merchant = req.Merchant,
                NormalizedMerchant = req.Merchant.Trim().ToUpperInvariant(),
                CategoryId = req.CategoryId,
                TransactionDate = req.TransactionDate,
                Notes = req.Notes,
                ReferenceNumber = reference,
                Source = TransactionSource.Manual,
                Confidence = 1.0,
                IsVerified = true,
                CreatedAt = DateTime.UtcNow
            };

            SetTotals(transaction, balanceEngine);
            db.Transactions.Add(transaction);

            wallet.CurrentBalance = balanceEngine.CalculateNewBalance(wallet.CurrentBalance, transaction.TransactionType, transaction.Amount);
            wallet.LastUpdated = DateTime.UtcNow;

            if (reference != null)
                db.ManualReceipts.Add(new ManualReceipt { UserId = userId.Value, Reference = reference, TransactionId = transaction.Id });

            try
            {
                for (int attempt = 0; ; attempt++)
                {
                    try
                    {
                        await db.SaveChangesAsync();
                        break;
                    }
                    catch (DbUpdateConcurrencyException conflict)
                    {
                        // SaveChanges rolled back the whole write. Rebase only a stale wallet.
                        if (reference != null && await ReplayAsync() is { } replay) return replay;
                        if (attempt >= 2 || conflict.Entries.Any(e => e.Entity != wallet))
                            return Results.StatusCode(StatusCodes.Status503ServiceUnavailable);
                        await db.Entry(wallet).ReloadAsync();
                        if (db.Entry(wallet).State == EntityState.Detached || wallet.UserId != userId.Value ||
                            !string.Equals(wallet.Currency, transaction.Currency, StringComparison.OrdinalIgnoreCase))
                            return Results.BadRequest();
                        wallet.CurrentBalance = balanceEngine.CalculateNewBalance(wallet.CurrentBalance,
                            transaction.TransactionType, transaction.Amount);
                        wallet.LastUpdated = DateTime.UtcNow;
                    }
                }
            }
            catch (DbUpdateException) when (reference != null)
            {
                db.ChangeTracker.Clear();
                var replay = await ReplayAsync();
                if (replay != null) return replay;
                throw;
            }

            return await RespondAsync(transaction);

            async Task<IResult> RespondAsync(Transaction transaction)
            {
                var category = transaction.CategoryId.HasValue ? await db.Categories.FindAsync(transaction.CategoryId.Value) : null;

                return Results.Ok(new TransactionResponse(
                    transaction.Id,
                    transaction.WalletId,
                    (int)transaction.TransactionType,
                    transaction.Amount,
                    transaction.Currency,
                    transaction.Merchant,
                    transaction.NormalizedMerchant,
                    transaction.CategoryId,
                    category?.NameAr,
                    category?.NameEn,
                    category?.Icon,
                    category?.ColorHex,
                    transaction.TransactionDate,
                    (int)transaction.Source,
                    transaction.Confidence,
                    transaction.IsVerified,
                    transaction.Notes,
                    transaction.ReferenceNumber,
                    transaction.CreatedAt,
                    Fee: transaction.Fee, TotalDebit: transaction.TotalDebit, TotalCredit: transaction.TotalCredit,
                    Direction: transaction.Direction.ToString().ToUpperInvariant()
                ));
            }
        }).RequireAuthorization();

        routes.MapPost("/api/messages/classify", async (string[] cues, ClaimsPrincipal principal, MizanDbContext db, IAIProvider ai) =>
        {
            var id = EndpointUser.GetUserId(principal);
            if (!await db.Users.AnyAsync(u => u.Id == id && u.AiAnalysisEnabled)) return Results.Forbid();
            if (await db.Preferences.AnyAsync(p => p.UserId == id && !p.SmartDetectionEnabled)) return Results.Forbid();
            if (!MessageClassifier.Valid(cues)) return Results.BadRequest();
            if (ai.ProviderName != "Gemini") return Results.NoContent();
            var kind = await MessageClassifier.Classify(ai, cues);
            if (kind == null) return Results.NoContent();
            return Results.Ok(new { kind });
        }).RequireAuthorization().RequireRateLimiting("ai-policy");

        routes.MapPost("/api/transactions/detected", async (
            CreateDetectedTransactionRequest req,
            ClaimsPrincipal principal,
            MizanDbContext db,
            IBalanceEngine balanceEngine) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            if (req.Amount <= 0 || string.IsNullOrWhiteSpace(req.Merchant)) return Results.BadRequest();

            if (req.CategoryId is Guid suppliedCategory && !await db.Categories.AnyAsync(c =>
                c.Id == suppliedCategory && (c.UserId == null || c.UserId == userId.Value)))
                return Results.BadRequest(new { error = "Invalid category." });

            var hash = string.IsNullOrWhiteSpace(req.MessageHash) ? null : req.MessageHash;
            if (hash?.Length > 256 || req.Fee < 0) return Results.BadRequest();

            // Re-read the wallet after an optimistic conflict. Each attempt has one atomic save.
            for (var attempt = 0; attempt < 3; attempt++)
            {
                // Idempotency check with MessageHash
                if (hash != null)
                {
                    var existing = await db.Transactions
                        .Include(t => t.Category)
                        .FirstOrDefaultAsync(t => t.UserId == userId.Value && t.RawMessageHash == hash);
                    if (existing != null)
                    {
                        return Results.Ok(new TransactionResponse(
                            existing.Id,
                            existing.WalletId,
                            (int)existing.TransactionType,
                            existing.Amount,
                            existing.Currency,
                            existing.Merchant,
                            existing.NormalizedMerchant,
                            existing.CategoryId,
                            existing.Category?.NameAr,
                            existing.Category?.NameEn,
                            existing.Category?.Icon,
                            existing.Category?.ColorHex,
                            existing.TransactionDate,
                            (int)existing.Source,
                            existing.Confidence,
                            existing.IsVerified,
                            existing.Notes,
                            existing.ReferenceNumber,
                            existing.CreatedAt,
                            Fee: existing.Fee, TotalDebit: existing.TotalDebit, TotalCredit: existing.TotalCredit,
                            Direction: existing.Direction.ToString().ToUpperInvariant()
                        ));
                    }
                }

                var wallet = await db.Wallets.FirstOrDefaultAsync(w => w.UserId == userId.Value &&
                    (req.WalletId == null || w.Id == req.WalletId));
                if (wallet == null && req.WalletId.HasValue) return Results.BadRequest();
                if (wallet != null && !string.Equals(req.Currency ?? "SAR", wallet.Currency, StringComparison.OrdinalIgnoreCase))
                    return Results.BadRequest();
                bool creatingWallet = wallet == null;
                if (wallet == null)
                {
                    wallet = new Wallet
                    {
                        Id = WalletsEndpoints.FirstWalletId(userId.Value),
                        UserId = userId.Value,
                        Name = "المحفظة الرئيسية",
                        InitialBalance = 0,
                        CurrentBalance = 0,
                        Currency = req.Currency ?? "SAR"
                    };
                    db.Wallets.Add(wallet);
                }

                var rawType = req.Type ?? req.TransactionType ?? "PURCHASE";
                TransactionType tType = rawType.ToUpperInvariant() switch
                {
                    "SALARY" => TransactionType.Salary,
                    "TRANSFER_IN" => TransactionType.TransferIn,
                    "TRANSFER_OUT" => TransactionType.TransferOut,
                    "LOCAL_TRANSFER" => TransactionType.LocalTransfer,
                    "BILL_PAYMENT" => TransactionType.BillPayment,
                    "POS_PURCHASE" => TransactionType.PosPurchase,
                    "ONLINE_PURCHASE" => TransactionType.OnlinePurchase,
                    "ATM_WITHDRAWAL" => TransactionType.AtmWithdrawal,
                    "REFUND" => TransactionType.Refund,
                    "FEE" => TransactionType.Fee,
                    "TRAFFIC_FINE" => TransactionType.TrafficFine,
                    "GOVERNMENT_PAYMENT" => TransactionType.GovernmentPayment,
                    "SUBSCRIPTION" => TransactionType.Subscription,
                    "DEPOSIT" => TransactionType.Deposit,
                    "PURCHASE" => TransactionType.Purchase,
                    _ => TransactionType.Purchase
                };

                var fee = req.Fee;
                // Account matching by suffix
                Guid? financialAccountId = null;
                var suffix = req.AccountSuffix ?? req.CardLast4;
                if (string.IsNullOrEmpty(suffix) && !string.IsNullOrEmpty(req.SourceAccount))
                {
                    var match = System.Text.RegularExpressions.Regex.Match(req.SourceAccount, @"\d{4}$");
                    if (match.Success) suffix = match.Value;
                }

                if (!string.IsNullOrEmpty(suffix))
                {
                    var account = await db.FinancialAccounts.FirstOrDefaultAsync(a => a.UserId == userId.Value && a.AccountSuffix == suffix);
                    if (account != null)
                    {
                        financialAccountId = account.Id;
                    }
                }

                // Category auto-assignment
                Guid? catId = req.CategoryId;
                if (!catId.HasValue)
                {
                    if (tType == TransactionType.TrafficFine || tType == TransactionType.GovernmentPayment)
                    {
                        var govCat = await db.Categories.Where(c => c.UserId == null).FirstOrDefaultAsync(c => c.Key == "government");
                        catId = govCat?.Id;
                    }
                    else if (tType == TransactionType.LocalTransfer || tType == TransactionType.TransferOut || tType == TransactionType.TransferIn)
                    {
                        var transCat = await db.Categories.Where(c => c.UserId == null).FirstOrDefaultAsync(c => c.Key == "transport" || c.Key == "other");
                        catId = transCat?.Id;
                    }
                    else if (tType == TransactionType.BillPayment)
                    {
                        var billCat = await db.Categories.Where(c => c.UserId == null).FirstOrDefaultAsync(c => c.Key == "bills");
                        catId = billCat?.Id;
                    }
                }

                var transaction = new Transaction
                {
                    UserId = userId.Value,
                    WalletId = wallet.Id,
                    TransactionType = tType,
                    Amount = req.Amount,
                    Fee = fee,
                    Tax = req.Tax,
                    Cashback = req.Cashback,
                    Currency = req.Currency ?? "SAR",
                    Merchant = req.Merchant,
                    NormalizedMerchant = req.NormalizedMerchant ?? req.Merchant.ToUpperInvariant().Trim(),
                    CategoryId = catId,
                    FinancialAccountId = financialAccountId,
                    BillerCode = req.BillerCode,
                    BillerName = req.BillerName,
                    ServiceType = req.ServiceType,
                    BillNumber = req.BillNumber,
                    RecipientName = req.RecipientName,
                    DestinationAccount = req.DestinationAccount,
                    DestinationBank = req.DestinationBank,
                    PaymentMethod = req.PaymentMethod,
                    CardLast4 = req.CardLast4,
                    Latitude = req.Latitude,
                    Longitude = req.Longitude,
                    LocationAccuracy = req.LocationAccuracy,
                    PlaceName = req.PlaceName,
                    City = req.City,
                    District = req.District,
                    LocationCapturedAt = req.Latitude.HasValue ? DateTime.UtcNow : null,
                    TransactionDate = req.TransactionDate,
                    Source = TransactionSource.Sms,
                    Confidence = req.Confidence,
                    IsVerified = req.Confidence >= 0.90,
                    RawMessageHash = hash,
                    ReferenceNumber = req.ReferenceNumber
                };

                // Update wallet balance deterministically
                wallet.CurrentBalance = balanceEngine.CalculateNewBalance(wallet.CurrentBalance, tType, req.Amount, fee);
                wallet.LastUpdated = DateTime.UtcNow;

                SetTotals(transaction, balanceEngine);
                db.Transactions.Add(transaction);
                try
                {
                    await db.SaveChangesAsync();
                }
                catch (DbUpdateConcurrencyException) when (attempt < 2)
                {
                    db.ChangeTracker.Clear();
                    continue;
                }
                catch (DbUpdateException) when (hash != null || creatingWallet)
                {
                    db.ChangeTracker.Clear();
                    if (creatingWallet && await db.Wallets.AnyAsync(w => w.Id == wallet.Id && w.UserId == userId.Value))
                        continue;
                    if (hash == null) throw;
                    if (!await db.Transactions.AnyAsync(t => t.UserId == userId.Value && t.RawMessageHash == hash))
                        throw;
                    continue;
                }

                var category = catId.HasValue
                    ? await db.Categories.FindAsync(catId.Value)
                    : null;

                return Results.Ok(new TransactionResponse(
                    transaction.Id,
                    transaction.WalletId,
                    (int)transaction.TransactionType,
                    transaction.Amount,
                    transaction.Currency,
                    transaction.Merchant,
                    transaction.NormalizedMerchant,
                    transaction.CategoryId,
                    category?.NameAr,
                    category?.NameEn,
                    category?.Icon,
                    category?.ColorHex,
                    transaction.TransactionDate,
                    (int)transaction.Source,
                    transaction.Confidence,
                    transaction.IsVerified,
                    transaction.Notes,
                    transaction.ReferenceNumber,
                    transaction.CreatedAt,
                    Fee: transaction.Fee,
                    TotalDebit: transaction.TotalDebit,
                    TotalCredit: transaction.TotalCredit,
                    Direction: transaction.Direction.ToString().ToUpperInvariant(),
                    CardLast4: transaction.CardLast4,
                    RecipientName: transaction.RecipientName,
                    BillerName: transaction.BillerName,
                    City: transaction.City,
                    District: transaction.District
                ));
            }
            return Results.Conflict();
        }).RequireAuthorization();

        // -----------------------------------------------------------------------------
        // Financial Accounts & Income Rules
        // -----------------------------------------------------------------------------
        routes.MapGet("/api/accounts", async (ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var accounts = await db.FinancialAccounts
                .Where(a => a.UserId == userId.Value)
                .OrderByDescending(a => a.IsPrimary)
                .ThenByDescending(a => a.CreatedAt)
                .Select(a => new FinancialAccountResponse(
                    a.Id, a.UserId, a.BankName, a.DisplayName, a.MaskedAccountNumber, a.AccountSuffix, a.Currency, a.IsPrimary, a.CreatedAt
                ))
                .ToListAsync();

            return Results.Ok(accounts);
        }).RequireAuthorization();

        routes.MapPost("/api/accounts", async (CreateFinancialAccountRequest req, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var account = new FinancialAccount
            {
                UserId = userId.Value,
                BankName = req.BankName,
                DisplayName = req.DisplayName,
                MaskedAccountNumber = req.MaskedAccountNumber,
                AccountSuffix = req.AccountSuffix,
                Currency = req.Currency,
                IsPrimary = req.IsPrimary
            };

            db.FinancialAccounts.Add(account);
            await db.SaveChangesAsync();

            return Results.Ok(new FinancialAccountResponse(
                account.Id, account.UserId, account.BankName, account.DisplayName, account.MaskedAccountNumber, account.AccountSuffix, account.Currency, account.IsPrimary, account.CreatedAt
            ));
        }).RequireAuthorization();

        routes.MapGet("/api/income-rules", async (ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var rules = await db.IncomeRules
                .Where(r => r.UserId == userId.Value)
                .Select(r => new IncomeRuleResponse(
                    r.Id, r.UserId, r.SourcePattern, r.MinAmount, r.MaxAmount, r.ExpectedDayStart, r.ExpectedDayEnd, r.DestinationAccountSuffix, r.AutoClassify, r.Confidence, r.CreatedAt
                ))
                .ToListAsync();

            return Results.Ok(rules);
        }).RequireAuthorization();

        routes.MapPost("/api/income-rules", async (CreateIncomeRuleRequest req, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var rule = new IncomeRule
            {
                UserId = userId.Value,
                SourcePattern = req.SourcePattern,
                MinAmount = req.MinAmount,
                MaxAmount = req.MaxAmount,
                ExpectedDayStart = req.ExpectedDayStart,
                ExpectedDayEnd = req.ExpectedDayEnd,
                DestinationAccountSuffix = req.DestinationAccountSuffix,
                AutoClassify = req.AutoClassify
            };

            db.IncomeRules.Add(rule);
            await db.SaveChangesAsync();

            return Results.Ok(new IncomeRuleResponse(
                rule.Id, rule.UserId, rule.SourcePattern, rule.MinAmount, rule.MaxAmount, rule.ExpectedDayStart, rule.ExpectedDayEnd, rule.DestinationAccountSuffix, rule.AutoClassify, rule.Confidence, rule.CreatedAt
            ));
        }).RequireAuthorization();

        routes.MapGet("/api/transactions/{id:guid}", async (Guid id, ClaimsPrincipal principal, MizanDbContext db) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var t = await db.Transactions
                .Include(t => t.Category)
                .FirstOrDefaultAsync(t => t.Id == id && t.UserId == userId.Value);

            if (t == null) return Results.NotFound();

            return Results.Ok(new TransactionResponse(
                t.Id,
                t.WalletId,
                (int)t.TransactionType,
                t.Amount,
                t.Currency,
                t.Merchant,
                t.NormalizedMerchant,
                t.CategoryId,
                t.Category?.NameAr,
                t.Category?.NameEn,
                t.Category?.Icon,
                t.Category?.ColorHex,
                t.TransactionDate,
                (int)t.Source,
                t.Confidence,
                t.IsVerified,
                t.Notes,
                t.ReferenceNumber,
                t.CreatedAt,
                Fee: t.Fee, TotalDebit: t.TotalDebit, TotalCredit: t.TotalCredit,
                Direction: t.Direction.ToString().ToUpperInvariant()
            ));
        }).RequireAuthorization();

        routes.MapPut("/api/transactions/{id:guid}", async (
            Guid id,
            UpdateTransactionRequest req,
            ClaimsPrincipal principal,
            MizanDbContext db,
            IBalanceEngine balanceEngine) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var t = await db.Transactions
                .Include(t => t.Category)
                .FirstOrDefaultAsync(t => t.Id == id && t.UserId == userId.Value);

            if (t == null) return Results.NotFound();

            var wallet = await db.Wallets
                .Include(w => w.Transactions)
                .FirstOrDefaultAsync(w => w.Id == t.WalletId && w.UserId == userId.Value);

            if (req.CategoryId is Guid category && !await db.Categories.AnyAsync(c =>
                c.Id == category && (c.UserId == null || c.UserId == userId.Value)))
                return Results.BadRequest(new { error = "Invalid category." });

            if (req.Amount <= 0) return Results.BadRequest();
            if (req.Amount.HasValue) t.Amount = req.Amount.Value;
            SetTotals(t, balanceEngine);
            if (!string.IsNullOrWhiteSpace(req.Merchant))
            {
                t.Merchant = req.Merchant;
                t.NormalizedMerchant = req.Merchant.Trim().ToUpperInvariant();
            }
            if (req.CategoryId.HasValue) t.CategoryId = req.CategoryId.Value;
            if (req.TransactionDate.HasValue) t.TransactionDate = req.TransactionDate.Value;
            if (req.Notes != null) t.Notes = req.Notes;

            t.UpdatedAt = DateTime.UtcNow;

            if (wallet != null)
            {
                var bal = wallet.InitialBalance;
                foreach (var tx in wallet.Transactions)
                {
                    bal = balanceEngine.CalculateNewBalance(bal, tx.TransactionType, tx.Amount, tx.Fee);
                }
                wallet.CurrentBalance = bal;
                wallet.LastUpdated = DateTime.UtcNow;
            }

            await db.SaveChangesAsync();

            return Results.Ok(new TransactionResponse(
                t.Id,
                t.WalletId,
                (int)t.TransactionType,
                t.Amount,
                t.Currency,
                t.Merchant,
                t.NormalizedMerchant,
                t.CategoryId,
                t.Category?.NameAr,
                t.Category?.NameEn,
                t.Category?.Icon,
                t.Category?.ColorHex,
                t.TransactionDate,
                (int)t.Source,
                t.Confidence,
                t.IsVerified,
                t.Notes,
                t.ReferenceNumber,
                t.CreatedAt,
                Fee: t.Fee, TotalDebit: t.TotalDebit, TotalCredit: t.TotalCredit,
                Direction: t.Direction.ToString().ToUpperInvariant()
            ));
        }).RequireAuthorization();

        routes.MapDelete("/api/transactions/{id:guid}", async (
            Guid id,
            ClaimsPrincipal principal,
            MizanDbContext db,
            IBalanceEngine balanceEngine) =>
        {
            var userId = EndpointUser.GetUserId(principal);
            if (userId == null) return Results.Unauthorized();

            var t = await db.Transactions.FirstOrDefaultAsync(t => t.Id == id && t.UserId == userId.Value);
            if (t == null) return Results.NotFound();

            var wallet = await db.Wallets
                .Include(w => w.Transactions)
                .FirstOrDefaultAsync(w => w.Id == t.WalletId && w.UserId == userId.Value);

            await db.CommitmentOccurrences.Where(o => o.ActualTransactionId == id).LoadAsync();
            db.Transactions.Remove(t);
            if (wallet != null)
            {
                wallet.Transactions.Remove(t);
                var bal = wallet.InitialBalance;
                foreach (var tx in wallet.Transactions)
                {
                    bal = balanceEngine.CalculateNewBalance(bal, tx.TransactionType, tx.Amount, tx.Fee);
                }
                wallet.CurrentBalance = bal;
                wallet.LastUpdated = DateTime.UtcNow;
            }

            await db.SaveChangesAsync();
            return Results.NoContent();
        }).RequireAuthorization();
    }
}
