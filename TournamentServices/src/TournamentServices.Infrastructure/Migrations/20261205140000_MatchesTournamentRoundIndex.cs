using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace TournamentServices.Infrastructure.Migrations
{
    /// <inheritdoc />
    public partial class MatchesTournamentRoundIndex : Migration
    {
        /// <inheritdoc />
        protected override void Up(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_matches_TournamentId",
                table: "matches");

            migrationBuilder.CreateIndex(
                name: "IX_matches_TournamentId_Round",
                table: "matches",
                columns: new[] { "TournamentId", "Round" });
        }

        /// <inheritdoc />
        protected override void Down(MigrationBuilder migrationBuilder)
        {
            migrationBuilder.DropIndex(
                name: "IX_matches_TournamentId_Round",
                table: "matches");

            migrationBuilder.CreateIndex(
                name: "IX_matches_TournamentId",
                table: "matches",
                column: "TournamentId");
        }
    }
}
