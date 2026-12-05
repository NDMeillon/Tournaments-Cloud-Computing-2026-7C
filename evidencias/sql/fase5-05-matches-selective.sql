-- Bench selectivo: un solo torneo, 300000 partidos, Round 0..19 uniforme.
-- La consulta Round = 0 devuelve ~15000 filas (5%), así el índice compuesto sí discrimina.
BEGIN;

DELETE FROM matches WHERE "TournamentId" = 'lab-sel-trn';
DELETE FROM tournaments WHERE "Id" = 'lab-sel-trn';
DELETE FROM teams WHERE "Id" LIKE 'lab-sel-t-%';

INSERT INTO tournaments ("Id", "Name", "MaxTeamsPerGroup", "NumberOfGroups")
VALUES ('lab-sel-trn', 'Selective bench', 4, 8);

INSERT INTO teams ("Id", "Name")
SELECT 'lab-sel-t-' || g, 'Sel Team ' || g
FROM generate_series(1, 32) AS g;

INSERT INTO matches (
    "Id", "TournamentId", "GroupId", "HomeTeamId", "VisitorTeamId",
    "HomeScore", "VisitorScore", "IsCompleted", "Round"
)
SELECT
    'lab-sel-m-' || i,
    'lab-sel-trn',
    NULL,
    'lab-sel-t-' || ((i % 32) + 1),
    'lab-sel-t-' || (((i + 7) % 32) + 1),
    0, 0, false,
    i % 20
FROM generate_series(1, 300000) AS i;

COMMIT;

SELECT
    COUNT(*) FILTER (WHERE "Round" = 0) AS target_rows,
    COUNT(*) AS total_rows
FROM matches
WHERE "TournamentId" = 'lab-sel-trn';
