-- =====================================================================
-- 04_consultas.sql
-- Consultas do grupo: 12 consultas, cinco pessoas.
-- =====================================================================


-- PESSOA 1
-- ---------------------------------------------------------------------
-- Pacientes e suas consultas, incluindo pacientes sem consultas
-- Pergunta: quais são todos os pacientes e suas consultas, incluindo
--           aqueles que ainda não possuem nenhuma consulta cadastrada?
-- Requisito atendido: junção externa LEFT OUTER JOIN
-- ---------------------------------------------------------------------
SELECT p.id_paciente,
       p.nome AS paciente,
       c.id_consulta,
       c.data_hora_inicio,
       c.status
FROM paciente p
     LEFT OUTER JOIN consulta c
         ON c.id_paciente = p.id_paciente
ORDER BY p.nome;


-- ---------------------------------------------------------------------
-- Médicos com pelo menos cinco consultas cadastradas
-- Pergunta: quais médicos possuem pelo menos cinco consultas cadastradas,
--           exibindo o nome e a quantidade de consultas?
-- Requisito atendido: agrupamento com GROUP BY e filtro HAVING
-- ---------------------------------------------------------------------
SELECT u.id_usuario,
       u.nome AS medico,
       COUNT(c.id_consulta) AS total_consultas
FROM usuario u
     INNER JOIN medico m
         ON m.id_usuario = u.id_usuario
     INNER JOIN consulta c
         ON c.id_medico = m.id_usuario
GROUP BY u.id_usuario, u.nome
HAVING COUNT(c.id_consulta) >= 5
ORDER BY total_consultas DESC;


-- ---------------------------------------------------------------------
-- Pacientes que nunca faltaram a uma consulta
-- Pergunta: quais pacientes nunca tiveram nenhuma consulta com status
--           'FALTOU'? Ordenar por nome.
-- Requisito atendido: subconsulta correlacionada com NOT EXISTS
-- ---------------------------------------------------------------------
SELECT p.id_paciente,
       p.nome,
       p.cpf
FROM paciente p
WHERE NOT EXISTS (
    SELECT 1
    FROM consulta c
    WHERE c.id_paciente = p.id_paciente
      AND c.status = 'FALTOU'
)
ORDER BY p.nome;


-- PESSOA 2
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


-- PESSOA 3
-- ---------------------------------------------------------------------
-- Médicos escalados em todos os dias de expediente
-- Pergunta: quais médicos possuem escala cadastrada em todos os dias
--           da semana em que existe expediente na clínica, exibindo o
--           nome do médico?
-- Requisito atendido: Divisão relacional (duplo NOT EXISTS)
-- ---------------------------------------------------------------------
SELECT u.id_usuario,
       u.nome AS medico
FROM usuario u,
     medico m
WHERE u.id_usuario = m.id_usuario
  AND NOT EXISTS (
    SELECT 1
    FROM (SELECT DISTINCT dia_semana FROM escala_expediente) d
    WHERE NOT EXISTS (
        SELECT 1
        FROM escala_expediente e
        WHERE e.id_medico = m.id_usuario
          AND e.dia_semana = d.dia_semana
    )
)
ORDER BY u.nome;


-- ---------------------------------------------------------------------
-- Médicos com elevado volume de consultas realizadas
-- Pergunta: Quais médicos possuem mais de 5 consultas com status 'REALIZADA',
--           exibindo o nome do médico, CRM, UF e o total de consultas atendidas?
-- Requisito atendido: Agrupamento com GROUP BY e filtro HAVING sobre valor agregado
-- ---------------------------------------------------------------------
SELECT u.nome AS medico,
       m.crm,
       m.uf_crm,
       COUNT(c.id_consulta) AS total_consultas_realizadas
FROM usuario u,
     medico m,
     consulta c
WHERE u.id_usuario = m.id_usuario
  AND m.id_usuario = c.id_medico
  AND c.status = 'REALIZADA'
GROUP BY u.nome, m.crm, m.uf_crm
HAVING COUNT(c.id_consulta) > 5
ORDER BY total_consultas_realizadas DESC, u.nome;


-- PESSOA 4
-- ---------------------------------------------------------------------
-- Exames de 2026 ainda pendentes de quem tem consulta marcada
-- Pergunta: quais exames solicitados em 2026 ainda sem realização são de
--           pacientes com consulta agendada ou confirmada a partir de
--           21/11/2026? Exibir o exame, o paciente, o telefone, o tipo do
--           exame, a data da solicitação e a próxima consulta. Ordenar
--           pela próxima consulta, pelo paciente e pelo tipo do exame.
-- Requisito atendido: subconsulta correlacionada com EXISTS
-- ---------------------------------------------------------------------
SELECT es.id_exame,
       p.nome              AS paciente,
       p.telefone,
       te.nome             AS tipo_exame,
       es.data_solicitacao,
       (SELECT MIN(c2.data_hora_inicio)
        FROM consulta c2
        WHERE c2.id_paciente = p.id_paciente
          AND c2.status IN ('AGENDADA', 'CONFIRMADA')
          AND c2.data_hora_inicio >= TIMESTAMP '2026-11-21 00:00') AS proxima_consulta
FROM exame_solicitado es
     INNER JOIN tipo_exame  te ON te.id_tipo_exame = es.id_tipo_exame
     INNER JOIN atendimento a  ON a.id_atendimento = es.id_atendimento
     INNER JOIN consulta    c  ON c.id_consulta    = a.id_consulta
     INNER JOIN paciente    p  ON p.id_paciente    = c.id_paciente
WHERE es.data_realizacao IS NULL
  AND es.data_solicitacao >= DATE '2026-01-01'
  AND es.data_solicitacao <  DATE '2027-01-01'
  AND EXISTS (SELECT 1
              FROM consulta c2
              WHERE c2.id_paciente = p.id_paciente
                AND c2.status IN ('AGENDADA', 'CONFIRMADA')
                AND c2.data_hora_inicio >= TIMESTAMP '2026-11-21 00:00')
ORDER BY proxima_consulta, p.nome, te.nome;


-- ---------------------------------------------------------------------
-- Consultas realizadas em 2026 por convênio
-- Pergunta: para cada convênio, quantas consultas realizadas em 2026
--           foram cobertas por carteirinha e quantos pacientes diferentes
--           elas atenderam? Ordenar do convênio com mais consultas para
--           o com menos.
-- Requisito atendido: junção com NATURAL JOIN (id_consulta, id_paciente,
--                     id_carteirinha e id_convenio têm o mesmo nome nas
--                     tabelas unidas)
-- ---------------------------------------------------------------------
SELECT convenio.nome               AS convenio,
       convenio.registro_ans,
       COUNT(*)                    AS consultas,
       COUNT(DISTINCT id_paciente) AS pacientes
FROM consulta
     NATURAL JOIN consulta_convenio
     NATURAL JOIN carteirinha
     NATURAL JOIN convenio
WHERE consulta.status = 'REALIZADA'
  AND consulta.data_hora_inicio >= TIMESTAMP '2026-01-01 00:00'
  AND consulta.data_hora_inicio <  TIMESTAMP '2027-01-01 00:00'
GROUP BY convenio.nome, convenio.registro_ans
ORDER BY consultas DESC, convenio.nome;


-- PESSOA 5
-- ---------------------------------------------------------------------
-- Medicamentos prescritos em 2026
-- Pergunta: para cada medicamento prescrito em receitas emitidas em
--           2026, em quantas receitas ele aparece e quantos pacientes
--           diferentes o receberam? Ordenar do mais prescrito para o
--           menos prescrito.
-- Requisito atendido: junção escrita com JOIN ... USING (forma 4 de 4)

-- ---------------------------------------------------------------------
SELECT ir.medicamento,
       COUNT(DISTINCT id_receita)  AS qtd_receitas,
       COUNT(DISTINCT id_paciente) AS qtd_pacientes
FROM receita
     JOIN item_receita ir USING (id_receita)
     JOIN atendimento     USING (id_atendimento)
     JOIN consulta        USING (id_consulta)
WHERE receita.data_emissao >= DATE '2026-01-01'
  AND receita.data_emissao <  DATE '2027-01-01'
GROUP BY ir.medicamento
ORDER BY qtd_receitas DESC, ir.medicamento;


-- ---------------------------------------------------------------------
-- Taxa de faltas por especialidade em 2026
-- Pergunta: para cada especialidade, quantas consultas já ocorridas em
--           2026 (realizadas ou com falta do paciente) houve, quantas
--           foram faltas e qual o percentual de faltas? Ordenar da
--           especialidade com maior percentual para a menor.
-- Requisito atendido: consulta adicional (junção com JOIN ... USING)
-- ---------------------------------------------------------------------
SELECT e.nome                                        AS especialidade,
       COUNT(*)                                      AS consultas_ocorridas,
       COUNT(*) FILTER (WHERE c.status = 'FALTOU')   AS faltas,
       ROUND(100.0 * COUNT(*) FILTER (WHERE c.status = 'FALTOU') / COUNT(*), 2)
                                                     AS perc_faltas
FROM consulta c
     JOIN medico_especialidade USING (id_medico)
     JOIN especialidade e      USING (id_especialidade)
WHERE c.status IN ('REALIZADA', 'FALTOU')
  AND c.data_hora_inicio >= TIMESTAMP '2026-01-01 00:00'
  AND c.data_hora_inicio <  TIMESTAMP '2027-01-01 00:00'
GROUP BY e.nome
ORDER BY perc_faltas DESC, e.nome;
