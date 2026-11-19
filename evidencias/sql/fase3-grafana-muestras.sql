-- Tabla nueva de laboratorio. No modifica teams, tournaments, groups, matches ni group_teams.
CREATE SCHEMA IF NOT EXISTS lab;

DROP TABLE IF EXISTS lab.matches_rt;
DROP TABLE IF EXISTS lab.response_samples;

CREATE TABLE lab.response_samples (
    id bigserial PRIMARY KEY,
    measured_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    phase text NOT NULL,
    execution_ms double precision NOT NULL,
    shared_hit integer,
    plan_node text NOT NULL
);

CREATE TABLE lab.matches_rt (
    id text PRIMARY KEY,
    tournament_id text NOT NULL,
    round integer NOT NULL,
    home_team_id text NOT NULL
);

INSERT INTO lab.matches_rt (id, tournament_id, round, home_team_id)
SELECT
    'm-' || g,
    'trn-' || (g % 200),
    ((g / 200) % 8),
    'team-' || (g % 500)
FROM generate_series(1, 300000) AS g;

ANALYZE lab.matches_rt;
