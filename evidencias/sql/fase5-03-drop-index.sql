-- Baseline deliberado: quita el índice compuesto. La consulta sigue siendo válida.
DROP INDEX IF EXISTS "IX_matches_TournamentId_Round";
-- Índice solo de FK para no romper listados por TournamentId sin Round.
CREATE INDEX IF NOT EXISTS "IX_matches_TournamentId" ON matches ("TournamentId");
