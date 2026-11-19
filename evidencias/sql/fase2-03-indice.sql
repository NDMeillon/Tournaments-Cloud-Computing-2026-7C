CREATE INDEX matches_bench_tournament_round_idx
    ON lab.matches_bench (tournament_id, round);

ANALYZE lab.matches_bench;
