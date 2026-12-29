-- Validación de PlantNet (Phase 5). Solo lectura: no modifica nada.
-- Devuelve UNA celda JSON con agregados y nombres de plantas; sin usuarios, fotos ni ubicaciones.
-- Ejecutar en Supabase → SQL Editor. Periodo: desde el deploy (2026-08-21 15:25 UTC).

WITH params AS (
  SELECT timestamptz '2026-08-21 15:25:00+00' AS deploy
),
ev AS (
  SELECT
    me.plant_search_id AS sid, me.model, me.success, me.response_ms, me.error_message,
    me.is_winner, me.consensus_group, me.consensus_match_level,
    LOWER(TRIM(me.scientific_name)) AS sci,
    -- Misma normalización que normalizeScientificName() en consensus.ts
    TRIM(regexp_replace(regexp_replace(regexp_replace(regexp_replace(regexp_replace(
      LOWER(me.scientific_name),
      $re$\s*'[^']+'$re$, '', 'g'),
      $re$(^|\s)[×x]\s+(?=[a-z])$re$, ' ', 'gi'),
      $re$\s+(var|subsp|ssp|f|fo|cv)\.\s+\S+$re$, '', 'gi'),
      $re$\s+spp\.?\s*$re$, '', 'gi'),
      $re$\s+$re$, ' ', 'g')) AS norm,
    (me.raw_response->'results'->0->>'score')::float AS score
  FROM model_evaluations me
  JOIN plant_searches ps ON ps.id = me.plant_search_id
  CROSS JOIN params p
  WHERE ps.created_at >= p.deploy
),
llm AS (SELECT * FROM ev WHERE model <> 'plantnet'),
pn  AS (SELECT * FROM ev WHERE model = 'plantnet'),
-- Ganador que habría salido sin PlantNet (mismo orden que pickWinner)
original AS (
  SELECT DISTINCT ON (sid) sid, model, sci
  FROM llm
  WHERE success
  ORDER BY sid,
    (consensus_group IS NOT DISTINCT FROM 'correct') DESC,
    CASE WHEN consensus_group = 'correct' THEN
      CASE consensus_match_level WHEN 'exact' THEN 3 WHEN 'normalized' THEN 2 WHEN 'genus' THEN 1 ELSE 0 END
    ELSE 0 END DESC,
    response_ms
),
llm_agg AS (
  SELECT sid, COUNT(*) AS filas_llm, MAX(response_ms) AS llm_max_ms FROM llm GROUP BY sid
),
base AS (
  SELECT
    ps.id, ps.created_at, ps.plantnet_diverged AS diverged,
    COALESCE(a.filas_llm, 0) AS filas_llm, a.llm_max_ms,
    (pn.sid IS NOT NULL) AS tiene_pn,
    COALESCE(pn.success, false) AS pn_ok,
    pn.score, pn.sci AS pn_sci, pn.response_ms AS pn_ms, pn.error_message AS pn_error,
    o.model AS original_model, o.sci AS original_sci,
    w.model AS final_model, w.sci AS final_sci,
    EXISTS (
      SELECT 1 FROM llm l
      WHERE l.sid = ps.id AND (l.sci = pn.sci OR (l.norm <> '' AND l.norm = pn.norm))
    ) AS algun_llm_coincide
  FROM plant_searches ps
  CROSS JOIN params p
  LEFT JOIN llm_agg a  ON a.sid = ps.id
  LEFT JOIN pn         ON pn.sid = ps.id
  LEFT JOIN original o ON o.sid = ps.id
  LEFT JOIN llm w      ON w.sid = ps.id AND w.is_winner
  WHERE ps.created_at >= p.deploy
),
latencia_total AS (
  -- Lo que espera el usuario: la respuesta sale cuando termina el proveedor más lento
  SELECT (ps.created_at >= p.deploy) AS post, ps.id, MAX(me.response_ms) AS ms
  FROM plant_searches ps
  JOIN model_evaluations me ON me.plant_search_id = ps.id
  CROSS JOIN params p
  WHERE ps.created_at >= p.deploy - interval '90 days'
  GROUP BY 1, 2
)
SELECT jsonb_pretty(jsonb_build_object(
  'A_cobertura', (SELECT jsonb_build_object(
      'busquedas', COUNT(*),
      'primera', MIN(created_at)::date,
      'ultima', MAX(created_at)::date,
      'ultimos_30_dias', COUNT(*) FILTER (WHERE created_at >= now() - interval '30 days'),
      'sin_ninguna_evaluacion', COUNT(*) FILTER (WHERE filas_llm = 0 AND NOT tiene_pn),
      'con_3_llms', COUNT(*) FILTER (WHERE filas_llm = 3),
      'con_fila_plantnet', COUNT(*) FILTER (WHERE tiene_pn),
      'plantnet_respondio_ok', COUNT(*) FILTER (WHERE pn_ok)
    ) FROM base),
  'A_errores_plantnet', (SELECT COALESCE(jsonb_object_agg(e, n), '{}'::jsonb) FROM (
      SELECT COALESCE(LEFT(pn_error, 80), 'sin mensaje') AS e, COUNT(*) AS n
      FROM base WHERE tiene_pn AND NOT pn_ok GROUP BY 1) x),
  'B_efecto', (SELECT jsonb_build_object(
      'score_menor_0_8', COUNT(*) FILTER (WHERE pn_ok AND score < 0.8),
      'score_0_8_o_mas', COUNT(*) FILTER (WHERE pn_ok AND score >= 0.8),
      'coincide_con_algun_llm', COUNT(*) FILTER (WHERE pn_ok AND score >= 0.8 AND algun_llm_coincide),
      'cambio_el_resultado_mostrado', COUNT(*) FILTER (WHERE pn_ok AND score >= 0.8 AND final_model <> original_model),
      'cambio_sin_plantnet_seguro', COUNT(*) FILTER (WHERE final_model <> original_model AND NOT (pn_ok AND COALESCE(score, 0) >= 0.8)),
      'divergencias', COUNT(*) FILTER (WHERE diverged),
      'flag_divergencia_incorrecto', COUNT(*) FILTER (
        WHERE tiene_pn AND filas_llm = 3
          AND diverged <> (pn_ok AND COALESCE(score, 0) >= 0.8 AND NOT algun_llm_coincide))
    ) FROM base),
  'B_ejemplos_cambio', (SELECT COALESCE(jsonb_agg(to_jsonb(x)), '[]'::jsonb) FROM (
      SELECT original_sci AS antes, final_sci AS mostrado, pn_sci AS plantnet, round(score::numeric, 2) AS score
      FROM base WHERE pn_ok AND score >= 0.8 AND final_model <> original_model
      ORDER BY created_at DESC LIMIT 15) x),
  'C_ejemplos_divergencia', (SELECT COALESCE(jsonb_agg(to_jsonb(x)), '[]'::jsonb) FROM (
      SELECT final_sci AS mostrado, pn_sci AS plantnet, round(score::numeric, 2) AS score,
             split_part(final_sci, ' ', 1) = split_part(pn_sci, ' ', 1) AS mismo_genero
      FROM base WHERE diverged ORDER BY created_at DESC LIMIT 25) x),
  'E_latencia_plantnet_ms', (SELECT jsonb_build_object(
      'p50', percentile_disc(0.5) WITHIN GROUP (ORDER BY pn_ms),
      'p95', percentile_disc(0.95) WITHIN GROUP (ORDER BY pn_ms),
      'max', MAX(pn_ms),
      'veces_el_mas_lento', COUNT(*) FILTER (WHERE pn_ms > llm_max_ms),
      'espera_extra_max_ms', MAX(GREATEST(pn_ms - llm_max_ms, 0))
    ) FROM base WHERE tiene_pn),
  'E_espera_usuario_ms', (SELECT jsonb_object_agg(CASE WHEN post THEN 'despues' ELSE 'antes' END, j) FROM (
      SELECT post, jsonb_build_object(
        'n', COUNT(*),
        'p50', percentile_disc(0.5) WITHIN GROUP (ORDER BY ms),
        'p95', percentile_disc(0.95) WITHIN GROUP (ORDER BY ms)) AS j
      FROM latencia_total GROUP BY post) x)
)) AS resultado;
