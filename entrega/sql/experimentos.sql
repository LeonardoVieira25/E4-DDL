-- PostgreSQL (psql): rodar no banco de teste, com a carga da E4.
-- Rodar o mesmo arquivo antes e depois de aplicar 07_indices.sql.
-- A agenda inclui todos os médicos. Os limites de data são
-- fechados no início e abertos no fim para incluir o dia inteiro.
\echo A - Agenda da clínica em 2026-09-15
EXPLAIN (ANALYZE, BUFFERS)
SELECT id_consulta, data_hora_inicio, id_medico, id_paciente, status
FROM consulta
WHERE data_hora_inicio >= TIMESTAMP '2026-09-15'
  AND data_hora_inicio <  TIMESTAMP '2026-09-16'
ORDER BY data_hora_inicio, id_consulta;

\echo B - Medicamentos mais receitados em 2026-09-15
EXPLAIN (ANALYZE, BUFFERS)
SELECT ir.medicamento, count(DISTINCT r.id_receita) AS total_receitas
FROM receita r
JOIN item_receita ir USING (id_receita)
WHERE r.data_emissao >= DATE '2026-09-15'
  AND r.data_emissao <  DATE '2026-09-16'
GROUP BY ir.medicamento
ORDER BY total_receitas DESC, ir.medicamento;

\echo C - Controle: mesmos indicadores B em toda a série
EXPLAIN (ANALYZE, BUFFERS)
SELECT ir.medicamento, count(DISTINCT r.id_receita) AS total_receitas
FROM receita r
JOIN item_receita ir USING (id_receita)
WHERE r.data_emissao >= DATE '2024-01-01'
  AND r.data_emissao <  DATE '2027-01-01'
GROUP BY ir.medicamento
ORDER BY total_receitas DESC, ir.medicamento;
