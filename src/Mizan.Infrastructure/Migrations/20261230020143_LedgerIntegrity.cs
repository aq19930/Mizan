using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Mizan.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class LedgerIntegrity : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            // Fail before narrowing or indexing legacy data. Never discard or merge postings.
            migrationBuilder.Sql("""
                IF EXISTS (SELECT 1 FROM [Transactions] WHERE DATALENGTH([RawMessageHash]) > 512)
                    THROW 51000, 'Oversized message hashes require review', 1;
                IF EXISTS (SELECT 1 FROM [Transactions] WHERE [RawMessageHash] IS NOT NULL
                           GROUP BY [UserId], [RawMessageHash] HAVING COUNT(*) > 1)
                    THROW 51001, 'Duplicate message hashes require review', 1;
                """);

            migrationBuilder.DropForeignKey(
                name: "FK_CommitmentOccurrences_Transactions_ActualTransactionId",
                table: "CommitmentOccurrences");

            migrationBuilder.DropForeignKey(
                name: "FK_Transactions_Wallets_WalletId",
                table: "Transactions");

            migrationBuilder.AlterColumn<string>(
                name: "RawMessageHash",
                table: "Transactions",
                type: "nvarchar(256)",
                maxLength: 256,
                nullable: true,
                oldClrType: typeof(string),
                oldType: "nvarchar(max)",
                oldNullable: true);

            // Filtered indexes require QUOTED_IDENTIFIER even under default sqlcmd settings.
            migrationBuilder.Sql("SET QUOTED_IDENTIFIER ON;");
            migrationBuilder.CreateIndex(
                name: "IX_Transactions_UserId_RawMessageHash",
                table: "Transactions",
                columns: new[] { "UserId", "RawMessageHash" },
                unique: true,
                filter: "[RawMessageHash] IS NOT NULL");

            migrationBuilder.AddForeignKey(
                name: "FK_CommitmentOccurrences_Transactions_ActualTransactionId",
                table: "CommitmentOccurrences",
                column: "ActualTransactionId",
                principalTable: "Transactions",
                principalColumn: "Id");

            migrationBuilder.AddForeignKey(
                name: "FK_Transactions_Wallets_WalletId",
                table: "Transactions",
                column: "WalletId",
                principalTable: "Wallets",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropForeignKey(
                name: "FK_CommitmentOccurrences_Transactions_ActualTransactionId",
                table: "CommitmentOccurrences");

            migrationBuilder.DropForeignKey(
                name: "FK_Transactions_Wallets_WalletId",
                table: "Transactions");

            migrationBuilder.DropIndex(
                name: "IX_Transactions_UserId_RawMessageHash",
                table: "Transactions");

            migrationBuilder.AlterColumn<string>(
                name: "RawMessageHash",
                table: "Transactions",
                type: "nvarchar(max)",
                nullable: true,
                oldClrType: typeof(string),
                oldType: "nvarchar(256)",
                oldMaxLength: 256,
                oldNullable: true);

            migrationBuilder.AddForeignKey(
                name: "FK_CommitmentOccurrences_Transactions_ActualTransactionId",
                table: "CommitmentOccurrences",
                column: "ActualTransactionId",
                principalTable: "Transactions",
                principalColumn: "Id",
                onDelete: ReferentialAction.NoAction);

            migrationBuilder.AddForeignKey(
                name: "FK_Transactions_Wallets_WalletId",
                table: "Transactions",
                column: "WalletId",
                principalTable: "Wallets",
                principalColumn: "Id",
                onDelete: ReferentialAction.Restrict);
        }
    }
}
