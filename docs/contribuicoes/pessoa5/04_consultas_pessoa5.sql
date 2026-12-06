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