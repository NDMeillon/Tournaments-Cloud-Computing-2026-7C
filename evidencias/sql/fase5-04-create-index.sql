-- Modo optimizado: índice compuesto (TournamentId, Round).
DROP INDEX IF EXISTS "IX_matches_TournamentId";
CREATE INDEX IF NOT EXISTS "IX_matches_TournamentId_Round"
    ON matches ("TournamentId", "Round");
