-- Misma forma que MatchDelegate en modo optimizado:
-- GetByTournamentRoundAsync(tournamentId, round: 0)
EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM matches
WHERE "TournamentId" = 'lab-bench-trn'
  AND "Round" = 0;
