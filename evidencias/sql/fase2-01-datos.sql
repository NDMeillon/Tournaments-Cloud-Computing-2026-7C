-- Laboratorio aparte. No altera teams, tournaments, groups, matches ni group_teams.
CREATE SCHEMA IF NOT EXISTS lab;

DROP TABLE IF EXISTS lab.matches_bench;

CREATE TABLE lab.matches_bench (
    id text PRIMARY KEY,
    tournament_id text NOT NULL,
    round integer NOT NULL,
    home_team_id text NOT NULL
);

INSERT INTO lab.matches_bench (id, tournament_id, round, home_team_id)
SELECT
    'm-' || g,
    'trn-' || (g % 200),
    ((g / 200) % 8),
    'team-' || (g % 500)
FROM generate_series(1, 300000) AS g;

ANALYZE lab.matches_bench;
