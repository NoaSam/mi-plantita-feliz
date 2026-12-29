-- Diagnóstico: qué modelo hace esperar al usuario. Solo lectura, sin datos personales.
-- Ejecutar en Supabase → SQL Editor. Devuelve UNA celda JSON.
WITH ev AS (
  SELECT to_char(date_trunc('month', created_at), 'YYYY-MM') AS mes,
         model, success, response_ms, is_winner, created_at,
         LEFT(COALESCE(error_message, 'sin mensaje'), 160) AS error
  FROM model_evaluations
  WHERE created_at >= timestamptz '2026-05-01'
)
SELECT jsonb_pretty(jsonb_build_object(
  'por_mes', (SELECT jsonb_agg(to_jsonb(x) ORDER BY x.mes, x.model) FROM (
      SELECT mes, model, COUNT(*) AS n,
             COUNT(*) FILTER (WHERE success) AS ok,
             COUNT(*) FILTER (WHERE is_winner) AS gana,
             COUNT(*) FILTER (WHERE response_ms >= 14900) AS agotados,
             percentile_disc(0.5) WITHIN GROUP (ORDER BY response_ms) AS p50_ms,
             percentile_disc(0.95) WITHIN GROUP (ORDER BY response_ms) AS p95_ms
      FROM ev GROUP BY mes, model) x),
  'errores', (SELECT jsonb_agg(to_jsonb(y) ORDER BY y.ultima DESC) FROM (
      SELECT model, error, COUNT(*) AS n,
             MIN(created_at)::date AS primera, MAX(created_at)::date AS ultima
      FROM ev WHERE NOT success GROUP BY model, error
      ORDER BY MAX(created_at) DESC LIMIT 30) y)
)) AS resultado;
