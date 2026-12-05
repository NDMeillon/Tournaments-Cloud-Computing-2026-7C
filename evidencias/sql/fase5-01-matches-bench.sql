-- Datos de laboratorio sobre la tabla REAL matches (misma forma que usa la API).
-- Prefijo lab-bench- para no mezclar con torneos de demo.
-- Ejecutar como tournament_svc contra tournament_db.

BEGIN;

DELETE FROM matches WHERE "TournamentId" LIKE 'lab-bench-%';
DELETE FROM tournaments WHERE "Id" LIKE 'lab-bench-%';
DELETE FROM teams WHERE "Id" LIKE 'lab-bench-%';

INSERT INTO tournaments ("Id", "Name", "MaxTeamsPerGroup", "NumberOfGroups")
VALUES ('lab-bench-trn', 'Lab bench tournament', 4, 8);

INSERT INTO tournaments ("Id", "Name", "MaxTeamsPerGroup", "NumberOfGroups")
SELECT 'lab-bench-noise-' || n, 'Noise ' || n, 4, 1
FROM generate_series(0, 18) AS n;

INSERT INTO teams ("Id", "Name")
SELECT 'lab-bench-t-' || g, 'Lab Team ' || g
FROM generate_series(1, 32) AS g;

-- 300000 filas. La consulta objetivo es TournamentId = lab-bench-trn AND Round = 0
-- (~15000 filas: una de cada 20).
INSERT INTO matches (
    "Id", "TournamentId", "GroupId", "HomeTeamId", "VisitorTeamId",
    "HomeScore", "VisitorScore", "IsCompleted", "Round"
)
SELECT
    'lab-bench-m-' || i,
    CASE
        WHEN i % 20 = 0 THEN 'lab-bench-trn'
        ELSE 'lab-bench-noise-' || (i % 19)
    END,
    NULL,
    'lab-bench-t-' || ((i % 32) + 1),
    'lab-bench-t-' || (((i + 7) % 32) + 1),
    0,
    0,
    false,
    CASE WHEN i % 20 = 0 THEN 0 ELSE (i % 5) END
FROM generate_series(1, 300000) AS i;

COMMIT;

SELECT
    COUNT(*) FILTER (WHERE "TournamentId" = 'lab-bench-trn' AND "Round" = 0) AS target_rows,
    COUNT(*) AS lab_match_rows
FROM matches
WHERE "TournamentId" LIKE 'lab-bench-%';
