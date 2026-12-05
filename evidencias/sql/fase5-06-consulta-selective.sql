EXPLAIN (ANALYZE, BUFFERS)
SELECT *
FROM matches
WHERE "TournamentId" = 'lab-sel-trn'
  AND "Round" = 0;
