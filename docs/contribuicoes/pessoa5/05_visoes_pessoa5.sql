-- =====================================================================
-- 05_visoes.sql
-- =====================================================================
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_agenda_recepcao AS
SELECT c.id_consulta,
       c.data_hora_inicio,
       c.data_hora_fim,
       c.status,
       p.nome            AS paciente,
       p.telefone        AS telefone_paciente,
       u.nome            AS medico,
       (SELECT string_agg(e.nome, ', ' ORDER BY e.nome)
          FROM medico_especialidade me
          JOIN especialidade e ON e.id_especialidade = me.id_especialidade
         WHERE me.id_medico = c.id_medico) AS especialidades,
       co.identificacao  AS consultorio,
       co.andar
FROM consulta c
     JOIN paciente    p  ON p.id_paciente     = c.id_paciente
     JOIN usuario     u  ON u.id_usuario      = c.id_medico
     JOIN consultorio co ON co.id_consultorio = c.id_consultorio
WHERE c.status IN ('AGENDADA', 'CONFIRMADA');