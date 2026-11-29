-- ---------------------------------------------------------------------
-- Pacientes que não retornaram em 2026
-- Pergunta: quais pacientes tiveram consulta realizada em 2025 e não
--           tiveram nenhuma consulta realizada em 2026? Ordenar por nome.
-- Requisito atendido: diferença entre conjuntos com EXCEPT (1 de 3)
-- ---------------------------------------------------------------------
SELECT p.id_paciente,
       p.nome
FROM paciente p
     INNER JOIN consulta c ON c.id_paciente = p.id_paciente
WHERE c.status = 'REALIZADA'
  AND c.data_hora_inicio >= TIMESTAMP '2025-01-01 00:00'
  AND c.data_hora_inicio <  TIMESTAMP '2026-01-01 00:00'
EXCEPT
SELECT p.id_paciente,
       p.nome
FROM paciente p
     INNER JOIN consulta c ON c.id_paciente = p.id_paciente
WHERE c.status = 'REALIZADA'
  AND c.data_hora_inicio >= TIMESTAMP '2026-01-01 00:00'
  AND c.data_hora_inicio <  TIMESTAMP '2027-01-01 00:00'
ORDER BY nome;


-- ---------------------------------------------------------------------
-- Consultas futuras de pacientes que já faltaram em 2026
-- Pergunta: quais consultas estão agendadas ou confirmadas para o
--           restante de 2026 (a partir de 21/11) de pacientes que já
--           tiveram alguma falta no ano? Ordenar pelo horário.
-- Requisito atendido: subconsulta correlacionada com EXISTS (2 de 3)
-- ---------------------------------------------------------------------
SELECT c.id_consulta,
       c.data_hora_inicio,
       c.status,
       p.nome     AS paciente,
       p.telefone,
       u.nome     AS medico
FROM consulta c
     INNER JOIN paciente p ON p.id_paciente = c.id_paciente
     INNER JOIN medico   m ON m.id_usuario  = c.id_medico
     INNER JOIN usuario  u ON u.id_usuario  = m.id_usuario
WHERE c.status IN ('AGENDADA', 'CONFIRMADA')
  AND c.data_hora_inicio >= TIMESTAMP '2026-11-21 00:00'
  AND EXISTS (SELECT 1
              FROM consulta f
              WHERE f.id_paciente = c.id_paciente
                AND f.status = 'FALTOU'
                AND f.data_hora_inicio >= TIMESTAMP '2026-01-01 00:00'
                AND f.data_hora_inicio <  TIMESTAMP '2027-01-01 00:00')
ORDER BY c.data_hora_inicio;


-- ---------------------------------------------------------------------
-- Realização dos exames solicitados em 2026 por tipo
-- Pergunta: para cada tipo de exame solicitado em 2026, quantos exames
--           foram solicitados, quantos já foram realizados, quantos
--           estão pendentes e qual o percentual de realização?
--           Ordenar do menor percentual para o maior.
-- Requisito atendido: consulta adicional (junção com INNER JOIN ... ON)
-- ---------------------------------------------------------------------
SELECT te.nome                                                     AS tipo_exame,
       COUNT(*)                                                    AS solicitados,
       COUNT(*) FILTER (WHERE es.data_realizacao IS NOT NULL)      AS realizados,
       COUNT(*) FILTER (WHERE es.data_realizacao IS NULL)          AS pendentes,
       ROUND(100.0 * COUNT(*) FILTER (WHERE es.data_realizacao IS NOT NULL)
             / COUNT(*), 2)                                        AS perc_realizados
FROM exame_solicitado es
     INNER JOIN tipo_exame te ON te.id_tipo_exame = es.id_tipo_exame
WHERE es.data_solicitacao >= DATE '2026-01-01'
  AND es.data_solicitacao <  DATE '2027-01-01'
GROUP BY te.nome
ORDER BY perc_realizados, te.nome;
