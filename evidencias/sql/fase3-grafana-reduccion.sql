SELECT ((1 - med_after / med_before) * 100)::double precision AS reduccion
FROM (
  SELECT
    percentile_cont(0.5) WITHIN GROUP (ORDER BY execution_ms) FILTER (WHERE phase = 'sin_indice') AS med_before,
    percentile_cont(0.5) WITHIN GROUP (ORDER BY execution_ms) FILTER (WHERE phase = 'con_indice') AS med_after
  FROM lab.response_samples
) s;
