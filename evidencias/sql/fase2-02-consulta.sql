EXPLAIN (ANALYZE, BUFFERS)
SELECT count(*)
FROM lab.matches_bench
WHERE tournament_id = 'trn-0'
  AND round = 0;
